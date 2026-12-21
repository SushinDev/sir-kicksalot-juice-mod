extends Node
# The Sleep spell. A bolt (or a trap, or an infused weapon) puts an enemy to
# sleep: they fall over and stay down until the time runs out or anything hurts
# them. Loaded by skills.gd, which also puts the spell in your spell list.

const COST := 30.0
const SLEEP_TIME := 10.0
const BOLT_SPEED := 18.0
const BOLT_GRAVITY := 3.0
const BOLT_LIFETIME := 2.5       # seconds before it fizzles
const AREA_RADIUS := 6.0         # Big Spells
const INFUSE_TIME := 30.0
const TRAP_TYPE := 100           # past the game's four trap types

var sleepers := {}               # Npc -> {until, life, label}
var infused := {}                # weapon -> particle


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for npc in sleepers.keys():
		if not is_instance_valid(npc):
			sleepers.erase(npc)
			continue
		var s: Dictionary = sleepers[npc]
		if npc.life <= 0.0 or not npc.controller is AiController:
			_wake(npc, false)
		elif npc.life < s.life - 0.01:
			_wake(npc, true)        # hurt by anything at all
		elif now >= s.until:
			_wake(npc, false)
		else:
			if is_instance_valid(s.label):
				s.label.position.y = 2.1 + 0.08 * sin(0.004 * now)
			if not npc.model.is_prone() or npc.model.is_prone_standup():
				npc.prone(-1, true, false, false)
			npc.controller.target_move = Vector2.ZERO
	for weapon in infused.keys():
		if not is_instance_valid(weapon) or now >= weapon.get_meta("sleep_until", 0):
			_fade(weapon)


# ---------------------------------------------------------------- the status

func sleep(npc, seconds: float = SLEEP_TIME) -> bool:
	if not is_instance_valid(npc) or not npc is Npc or npc.life <= 0.0 or npc.type == Npc.Type.SEER \
			or not npc.controller is AiController or npc.mighty_boots or npc.ice_amount > 0.0:
		return false
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	if sleepers.has(npc):
		sleepers[npc].until = until
		return true
	var label := Label3D.new()
	label.text = "Z z z"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.01
	label.font_size = 48
	label.modulate = Color(0.7, 0.8, 1.0)
	label.position = Vector3(0.0, 2.1, 0.0)
	npc.add_child(label)
	sleepers[npc] = {"until": until, "life": npc.life, "label": label}
	npc.controller.target_move = Vector2.ZERO
	npc.controller.process_mode = Node.PROCESS_MODE_DISABLED
	npc.prone(-1, true, false, false)
	Sound.play(npc, "heal")
	return true


func is_asleep(npc) -> bool:
	return sleepers.has(npc)


func _wake(npc, hurt: bool) -> void:
	var s: Dictionary = sleepers[npc]
	sleepers.erase(npc)
	if is_instance_valid(s.label):
		s.label.queue_free()
	if not is_instance_valid(npc):
		return
	if is_instance_valid(npc.controller):
		npc.controller.process_mode = Node.PROCESS_MODE_INHERIT
		if hurt and npc.life > 0.0:
			npc.controller.awake()
	if npc.life > 0.0:
		# The game's own routine usually does this, but not for someone who never saw you.
		get_tree().create_timer(1.0, false).timeout.connect(func():
			if is_instance_valid(npc) and npc.life > 0.0 and npc.model.is_prone() and not sleepers.has(npc):
				npc.standup())


# ---------------------------------------------------------------- casting

func cast_sleep() -> bool:
	var p = get_parent().player()
	if p == null or p.life <= 0.0 or p.skills == null or p.skills.get(get_parent().SLEEP) != 1:
		return false
	if p.mana < COST:
		Sound.play(p, "error")
		p.ui.stat_bars.flash_mana()
		return false
	p.use_mana(COST)
	var target = Spell.get_spell_target(p)
	if p.skills.spell_trap and target != null and Spell.can_place_trap(target):
		_place_trap(target, p)
	else:
		var bolt := Bolt.new()
		bolt.mod = self
		bolt.caster = p
		bolt.vel = -p.pov.global_basis.z * BOLT_SPEED
		Level.level.add_child(bolt)
		bolt.global_position = p.pov.global_position
		Sound.play(p, "spell_ice")
	return true


# Where a bolt ended: whoever it hit, and with Big Spells everyone around.
func impact(collider, at: Vector3, normal: Vector3, caster) -> void:
	var entity = collider
	if is_instance_valid(entity) and entity.has_method("get_entity"):
		entity = entity.get_entity()
	if entity is Humanoid and entity != caster:
		sleep(entity)
	if is_instance_valid(caster) and caster.skills != null and caster.skills.big_spells:
		put_area_to_sleep(at + 0.3 * normal, caster)
	else:
		_puff(at, 0.4)


