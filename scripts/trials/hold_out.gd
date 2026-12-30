class_name HoldOut
extends Trial
## A fight that does not end by winning it: ships keep coming until the time is up.

const SECONDS := [22, 24, 26]  ## by sector
const HITS := 3
const SHIPS := [
	["res://data/enemies/gunboat.tres", "res://data/enemies/drone.tres", "res://data/enemies/drone.tres"],
	["res://data/enemies/gunboat.tres", "res://data/enemies/drone.tres", "res://data/enemies/mine_layer.tres"],
	["res://data/enemies/gunboat.tres", "res://data/enemies/drone.tres", "res://data/enemies/mine_layer.tres", "res://data/enemies/tether_ship.tres"],
]

var _ships: ShipFeed


func _set_up() -> void:
	need = HITS
	count_name = "HITS"
	time = float(by_sector(SECONDS))


func _begin() -> void:
	_ships = ShipFeed.new(arena.spawner, by_sector(SHIPS), by_sector([5, 6, 6]))


func _tick(delta: float) -> void:
	_ships.tick(delta)


func _was_hit() -> void:
	count += 1
	spoil("Hit %d / %d" % [count, HITS])
	if count >= HITS:
		end(false)


func _time_up() -> void:
	end(true)
