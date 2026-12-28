class_name RunState
extends RefCounted
## One roguelite run: the sector map, where the player is on it, scrap, and stats.
## Lives on the Game autoload; a new run makes a new RunState.

const SAVE_PATH := "user://progress.cfg"

var rng := RandomNumberGenerator.new()
var map: SectorMap
var row: int = -1          ## current row on the map (-1 = not launched yet)
var col: int = 0
var scrap: int = 0
var scrap_earned: int = 0
var stops_cleared: int = 0
var start_msec: int = 0
var won: bool = false
var used_waves: Array[int] = []   ## wave indexes already fought this run
var path: Array[Vector2i] = []    ## (row, col) of every stop visited, in order


func _init(seed_value: int = 0) -> void:
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	map = SectorMap.generate(rng)
	start_msec = Time.get_ticks_msec()


## Stops the player may pick next: the launch stop, or those linked from the current one.
func next_choices() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if row < 0:
		out.append(map.stop(0, 0))
		return out
	if row + 1 >= map.stop_count():
		return out
	for c: int in map.stop(row, col).links:
		out.append(map.stop(row + 1, c))
	return out


func move_to(stop: Dictionary) -> void:
	row = stop.row
	col = stop.col
	path.append(Vector2i(row, col))


func visited(r: int, c: int) -> bool:
	return path.has(Vector2i(r, c))


func current() -> Dictionary:
	return map.stop(maxi(row, 0), col)


func add_scrap(amount: int) -> void:
	scrap += amount
	scrap_earned += amount


func elapsed_text() -> String:
	var s := (Time.get_ticks_msec() - start_msec) / 1000
	return "%d:%02d" % [s / 60, s % 60]


## Saves best results and returns {best_stops, best_kills, wins, runs}.
func record_result(kills: int) -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	var best_stops := maxi(int(cfg.get_value("best", "stops", 0)), stops_cleared)
	var best_kills := maxi(int(cfg.get_value("best", "kills", 0)), kills)
	var wins := int(cfg.get_value("best", "wins", 0)) + (1 if won else 0)
	var runs := int(cfg.get_value("best", "runs", 0)) + 1
	cfg.set_value("best", "stops", best_stops)
	cfg.set_value("best", "kills", best_kills)
	cfg.set_value("best", "wins", wins)
	cfg.set_value("best", "runs", runs)
	cfg.save(SAVE_PATH)
	return {"best_stops": best_stops, "best_kills": best_kills, "wins": wins, "runs": runs}
