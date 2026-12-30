class_name PlayerWeapons
extends PlayerPart
## Everything the ship sets off besides the dash itself: blasts, the Burning Wake and the
## bolt it can carry out of a storm. Nothing here ever hurts the player.

const NOVA_COLOR := Color(0.85, 0.6, 1.0)
const NOVA_REACH := 6.0       ## of the blast; the pull before it reaches further
const NOVA_PULL := 9.0
const NOVA_PULL_II := 12.0
const WAVE_COLOR := Color(0.6, 0.9, 1.0)
const BOLT_TIME := 5.0        ## seconds a stolen bolt lasts
const BOLT_DAMAGE := 45.0
const FIRE_GAP := 0.035       ## seconds between two patches of fire

var bolt_left: float = 0.0

var _burn_trail: BurnTrail
var _fire_wait: float = 0.0
var _spark_wait: float = 0.0


func tick(delta: float) -> void:
	PlayerLook.warn_ending(bolt_left, delta)
	bolt_left = maxf(bolt_left - delta, 0.0)
	if bolt_left > 0.0:
		_crackle(delta)


# --- Blasts ---------------------------------------------------------------------------------

## Damages and throws back every ship around a point.
func blast(at: Vector3, radius: float, damage: float, color: Color, skip: Enemy = null, cause: StringName = &"blast") -> void:
	Sound.play(&"blast", at)
	Fx.ring(player, at, color, radius, 0.3)
	Fx.flash(player, at, color, 5.0, radius * 2.5, 0.3)
	Game.shake(0.25)
	for e in Enemy.alive(self):
		if e.is_dead or e == skip:   # one of the others may have taken it along
			continue
		var d := Geo.to(at, e.global_position)
		if d.length() < radius + e.hit_radius():
			Fx.number(player, e.global_position, e.shown_damage(damage), color)
			e.take_ram(damage, d.normalized() * 14.0, cause)


func dash_started() -> void:
	_fire_wait = 0.0
	if player.has_combo(&"double_boom"):
		dash_blast()


## Shockwave.
func dash_blast() -> void:
	var level := player.has_upgrade(&"shockwave")
	if level == 0:
		return
	var at := player.global_position
	var reach := 3.5 + 1.0 * level
	blast(at, reach, player.power(&"shockwave"), WAVE_COLOR)
	if level < 2:
		return
	for n: Node3D in get_tree().get_nodes_in_group("enemy_bullets"):
		if n.global_position.distance_to(at) < reach + 1.0:
			Fx.burst(player, n.global_position, WAVE_COLOR, 5, 6.0, 0.1)
			n.queue_free()


## Chain Nova: ships are pulled together at a point, then a blast hits all of them.
func nova(at: Vector3) -> void:
	var level := player.has_upgrade(&"nova")
	player.count("novas")
	GravityWell.collapse.call_deferred(player, at, NOVA_PULL_II if level >= 2 else NOVA_PULL, func() -> void:
		Fx.warp(at, NOVA_REACH + 2.0, 2.4, 0.45)
		Game.hitstop(0.05)
		blast(at, NOVA_REACH, player.power(&"nova"), NOVA_COLOR, null, &"nova"))
	if level >= 2:
		player.hull.heal(3.0)


## A ship set to explode by Chain Reaction went off.
func chain_blast(at: Vector3, radius: float, damage: float) -> void:
	blast(at, radius, damage, Color(1.0, 0.65, 0.95))


## Chain Reaction on a ship destroyed by a crash, or about to crash as a wreck. Fireworks makes
## it hit harder.
func arm_wreck(ship: Enemy) -> void:
	var is_keg := player.has_combo(&"fireworks")
	var damage := player.power(&"chain_reaction")
	ship.blast_on_explode = maxf(damage, float(Upgrades.COMBO_DAMAGE[&"fireworks"])) if is_keg else damage
	ship.blast_radius = 5.0 if is_keg else 4.0


## A Limpet Charge went off on `carrier`: it hits every other ship around it, and a boss that carries it.
func limpet_blast(carrier: Enemy, damage: float) -> void:
	var at := carrier.global_position
	Fx.burst(player, at, Color(1.0, 0.75, 0.35), 24, 15.0, 0.22)
	Fx.warp(at, 6.5, 1.6, 0.4)
	Game.hitstop(0.03)
	blast(at, 5.5, damage, Color(1.0, 0.7, 0.3), null if carrier.is_huge() else carrier)
	if player.has_combo(&"scorched_edge"):
		for i in 7:
			set_fire(at + Vector3(cos(TAU * i / 7.0), 0.0, sin(TAU * i / 7.0)) * 2.2)


## Wildfire: a ship that dies burning lights the ones around it.
func spread_fire(at: Vector3) -> void:
	if player.has_upgrade(&"wildfire") == 0:
		return
	var lit := 0
	for e in Enemy.alive(self):
		if Geo.to(at, e.global_position).length() < Upgrades.WILDFIRE_REACH + e.hit_radius():
			e.marks.ignite()
			lit += 1
	if lit > 0:
		player.count("wildfires")
		Fx.ring(player, at, StateLook.tint(&"burning"), Upgrades.WILDFIRE_REACH, 0.35)


# --- Burning Wake ---------------------------------------------------------------------------

func leave_fire(delta: float) -> void:
	if player.has_upgrade(&"burn_trail") == 0:
		return
	_fire_wait -= delta
	if _fire_wait <= 0.0:
		_fire_wait = FIRE_GAP
		set_fire(player.global_position)


func set_fire(at: Vector3) -> void:
	if not is_instance_valid(_burn_trail):
		_burn_trail = BurnTrail.new()
		get_tree().current_scene.add_child(_burn_trail)
	_burn_trail.add_patch(at)


# --- The stolen bolt ------------------------------------------------------------------------

## A storm's bolt taken along by a dash: it strikes the next ship this ship dashes.
func take_bolt() -> void:
	bolt_left = BOLT_TIME
	player.count("bolts_taken")
	Sound.play(&"deflect", null, 0.0, 0.7)
	Fx.burst(player, player.global_position, Color(0.8, 0.85, 1.0), 14, 10.0, 0.13)
	Game.shake(0.2)


func drop_bolt(at: Vector3) -> void:
	if bolt_left <= 0.0:
		return
	bolt_left = 0.0
	player.count("bolts_used")
	StormCell.bolt.call_deferred(get_tree().current_scene, Geo.flat(at), 3.0, BOLT_DAMAGE)


## Sparks jump around the hull and to the floor while it carries a bolt.
func _crackle(delta: float) -> void:
	_spark_wait -= delta
	if _spark_wait > 0.0:
		return
	_spark_wait = 0.09
	var a := randf() * TAU
	var from := player.global_position + player.get_forward() * randf_range(-1.6, 1.8)
	Fx.beam(player, from, from + Vector3(cos(a), 0.0, sin(a)) * randf_range(1.6, 2.8), Color(0.75, 0.82, 1.0), 0.12, true)
