class_name BossRun
extends BossComponent
## The run: a boss lies open and the player goes from part to part, one dash each. It goes on as
## long as every dash hits something and the next one starts in time.

var hits: int = 0              ## parts hit in this run
var _left: float = 0.0
var _dashed: bool = false
var _scored: bool = false
var _forgiven: bool = false
var _paid_dash: int = -1       ## the player's dash that already got its charge back


func begin() -> void:
	hits = 0
	_left = boss.run_time
	_dashed = false
	_scored = false
	_forgiven = false


func stop() -> void:
	_left = 0.0


## The dash that starts now hits a sealed part. It pays nothing, but does not end the run.
func forgive() -> void:
	_forgiven = true


func is_on() -> bool:
	return _left > 0.0


## How much of the time for the next dash is left, 0 to 1.
func share() -> float:
	return clampf(_left / boss.run_gap, 0.0, 1.0)


## A dash hit a part. A perfect hit pays its charge back.
func score(perfect: bool, player: Player) -> void:
	_scored = true
	hits += 1
	player.count("run_hits")
	player.stats["best_tear"] = maxi(int(player.stats.get("best_tear", 0)), hits)
	Sound.play(&"chain", null, 0.0, 1.0 + 0.1 * mini(hits, 10))
	Fx.warp(player.global_position, 6.0, 1.4, 0.35)
	if perfect and _paid_dash != int(player.stats.dashes):
		_paid_dash = int(player.stats.dashes)
		player.energy.refund(DashEnergy.DASH)


## Returns false once the run is over.
func tick(delta: float, player: Player) -> bool:
	player.hull.make_safe(0.15)
	if player.is_dashing:
		_dashed = true
		return true
	if _dashed or _scored:   # a dash into a part right ahead ends before it is seen here
		_dashed = false
		if not _scored:
			var goes_on := _forgiven and _left > 0.0
			_forgiven = false
			return goes_on
		_scored = false
		_forgiven = false
		_left = boss.run_gap
		player.reflexes.slow_world(0.5, false)
		boss.status_changed.emit()
	_left -= delta
	return _left > 0.0
