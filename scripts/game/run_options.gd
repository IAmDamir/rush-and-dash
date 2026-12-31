class_name RunOptions
extends RefCounted
## Command line flags for testing. Any flag at all skips the title.
##  --title / --tutorial        open that instead of a run
##  --seed=N                    the same encounters and rewards every time
##  --start-sector=N --start-stop=N --upgrades=a,b    start further along the route
##  --ship=mirror               fly this ship; --ships=mirror,wyrm    these masters were beaten before
##  --start-wave=N              every wave of the test set in order, endlessly
##  --warm                      draw everything once at the start, as in a normal launch
##  --autopilot                 a bot plays, see Autopilot for its own flags
##  In debug builds, the picks of the debug menu (F1), see DebugPicks:
##  --offer=siphon,run_up   --wave-ships=gunboat,frigate:volatile   --wave-hazards=wild_orb,rock
##  --enter=ARMOR | FURNACE | storm_run    begin with this, at the start stop    --whats-new

var args: PackedStringArray = OS.get_cmdline_user_args()
var run_seed: int = 0
var start_stop: int = 1
var start_sector: int = 1
var start_wave: int = 0            ## 0 = a normal run
var upgrades: PackedStringArray = []
var autopilot: bool = false
var ship: StringName = &""         ## empty = ask, if there is anything to choose


func _init() -> void:
	autopilot = "--autopilot" in args
	for arg in args:
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--start-wave":
				start_wave = maxi(int(value), 1)
			"--seed":
				run_seed = int(value)
			"--start-stop":
				start_stop = int(value)
			"--start-sector":
				start_sector = clampi(int(value), 1, Encounters.SECTORS)
			"--ship":
				ship = StringName(value) if Hangar.SHIPS.has(StringName(value)) else Hangar.CORE
			"--ships":
				Hangar.unlock_for_test(value.split(",", false))
			"--upgrades":
				upgrades = value.split(",", false)
	DebugPicks.read_flags(self)
	if not DebugPicks.stage.is_empty():
		start_sector = DebugPicks.stage.sector
		start_stop = DebugPicks.stage.stop


func first_screen() -> StringName:
	for m: String in ["title", "tutorial"]:
		if "--" + m in args:
			return StringName(m)
	return &"title" if args.is_empty() else &"run"


## The route up to the chosen stop counts as done.
func skip_ahead(run: RunState) -> void:
	if start_stop > 1 or start_sector > 1:
		run.stop = (start_sector - 1) * Encounters.STOPS + mini(start_stop, Encounters.STOPS) - 2
		run.stops_cleared = run.stop + 1
