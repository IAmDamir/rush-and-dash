class_name EnemyMarks
extends EnemyPart
## What other ships and upgrades have put on this ship for a while: Target Lock, the cover of a
## Shield Frigate, the pull of a gravity well, fire. All times are Game.time.

const COVER := 0.5             ## damage share that gets through while a Shield Frigate covers the ship

var _locked_until: float = -1.0
var _covered_until: float = -1.0
var _pulled_until: float = -1.0
var _burning_until: float = -1.0
var _lock_mark: LockMark = null


## Target Lock: the player's next dash on this ship counts as perfect wherever it lands.
func lock_on() -> void:
	var tint := StateLook.tint(&"locked")
	_locked_until = Game.time + Upgrades.LOCK_TIME
	Fx.ring(ship, ship.global_position, tint, ship.hit_radius() + 2.2, 0.25)
	Fx.flash(ship, ship.global_position, tint, 3.5, 7.0, 0.3)
	Fx.warp(ship.global_position, ship.hit_radius() + 3.0, 0.9, 0.35)


func is_locked() -> bool:
	return not ship.is_dead and Game.time < _locked_until


func lock_left() -> float:
	return maxf(_locked_until - Game.time, 0.0)


## Spends the lock. Returns false if there was none.
func use_lock() -> bool:
	if not is_locked():
		return false
	_locked_until = -1.0
	Game.count("locks_used")
	Fx.ring(ship, ship.global_position, StateLook.tint(&"locked"), ship.hit_radius() + 3.5, 0.3)
	return true


func show_lock() -> void:
	if is_locked() == (_lock_mark != null):
		return
	if _lock_mark != null:
		_lock_mark.queue_free()
		_lock_mark = null
	else:
		_lock_mark = LockMark.put_on(ship)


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
	return Game.time < _burning_until