func put_area_to_sleep(centre: Vector3, caster) -> void:
	_puff(centre, 1.0)
	var space: PhysicsDirectSpaceState3D = caster.get_world_3d().direct_space_state
	for n in get_tree().get_nodes_in_group("npc"):
		if not is_instance_valid(n) or n == caster or n.life <= 0.0:
			continue
		if n.global_position.distance_to(centre) > AREA_RADIUS:
			continue
		var ray := PhysicsRayQueryParameters3D.create(centre + 0.5 * Vector3.UP, n.global_position + Vector3.UP,
			1 << (Collision.Layers.WALLS - 1))
		if space.intersect_ray(ray).is_empty():
			sleep(n)


func _puff(at: Vector3, seconds: float) -> void:
	var p = Particles.instantiate_illusion(Level.level, at)
	Particles.stop_particle(Level.level, p, seconds, 1.0)
	Sound.play(Level.level, "heal", at)


# ---------------------------------------------------------------- traps

func _place_trap(target, caster) -> void:
	var trap := SpellTrap.new(TRAP_TYPE, caster)
	Level.level.add_child(trap)
	Spell.set_transform_from_target(target, trap)
	Spell.attach_trap(trap, target[0])
	var glow = Particles.instantiate_illusion(trap, trap.global_position)
	glow.set_meta("sleep_glow", true)
	Sound.play(trap, "heal")
	trap.body_entered.connect(_trap_entered.bind(trap))


# Runs after the game's own handler, which already frees the trap.
func _trap_entered(body, trap) -> void:
	if not is_instance_valid(trap) or body is StaticEntity or trap.is_ignored(body) or not trap.is_armed():
		return
	if not body is Humanoid or body == trap.caster:
		return
	var skills = trap.caster.skills if is_instance_valid(trap.caster) else null
	if skills != null and skills.big_spells:
		put_area_to_sleep(trap.global_position, trap.caster)
	else:
		sleep(body)
		_puff(trap.global_position, 0.4)


# ---------------------------------------------------------------- infused weapons

func infuse(p) -> bool:
	var weapon = p.handled_entity
	if p.skills == null or not p.skills.infuse_weapon or not weapon is SmallItem or weapon.type == SmallItem.Type.WAND:
		Sound.play(p, "error")
		return false
	if p.mana < COST:
		Sound.play(p, "error")
		p.ui.stat_bars.flash_mana()
		return false
	p.use_mana(COST)
	weapon.set_meta("sleep_until", Time.get_ticks_msec() + int(INFUSE_TIME * 1000.0))
	if not infused.has(weapon):
		var glow = Particles.instantiate_illusion(weapon, weapon.global_position)
		glow.local_coords = true
		infused[weapon] = glow
	Sound.play(p, "heal")
	return true


func _fade(weapon) -> void:
	var glow = infused[weapon]
	infused.erase(weapon)
	if is_instance_valid(weapon):
		weapon.remove_meta("sleep_until")
	if is_instance_valid(glow):
		Particles.stop_emitting(glow)
		glow.queue_free()


# Called for every blow you land.
func on_weapon_hit(weapon, npc) -> void:
	if weapon is SmallItem and weapon.has_meta("sleep_until") and weapon.handled and npc.life > 0.0 \
			and Time.get_ticks_msec() < weapon.get_meta("sleep_until"):
		sleep(npc)


# ---------------------------------------------------------------- the bolt

class Bolt extends Node3D:
	var mod
	var caster
	var vel := Vector3.ZERO
	var age := 0.0
	var glow

	func _ready() -> void:
		glow = Particles.instantiate_illusion(self, global_position)

	func _physics_process(delta: float) -> void:
		age += delta
		vel.y -= BOLT_GRAVITY * delta
		var from := global_position
		var to := from + vel * delta
		var mask := (1 << (Collision.Layers.WALLS - 1)) | (1 << (Collision.Layers.CHARACTERS - 1)) | (1 << (Collision.Layers.BODIES - 1))
		var ray := PhysicsRayQueryParameters3D.create(from, to, mask, [caster.get_rid()] if is_instance_valid(caster) else [])
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			mod.impact(hit.collider, hit.position, hit.normal, caster)
			_finish()
		elif age > BOLT_LIFETIME:
			_finish()
		else:
			global_position = to

	func _finish() -> void:
		set_physics_process(false)
		if is_instance_valid(glow):
			glow.reparent(Level.level)
			Particles.stop_particle(Level.level, glow, 0.2, 1.0)
		queue_free()
