extends Node
# The skills mod: every new skill. Melee skills are in melee.gd and Astral
# Projection in astral.gd, both loaded from here.
# This file puts the skills in the tree and runs Focus, Arrow Time,
# Silent Steps and Fly Kick.

const STAGGER := "metadata/stagger"
const CHARGE := "metadata/charged_attack"
const PARRY := "metadata/parry"
const FOCUS := "metadata/focus"
const ARROW_TIME := "metadata/arrow_time"
const SILENT := "metadata/silent_steps"
const ASTRAL := "metadata/astral_projection"
const FLY_KICK := "metadata/fly_kick"
const BLOOD_BOIL := "metadata/blood_boil"
const GLASS := "metadata/glass_cannon"
const SLEEP := "metadata/sleep_spell"
const ROLL_STRIKE := "metadata/roll_strike"
const AIR_STRIKE := "metadata/air_strike"
const SLOW := "metadata/slow_motion"
const WALL_JUMP := "metadata/wall_jump"
# The game links these two directly; Wall Jump sits between them instead.
const REPLACED_LINK := ["backstab", "grappling_hook"]
const MINE := [STAGGER, CHARGE, PARRY, FOCUS, ARROW_TIME, SILENT, ASTRAL, FLY_KICK, BLOOD_BOIL, GLASS, SLOW, WALL_JUMP, SLEEP, ROLL_STRIKE, AIR_STRIKE]
const OLD_TK := "metadata/telekinesis"    # removed: points are handed back
const OLD_TK_COST := 2

const LINKS := [[SLEEP, "big_spells"], [CHARGE, "strength"], [AIR_STRIKE, "high_kick"], [STAGGER, "fencing"], ["fencing", PARRY], ["low_kick", FLY_KICK],
	["big_spells", BLOOD_BOIL], ["more_mana", GLASS], [SLOW, FOCUS], ["backstab", WALL_JUMP], [WALL_JUMP, "grappling_hook"],
	["head_shot", FOCUS], ["double_jump", ARROW_TIME], ["fast_sneak", SILENT],
	["illusion", ASTRAL], [ASTRAL, "mind_control"]]

# The tree is full, so it gets three more columns: each colour shifts right and
# these few move to make room next to their prerequisites.
const MOVED := {
	STAGGER: Vector2(0, 0), CHARGE: Vector2(2, 0), PARRY: Vector2(0, 2), "block_arrows": Vector2(0, 4),
	ROLL_STRIKE: Vector2(10, 4), AIR_STRIKE: Vector2(8, 0), "endurance": Vector2(10, 0),
	WALL_JUMP: Vector2(16, 0), "backstab": Vector2(18, 0), "low_profile": Vector2(20, 0), "arrow_in_the_knee": Vector2(14, 0), SLOW: Vector2(12, 0), FLY_KICK: Vector2(8, 8), "self_defence": Vector2(10, 8),
	FOCUS: Vector2(10, 2), ARROW_TIME: Vector2(10, 6), SILENT: Vector2(18, 2), "sneak_magic": Vector2(20, 2),
}
const BUTTON := Vector2(36, 40)
const LAST_COLUMN := 30.0

const FINISHER_TEXT := "{VALUE1} damage when the target is on the ground.\nMelee hits on downed or parried enemies execute them"

# A spell of our own, numbered just past the game.s last one (Teleport).
const BOIL_SPELL := 9
const BOIL_NAME := "Blood Boil"
const SLEEP_SPELL := 10
const SLEEP_NAME := "Sleep"

const SLOW_SCALE := 0.35             # Left Alt slow motion
const WALL_REACH := 0.8             # how close a wall must be to jump off it
const WALL_PUSH := 7.0              # m/s away from the wall
const WALL_PUSH_TIME := 0.25        # seconds the push lasts whatever you press
const WALL_FACING := 0.7            # looking this squarely at a wall means climbing it
const BOIL_COST := 80.0
const BOIL_RANGE := 20.0
const BOIL_RADIUS := 3.5              # enemies this close to the blast catch fire
const BOIL_MAX_LIFE := 100.0         # tougher enemies survive with a chunk gone
const BOIL_BOSS_RATIO := 0.4
const GLASS_LIFE := 0.5
const GLASS_MANA := 1.5              # both the pool and its refill

