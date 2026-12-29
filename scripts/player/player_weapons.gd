class_name PlayerWeapons
extends PlayerPart
## Everything the ship sets off besides the dash itself: blasts, broadsides, the Burning Wake and
## the bolt it can carry out of a storm. Nothing here ever hurts the player.

const BROADSIDE_SPEED := 34.0
const BROADSIDE_COLOR := Color(1.0, 0.75, 0.4)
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
func blast(at: Vector3, radius: float, damage: float, color: Color, skip: Enemy = null) -> void:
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
			e.take_ram(damage, d.normalized() * 14.0, &"blast")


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


func nova() -> void:
	blast.call_deferred(player.global_position, 8.0, player.power(&"nova"), Color(0.85, 0.6, 1.0))
	if player.has_upgrade(&"nova") >= 2:
		player.hull.heal(3.0)


## A ship set to explode by Chain Reaction went off.
func chain_blast(at: Vector3, radius: float, damage: float) -> void:
	blast(at, radius, damage, Color(1.0, 0.65, 0.95))


## Chain Reaction on a ship destroyed by a crash, or about to crash as a wreck. Powder Keg makes
## it hit harder.
func arm_wreck(ship: Enemy) -> void:
	var is_keg := player.has_combo(&"powder_keg")
	var damage := player.power(&"chain_reaction")
	ship.blast_on_explode = maxf(damage, float(Upgrades.COMBO_DAMAGE[&"powder_keg"])) if is_keg else damage
	ship.blast_radius = 5.0 if is_keg else 4.0


## A Limpet Charge went off on `carrier`: it hits every other ship around it.
func limpet_blast(carrier: Enemy, damage: float) -> void:
	var at := carrier.global_position
	Fx.burst(player, at, Color(1.0, 0.75, 0.35), 24, 15.0, 0.22)
	Fx.warp(at, 6.5, 1.6, 0.4)
	Game.hitstop(0.03)
	blast(at, 5.5, damage, Color(1.0, 0.7, 0.3), carrier)
	if player.has_combo(&"scorched_edge"):
		for i in 7:
			_set_fire(at + Vector3(cos(TAU * i / 7.0), 0.0, sin(TAU * i / 7.0)) * 2.2)


# --- Broadside ------------------------------------------------------------------------------

func broadside_damage() -> float:
	return player.power(&"broadside")


## A perfect hit fires three shots straight out of each side of the ship.
func fire_broadside(struck: Enemy) -> void:
	var level := player.has_upgrade(&"broadside")
	if level == 0:
		return
	var at := player.global_position
	var dir := player.dash.direction
	var right := Geo.right_of(dir)
	for side: float in [-1.0, 1.0]:
		for k in 3:
			var from := at + right * side * player.hull_width * 0.45 + dir * (float(k) - 1.0) * 1.3
			_fire_shot(from, right * side * BROADSIDE_SPEED, struck)
		Fx.flash(player, at + right * side * 2.0, Color(1.0, 0.7, 0.35), 3.5, 7.0, 0.2)
		if level >= 2:
			_fire_shot(at + dir * side * 2.4, dir * side * BROADSIDE_SPEED * (1.7 if side > 0.0 else 1.0), struck)
	Fx.warp(at, 5.0, 1.2, 0.35)
	player.count("broadsides")
	Sound.play(&"broadside")


func _fire_shot(from: Vector3, velocity: Vector3, struck: Enemy) -> void:
	PlayerShot.fire(player, from, velocity, broadside_damage(), BROADSIDE_COLOR, struck)


# --- Burning Wake ---------------------------------------------------------------------------

func leave_fire(delta: float) -> void:
	if player.has_upgrade(&"burn_trail") == 0:
		return
	_fire_wait -= delta
	if _fire_wait <= 0.0:
		_fire_wait = FIRE_GAP
		_set_fire(player.global_position)


func _set_fire(at: Vector3) -> void:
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
