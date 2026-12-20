extends Node
# Gameplay mod: punchier combat (faster attacks, hit-stop, screen shake, blood,
# slow-motion kills), half enemy health, double enemies, and double skill books.
# J turns the combat changes and enemy changes on and off.

const TOGGLE_KEY := KEY_J

# ---- tuning ----
const WEAPON_SPEED := 1.25
const KICK_SPEED := 1.3
const HEAVY_KNOCKBACK := 5.5     # power attacks and thrown things
const KICK_KNOCKBACK := 8.0
const HITSTOP := 0.07            # seconds of near-freeze on impact
const KILL_SLOWMO := 0.7         # seconds
const KILL_SLOWMO_SCALE := 0.25
const KILL_SLOWMO_CHANCE := 0.35 # always on the last enemy who was after you
const SHAKE := 0.06
const ENEMY_HEALTH := 0.5         # share of their normal health
const DOUBLE_ENEMIES := true
# Story and one-off characters that must stay one of a kind.
const UNIQUE_TYPES := [Npc.Type.GARY, Npc.Type.YOUNGLING, Npc.Type.PRINCESS, Npc.Type.MESSENGER,
	Npc.Type.SEER, Npc.Type.GLORIOUS_LEADER, Npc.Type.CAPTURED_MAGE, Npc.Type.GOBZILLA,
	Npc.Type.EL_LUCHADOR]

var enabled := true
var freeze_until := 0
var slow_until := 0
var time_held := false
var shake := 0.0
var sped: Array = []             # weapons we sped up
var was_kicking := false
const BOOK_BONUS := "book_bonus"   # books already topped up, kept in the save
var label: Label


func _ready() -> void:
	process_priority = 900
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	label = Label.new()
	label.position = Vector2(20, 48)
	layer.add_child(label)


func _on_node_added(node: Node) -> void:
	if node is HitBox:
		node.hit.connect(_on_hit.bind(node))
	var script = node.get_script()
	if script != null and script.resource_path == "res://ui/level_completed_panel.gd":
		node.visibility_changed.connect(_on_level_completed.bind(node))


func _player() -> Player:
	if not is_instance_valid(Level.level) or not Level.level.is_inside_tree():
		return null
	var p = Level.level.player
	return p if is_instance_valid(p) else null


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == TOGGLE_KEY:
		enabled = not enabled
		label.text = "Combat juice " + ("ON" if enabled else "OFF")
		get_tree().create_timer(1.5, true, false, true).timeout.connect(func(): label.text = "")


# Feel of a hit. What the hit does to the enemy belongs to the skills mod.
func _on_hit(target: Node3D, impact_pos: Vector3, _normal: Vector3, block_pos: Vector3, box: HitBox) -> void:
	var player := _player()
	if not enabled or player == null or not is_instance_valid(target) or not target is Npc:
		return
	var source: Entity = box.entity
	if not is_instance_valid(source):
		return
	var kick := box == player.kick_hitbox
	var weapon: bool = source is SmallItem and source.has_meta("juice_player") \
			and not (source.handled and source.handler != player)
	if not (kick or weapon):
		return
	var npc: Npc = target
	if npc.life <= 0:
		if not npc.has_meta("juice_dead"):
			npc.set_meta("juice_dead", true)
			_kill(npc, player, kick)
		return
	if not kick and npc.is_blocking_attack(block_pos):
		_impact(0.6)
		return
	var heavy: bool = weapon and (not source.handled or source.power_attack)
	_blood(npc, impact_pos, player, kick)
	_impact(1.8 if kick or heavy else 1.0)


func _blood(npc: Npc, impact_pos: Vector3, player: Player, kick: bool) -> void:
	var blood = npc.get_blood_color()
	if blood != null and not kick:
		var away := (npc.global_position - player.global_position).normalized()
		var p = Particles.instantiate_blood(npc, impact_pos, -away, blood)
		Particles.stop_particle(Level.level, p, 0.3, 1.0)


func _kill(npc: Npc, player: Player, kick: bool) -> void:
	var away := (npc.global_position - player.global_position).normalized()
	npc.velocity += away * (KICK_KNOCKBACK if kick else HEAVY_KNOCKBACK) + Vector3.UP * 3.0
	_impact(2.0)
	var others := 0
	for n in get_tree().get_nodes_in_group("npc"):
		if is_instance_valid(n) and n != npc and n.life > 0 and n.controller is AiController \
				and n.controller.is_aware() and n.global_position.distance_to(player.global_position) < 20.0:
			others += 1
	if others == 0 or randf() < KILL_SLOWMO_CHANCE:
		slow_motion()


func slow_motion() -> void:
	slow_until = Time.get_ticks_msec() + int(KILL_SLOWMO * 1000)


func _impact(strength: float) -> void:
	freeze_until = max(freeze_until, Time.get_ticks_msec() + int(HITSTOP * strength * 1000))
	shake = max(shake, SHAKE * strength)


func _process(delta: float) -> void:
	var player := _player()
	sync_books()
	if player == null or get_tree().paused:
		_restore_time()
		return
	_double_enemies()
	_update_enemy_health()
	_update_weapon_speed(player)
	_update_kick_speed(player)

	var now := Time.get_ticks_msec()
	if now < freeze_until:
		Engine.time_scale = 0.05
		time_held = true
	elif now < slow_until:
		Engine.time_scale = KILL_SLOWMO_SCALE
		time_held = true
	else:
		_restore_time()

	shake = move_toward(shake, 0.0, delta * 0.6 + 0.001)
	player.camera.h_offset = randf_range(-shake, shake)
	player.camera.v_offset = randf_range(-shake, shake)


