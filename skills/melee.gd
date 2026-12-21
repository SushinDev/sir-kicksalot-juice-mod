extends Node
# Melee skills: Stagger, Charged Attack, Parry, and Finisher's executions.

const HIT_KNOCKBACK := 3.5       # extra m/s on a weapon hit
const HEAVY_KNOCKBACK := 5.5     # power attacks and thrown things
const KICK_KNOCKBACK := 8.0
const COMBO_HITS := 3            # this many quick hits knocks an enemy down
const COMBO_WINDOW := 2.5        # seconds
const CHARGE_TIME := 0.5          # hold attack this long for a charged blow
const CHARGE_BONUS := 0.35       # extra damage, as a share of the weapon's own
const PARRY_WINDOW := 0.3        # block this soon before a hit to parry it
const PARRY_STAGGER := 1.6       # seconds the attacker is open
const EXECUTE_MAX_LIFE := 100.0  # tougher enemies only take a big chunk
const BOSS_EXECUTE_RATIO := 0.35

var real_skills: Skills          # set while a swing borrows a copy of them
var hold_started := 0            # when the current held swing was raised
var block_started := -10000
var was_blocking := false
var last_stamina := 0.0          # player state from before the incoming hit
var last_velocity := Vector3.ZERO
var label: Label


func _ready() -> void:
	process_priority = 900
	get_tree().node_added.connect(_on_node_added)
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	label = Label.new()
	label.position = Vector2(20, 104)
	layer.add_child(label)


func _owns(skill: String) -> bool:
	return get_parent().owns(skill)


func _on_node_added(node: Node) -> void:
	if node is HitBox and not node.has_meta("melee_hooked"):
		node.set_meta("melee_hooked", true)
		node.hit.connect(_on_hit.bind(node))


func _player() -> Player:
	return get_parent().player()


# Screen effects come from the gameplay mod, if it is installed and on.
func _juice() -> Node:
	var juice := get_node_or_null("/root/juice_mod")
	return juice if juice != null and juice.enabled else null


func _impact(strength: float) -> void:
	if _juice() != null:
		_juice()._impact(strength)


# Runs after the game's own hit handling, for every hitbox in the game.
func _on_hit(target: Node3D, impact_pos: Vector3, _normal: Vector3, block_pos: Vector3, box: HitBox) -> void:
	var player := _player()
	if player == null or not is_instance_valid(target):
		return
	var source: Entity = box.entity
	if not is_instance_valid(source):
		return
	if target == player or target == player.handled_entity:
		_try_parry(player, source, block_pos)
		return
	if not target is Npc:
		return
	var kick := box == player.kick_hitbox
	var possessed: bool = get_parent().astral.held == source
	var weapon: bool = source is SmallItem and source.has_meta("juice_player") \
			and not (source.handled and source.handler != player)
	if not (kick or weapon):
		return
	var npc: Npc = target
	get_parent().sleep.on_weapon_hit(source, npc)

	if weapon and source.handled and source.has_meta("juice_charged") and npc.life > 0 \
			and not npc.is_blocking_attack(block_pos):
		source.remove_meta("juice_charged")
		var attack = source.attacks[source.attack_dir]
		if attack:
			npc.damage(attack.damage_amount * SmallItem.WEAPON_DAMAGE_RATIO * CHARGE_BONUS, impact_pos, Vector3.UP)

	if npc.life <= 0 or (not kick and npc.is_blocking_attack(block_pos)):
		return

	var away := npc.global_position - player.global_position
	away.y = 0.0
	away = away.normalized()
	var open: bool = npc.model.is_prone() or Time.get_ticks_msec() < npc.get_meta("juice_open_until", 0)
	if not kick and source.handled and open and _owns("finisher"):
		_execute.call_deferred(npc, player, source, impact_pos, away)
		return
	if not _owns("metadata/stagger"):
		return
	var heavy: bool = weapon and ((not source.handled and not possessed) or source.power_attack)
	var speed := KICK_KNOCKBACK if kick else (HEAVY_KNOCKBACK if heavy else HIT_KNOCKBACK)

	var now := Time.get_ticks_msec()
	var combo: int = npc.get_meta("juice_combo", 0)
	if now - npc.get_meta("juice_last", 0) > COMBO_WINDOW * 1000:
		combo = 0
	combo += 1
	npc.set_meta("juice_last", now)
	npc.set_meta("juice_combo", combo)

	if not npc.model.is_prone():
		# Flinch, even out of their own attack.
		var side := Vector2(randf_range(-1.0, 1.0), 1.0).normalized()
		npc.model.hurt(side, 0.8)
		if kick or heavy or combo >= COMBO_HITS:
			npc.set_meta("juice_combo", 0)
			_knock_down.call_deferred(npc, away)
	npc.push(speed * speed * npc.weight, away)
	npc.velocity = away * speed + Vector3.UP * (2.5 if kick or heavy else 1.0)


