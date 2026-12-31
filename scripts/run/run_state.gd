class_name RunState
extends RefCounted
## One roguelite run: which stop the player is at, the encounters offered next, scrap and
## stats. Lives on the Game autoload; a new run makes a new RunState.

signal scrap_changed

const SAVE_PATH := "user://progress.cfg"

## Test runs must not count as the player's, so nothing of them is saved.
static var is_saving: bool = OS.get_cmdline_user_args().is_empty()
static var save_path: String = SAVE_PATH


## A run changed from the debug menu does not count either.
static func may_save() -> bool:
	return is_saving and not DebugPicks.is_run_unsaved


var rng := RandomNumberGenerator.new()
var stop: int = -1                       ## current stop through all sectors, 0-based (-1 = not launched yet)
var met: Dictionary = {}                 ## kinds of veteran ships already introduced
var history: Array[Dictionary] = []      ## encounters picked so far, in order
var last_path: int = -1                  ## the card path just taken, not offered at the next stop
var scrap: int = 0:
	set(value):
		scrap = value
		scrap_changed.emit()
var scrap_earned: int = 0
var stops_cleared: int = 0
var new_ships: Array[StringName] = []     ## unlocked during this run, see Hangar
var play_time: float = 0.0                ## real seconds of play, see Game: no menus, no choices
var won: bool = false
var _scrap_part: float = 0.0               ## earned but not yet a whole piece


func _init(seed_value: int = 0) -> void:
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()


## The sector being played (or about to be, between a boss and the next sector's first stop).
func sector() -> int:
	return Encounters.sector_of(maxi(stop, 0))


func is_last_sector() -> bool:
	return sector() == Encounters.SECTORS - 1


## Encounters to choose from for the next stop. `owned`: the upgrades of the ship.
func next_offers(owned: Dictionary) -> Array[Dictionary]:
	var out := Encounters.offers(stop + 1, history, rng, last_path)
	for o: Dictionary in out:
		if o.kind == Encounters.Kind.TRIAL:
			var seen := history.map(func(h: Dictionary) -> StringName: return h.get("trial", &""))
			var trial := Trials.roll(owned, seen, rng)
			o.merge(trial)
			if trial.is_empty():
				o.kind = Encounters.Kind.SHOP
	# Test flag --force=MINES: every fight orb is of this kind.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--trial="):   # and --trial=storm_run: the stop offers this trial
			var id := StringName(arg.get_slice("=", 1))
			if out.size() == 1:
				out.append({})   # the first stop has a single orb
			out[-1].merge(trial_offer(id), true)
		if arg.begins_with("--force="):
			var kind := Encounters.Kind.keys().find(arg.get_slice("=", 1))
			for o: Dictionary in out:
				if Encounters.is_fight(o.kind) and int(Encounters.INFO[kind].min_stop) <= stop + 1:
					o.kind = kind
	return out


static func trial_offer(id: StringName) -> Dictionary:
	return {"kind": Encounters.Kind.TRIAL, "elite": false, "reward": -1, "trial": id, "prize": Trials.ALL[id].prizes[0]}


func enter(encounter: Dictionary) -> void:
	stop += 1
	encounter["stop"] = stop
	history.append(encounter)
	last_path = encounter.reward


func add_scrap(amount: int) -> void:
	scrap += amount
	scrap_earned += amount


## Scrap for a destroyed ship. Small ships are worth less than one piece, so the rest is kept.
func pay_for_kill(threat: int) -> void:
	_scrap_part += threat * 0.5
	add_scrap(int(_scrap_part))
	_scrap_part -= int(_scrap_part)


func elapsed_text() -> String:
	var s := int(play_time)
	return "%d:%02d" % [s / 60, s % 60]


const SECTION := "three_sectors"   ## best results of the shorter one-sector runs stay under "best"


## Best results so far: {stops, kills, wins, runs}.
static func best() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(save_path)
	var out := {}
	for key: String in ["stops", "kills", "wins", "runs"]:
		out[key] = int(cfg.get_value(SECTION, key, 0))
	return out


## Saves best results and returns {best_stops, best_kills, wins, runs}.
func record_result(kills: int) -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(save_path)
	var best_stops := maxi(int(cfg.get_value(SECTION, "stops", 0)), stops_cleared)
	var best_kills := maxi(int(cfg.get_value(SECTION, "kills", 0)), kills)
	var wins := int(cfg.get_value(SECTION, "wins", 0)) + (1 if won else 0)
	var runs := int(cfg.get_value(SECTION, "runs", 0)) + 1
	cfg.set_value(SECTION, "stops", best_stops)
	cfg.set_value(SECTION, "kills", best_kills)
	cfg.set_value(SECTION, "wins", wins)
	cfg.set_value(SECTION, "runs", runs)
	if may_save():
		cfg.save(save_path)
	return {"best_stops": best_stops, "best_kills": best_kills, "wins": wins, "runs": runs}