const FOCUS_ZOOM := 0.55           # share of the normal field of view
const FOCUS_GRAVITY := 0.3         # share of the normal arrow drop
const FOCUS_HEADSHOT := 2.0
const FOCUS_TIME_SCALE := 0.35
const FOCUS_DRAW := 2.0
const FLY_KICK_SPEED := 14.0          # forward m/s
const FLY_KICK_LIFT := 2.0
const ARROW_TIME_SCALE := 0.15
const ARROW_TIME_DRAW := 3.0       # draw faster, or it takes forever in slow motion

var focusing := false
var slowed := false
var kicking := false
var flown := false              # one dash per time in the air
var casting := -1           # which of our spells is being cast
var spells := {}             # spell number -> skill, name, cost, icon, text
var icons := {}
var sleep: Node              # Sleep, from sleep.gd
var astral: Node             # Astral Projection, from astral.gd
var melee: Node              # the melee skills, from melee.gd
var slow_on := false        # toggled with Left Alt
var slow_applied := false
var alt_down := false       # Alt is held and nothing else has used it
var slow_label: Label
var wall_used := false      # one wall jump per time in the air
var push := Vector3.ZERO
var push_left := 0.0
var old_finisher := ""


func _ready() -> void:
	var folder: String = get_script().resource_path.get_base_dir()
	melee = load(folder + "/melee.gd").new()
	add_child(melee)
	sleep = load(folder + "/sleep.gd").new()
	add_child(sleep)
	astral = load(folder + "/astral.gd").new()
	add_child(astral)
	spells = {
		BOIL_SPELL: {"skill": BLOOD_BOIL, "name": BOIL_NAME, "cost": BOIL_COST, "icon": Sprites.Sprite.FIRE,
			"text": "Makes an enemy burst apart.\nEnemies near it catch fire"},
		SLEEP_SPELL: {"skill": SLEEP, "name": SLEEP_NAME, "cost": sleep.COST, "icon": Sprites.Sprite.ILLUSION,
			"text": "Puts an enemy to sleep for 10 seconds.\nAny damage wakes them"},
	}
	process_priority = 950
	get_tree().node_added.connect(_on_node_added)
	# Arrows move in _process, so look ahead of them for headshots.
	var early := Node.new()
	early.set_script(_watcher())
	early.mod = self
	early.process_priority = -100
	early.process_mode = Node.PROCESS_MODE_ALWAYS    # menus pause the game
	add_child(early)
	# And one that runs after the HUD, to fill in what it does not know about.
	var late := Node.new()
	late.set_script(_script("extends Node\nvar mod\nfunc _process(_delta):\n\tmod.draw_spell()\n"))
	late.mod = self
	late.process_priority = 1000
	late.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(late)
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	slow_label = Label.new()
	slow_label.text = "SLOW MOTION"
	slow_label.position = Vector2(20, 76)
	slow_label.hide()
	layer.add_child(slow_label)


