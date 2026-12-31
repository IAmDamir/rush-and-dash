class_name DebugPicks
extends RefCounted
## For playtests, in debug builds only: cards, ships, hazards and a stage that are certain to appear.
## The debug menu (F1) and the flags in RunOptions fill this in, and the run asks it. With nothing picked
## every function here gives back what it got, and no random number is used up.
## Picks stay for later runs until reset() or until the game closes. A run they touched is not saved.

const NEW_CARDS: Array[StringName] = [&"first_strike", &"siphon", &"chain_reaction", &"shockwave", &"open_wound",
	&"magazine", &"bullet_time", &"blood_price", &"run_up"]
const HAZARDS: Array[StringName] = [&"rock", &"hot_rock", &"storm_buoy", &"wild_orb", &"elastic_knot"]
const NEW_HAZARDS: Array[StringName] = [&"hot_rock", &"storm_buoy", &"wild_orb", &"elastic_knot"]
## The veterans each ship can be. Swarmers never are one, and big ships are too slow to jink.
const VETERANS := {"drone": [], "gunboat": [&"anchored", &"jinking", &"volatile"], "tether": [&"anchored", &"jinking", &"volatile"],
	"mines": [&"anchored", &"jinking", &"volatile"], "frigate": [&"anchored", &"volatile"], "cruiser": [&"anchored", &"volatile"]}
const ROCKS := 4               ## at least, in a wave with picked rocks
const SWARM := 5               ## swarmers come in a group

static var owned: Dictionary = {}              ## card -> level, on the ship from the start
static var offers: Array[StringName] = []      ## cards that the next choices show first
static var ships: Array[String] = []           ## "gunboat", or "gunboat:volatile" for a veteran
static var hazards: Array[StringName] = []
static var stage: Dictionary = {}              ## {sector, stop, what}: where every run starts, counted from 1
## The run going on was changed by hand, so nothing of it may reach the progress file.
static var is_run_unsaved: bool = false

static var _shown: Dictionary = {}             ## card -> how many choices of this run showed it
static var _has_read_flags: bool = false


static func is_allowed() -> bool:
	return OS.is_debug_build()


static func has_picks() -> bool:
	return not (owned.is_empty() and offers.is_empty() and ships.is_empty() and hazards.is_empty() and stage.is_empty())


## Call after every change.
static func touch() -> void:
	is_run_unsaved = has_picks() or (is_run_unsaved and Game.run != null)


## A fresh run counts again, unless something is still picked.
static func new_run() -> void:
	is_run_unsaved = has_picks()
	_shown.clear()


static func reset() -> void:
	owned.clear()
	offers.clear()
	ships.clear()
	hazards.clear()
	stage.clear()
	touch()


static func test_whats_new() -> void:
	for id in NEW_HAZARDS:
		if not id in hazards:
			hazards.append(id)
	offers.assign(NEW_CARDS + offers.filter(func(id: StringName) -> bool: return not id in NEW_CARDS))
	touch()


## Adds the pick, or takes it back.
static func toggle(list: Array, what: Variant) -> void:
	if what in list:
		list.erase(what)
	else:
		list.append(what)
	touch()


# --- Cards ------------------------------------------------------------------------------

## The picked card that keeps this one away, or "". The rules of the game decide, see Upgrades.
static func blocked_by(id: StringName, ship_has: Dictionary) -> StringName:
	return Upgrades.excluded_by(id, ship_has) if int(ship_has.get(id, 0)) == 0 else &""


static func own(id: StringName, level: int) -> void:
	owned.erase(id)
	if level > 0:
		owned[id] = mini(level, int(Upgrades.info(id).max))
	touch()


## Puts the picked cards on the ship, as far as it does not have them yet.
static func give(player: Player) -> void:
	for id: StringName in owned:
		if blocked_by(id, player.upgrades) == &"":
			while int(player.upgrades.get(id, 0)) < int(owned[id]):
				Upgrades.apply(player, id)


