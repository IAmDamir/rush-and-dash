class_name WreckingBall
extends PlayerPart
## Wrecking Ball: the first ship a dash hits sticks to the prow. It rams everything in the way, and
## flies on ahead when the dash ends. Ricochet then picks where to.

const HEAVIEST := 5.0          ## a frigate still fits, a cruiser does not
const THROW_SPEED := 28.0
const REACH := 1.3             ## around the carried ship
const COLOR := Color(1.0, 0.8, 0.35)

var carried: Enemy = null
var _struck: Dictionary = {}


## Takes `ship` along. False if it cannot be carried.
func grab(ship: Enemy) -> bool:
	if player.has_upgrade(&"wrecking_ball") == 0 or carried != null or not player.is_dashing:
		return false
	if ship.is_queued_for_deletion() or ship.veteran == &"anchored" or ship.mass > HEAVIEST or not ship.can_fall():
		return false
	carried = ship
	_struck.clear()
	carried.throwing.carry()
	player.count("carried")
	Fx.ring(player, ship.global_position, COLOR, 2.6, 0.2)
	return true


## A second pass can ram the same ships again.
func begin_second_pass() -> void:
	_struck.clear()


func sweep() -> void:
	if carried == null:
		return
	if not is_instance_valid(carried) or carried.is_queued_for_deletion():
		carried = null
		return
	var dir := player.dash.direction
	var at := Geo.flat(player.dash.tip() + dir * 0.9)
	carried.throwing.carry_to(at, player.velocity)
	for e in Enemy.alive(self):
		if e == carried or e.is_huge() or _struck.has(e.get_instance_id()):
			continue
		var to := Geo.to(at, e.global_position)
		if to.length() > REACH + e.hit_radius():
			continue
		_struck[e.get_instance_id()] = true
		_ram(e, to, dir)


func _ram(e: Enemy, to: Vector3, dir: Vector3) -> void:
	var damage := player.power(&"wrecking_ball")
	var side := to - dir * to.dot(dir)
	var at := (carried.global_position + e.global_position) * 0.5
	Fx.number(player, at, e.shown_damage(damage), COLOR, true)
	Fx.burst(player, at, COLOR, 16, 14.0, 0.18)
	Fx.flash(player, at, COLOR, 4.5, 8.0, 0.22)
	Sound.play(&"crash", at)
	Game.hitstop(0.04)
	Game.shake(0.3)
	player.count("ball_hits")
	Game.count("crashes")
	Game.ships_crashed.emit()
	carried.limpet.crashed()
	e.take_ram(damage, (side.normalized() * 0.6 + dir * 0.7).normalized() * 24.0, &"collision")


func release() -> void:
	var ship := carried
	carried = null
	if ship == null or not is_instance_valid(ship) or ship.is_queued_for_deletion():
		return
	var dir := player.dash.direction
	ship.throwing.release(dir * THROW_SPEED)
	ship.throwing.ricochet(player.hits.crashes(), null, dir)
	Fx.ring(player, ship.global_position, COLOR, 3.0, 0.25)
