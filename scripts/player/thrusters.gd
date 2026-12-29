class_name Thrusters
extends PlayerPart
## The sidestep: a third of a charge moves the ship in the direction held, whatever way it faces,
## and leaves it faster for a moment.
##  Follow-Up      after a dash that hit, one thrust is free and time slows while it glides
##  Ramjet         holding the button keeps them burning: the ship can be steered, and be hit. Every
##                 PULSE of it counts as another thrust for everything a thrust sets up
##  Running Start  a dash right after a thrust hits harder

@export var speed: float = 34.0
@export var duration: float = 0.18
@export var cost: float = 0.333              ## in dash charges
@export var exit_speed: float = 18.0
@export var slip_time: float = 1.0           ## seconds of extra speed afterwards
@export var slip_bonus: float = 0.4          ## extra cruise speed at the start, fading out

var is_active: bool = false
var direction: Vector3 = Vector3.BACK
var follow_left: float = 0.0       ## Follow-Up: seconds in which a thrust is free
var primed_left: float = 0.0       ## Running Start: seconds in which a dash still hits harder

var _left: float = 0.0
var _slip_left: float = 0.0
var _burning_on: bool = false      ## Ramjet
var _pulse_left: float = 0.0       ## Ramjet: until it counts as a thrust again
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
	_burning_on = false
	_follow_pressed = false
	follow_left = 0.0
	_pulse_left = Upgrades.RAMJET_PULSE
	_set_up(false)
	player.velocity = direction * _speed_now()
	if free:
		player.reflexes.slow_time(duration / Game.FOCUS_SCALE, &"follow_up")
		player.count("follow_ups")
	else:
		player.energy.spend(cost)
	player.count("boosts")
	player.look.thrust_started()


## Everything a thrust prepares for the next dash.
func _set_up(goes_on: bool) -> void:
	if player.has_upgrade(&"running_start") > 0:
		primed_left = duration + Upgrades.PRIMED_TIME
	player.passes.watch(direction, goes_on)
	player.broadside.thrust_started()
	player.bay.thrust_started()
	player.reflexes.check_near_miss()


func burn(delta: float) -> void:
	_left -= delta
	_pulse_left -= delta
	player.velocity = direction * _speed_now()
	player.look.thrust_afterimage(delta)
	if _left > 0.0:
		return
	if player.has_upgrade(&"ramjet") > 0 and player.energy.charge > 0.0 and Input.is_action_pressed("boost"):
		_burn_on(delta)
		return
	is_active = false
	player.velocity = direction * exit_speed
	_slip_left = slip_time


func _burn_on(delta: float) -> void:
	if not _burning_on:
		_burning_on = true
		player.count("ramjets")
		Sound.play(&"thrust", null, 0.0, 0.75)
	if _pulse_left <= 0.0:
		_pulse_left += Upgrades.RAMJET_PULSE
		_set_up(true)
		player.count("pulses")
		player.look.ramjet_pulse()
	var held := PlayerFlight.held_direction()
	if held.length() > 0.2:
		var now := atan2(direction.x, direction.z)
		var turn := angle_difference(now, atan2(held.x, held.z))
		now += clampf(turn, -Upgrades.RAMJET_TURN * delta, Upgrades.RAMJET_TURN * delta)
		direction = Vector3(sin(now), 0.0, cos(now))
	player.velocity = direction * _speed_now() * Upgrades.RAMJET_SPEED
	player.stats["ram_seconds"] = snappedf(float(player.stats.get("ram_seconds", 0.0)) + delta, 0.01)
	player.energy.spend(delta * Upgrades.RAMJET_BURN)


## Ramjet: burning on past the normal end. Shots can hit the ship now.
func is_ramming() -> bool:
	return is_active and _burning_on


## Ramjet: share of the way to the next pulse.
func pulse_share() -> float:
	return 1.0 - _pulse_left / Upgrades.RAMJET_PULSE


## A dash cancels them: sidestep, then ram. True if the dash comes soon enough for Running Start.
func yield_to_dash() -> bool:
	is_active = false
	var primed := primed_left > 0.0
	primed_left = 0.0
	follow_left = 0.0
	_follow_pressed = false
	return primed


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
	primed_left = maxf(primed_left - delta, 0.0)
	if not player.is_dashing:
		follow_left = maxf(follow_left - delta, 0.0)


func _speed_now() -> float:
	return speed * player.tether.drag()