# Block raised just before an enemy's blow: no stamina lost, they reel.
func _try_parry(player: Player, source: Entity, block_pos: Vector3) -> void:
	if not _owns("metadata/parry"):
		return
	if not source is SmallItem or not source.handled or not source.handler is Npc:
		return
	if Time.get_ticks_msec() - block_started > PARRY_WINDOW * 1000 or not player.model.is_block():
		return
	if not player.is_blocking_attack(block_pos):
		return
	var npc: Npc = source.handler
	player.stamina = max(player.stamina, last_stamina)
	player.velocity = last_velocity
	player.pushed = false
	var away := npc.global_position - player.global_position
	away.y = 0.0
	away = away.normalized()
	npc.set_meta("juice_open_until", Time.get_ticks_msec() + int(PARRY_STAGGER * 1000))
	npc.model.hurt(Vector2(0, 1), 0.3)    # slow flinch: a long stagger
	npc.push(4.0 * npc.weight, away)
	# Claws are part of the body; everything else gets knocked out of their hand.
	if source.type != SmallItem.Type.ZOMBIE_CLAWS:
		npc.disarm()
	Sound.play(player, "lightning_spell" if source.electricity_amount > 0 else source.collision_sound)
	Particles.instantiate_spark(source, source.global_position, -away)
	_flash("PARRY")
	_impact(2.5)


func _execute(npc: Npc, player: Player, weapon: Entity, pos: Vector3, away: Vector3) -> void:
	if not is_instance_valid(npc) or npc.life <= 0:
		return
	npc.set_meta("juice_open_until", 0)
	var lethal: bool = npc.max_life <= EXECUTE_MAX_LIFE
	var amount: float = npc.life + 1.0 if lethal else npc.max_life * BOSS_EXECUTE_RATIO
	# Blades take the head off.
	if lethal and is_instance_valid(weapon) and weapon.can_dismember and Config.config.gore:
		npc.dismember(Npc.Member.HEAD, true)
	if npc.life > 0:
		npc.damage(amount, pos, -away)
	_flash("EXECUTION")
	_impact(3.0)
	if npc.life <= 0:
		npc.set_meta("juice_dead", true)
		npc.velocity += away * HEAVY_KNOCKBACK + Vector3.UP * 3.0
		if _juice() != null:
			_juice().slow_motion()


func _flash(text: String) -> void:
	label.text = text
	get_tree().create_timer(1.0, true, false, true).timeout.connect(func():
		if label.text == text:
			label.text = "")


func _knock_down(npc: Npc, away: Vector3) -> void:
	if is_instance_valid(npc) and npc.life > 0 and not npc.model.is_prone():
		npc.prone(-1, false, false, true, away * 3.0)


func _process(_delta: float) -> void:
	var player := _player()
	if player == null or get_tree().paused:
		return
	var blocking: bool = player.model.is_block()
	if blocking and not was_blocking:
		block_started = Time.get_ticks_msec()
	was_blocking = blocking
	last_stamina = player.stamina
	last_velocity = player.velocity
	# Weapons you have held hit as yours, even after you throw them.
	var held = player.handled_entity
	if is_instance_valid(held) and held is SmallItem:
		held.set_meta("juice_player", true)
	_update_charge(player)


# Hold attack to keep a swing raised for as long as you like. The game only
# allows that with the Power Attack skill, so lend the player a copy of their
# skills that has it, just for the length of the swing. Owners of the skill
# keep the game's own power attack, unchanged.
func _update_charge(player: Player) -> void:
	# The Power Attack skill wins: never add the charge bonus on top of it.
	if real_skills == null and player.skills != null and player.skills.power_attack \
			and is_instance_valid(player.handled_entity):
		player.handled_entity.remove_meta("juice_charged")
	var held = player.handled_entity
	var melee: bool = is_instance_valid(held) and held is SmallItem and not held.is_range_weapon() and not held.throw_only
	var attacking: bool = player.model.is_attacking()
	if real_skills == null:
		if melee and attacking and player.skills != null and not player.skills.power_attack \
				and _owns("metadata/charged_attack"):
			real_skills = player.skills
			player.skills = real_skills.duplicate()
			player.skills.no_save = real_skills.no_save
			player.skills.power_attack = 1
	elif not attacking or not melee:
		_return_skills(player)
	if real_skills == null:
		hold_started = 0
		return

	if player.is_maintaining_power_attack:
		# Never let the game's stamina-costing power attack arm itself.
		player.power_attack_delay.reset(1000000.0)
		if hold_started == 0:
			hold_started = Time.get_ticks_msec()
			held.remove_meta("juice_charged")
		elif not held.has_meta("juice_charged") and Time.get_ticks_msec() - hold_started >= CHARGE_TIME * 1000:
			held.set_meta("juice_charged", true)
			_flash("CHARGED")
			Sound.play(player, "boop")
	else:
		hold_started = 0


func _return_skills(player: Player) -> void:
	if real_skills != null:
		player.skills = real_skills
		real_skills = null


