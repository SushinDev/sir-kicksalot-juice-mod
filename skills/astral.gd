extends Node
# Astral Projection (X). Telekinesis cast while astral possesses
# a weapon or grabs an enemy: it floats with you, to swing or throw.

const ASTRAL_KEY := KEY_X

# Added to the tree by skills.gd.
const ASTRAL_SKILL := "metadata/astral_projection"

const ASTRAL_START_COST := 10.0
const ASTRAL_DRAIN := 4.0        # mana per second
const POSSESS_COST := 10.0       # what Telekinesis costs on an item
const ENEMY_COST := 40.0         # and on a person
const TK_DRAIN := 3.0            # mana per second while possessing something
const TK_RANGE := 20.0
const TK_PULL_SPEED := 16.0
const SWING_TIME := 0.35
const SWING_REACH := 2.0
const SPELL_COOLDOWN := 0.8
# Keys that would make the empty body act while you are away from it.
const BODY_ACTIONS := ["attack", "block", "kick", "spell", "throw", "throw_drop", "drop",
	"swap_weapon", "grab", "jump", "roll", "crouch", "life_potion", "mana_potion"]

var astral := false
var body: Player
var held: Entity
var last_life := 0.0
var swing := -1.0
var arrived := false    # the held object has reached the astral eye
var cooldown := 0.0
var label: Label
var crosshair: Label


func _ready() -> void:
	# Run after the game's own nodes, so held objects stay where we put them.
	process_priority = 1000
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	label = Label.new()
	label.position = Vector2(20, 20)
	layer.add_child(label)
	crosshair = Label.new()
	crosshair.text = "+"
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	layer.add_child(crosshair)
	label.hide()
	crosshair.hide()


func _owns(skill: String) -> bool:
	return get_parent().owns(skill)


func _player() -> Player:
	if not is_instance_valid(Level.level) or not Level.level.is_inside_tree():
		return null
	var p = Level.level.player
	if not is_instance_valid(p) or p.life <= 0 or not is_instance_valid(p.controller):
		return null
	return p


func _view() -> Camera3D:
	return body.controller.free_camera if astral else body.camera


func _ensure_mana() -> void:
	if body.max_mana <= 0.0:
		body.max_mana = Player.BASE_MANA
		body.mana = body.max_mana


func _drain(amount: float) -> bool:
	body.mana = max(body.mana - amount, 0.0)
	body.time_mana_use = 0.0
	return body.mana > 0.0


func _fail() -> void:
	Sound.play(body, "error")
	body.ui.stat_bars.flash_mana()


# ---------------------------------------------------------------- astral

func start_astral() -> bool:
	body = _player()
	# While mind controlling, the player's controller is not on the body.
	if body == null or not body.controller is PlayerController or not _owns(ASTRAL_SKILL):
		return false
	_ensure_mana()
	if body.mana <= ASTRAL_START_COST:
		_fail()
		return false
	_drain(ASTRAL_START_COST)
	body.release_block()
	body.reset_spell()
	var controller = body.controller
	controller.buffered_action = null
	controller.camera_target_rotation = controller.target_rotation
	controller.set_camera_mode(PlayerController.CameraMode.FREE)
	controller.free_camera.global_position = body.pov.global_position
	controller.free_camera.fov = body.camera.fov
	astral = true
	last_life = body.life
	Sound.play(body, "mind_control")
	return true


func end_astral() -> void:
	if not astral:
		return
	astral = false
	_release()
	if is_instance_valid(body) and is_instance_valid(body.controller) and body.controller is PlayerController:
		body.controller.set_camera_mode(PlayerController.CameraMode.FPS)
		UI.ui.visible = true
		Sound.play(body, "mind_control")