func _script(source: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = source
	s.reload()
	return s


func _watcher() -> GDScript:
	var s := GDScript.new()
	s.source_code = "extends Node\nvar mod\nfunc _process(delta):\n\tmod.check_arrows(delta)\n"
	s.reload()
	return s


func player() -> Player:
	if not is_instance_valid(Level.level) or not Level.level.is_inside_tree():
		return null
	var p = Level.level.player
	return p if is_instance_valid(p) else null


# Tutorials use throwaway skill sets that can't be changed, so allow everything.
func owns(skill: String) -> bool:
	var p := player()
	return p != null and p.skills != null and (p.skills.no_save or p.skills.get(skill) == 1)


# ---------------------------------------------------------------- skill tree

# The skills are only listed while a skill panel is open: other screens total up
# every listed skill on saves that may not have these yet.
func _on_node_added(node: Node) -> void:
	if node is Projectile:
		_on_projectile(node)
		return
	var script = node.get_script()
	if script == null:
		return
	if script.resource_path == "res://ui/skill_tree.gd":
		_add_skills()    # before it builds its buttons
		node.ready.connect(_layout.bind(node))
	elif script.resource_path == "res://ui/skills_panel.gd":
		node.visibility_changed.connect(_on_panel_visibility.bind(node))


func _on_panel_visibility(panel: Control) -> void:
	if not panel.is_visible_in_tree():
		_remove_skills()
		return
	_init_skills(Savegame.current.skills if Savegame.current else null)
	_init_skills(panel.skills)
	_refund_telekinesis(panel)
	_add_skills()
	panel.update()
	panel.tree_panel.queue_redraw()


func _init_skills(skills: Skills) -> void:
	if skills == null:
		return
	for skill in MINE:
		if skills.get(skill) == null:
			skills.set(skill, 0)


func _refund_telekinesis(panel: Control) -> void:
	var save = Savegame.current
	if save == null or save.skills == null or save.skills.get(OLD_TK) != 1:
		return
	save.skills.set(OLD_TK, 0)
	save.skill_points += OLD_TK_COST
	if panel.skills != null and not panel.skills.no_save:
		panel.skills.set(OLD_TK, 0)
		panel.nb_skill_points += OLD_TK_COST


func _add_skills() -> void:
	if Skills.skills_data.has(STAGGER):
		return
	var data: Dictionary = Skills.skills_data
	data[STAGGER] = Skills.SkillData.new(1, 0, 0, true, Color.RED, Sprites.Sprite.PRONE,
		"Stagger", "Melee hits make enemies flinch and reel back.\nThree quick hits, a heavy blow or a kick knocks them down")
	data[CHARGE] = Skills.SkillData.new(1, 0, 0, true, Color.RED, Sprites.Sprite.POWER_ATTACK,
		"Charged Attack", "Hold {attack} as long as you like.\nA charged blow hits a little harder")
	data[PARRY] = Skills.SkillData.new(2, 0, 4, false, Color.RED, Sprites.Sprite.FENCING,
		"Parry", "Block just before a blow lands to disarm the attacker\nand leave them open")
	data[FOCUS] = Skills.SkillData.new(2, 8, 2, false, Color.GREEN, Sprites.Sprite.SEE,
		"Focus", "Draw your bow while crouching: time slows, you zoom in,\narrows drop less and headshot damage is doubled")
	data[ARROW_TIME] = Skills.SkillData.new(2, 8, 6, false, Color.GREEN, Sprites.Sprite.DOUBLE_JUMP,
		"Arrow Time", "Draw your bow in mid-air to slow time to a crawl")
	data[SILENT] = Skills.SkillData.new(3, 14, 2, false, Color.GREEN, Sprites.Sprite.HEAR,
		"Silent Steps", "Your footsteps make no sound")
	data[ASTRAL] = Skills.SkillData.new(4, 16, 6, false, Color.BLUE, Sprites.Sprite.MIND_CONTROL,
		"Astral Projection", "Press X to leave your body and fly, casting spells from there.\nCast Telekinesis on a weapon to possess it.\nDrains mana. Your body stays vulnerable")
	data[FLY_KICK] = Skills.SkillData.new(2, 6, 8, false, Color.RED, Sprites.Sprite.HIGH_KICK,
		"Fly Kick", "Kick in mid-air to launch yourself forward")
	data[SLOW] = Skills.SkillData.new(2, 7, 0, true, Color.GREEN, Sprites.Sprite.ADRENALINE,
		"Slow Motion", "Tap Left Alt to slow time, and again to stop")
	data[ROLL_STRIKE] = Skills.SkillData.new(1, 6, 4, true, Color.RED, Sprites.Sprite.ROLL,
		"Roll Strike", "Attack right after a roll, or click during one,\nto skip the windup and strike very fast")
	data[AIR_STRIKE] = Skills.SkillData.new(1, 0, 6, true, Color.RED, Sprites.Sprite.HIGH_KICK,
		"Air Strike", "Melee attacks in the air do 20% more damage\nand swing 30% faster")
	data[SLEEP] = Skills.SkillData.new(3, 24, 0, true, Color.BLUE, Sprites.Sprite.ILLUSION,
		SLEEP_NAME, "A spell that puts an enemy to sleep for 10 seconds.\nAny damage wakes them.\nSpell Trap: makes a sleep trap\nBig Spells: sleeps everyone around the impact\nInfuse Weapons: your blows send enemies to sleep")
	data[BLOOD_BOIL] = Skills.SkillData.new(4, 19, 4, false, Color.BLUE, Sprites.Sprite.FIRE,
		BOIL_NAME, "A spell that makes an enemy burst apart.\nEnemies near it catch fire")
	data[GLASS] = Skills.SkillData.new(4, 22, 6, false, Color.BLUE, Sprites.Sprite.DEAD,
		"Glass Cannon", "-50% Life\n+50% Mana and mana regeneration")
	Skills.skill_links.append_array(LINKS)
	Skills.skill_links.erase(REPLACED_LINK)
	data[WALL_JUMP] = Skills.SkillData.new(2, 11, 0, false, Color.GREEN, Sprites.Sprite.HIGH_KICK,
		"Wall Jump", "Press {jump} in mid-air next to a wall to leap away from it.\nDoes nothing while you face the wall")
	old_finisher = data["finisher"].description
	data["finisher"].description = FINISHER_TEXT


func _remove_skills() -> void:
	if not Skills.skills_data.has(STAGGER):
		return
	for skill in MINE:
		Skills.skills_data.erase(skill)
	for link in LINKS:
		Skills.skill_links.erase(link)
	if not REPLACED_LINK in Skills.skill_links:
		Skills.skill_links.append(REPLACED_LINK)
	Skills.skills_data["finisher"].description = old_finisher


func column_of(skill: String) -> Vector2:
	if MOVED.has(skill):
		return MOVED[skill]
	var d = Skills.skills_data[skill]
	var shift := 2 if d.color == Color.RED else (4 if d.color == Color.GREEN else 6)
	return Vector2(d.x + shift, d.y)


func _layout(tree: Control) -> void:
	var step := (maxf(tree.size.x, 595.0) - BUTTON.x - 8.0) / LAST_COLUMN
	for skill in tree.buttons:
		if not Skills.skills_data.has(skill):
			continue
		var cell := column_of(skill)
		var button: Button = tree.buttons[skill]
		button.custom_minimum_size = BUTTON
		button.size = BUTTON
		button.position = Vector2(4.0 + step * cell.x, 10.0 + 25.0 * cell.y)
	tree.queue_redraw()


# ---------------------------------------------------------------- archery

func _bow(p: Player) -> bool:
	var held = p.handled_entity
	return is_instance_valid(held) and held is SmallItem and held.type == SmallItem.Type.BOW


func _on_projectile(p: Projectile) -> void:
	if focusing and p.type == Projectile.Type.ARROW and not p.grappling_hook:
		p.gravity *= FOCUS_GRAVITY
		p.set_meta("focus", true)


# Double the damage of a focused arrow just before it strikes a head.
func check_arrows(delta: float) -> void:
	if get_tree().paused or not is_instance_valid(Level.level):
		return
	for p in Level.level.find_children("*", "CharacterBody3D", false, false):
		if not p is Projectile or not p.has_meta("focus"):
			continue
		# Point it the way the arrow itself is about to, so the shapes match.
		var next: Vector3 = p.velocity - Vector3.UP * p.gravity * delta
		if next.x != 0.0 or next.z != 0.0:
			p.look_at(p.global_position + next)
		var motion: Vector3 = next * delta
		var col: KinematicCollision3D = p.move_and_collide(motion, true)
		if col == null or col.get_collider() == null:
			continue
		var collider = col.get_collider()
		var entity = collider.get_entity() if collider.has_method("get_entity") else null
		if entity is Humanoid and not entity.model.is_prone() and entity.is_headshot(col.get_position()):
			p.damage_amount *= FOCUS_HEADSHOT
			p.sneak_damage *= FOCUS_HEADSHOT
			p.remove_meta("focus")


# True while the bow is being drawn or held at full draw.
func _drawing(p: Player) -> bool:
	return p.controller is PlayerController and p.life > 0 and _bow(p) and p.model.is_shooting() \
		and Input.is_action_pressed("attack") and not p.handled_entity.grapple_shot


# Focus is a crouched draw, Arrow Time a mid-air one. Both slow time.
func _update_bow(p: Player) -> void:
	var drawing := _drawing(p)
	var airborne: bool = not p.is_on_floor() and p.ladder_grabbed == null
	var want_focus: bool = drawing and p.crouched and owns(FOCUS)
	var want_air: bool = drawing and airborne and owns(ARROW_TIME)

	if want_focus:
		p.camera.fov = lerpf(p.camera.fov, Config.config.fov * FOCUS_ZOOM, 0.25)
	elif focusing:
		p.camera.fov = Config.config.fov
	focusing = want_focus

	if want_focus or want_air:
		Engine.time_scale = ARROW_TIME_SCALE if want_air else FOCUS_TIME_SCALE
		# Draw faster, to make up for some of the slowness.
		var draw: float = ARROW_TIME_DRAW if want_air else FOCUS_DRAW
		var at = p.model.at
		var speed: float = at["parameters/upper_body_time_scale/scale"]
		if not p.shoot_loaded and speed > 0.0 and speed < draw:
			at["parameters/upper_body_time_scale/scale"] = draw
	elif slowed:
		_restore_time()
	slowed = want_focus or want_air


func _update_fly_kick(p: Player) -> void:
	var now: bool = p.model.is_kick() or p.model.is_low_kick()
	var airborne: bool = not p.is_on_floor() and p.ladder_grabbed == null
	if not airborne:
		flown = false
	elif now and not kicking and not flown and p.controller is PlayerController and owns(FLY_KICK):
		flown = true
		var forward := -p.global_transform.basis.z
		forward.y = 0.0
		p.velocity = forward.normalized() * FLY_KICK_SPEED + Vector3.UP * maxf(p.velocity.y, FLY_KICK_LIFT)
		Sound.play(p, "swoosh")
	kicking = now


func _restore_time() -> void:
	Engine.time_scale = Level.level.max_time_scale if is_instance_valid(Level.level) else 1.0


func _process(_delta: float) -> void:
	var p := player()
	if p == null or get_tree().paused or not is_instance_valid(p.controller):
		_update_slow(p)
		if slowed:
			slowed = false
			_restore_time()
		return
	_update_bow(p)
	_update_fly_kick(p)
	_update_glass(p, _delta)
	_update_spell(p)
	_update_slow(p)
	_update_wall_jump(p, _delta)
	if owns(SILENT) and p.step_sound_time < 0.5:
		# The game plays a step when this runs out. Landing still makes noise.
		p.step_sound_time = 1.0


# ---------------------------------------------------------------- glass cannon

# Not granted by tutorials' "everything unlocked": halving health isn't a bonus.
func _update_glass(p: Player, delta: float) -> void:
	var on: bool = p.skills != null and p.skills.get(GLASS) == 1
	# Levels and other skills set these too, so scale whatever is there now.
	_scale_pool(p, "life", GLASS_LIFE, on)
	_scale_pool(p, "mana", GLASS_MANA, on)
	if on and p.time_mana_use >= Player.MANA_RECHARGE_DELAY and not p.controller is MindControllingController:
		var rate: float = Player.MANA_RECHARGE_RATE * (Skills.MANA_REGEN_RATIO if p.skills.mana_regen else 1.0)
		p.mana = move_toward(p.mana, p.max_mana, (GLASS_MANA - 1.0) * rate * delta * Player.BASE_MANA)


func _scale_pool(p: Player, pool: String, ratio: float, on: bool) -> void:
	var max_name := "max_" + pool
	var tag := "glass_" + pool    # the maximum as we last left it
	var now: float = p.get(max_name)
	var ours: bool = p.has_meta(tag) and is_equal_approx(now, p.get_meta(tag))
	if on == ours or now <= 0.0:
		if not on and p.has_meta(tag):
			p.remove_meta(tag)
		return
	var factor := ratio if on else 1.0 / ratio
	p.set(max_name, now * factor)
	p.set(pool, p.get(pool) * factor)
	if on:
		p.set_meta(tag, now * factor)
	else:
		p.remove_meta(tag)


# ---------------------------------------------------------------- blood boil

# Keeps the spell in the list while the skill is owned, and casts it when the
# game finishes the casting animation.
func _update_spell(p: Player) -> void:
	for id in spells:
		var have: bool = id in p.known_action_items
		# Bought only: tutorials would otherwise put it in your hand unasked.
		if p.skills != null and p.skills.get(spells[id].skill) == 1:
			if not have:
				p.known_action_items.append(id)
		elif have:
			p.known_action_items.erase(id)

	var now: int = p.action_item_in_progress if p.action_item_in_progress in spells else -1
	if now != -1 and casting == -1 and is_instance_valid(p.model.get_left_hand_node()) and p.spell_particle == null:
		var hand = p.model.get_left_hand_node()
		var glow
		if now == BOIL_SPELL:
			glow = Projectile.get_fire_particle(hand)
			glow.process_material.emission_sphere_radius = 0.1
			glow.amount = 10
		else:
			glow = Particles.instantiate_illusion(hand, hand.global_position)
		glow.position += 0.1 * Vector3.LEFT
		glow.local_coords = true
		p.spell_particle = glow
	elif casting != -1 and now == -1:
		# Still in the casting pose means it went off; otherwise it was cut short.
		if p.model.is_spelling():
			cast_custom(casting)
		if is_instance_valid(p.spell_particle):
			p.spell_particle.queue_free()
			p.spell_particle = null
	casting = now


# Casts one of our spells now. False if it is not one of ours.
func cast_custom(id: int) -> bool:
	match id:
		BOIL_SPELL:
			blood_boil()
		SLEEP_SPELL:
			sleep.cast_sleep()
		_:
			return false
	return true


# A tap of Left Alt toggles. It acts on release, so Alt+Tab does not count.
func _alt_key(event: InputEvent) -> void:
	if not event is InputEventKey or event.echo:
		return
	if event.physical_keycode == KEY_ALT and event.location != KEY_LOCATION_RIGHT:
		if event.pressed:
			alt_down = true
		elif alt_down:
			alt_down = false
			slow_on = not slow_on
	elif event.pressed and event.physical_keycode in [KEY_TAB, KEY_ENTER, KEY_F4]:
		alt_down = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		alt_down = false


# Runs after the other slow motions, and never speeds up a slower one.
func _update_slow(p: Player) -> void:
	if not owns(SLOW):
		slow_on = false
	var want: bool = slow_on and p != null and p.life > 0 and not get_tree().paused
	if want:
		Engine.time_scale = minf(Engine.time_scale, SLOW_SCALE)
	elif slow_applied:
		_restore_time()
		if p != null and p.controller is MindControllingController:
			Engine.time_scale *= 0.5
	slow_applied = want
	if p == null or p.life <= 0:
		slow_on = false    # a new life or level starts at normal speed
	slow_label.visible = want


func _input(event: InputEvent) -> void:
	if not get_tree().paused and owns(SLOW):
		_alt_key(event)
	var p := player()
	if p == null or get_tree().paused or not p.controller is PlayerController:
		return
	if event.is_action_pressed("jump") and not event.is_echo() and wall_jump():
		get_viewport().set_input_as_handled()    # keep the double jump for later
		return
	var chosen = p.selected_action_item
	if event.is_action_pressed("spell") and not event.is_echo() and chosen in spells \
			and p.controller.camera_mode != PlayerController.CameraMode.FREE:
		get_viewport().set_input_as_handled()
		if p.model.is_block():
			# Holding block and pressing spell infuses a weapon, as for the game's own spells.
			if chosen == SLEEP_SPELL:
				sleep.infuse(p)
			return
		if p.mana >= spells[chosen].cost:
			p.controller.set_buffered_action(PlayerController.BufferedAction.SPELL)
		elif p.nb_mana_potions > 0 and Config.config.auto_drink_mana_potion:
			p.controller.set_buffered_action(PlayerController.BufferedAction.MANA_POTION)
		else:
			Sound.play(p, "error")
			p.ui.stat_bars.flash_mana()
		return
	# The game steps through its own spell numbers only, which would skip ours.
	for step in [["next_spell", 1], ["previous_spell", -1]]:
		if event.is_action_pressed(step[0]) and p.action_item_in_progress == null:
			var ours := false
			for id in spells:
				ours = ours or id in p.known_action_items
			if not ours:
				continue
			var list: Array = p.known_action_items
			var at := posmod(list.find(p.selected_action_item) + step[1], list.size())
			p.controller.select_action_item(list[at])
			get_viewport().set_input_as_handled()


# Icon and name in the HUD and the spell wheel.
func draw_spell() -> void:
	var p := player()
	if p == null or not is_instance_valid(UI.ui):
		return
	for id in spells:
		if not icons.has(id):
			icons[id] = Sprites.get_atlas_texture(spells[id].icon)
		var index: int = p.known_action_items.find(id)
		if index >= 0 and index < UI.ui.consumables.size():
			var slot = UI.ui.consumables[index]
			slot.get_node("icon").texture = icons[id]
			slot.modulate.a = 1.0 if p.mana >= spells[id].cost else 0.5
	var wheel = UI.ui.item_wheel
	if not wheel.draw.is_connected(_draw_wheel):
		wheel.draw.connect(_draw_wheel.bind())
	if wheel.is_visible_in_tree() and wheel.selected >= 0 and wheel.selected < wheel.options.size() \
			and wheel.options[wheel.selected] is int and wheel.options[wheel.selected] in spells:
		var shown = spells[wheel.options[wheel.selected]]
		wheel.label.text = shown.name
		wheel.extra_label.text = shown.text


func _draw_wheel() -> void:
	var wheel = UI.ui.item_wheel
	for o in mini(wheel.nb_options, wheel.options.size()):
		if wheel.options[o] is int and wheel.options[o] in spells and icons.has(wheel.options[o]):
			var middle: float = 0.5 * (wheel.angles_start[o] + wheel.angles_end[o])
			var at: Vector2 = 0.5 * (wheel.inner_radius + wheel.outer_radius) * Vector2.from_angle(middle) - 0.5 * wheel.SPRITE_SIZE
			wheel.draw_texture_rect(icons[wheel.options[o]], Rect2(at, wheel.SPRITE_SIZE), false)


# The enemy closest to the crosshair, seen from the body or the astral eye.
func _aimed_enemy(p: Player) -> Npc:
	var view: Camera3D = get_viewport().get_camera_3d()
	if view == null:
		return null
	var origin := view.global_position
	var forward := -view.global_transform.basis.z
	var best: Npc = null
	var best_score := 0.95
	for n in get_tree().get_nodes_in_group("npc"):
		if not is_instance_valid(n) or n.life <= 0 or n.type == Npc.Type.SEER:
			continue
		var to: Vector3 = n.global_position - origin
		var score := forward.dot(to.normalized())
		if to.length() > BOIL_RANGE or score <= best_score or not _clear(origin, n.global_position):
			continue
		best = n
		best_score = score
	return best


func _clear(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1 << (Collision.Layers.WALLS - 1))
	return player().get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func blood_boil() -> bool:
	var p := player()
	if p == null or p.life <= 0 or p.skills == null or p.skills.get(BLOOD_BOIL) != 1 or p.controller is MindControllingController:
		return false
	var target := _aimed_enemy(p)
	if target == null or p.mana < BOIL_COST:
		Sound.play(p, "error")
		if target != null:
			p.ui.stat_bars.flash_mana()
		return false
	p.use_mana(BOIL_COST)
	var centre: Vector3 = target.global_position
	for n in get_tree().get_nodes_in_group("npc"):
		if is_instance_valid(n) and n != target and n.life > 0 \
				and n.global_position.distance_to(centre) <= BOIL_RADIUS and _clear(centre, n.global_position):
			n.set_on_fire(true)
	Sound.play(Level.level, "explosion", centre)
	SoundEvent.emit(centre, 8.0)
	if target.max_life > BOIL_MAX_LIFE:
		target.set_on_fire(true)
		target.damage(BOIL_BOSS_RATIO * target.max_life, centre, Vector3.UP)
	else:
		_burst(target)
	return true


func _burst(npc: Npc) -> void:
	var centre: Vector3 = npc.global_position
	var blood = npc.get_blood_color()
	if Config.config.gore:
		for member in [Npc.Member.LEFT_ARM, Npc.Member.RIGHT_ARM, Npc.Member.LEFT_LEG, Npc.Member.RIGHT_LEG, Npc.Member.HEAD]:
			npc.dismember(member, true, false)
		if blood != null:
			for dir in [Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
				var particles = Particles.instantiate_blood(Level.level, centre, dir, blood)
				particles.amount = 120
				Particles.stop_particle(Level.level, particles, 0.5, 1.0)
	if npc.life > 0:
		npc.damage(npc.life + 1.0, centre, Vector3.UP)
	# What the game does when a frozen body shatters: nothing is left but loot.
	npc.drop_all_weapons.call_deferred()
	npc.drop_planted_entities()
	npc.queue_free.call_deferred()


# ---------------------------------------------------------------- wall jump

# Which way is out from the nearest wall within reach, or zero if there is none.
func _wall_normal(p: Player) -> Vector3:
	var space := p.get_world_3d().direct_space_state
	var best := Vector3.ZERO
	var nearest := WALL_REACH
	var look := -p.camera.global_basis.z
	look = Vector3(look.x, 0.0, look.z).normalized()
	for i in 8:
		var to := p.global_position + WALL_REACH * Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p.global_position, to,
			1 << (Collision.Layers.WALLS - 1), [p.get_rid()]))
		if hit.is_empty() or absf(hit.normal.y) > 0.3:
			continue
		# Facing a wall in reach: leave the jump to climbing.
		if look.dot(-Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()) > WALL_FACING:
			return Vector3.ZERO
		var distance: float = p.global_position.distance_to(hit.position)
		if distance < nearest:
			nearest = distance
			best = Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
	return best


func wall_jump() -> bool:
	var p := player()
	if p == null or wall_used or not owns(WALL_JUMP) or p.life <= 0 or not p.controller is PlayerController:
		return false
	# Not while an ordinary jump is still possible (on the ground, or just off it).
	if p.can_jump() or p.ladder_grabbed != null or p.model.is_prone() or p.model.is_roll():
		return false
	var away := _wall_normal(p)
	if away == Vector3.ZERO:
		return false
	wall_used = true
	push = away * WALL_PUSH
	push_left = WALL_PUSH_TIME
	p.velocity = push + Vector3.UP * p.JUMP_VELOCITY
	p.model.jump()
	Sound.play(p, "swoosh")
	return true


func _update_wall_jump(p: Player, delta: float) -> void:
	if p.is_on_floor() or p.ladder_grabbed != null:
		wall_used = false
		push_left = 0.0
	elif push_left > 0.0:
		# The game's air control would cancel the push at once.
		push_left -= delta
		p.velocity.x = push.x
		p.velocity.z = push.z