func _restore_time() -> void:
	if time_held:
		time_held = false
		Engine.time_scale = Level.level.max_time_scale if is_instance_valid(Level.level) else 1.0


# Gives each ordinary enemy a partner beside it. Enemies the level's story
# tracks (they carry a colour tag) and tutorials are left alone.
func _double_enemies() -> void:
	if not DOUBLE_ENEMIES or not enabled or Level.level_idx in LevelData.TUTO_LEVELS:
		return
	for npc in get_tree().get_nodes_in_group("npc"):
		if not is_instance_valid(npc) or npc.has_meta("juice_twinned") or npc.is_queued_for_deletion():
			continue
		# Wait until it has landed, so there is known ground beside it.
		if npc.life <= 0 or not npc.is_on_floor():
			continue
		npc.set_meta("juice_twinned", true)
		if npc.id < 0 or npc.type in UNIQUE_TYPES or not npc.controller is AiController \
				or npc.controller.color != null:
			continue
		var spot = _free_spot(npc)
		if spot == null:
			continue
		var spawner = Level.Spawner.new()
		spawner.position = spot
		spawner.rotation = npc.rotation
		spawner.type = npc.type
		spawner.patrol = npc.controller.patrol
		# A negative id keeps partners out of the game's checkpoint bookkeeping.
		var twin = Level.level.spawn_npc(spawner, null, false, -2 - npc.id)
		twin.set_meta("juice_twinned", true)


# A walkable point about a step away, with no wall in between.
func _free_spot(npc: Npc):
	var astar = Level.level.level_gridmap.astar.astar3d
	var space := npc.get_world_3d().direct_space_state
	for distance in [1.2, 2.0]:
		for i in 8:
			var want: Vector3 = npc.global_position + distance * Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
			var point: Vector3 = astar.get_point_position(astar.get_closest_point(want - Vector3.UP * 0.8))
			var spot := Vector3(point.x, npc.global_position.y, point.z)
			var gap := spot.distance_to(npc.global_position)
			if gap < 0.8 or gap > 2.6:
				continue
			var down := PhysicsRayQueryParameters3D.create(spot, spot + Vector3.DOWN * 1.6,
				1 << (Collision.Layers.WALLS - 1))
			var across := PhysicsRayQueryParameters3D.create(npc.global_position, spot,
				1 << (Collision.Layers.WALLS - 1))
			if space.intersect_ray(down).is_empty() or not space.intersect_ray(across).is_empty():
				continue
			var crowded := false
			for other in get_tree().get_nodes_in_group("npc"):
				if is_instance_valid(other) and other.global_position.distance_to(spot) < 0.8:
					crowded = true
			if not crowded:
				return spot
	return null


# Scales every enemy once, including ones that spawn later. J scales them back.
func _update_enemy_health() -> void:
	for npc in get_tree().get_nodes_in_group("npc"):
		if not is_instance_valid(npc) or npc.has_meta("juice_health") == enabled:
			continue
		var scale := ENEMY_HEALTH if enabled else 1.0 / ENEMY_HEALTH
		npc.max_life *= scale
		npc.life *= scale
		if enabled:
			npc.set_meta("juice_health", true)
		else:
			npc.remove_meta("juice_health")


# Only weapons in your hands get faster; anything you drop goes back to normal.
func _update_weapon_speed(player: Player) -> void:
	var held = player.handled_entity
	if is_instance_valid(held) and held is SmallItem:
		held.set_meta("juice_player", true)
	for item in sped.duplicate():
		if not is_instance_valid(item):
			sped.erase(item)
		elif item != held or not enabled:
			item.handle_speed = item.get_meta("juice_speed")
			item.remove_meta("juice_speed")
			sped.erase(item)
			# An enemy picked it up: its hits are no longer yours.
			if item.handled and item.handler != player:
				item.remove_meta("juice_player")
	if enabled and is_instance_valid(held) and held is SmallItem and not held.has_meta("juice_speed"):
		held.set_meta("juice_speed", held.handle_speed)
		held.handle_speed *= WEAPON_SPEED
		sped.append(held)


func _update_kick_speed(player: Player) -> void:
	var kicking: bool = player.model.is_kick() or player.model.is_low_kick()
	if enabled and kicking and not was_kicking:
		player.model.at["parameters/time_scale/scale"] *= KICK_SPEED
	was_kicking = kicking
# ---------------------------------------------------------------- skill books

# The game gives one point per book. Add the second one for every book in the
# save that has not had it yet: old finds at first load, new ones as picked up.
func sync_books() -> void:
	var save = Savegame.current
	if save == null:
		return
	var found := 0
	for books in save.found_books.values():
		found += books.size()
	var paid: int = save.get_meta(BOOK_BONUS, 0)
	if found <= paid:
		return
	save.skill_points += found - paid
	save.set_meta(BOOK_BONUS, found)
	save.save_to_file()
	if is_instance_valid(UI.ui):
		UI.ui.update_skill_points()


# The end-of-level screen reads this just after it is shown.
func _on_level_completed(panel: Control) -> void:
	if panel.visible:
		LevelCompletedPanel.book_skill_points *= 2


