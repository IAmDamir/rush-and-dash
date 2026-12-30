class_name ShipFeed
extends RefCounted
## Keeps a number of ships in the arena while a trial runs.

const PAUSE := 0.35

var _spawner: WaveSpawner
var _kinds: Array              ## paths of EnemyData, one is drawn for each ship
var _most: int
var _wait: float = 0.0


func _init(spawner: WaveSpawner, kinds: Array, most: int) -> void:
	_spawner = spawner
	_kinds = kinds
	_most = most


func tick(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _spawner.ships_left() >= _most:
		return
	_wait = PAUSE
	_spawner.call_in(load(_kinds[randi() % _kinds.size()]), WaveSpawner.WARNING)
