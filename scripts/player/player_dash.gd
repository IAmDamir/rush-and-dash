class_name PlayerDash
extends PlayerPart
## The dash: straight ahead, through ships, hitting each once. Only shields, rocks and a boss part
## stop it. With Hairpin it can turn back for a second pass while the button is held.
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
var is_primed: bool = false       ## Running Start: it began right after a thrust
var is_slung: bool = false        ## it went through a sling web
var is_blink: bool = false        ## through a part of an open boss

var _left: float = 0.0
var _speed_now: float = 44.0
var _start_tip: Vector3 = Vector3.ZERO
var _length: float = 0.0
var _overrun: float = 0.0
var _hold_left: float = 0.0       ## Hairpin: seconds this dash can still be held on
var _turned: bool = false         ## Hairpin: this dash has turned for its second pass


func try_start() -> void:
	if player.energy.has(1.0):
		player.energy.spend(1.0)
		_start()
	elif can_overdraw():
		player.energy.hold_refill()   # what is left of a charge stays
		player.hull.pay(Upgrades.OVERDRAW_PRICE)
		player.count("overdraws")
		_start()
	else:
		player.energy.deny()


## Overdraw: the hull pays for a dash. The last bit of hull is never for sale.
func can_overdraw() -> bool:
	return player.has_upgrade(&"overdraw") > 0 and player.hull.health > Upgrades.OVERDRAW_PRICE


func _start() -> void:
	# Snap the remaining turn so the dash goes exactly where the player is aiming,
	# as long as the prow is already close to it. Larger turns stay limited (see PlayerAim).
	player.rotation.y = Geo.yaw(player.aim.dash_way())
	is_primed = player.thrusters.yield_to_dash()
	is_active = true
	Game.end_focus()   # a dash snaps time back to full speed
	player.reflexes.dash_started()
	is_slung = false
	_turned = false
	_hold_left = Upgrades.HAIRPIN_TIME if player.has_upgrade(&"hairpin") > 0 else 0.0
	_left = duration
	for boss in Boss.all(self):
		boss.on_dash_start(player)
	direction = player.get_forward()
	_speed_now = speed * player.tether.dash_drag(direction)
	player.velocity = direction * _speed_now
	player.hits.begin()
	_overrun = 0.0
	_start_tip = tip()
	_length = _speed_now * duration
	_try_blink()
	player.look.dash_started(_start_tip)
	player.weapons.dash_started()
	player.broadside.dash_started()
	player.bay.dash_started()
	player.set_ghost(true)
	player.energy.renew_budget()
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
			_hold_left = 0.0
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
	if holds_on():
		_turn_back(delta)
	elif _overrun < _overrun_limit():
		_overrun += delta   # never stop inside a ship: run on briefly until clear
		_speed_now = minf(_speed_now, speed)
	else:
		end()


func end() -> void:
	is_active = false
	player.ball.release()
	player.look.dash_ended()   # still knows whether it was a blink
	player.reflexes.dash_ended()
	player.velocity = direction * (BLINK_EXIT if is_blink else exit_speed)
	is_blink = false
	player.set_ghost(false)
	if player.hits.is_empty() and player.has_upgrade(&"fast_recharge") >= 2:
		player.energy.refund(0.5)
	player.broadside.dash_ended()
	player.weapons.dash_blast()


## Something stopped the dash.
func stop(new_velocity: Vector3) -> void:
	if is_active:
		end()
	player.velocity = new_velocity


## A sling web throws the dash on: further, and at full strength from here.
func sling(share: float) -> void:
	if not is_active or is_slung:
		return
	is_slung = true
	_left += duration * share
	_length += _speed_now * duration * share
	player.count("slings")


# --- Hairpin --------------------------------------------------------------------------------

## The dash button is still down and there is charge to burn.
func holds_on() -> bool:
	return is_active and _hold_left > 0.0 and player.energy.charge > 0.0 and Input.is_action_pressed("dash")


func has_turned() -> bool:
	return is_active and _turned


func _turn_back(delta: float) -> void:
	if not _turned:
		_turned = true
		player.count("hairpins")
		player.hits.begin_second_pass()
		player.ball.begin_second_pass()
		player.energy.renew_budget()
		player.look.hairpin_started()
	_hold_left -= delta
	player.energy.spend(delta / Upgrades.HAIRPIN_TIME)
	# Whip round toward the aim point, and fly straight once it is ahead or close.
	var to_aim := player.aim.offset()
	if to_aim.length() > 2.0:
		player.rotation.y = rotate_toward(player.rotation.y, Geo.yaw(to_aim), Upgrades.HAIRPIN_TURN * delta)
		direction = player.get_forward()
		player.velocity = direction * _speed_now


## How long this dash may run on: until clear of the ships it is inside of.
func _overrun_limit() -> float:
	var limit := 0.0
	for e in player.hits.overlapping():
		if not e.lets_land():
			limit = maxf(limit, 0.4 if e.is_huge() else overrun_max)
	return limit