# Cast the selected spell as if the caster stood where the astral eye is.
func cast_from_astral() -> void:
	var action = body.selected_action_item
	if cooldown > 0.0 or action in [Humanoid.ActionItem.LIFE_POTION, Humanoid.ActionItem.MANA_POTION]:
		return
	cooldown = SPELL_COOLDOWN
	var skill_mod = get_parent()
	if action == skill_mod.BOIL_SPELL:
		skill_mod.blood_boil()
		return
	if action == Humanoid.ActionItem.TELEPORT_SPELL and possess():
		return
	var eye: Transform3D = _view().global_transform
	var rot: Vector3 = body.controller.camera_target_rotation
	var mind: bool = action == Humanoid.ActionItem.MIND_CONTROL_SPELL
	if mind:
		# Mind control moves the real camera itself, so come home first.
		end_astral()

	var old_body := body.global_transform
	var old_pov := body.pov.transform
	var old_camera := body.camera.transform
	body.rotation = Vector3(0, rot.y, 0)
	body.pov.rotation = Vector3(rot.x, 0, 0)
	body.global_position += eye.origin - body.pov.global_position
	body.camera.global_transform = eye
	var cast_position := body.global_position

	body.action_item_in_progress = action
	body.trigger_spell()

	# The teleport spell moves the body on purpose: keep that.
	var teleported := action == Humanoid.ActionItem.TELEPORT_SPELL \
		and body.global_position.distance_to(cast_position) > 0.05
	if not teleported:
		body.global_transform = old_body
	body.pov.transform = old_pov
	body.velocity = Vector3.ZERO
	if body.controller is PlayerController:
		body.camera.transform = old_camera
		if teleported:
			end_astral()


# ---------------------------------------------------------------- telekinesis


func _find_target() -> Entity:
	var view := _view()
	var origin := view.global_position
	var forward := -view.global_transform.basis.z
	var best: Entity = null
	var best_score := 0.94    # about 20 degrees around the crosshair
	for e in get_tree().get_nodes_in_group("entity"):
		if not is_instance_valid(e) or not (e is SmallItem or e is Npc) or e == held or e.handled or not e.is_inside_tree():
			continue
		if e is Npc and e.type == Npc.Type.SEER:
			continue
		var to: Vector3 = e.global_position - origin
		if to.length() > TK_RANGE or to.length() < 0.1:
			continue
		var score := forward.dot(to.normalized())
		if score <= best_score:
			continue
		var ray := PhysicsRayQueryParameters3D.create(origin, e.global_position + 0.2 * Vector3.UP,
			1 << (Collision.Layers.WALLS - 1), [e.get_rid(), body.get_rid()])
		var hit := view.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and hit.position.distance_to(e.global_position) > 0.6:
			continue
		best = e
		best_score = score
	return best


# Telekinesis cast on a weapon possesses it; cast at nothing, it lets go.
# Returns false when the spell should be cast normally instead.
func possess() -> bool:
	var target := _find_target()
	if target == null:
		if not is_instance_valid(held):
			return false
		_release()
		return true
	var cost := ENEMY_COST if target is Npc else POSSESS_COST
	if body.mana < cost:
		_fail()
		return true
	_release()
	_drain(cost)
	_unstick(target)
	held = target
	if target is SmallItem:
		target.set_meta("juice_player", true)    # it hits like your own
	elif target.life > 0:
		target.prone(-1, false, false, true)
	arrived = false
	held.add_collision_exception_with(body)
	Sound.play(body, "spell_teleport")
	return true


# A swung or thrown blade can stick in walls and enemies: pull it free.
func _unstick(e: Entity) -> void:
	var holder = e.get("planting_entity")
	if is_instance_valid(holder):
		holder.unplant(e)


func _release() -> void:
	if is_instance_valid(held) and not held.handled:
		if held is SmallItem:
			held.set_lethal(false, [])
		held.velocity = Vector3.ZERO if held.velocity.length() < 1.0 else 0.2 * held.velocity
	held = null
	swing = -1.0


func throw_held() -> void:
	if not is_instance_valid(held):
		return
	var view := _view()
	var direction := -view.global_transform.basis.z
	var thrown := held
	held = null
	swing = -1.0
	_unstick(thrown)
	if thrown is Npc:
		thrown.push(144.0 * thrown.weight, direction)
		thrown.velocity = 12.0 * direction + 2.0 * Vector3.UP
		Sound.play(body, "swoosh")
		return
	thrown.velocity = Humanoid.THROW_SPEED * direction
	thrown.on_thrown()
	if thrown is SmallItem:
		_arm(thrown)
	Sound.play(body, "swoosh")


