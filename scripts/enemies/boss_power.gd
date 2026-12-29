class_name BossPower
extends BossComponent
## The lights of a boss. They show whether its guard is up: bright, knocked out, flickering back on.

const RESTART := 0.4
const SPARK_GAP := 0.09

var level: float = 1.0         ## 0 = knocked out, 1 = steady, above 1 = a surge
var _restart: float = 0.0      ## seconds left of the flicker with which they come back
var _spark_wait: float = 0.0


## Every light goes out at once.
func out() -> void:
	level = 0.0
	_restart = 0.0
	_spark_wait = 0.0
	Sound.play(&"power_down", boss.view_point())


## The lights flicker back on: it is guarded again.
func back() -> void:
	if _restart > 0.0 or level >= 0.99:
		return
	_restart = RESTART
	Sound.play(&"power_up", boss.view_point())


func tick(delta: float, age: float) -> void:
	if _restart > 0.0:
		_flicker_on(delta)
	elif level > 1.0:
		level = maxf(level - delta * 3.0, 1.0)
	elif boss.mode == TornBoss.Mode.STUNNED:
		level = 0.9 if sin(age * 31.0) + sin(age * 47.0) > 0.9 else 0.3
	elif boss.is_powerless():
		level = 0.0
		_spark(delta)
	else:
		level = 1.0


func _flicker_on(delta: float) -> void:
	_restart -= delta
	level = 1.0 if sin(_restart * 70.0) > 0.0 else 0.1
	if _restart <= 0.0:
		level = 2.2   # a surge, then steady
		Fx.ring(boss, boss.view_point(), boss.color, 7.0, 0.3)
		Fx.flash(boss, boss.view_point(), boss.color, 4.0, 14.0, 0.3)


## Dead in the air: only stray sparks run over the hull.
func _spark(delta: float) -> void:
	_spark_wait -= delta
	if _spark_wait <= 0.0:
		_spark_wait = SPARK_GAP
		Fx.burst(boss, boss.body_point() + Vector3.UP * 0.8, Color(0.7, 0.95, 1.0), 5, 6.0, 0.09)
