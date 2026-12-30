class_name PlayerDash
extends PlayerPart
## The dash: straight ahead, through ships, hitting each once. Only shields, rocks and a boss part
## stop it.
## On an open boss it is a blink: gone in a streak of light, right through the part it is aimed at,
## and back on the far side. So every strike crosses the boss, and none of it is out of reach.

const BLINK_TIME := 0.1
const BLINK_PAST := 3.6           ## clear space between the part and the ship after a blink
const BLINK_EXIT := 6.0           ## speed after it

@export var speed: float = 44.0
@export var duration: float = 0.24
@export var exit_speed: float = 16.0          ## speed kept after a dash ends
@export var overrun_max: float = 0.15         ## seconds a dash may run on to clear a ship it ends inside

var is_active: bool = false
var direction: Vector3 = Vector3.FORWARD
var is_slung: bool = false        ## it went through a sling web
var is_blink: bool = false        ## through a part of an open boss
var is_drawn: bool = false        ## Full Draw: let go at the right moment

var _left: float = 0.0
var _speed_now: float = 44.0
var _start_tip: Vector3 = Vector3.ZERO
var _length: float = 0.0
var _overrun: float = 0.0
var _haste: float = 1.0


func try_start(drawn: bool = false) -> void:
	if not player.energy.can_dash():
		player.energy.deny()
		return
	var in_hull := player.blood.is_next()
	# What hull pays for has no energy to give back.
	player.energy.spend_dash(0.0 if in_hull else player.energy.dash_cost())
	if in_hull:
		player.blood.pay()
	player.blood.dash_started(in_hull)
	player.dash_row.dash_started()
	player.run_up.dash_started()
	is_drawn = drawn
	_start()


func _start() -> void:
	# Snap the remaining turn so the dash goes exactly where the player is aiming,
	# as long as the prow is already close to it. Larger turns stay limited (see PlayerAim).
	player.rotation.y = Geo.yaw(player.aim.dash_way())
	player.thrusters.yield_to_dash()
	is_active = true
	var keeps_slow := player.breath.is_on()
	if not keeps_slow:
		Game.end_focus()   # a dash snaps time back to full speed
	player.reflexes.dash_started()
	is_slung = false
	_left = duration * (Upgrades.DRAW_REACH if is_drawn else 1.0)
	for boss in Boss.all(self):
		boss.on_dash_start(player)
	direction = player.get_forward()
	# In slowed time the ship keeps its own speed.
	_haste = Game.FOCUS_HASTE if keeps_slow else 1.0
	_left /= _haste
	_speed_now = speed * _haste * player.tether.dash_drag(direction)
	player.velocity = direction * _speed_now
	player.hits.begin()
	_overrun = 0.0
	_start_tip = tip()
	_length = _speed_now * _left
	_try_blink()
	player.look.dash_started(_start_tip)
	player.weapons.dash_started()
	player.crosscut.dash_started()
	player.phantom.dash_started()
	player.backdraft.dash_started()
	player.long_body.dash_started()
	player.bay.dash_started()
	player.set_ghost(true)
	player.count("dashes")


func _try_blink() -> void:
	is_blink = false
	for boss in Boss.all(self):
		if not boss.lets_blink():
			continue
		for i in boss.dash_points(player):
			var ahead := maxf(Geo.to(player.global_position, boss.point_position(i)).dot(direction), 0.0)
			_length = minf(ahead + player.hull_length * 0.5 + BLINK_PAST, maxf(Geo.to_edge(player.global_position, direction) - 1.5, 1.0))
			_left = BLINK_TIME + 0.005
			_speed_now = _length / BLINK_TIME
			player.velocity = direction * _speed_now
			is_blink = true
			return


## Where this dash leaves the ship.
func landing() -> Vector3:
	return _start_tip + direction * (_length - player.hull_length * 0.5)


## True if the ship was already over this spot when the dash began.
func began_over(at: Vector3, radius: float) -> bool:
	return Geo.to(_start_tip - direction * player.hull_length * 0.5, at).length() < player.hull_length * 0.5 + radius


## The point of the prow.
func tip() -> Vector3:
	return player.global_position + direction * player.hull_length * 0.5


## How much of the dash the prow has flown, 0 to 1.
func progress() -> float:
	return progress_at(tip())


## How far along the path a point lies, 0 to 1.
func progress_at(at: Vector3) -> float:
	return (at - _start_tip).dot(direction) / maxf(_length, 0.01)


## Dash strength where the prow tip is right now: what a ship there would take.
func tip_strength() -> float:
	return player.strength.along(progress())


func fly(delta: float) -> void:
	_left -= delta
	player.velocity = direction * _speed_now
	player.weapons.leave_fire(delta)
	player.look.dash_sparks(delta)
	if _left > 0.0:
		return
	if _overrun < _overrun_limit():
		_overrun += delta   # never stop inside a ship: run on briefly until clear
		_speed_now = minf(_speed_now, speed)
	else:
		end()


func end() -> void:
	is_active = false
	player.ball.release()
	player.crosscut.dash_ended()
	player.phantom.dash_ended()
	player.backdraft.dash_ended()
	player.long_body.dash_ended()
	player.dash_row.dash_ended()
	player.flight.dash_ended()
	player.look.dash_ended()   # still knows whether it was a blink
	player.reflexes.dash_ended()
	player.velocity = direction * (BLINK_EXIT if is_blink else exit_speed)
	is_blink = false
	is_drawn = false
	player.set_ghost(false)
	if player.hits.is_empty() and player.has_upgrade(&"fast_recharge") >= 2:
		player.energy.earn(Upgrades.MISS_REFUND, &"fast_recharge")
	player.weapons.dash_blast()


## Something stopped the dash.
func stop(new_velocity: Vector3) -> void:
	if is_active:
		end()
	player.velocity = new_velocity


## Skewer: a pierced ship drives it further.
func extend(meters: float) -> void:
	if is_active and not is_blink:
		_left += meters / maxf(_speed_now, 1.0)
		_length += meters


## A sling web throws the dash on: further, and at full strength from here.
func sling(share: float) -> void:
	if not is_active or is_slung or is_blink:   # a blink ends where the boss needs it to
		return
	is_slung = true
	_left += duration * share / _haste
	_length += _speed_now * duration * share / _haste
	player.count("slings")


## How long this dash may run on: until clear of the ships it is inside of.
func _overrun_limit() -> float:
	var limit := 0.0
	for e in player.hits.overlapping():
		if not e.lets_land():
			limit = maxf(limit, 0.4 if e.is_huge() else overrun_max)
	return limit