func swing_held() -> void:
	if is_instance_valid(held) and swing < 0.0:
		swing = 0.0
		if held is SmallItem:
			_arm(held)
		Sound.play(body, "swoosh")


func _arm(item: SmallItem) -> void:
	item.set_lethal(true, [body, item])
	item.attacker_skills = body.skills
	item.attack_dir = SmallItem.AttackDir.THROW


func _move_held(delta: float) -> void:
	if not is_instance_valid(held) or held.handled or not held.is_inside_tree():
		held = null
		return
	if not _drain(TK_DRAIN * delta):
		_release()
		return
	_unstick(held)
	var view := _view()
	var forward := -view.global_transform.basis.z

	# Float it in front of the astral eye.
	var reach := 2.2 if held is Npc else 1.5
	var goal: Vector3 = view.global_position + reach * forward - 0.3 * view.global_transform.basis.y
	if swing >= 0.0:
		swing += delta / SWING_TIME
		goal += forward * SWING_REACH * sin(PI * min(swing, 1.0))
	# A lethal blade ignores walls, so stop it here or it sinks through the floor.
	var ray := PhysicsRayQueryParameters3D.create(view.global_position, goal,
		1 << (Collision.Layers.WALLS - 1), [held.get_rid(), body.get_rid()])
	var hit := view.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		goal = hit.position.move_toward(view.global_position, 0.3)
	if arrived and held.global_position.distance_to(goal) > 4.0:
		held.global_position = goal    # left behind a wall: rejoin the spirit
	elif held.global_position.distance_to(goal) < 1.0:
		arrived = true
	var motion := (goal - held.global_position).limit_length(TK_PULL_SPEED * delta)
	held.move_and_collide(motion)
	if held is SmallItem:
		# Point the blade where you look.
		held.global_basis = (view.global_basis * Basis(Vector3.RIGHT, -PI / 2)).scaled(held.global_basis.get_scale())
	# Velocity is what the game's hit code reads for knockback direction.
	held.velocity = Humanoid.THROW_SPEED * forward if swing >= 0.0 and held is SmallItem else Vector3.ZERO
	if swing >= 1.0:
		swing = -1.0
		if held is SmallItem:
			held.set_lethal(false, [])


# ---------------------------------------------------------------- input / loop

func _input(event: InputEvent) -> void:
	if get_tree().paused or _player() == null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == ASTRAL_KEY:
			if astral:
				end_astral()
			else:
				start_astral()
			get_viewport().set_input_as_handled()
			return
	if not astral:
		return
	for action in BODY_ACTIONS:
		if InputMap.has_action(action) and event.is_action(action):
			if event.is_action_pressed(action):
				if action == "spell":
					cast_from_astral()
				elif action == "attack":
					swing_held()
				elif action == "block" or action == "throw":
					throw_held()
			# Releases pass through so the body never gets a stuck button.
			if event.is_pressed():
				get_viewport().set_input_as_handled()
			return


func _process(delta: float) -> void:
	cooldown = max(cooldown - delta, 0.0)
	var player := _player()
	if player == null or player != body:
		if astral:
			# Died, or left the level.
			astral = false
			if is_instance_valid(body) and is_instance_valid(body.controller) and body.controller is PlayerController:
				body.controller.set_camera_mode(PlayerController.CameraMode.FPS)
		held = null
		body = player
		label.hide()
		crosshair.hide()
		return

	if astral:
		if body.life < last_life:
			end_astral()    # pain snaps you back
		elif not _drain(ASTRAL_DRAIN * delta):
			end_astral()
		else:
			last_life = body.life
			var rise := float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Z))
			body.controller.free_camera.global_position += 4.0 * rise * delta * Vector3.UP
			UI.ui.visible = true    # keep the mana bar on screen

	_move_held(delta)

	label.visible = astral
	crosshair.visible = astral
	if astral:
		label.text = "ASTRAL  -  X: return   E/Z: up/down   Spell key: cast (Telekinesis: possess a weapon or enemy)   Attack: swing   Block: throw"