## A choice of cards with the picked ones first, those shown least often in front.
static func offer(rolled: Array[StringName], ship_has: Dictionary) -> Array[StringName]:
	if offers.is_empty():
		return rolled
	var picked := offers.filter(func(id: StringName) -> bool:
		return int(ship_has.get(id, 0)) < int(Upgrades.info(id).max) and Upgrades.excluded_by(id, ship_has) == &"")
	var out: Array[StringName] = []
	for times in 1000:
		for id: StringName in picked:
			if out.size() < rolled.size() and int(_shown.get(id, 0)) == times:
				out.append(id)
		if out.size() >= mini(rolled.size(), picked.size()):
			break
	for id in out:
		_shown[id] = int(_shown.get(id, 0)) + 1
	for id in rolled:
		if out.size() < rolled.size() and not id in out:
			out.append(id)
	return out


# --- Fights -----------------------------------------------------------------------------

## Every wave gets the picked ships that it does not bring already, and enough rocks.
static func add_to_waves(waves: Array[WaveData]) -> void:
	for wave in waves:
		if &"rock" in hazards:
			wave.rocks = maxi(wave.rocks, ROCKS)
		for pick in ships:
			var ship := pick.get_slice(":", 0)
			var data := Encounters.ship_data(ship)
			var veteran := StringName(pick.get_slice(":", 1)) if ":" in pick else &""
			if veteran == &"" and wave.groups.any(func(g: SpawnGroup) -> bool: return g.enemy == data and g.veteran == &""):
				continue
			var group := SpawnGroup.new()
			group.enemy = data
			group.veteran = veteran
			group.count = SWARM if ship == "drone" else 1
			group.formation = SpawnGroup.Formation.CLUSTER if ship == "drone" else SpawnGroup.Formation.SCATTERED
			group.delay = 0.5
			wave.groups.append(group)


## The picked hazards that float in with every wave. Plain rocks belong to the wave itself.
static func loose() -> Array[HazardField.Loose]:
	var out: Array[HazardField.Loose] = []
	for id in hazards:
		if id != &"rock":
			out.append(HazardField.Loose[String(id).to_upper()])
	return out


# --- Stages -----------------------------------------------------------------------------

## `what`: a name of Encounters.Kind, a trial, or "" to choose there. A boss waits at the end of its own
## sector, and nothing else does.
static func set_stage(sector: int, stop: int, what: String) -> void:
	var kind := Encounters.Kind.keys().find(what)
	if kind >= 0 and Encounters.is_boss(kind):
		for i in Encounters.SECTORS:
			if kind in Encounters.BOSSES[i]:
				sector = i + 1
		stop = Encounters.STOPS
	elif kind >= 0 or Trials.ALL.has(StringName(what)):
		stop = mini(stop, Encounters.STOPS - 1)
	else:
		what = ""
	stage = {"sector": clampi(sector, 1, Encounters.SECTORS), "stop": clampi(stop, 1, Encounters.STOPS), "what": what}
	touch()


## The stop a run starts with, or {} to choose one as usual.
static func first_encounter() -> Dictionary:
	var what := str(stage.get("what", ""))
	if what == "":
		return {}
	if Trials.ALL.has(StringName(what)):
		return RunState.trial_offer(StringName(what))
	var kind: int = Encounters.Kind[what]
	var pays := Encounters.is_fight(kind) and (int(stage.stop) > 1 or int(stage.sector) > 1)
	return {"kind": kind, "elite": false, "reward": Upgrades.TYPES.pick_random() if pays else -1}


# --- Flags ------------------------------------------------------------------------------

## The same picks from the command line, once, so that a reset holds.
static func read_flags(options: RunOptions) -> void:
	if _has_read_flags or not is_allowed():
		return
	_has_read_flags = true
	for arg in options.args:
		var values := arg.get_slice("=", 1).split(",", false)
		match arg.get_slice("=", 0):
			"--whats-new":
				test_whats_new()
			"--offer":
				for id in values:
					if Upgrades.CATALOGUE.has(StringName(id)):
						offers.append(StringName(id))
			"--wave-ships":
				for pick in values:
					var ship := pick.get_slice(":", 0)
					if VETERANS.has(ship) and (not ":" in pick or StringName(pick.get_slice(":", 1)) in VETERANS[ship]):
						ships.append(pick)
			"--wave-hazards":
				for id in values:
					if StringName(id) in HAZARDS:
						hazards.append(StringName(id))
			"--enter":
				set_stage(options.start_sector, options.start_stop, arg.get_slice("=", 1))
	touch()
