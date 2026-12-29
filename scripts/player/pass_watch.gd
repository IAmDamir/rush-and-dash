class_name PassWatch
extends PlayerPart
## Watches the thrusters for ships the player slips past: that pays charge back (Slipstream) and
## marks them (Firebrand).

const REACH := 4.6       ## how close past a ship's hull counts
const AGAIN := 2.0       ## seconds before the same ship counts again
const LATE := 0.2        ## seconds after the thrusters stop that still count

var _dir: Vector3 = Vector3.FORWARD
var _left: float = 0.0
var _ahead: Dictionary = {}    ## instance ids of ships in front when the thrusters fired
var _passed: Dictionary = {}   ## instance id -> Game.time when it counts again
var _paid: bool = false


## `goes_on`: the same thrust burns on with a Ramjet, and counts as another one.
func watch(dir: Vector3, goes_on: bool = false) -> void:
	_dir = dir
	_left = 0.0
	if not goes_on:
		_paid = false
	_ahead.clear()
	if player.has_upgrade(&"slipstream") == 0 and player.has_upgrade(&"firebrand") == 0:
		return
	_left = LATE
	for e in Enemy.alive(self):
		if (e.global_position - player.global_position).dot(dir) > 0.0:
			_ahead[e.get_instance_id()] = true


func _physics_process(delta: float) -> void:
	if player.is_dead or player.is_dashing or _left <= 0.0:
		return
	if not player.is_boosting:
		_left -= delta
	for e in Enemy.alive(self):
		var id := e.get_instance_id()
		if not _ahead.has(id) or Game.time < float(_passed.get(id, -1.0)):
			continue
		var to := Geo.to(player.global_position, e.global_position)
		if to.dot(_dir) <= 0.4 and Geo.lateral(to, _dir) < REACH + e.hit_radius():
			_slip_past(e)


func _slip_past(e: Enemy) -> void:
	_passed[e.get_instance_id()] = Game.time + AGAIN
	player.count("passes")
	Fx.beam(player, player.global_position, e.global_position, Color(1.0, 0.7, 0.3), 0.18)
	Fx.warp(player.global_position.lerp(e.global_position, 0.5), 2.8, 0.7, 0.3)
	if player.has_upgrade(&"slipstream") > 0 and (not _paid or player.has_upgrade(&"ramjet") > 0):
		# One refund for each thrust. With a Ramjet every further ship pays a little too.
		player.energy.refund(Upgrades.PASS_MORE if _paid else Upgrades.PASS_REFUND)
		_paid = true
		player.hull.make_safe(Upgrades.PASS_SAFE)
	if player.has_upgrade(&"firebrand") > 0:
		_brand(e)


## Marks a ship. Past the most marks, the oldest one goes out.
func _brand(e: Enemy) -> void:
	var others: Array[Enemy] = []
	for other in Enemy.alive(self):
		if other != e and other.marks.is_branded():
			others.append(other)
	if others.size() >= Upgrades.BRANDS:
		others.sort_custom(func(a: Enemy, b: Enemy) -> bool: return a.marks.brand_left() < b.marks.brand_left())
		others[0].marks.unbrand()
	e.marks.brand()
	Sound.play(&"mark")
