class_name Thrusters
extends PlayerPart
## The sidestep: one pip moves the ship in the direction held, whatever way it faces, and leaves it
## faster for a moment.
##  Follow-Up      after a dash that hit, one thrust is free and time slows while it glides

@export var speed: float = 34.0
@export var duration: float = 0.18
@export var cost: float = 1.0                ## in pips
@export var exit_speed: float = 18.0
@export var slip_time: float = 1.0           ## seconds of extra speed afterwards
@export var slip_bonus: float = 0.4          ## extra cruise speed at the start, fading out

var is_active: bool = false
var direction: Vector3 = Vector3.BACK
var paid: float = 0.0              ## pips the last thrust cost
var follow_left: float = 0.0       ## Follow-Up: seconds in which a thrust is free

var _left: float = 0.0
var _slip_left: float = 0.0
var _follow_pressed: bool = false


func try_start() -> void:
	if follow_left > 0.0:
		_follow_pressed = true
	elif not player.is_dashing and player.energy.has(cost):
		_start()


## A Follow-Up pressed inside a ship waits until the dash is out of it.
func start_follow_up() -> void:
	if not _follow_pressed or (player.is_dashing and player.hits.inside_a_ship()):
		return
	if player.is_dashing:
		player.dash.end()
	_start(true)


## `free`: a Follow-Up. It costs nothing, and the world almost stands still while the ship glides.
func _start(free: bool = false) -> void:
	var dir := PlayerFlight.held_direction()
	if dir.length() < 0.2:
		# No direction held: along the current drift, or straight back from the prow.
		dir = player.velocity if player.velocity.length() > 2.0 else -player.get_forward()
	direction = Geo.flat(dir).normalized()
	is_active = true
	_left = duration
	_follow_pressed = false
	follow_left = 0.0
	paid = 0.0 if free else cost
	# Everything a thrust prepares for the next dash.
	player.passes.watch(direction)
	player.bay.thrust_started()
	player.tripwires.thrust_started()
	player.run_up.thrust_started()
	player.velocity = direction * _speed_now()
	if free:
		player.reflexes.slow_time(duration / Game.FOCUS_SCALE, &"follow_up")
		player.count("follow_ups")
	else:
		player.energy.spend(cost)
	player.reflexes.check_near_miss()   # once it is paid for, or a full bar would waste the pip
	player.count("boosts")
	player.look.thrust_started()


func burn(delta: float) -> void:
	_left -= delta
	player.velocity = direction * _speed_now()
	player.look.thrust_afterimage(delta)
	if _left > 0.0:
		return
	is_active = false
	player.velocity = direction * exit_speed
	_slip_left = slip_time


## A dash cancels them: sidestep, then ram.
func yield_to_dash() -> void:
	is_active = false
	follow_left = 0.0
	_follow_pressed = false


## A dash hit something.
func open_follow_up() -> void:
	if player.has_upgrade(&"follow_up") > 0:
		follow_left = Upgrades.FOLLOW_TIME


func is_slipping() -> bool:
	return _slip_left > 0.0


## Cruise speed factor in the moment after a thrust.
func after_speed() -> float:
	return 1.0 + slip_bonus * _slip_left / slip_time


func tick(delta: float) -> void:
	_slip_left = maxf(_slip_left - delta, 0.0)
	if not player.is_dashing:
		follow_left = maxf(follow_left - delta, 0.0)


func _speed_now() -> float:
	return speed * player.tether.drag()
