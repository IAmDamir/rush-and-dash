class_name EnemyMarks
extends EnemyPart
## What other ships and upgrades have put on this ship for a while: the mark of a
## Firebrand and the fire it lights, the cover of a Shield Frigate, the pull of a gravity well.
## All times are Game.time.

const COVER := 0.5             ## damage share that gets through while a Shield Frigate covers the ship

const FIRE_TIME := 3.0
const FIRE_TICK := 0.25

var wounds: int = 0            ## Open Wound: perfect hits in a row
var is_held: bool = false      ## Held Breath: a blow waits for time to run on

var _branded_until: float = -1.0
var _covered_until: float = -1.0
var _pulled_until: float = -1.0
var _burning_until: float = -1.0
var _fire_left: float = 0.0    ## seconds of Firebrand fire left
var _fire_wait: float = 0.0
var _brand_mark: LockMark = null


## Firebrand: the player's next dash on this ship sets it on fire.
func brand() -> void:
	var tint := StateLook.tint(&"branded")
	_branded_until = Game.time + Upgrades.BRAND_TIME
	Fx.ring(ship, ship.global_position, tint, ship.hit_radius() + 2.2, 0.25)
	Fx.flash(ship, ship.global_position, tint, 3.5, 7.0, 0.3)
	Fx.warp(ship.global_position, ship.hit_radius() + 3.0, 0.9, 0.35)


func is_branded() -> bool:
	return not ship.is_dead and Game.time < _branded_until


func brand_left() -> float:
	return maxf(_branded_until - Game.time, 0.0)


func unbrand() -> void:
	_branded_until = -1.0


## Shows or hides the arrowheads around a marked ship.
func show_brand() -> void:
	if is_branded() == (_brand_mark != null):
		return
	if _brand_mark != null:
		_brand_mark.queue_free()
		_brand_mark = null
	else:
		_brand_mark = LockMark.put_on(ship)


# --- Fire -----------------------------------------------------------------------------------

func ignite() -> void:
	if _fire_left > 0.0:
		return
	_fire_left = FIRE_TIME
	_fire_wait = 0.0
	Game.count("fires_lit")
	Sound.play(&"thrust", ship.global_position, -2.0, 0.6)
	Fx.burst(ship, ship.global_position, StateLook.tint(&"burning"), 16, 9.0, 0.2)
	Fx.flash(ship, ship.global_position, StateLook.tint(&"burning"), 4.0, 8.0, 0.35)


## Flashover: all of its fire has gone off at once.
func put_out() -> void:
	_fire_left = 0.0
	_burning_until = -1.0


## A crash passes the fire on, whichever of the two is burning.
func share_fire(other: Enemy) -> void:
	if _fire_left > 0.0:
		other.marks.ignite()
	elif other.marks._fire_left > 0.0:
		ignite()


## True if the fire alone will finish this ship.
func is_doomed() -> bool:
	return _fire_left > 0.0 and not ship.is_dead and not ship.is_huge() \
		and _fire_left * float(Upgrades.DAMAGE[&"firebrand"]) * ship.cover_factor() >= ship.health


func tick(delta: float) -> void:
	if _fire_left <= 0.0:
		return
	_fire_left -= delta
	_fire_wait -= delta
	if _fire_wait > 0.0:
		return
	_fire_wait += FIRE_TICK
	Fx.burst(ship, ship.global_position, Color(1.0, 0.55, 0.2), 4, 5.0, 0.12)
	if ship.is_dead:
		return
	ship.take_damage(float(Upgrades.DAMAGE[&"firebrand"]) * FIRE_TICK, &"fire")


func cover() -> void:
	_covered_until = Game.time + 0.3


func uncover() -> void:
	_covered_until = -1.0


func is_covered() -> bool:
	return Game.time < _covered_until


func pull() -> void:
	_pulled_until = Game.time + 0.15


func is_pulled() -> bool:
	return Game.time < _pulled_until


func burn() -> void:
	_burning_until = Game.time + 0.5


func is_burning() -> bool:
	return _fire_left > 0.0 or Game.time < _burning_until
