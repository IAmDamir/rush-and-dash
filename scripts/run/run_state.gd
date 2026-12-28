class_name RunState
extends RefCounted
## One roguelite run: which stop the player is at, the encounters offered next, scrap and
## stats. Lives on the Game autoload; a new run makes a new RunState.

const SAVE_PATH := "user://progress.cfg"

var rng := RandomNumberGenerator.new()
var stop: int = -1                       ## current stop, 0-based (-1 = not launched yet)
var history: Array[Dictionary] = []      ## encounters picked so far, in order
var scrap: int = 0
var scrap_earned: int = 0
var stops_cleared: int = 0
var start_msec: int = 0
var won: bool = false


func _init(seed_value: int = 0) -> void:
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	start_msec = Time.get_ticks_msec()


## Encounters to choose from for the next stop.
func next_offers() -> Array[Dictionary]:
	return Encounters.offers(stop + 1, history, rng)


func enter(encounter: Dictionary) -> void:
	stop += 1
	history.append(encounter)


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
	if not "--autopilot" in OS.get_cmdline_user_args():   # bot runs must not count as the player's
		cfg.save(SAVE_PATH)
	return {"best_stops": best_stops, "best_kills": best_kills, "wins": wins, "runs": runs}
