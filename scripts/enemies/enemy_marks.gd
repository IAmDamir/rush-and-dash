class_name EnemyMarks
extends EnemyPart
## What other ships and upgrades have put on this ship for a while: fire, the cover of a Shield
## Frigate, the pull of a gravity well, a stun.
## All times are Game.time.

const COVER := 0.5             ## damage share that gets through while a Shield Frigate covers the ship

const FIRE_TIME := 3.0
const BOSS_FIRE_TIME := 12.0
const FIRE_TICK := 0.25

var wounds: int = 0            ## Open Wound: perfect hits in a row
var is_held: bool = false      ## Held Breath: a blow waits for time to run on

var _haunted_until: float = -1.0
var _covered_until: float = -1.0
var _pulled_until: float = -1.0
var _burning_until: float = -1.0
var _stunned_until: float = -1.0
var _spark_wait: float = 0.0
var _fire_left: float = 0.0    ## seconds of Firebrand fire left
var _fire_wait: float = 0.0


## Phantom Dash: the second hit is on its way.
func haunt(duration: float) -> void:
	_haunted_until = Game.time + duration


func is_haunted() -> bool:
	return Game.time < _haunted_until


# --- Fire -----------------------------------------------------------------------------------

## Sets the ship on fire, or keeps the fire going. A boss burns longer, unless `duration` says how long.
func ignite(duration: float = 0.0) -> void:
	if ship.is_dead:
		return
	var was_burning := _fire_left > 0.0
	_fire_left = maxf(_fire_left, duration if duration > 0.0 else BOSS_FIRE_TIME if ship.is_huge() else FIRE_TIME)
	if was_burning:
		return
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
	if is_stunned():
		_spark_wait -= delta
		if _spark_wait <= 0.0:
			_spark_wait = 0.12
			var out := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * ship.hit_radius()
			Fx.beam(ship, ship.global_position - out, ship.global_position + out * 1.4, StateLook.tint(&"stunned"), 0.1, true)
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
	burn()   # it still counts as burning if this very tick destroys it
	ship.take_damage(float(Upgrades.DAMAGE[&"firebrand"]) * FIRE_TICK, &"fire")


func cover() -> void:
	_covered_until = Game.time + 0.3


func uncover() -> void:
	_covered_until = -1.0


func is_covered() -> bool:
	return Game.time < _covered_until


func stun(duration: float) -> void:
	_stunned_until = maxf(_stunned_until, Game.time + duration)


func is_stunned() -> bool:
	return Game.time < _stunned_until and not ship.is_dead


func pull() -> void:
	_pulled_until = Game.time + 0.15


func is_pulled() -> bool:
	return Game.time < _pulled_until


func burn() -> void:
	_burning_until = Game.time + 0.5


## Meltdown: its shield no longer stops the player.
func is_melting() -> bool:
	var player := Game.player as Player
	return is_burning() and is_instance_valid(player) and player.has_upgrade(&"meltdown") > 0


func is_burning() -> bool:
	return _fire_left > 0.0 or Game.time < _burning_until
