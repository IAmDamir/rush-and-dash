class_name LongShot
extends Trial
## Swarmers cross the arena one after the other. They do not attack, they just want to get away.

const NEEDS := [6, 7, 8]       ## by sector
const RUNNER := "res://data/enemies/drone.tres"
const PASS_BY := Vector2(5.0, 12.0)     ## how far from the player their way leads by, m

var _to_come: int = 8
var _spare: int = 2            ## how many may get away
var _gap: float = 2.5
var _speed: float = 9.0
var _wait_next: float = 0.0
var _runners: Array[Enemy] = []


func _set_up() -> void:
	need = by_sector(NEEDS)
	_spare = 2
	_to_come = need + _spare
	_gap = by_sector([2.0, 1.8, 1.6])
	_speed = by_sector([12.0, 13.5, 15.0])
	time = _to_come * _gap + 7.0


func _tick(delta: float) -> void:
	_wait_next -= delta
	if _wait_next <= 0.0 and _to_come > 0:
		_wait_next = _gap
		_to_come -= 1
		_send()
	for i in range(_runners.size() - 1, -1, -1):
		var ship: Enemy = _runners[i] if is_instance_valid(_runners[i]) else null
		if ship == null or ship.is_dead:
			_runners.remove_at(i)
			gain()
		elif ship.global_position.length() > Game.ARENA_RADIUS - 1.2 and ship.global_position.dot(ship.drift) > 0.0:
			_runners.remove_at(i)
			_escaped(ship)
		if _is_over:
			return


## In at the rim, past the player, out on the other side.
func _send() -> void:
	var a := randf() * TAU
	var from := Vector3(cos(a), 0.0, sin(a)) * (Game.ARENA_RADIUS - 2.0)
	var at := Geo.flat(player.global_position).limit_length(Game.ARENA_RADIUS * 0.6)
	var side := Geo.right_of(Geo.to(from, at).normalized()) * randf_range(PASS_BY.x, PASS_BY.y) * (1.0 if randf() < 0.5 else -1.0)
	var ship := arena.spawner.spawn(load(RUNNER), from)
	ship.ai_off = true
	ship.drift = Geo.to(from, at + side).normalized() * _speed
	ship.linear_velocity = ship.drift
	_runners.append(ship)
	Fx.ring(self, from, UiKit.GOLD, 3.0, 0.4)


func _escaped(ship: Enemy) -> void:
	Fx.burst(self, ship.global_position, UiKit.GOLD, 8, 8.0, 0.14)
	ship.leave()
	arena.spawner.ship_lost()
	_spare -= 1
	spoil("Got away")
	if _spare < 0:
		end(false)
