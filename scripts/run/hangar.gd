class_name Hangar
extends RefCounted
## The ships a run can start with. The first time a player beats a master, the ship built around its
## card is theirs, and the progress file remembers it. All ships hit equally hard: a plain dash deals
## the same with every one of them.

const CORE := &"core"
const SECTION := "masters"         ## in the progress file: which masters were ever beaten
const LAST := "last_ship"

## boss: who has to be beaten; card: on the ship from the start; hull; the factors change the ship's
## numbers. engine, deep, hot: the colors of its engine and of the trace of a dash.
const SHIPS := {
	&"core": {"name": "Core", "boss": -1, "card": &"", "hull": 80.0, "desc": "The most hull.",
		"color": Color(0.45, 0.88, 1.0), "engine": Color(0.45, 0.85, 1.0), "deep": Color(0.05, 0.25, 0.95), "hot": Color(0.3, 0.88, 1.0)},
	&"mirror": {"name": "Mirror", "boss": Encounters.Kind.MIRROR, "card": &"dash_row", "hull": 60.0, "speed": 1.1, "desc": "Flies 10% faster.",
		"color": Color(1.0, 0.62, 0.92), "engine": Color(0.95, 0.6, 1.0), "deep": Color(0.42, 0.12, 0.85), "hot": Color(0.95, 0.72, 1.0)},
	&"furnace": {"name": "Furnace", "boss": Encounters.Kind.FURNACE, "card": &"backdraft", "hull": 70.0, "speed": 0.9, "desc": "Flies 10% slower.",
		"color": Color(1.0, 0.62, 0.3), "engine": Color(1.0, 0.6, 0.25), "deep": Color(0.7, 0.16, 0.03), "hot": Color(1.0, 0.72, 0.32)},
	&"wyrm": {"name": "Wyrm", "boss": Encounters.Kind.WYRM, "card": &"long_body", "hull": 60.0, "dash": 1.15, "turn": 0.85, "desc": "Dashes farther, turns slower.",
		"color": Color(0.8, 0.95, 0.4), "engine": Color(0.75, 0.95, 0.35), "deep": Color(0.12, 0.42, 0.1), "hot": Color(0.8, 1.0, 0.45)},
}

## Test runs never touch the progress file: what they beat is kept here (--ships=mirror,wyrm).
static var _test_beaten: Array[String] = []
static var _test_last: StringName = CORE


static func info(id: StringName) -> Dictionary:
	return SHIPS[id]


## The ships this player can fly, the first one always.
static func unlocked() -> Array[StringName]:
	var beaten := masters_beaten()
	var out: Array[StringName] = []
	for id: StringName in SHIPS:
		if id == CORE or beaten.has(_master(SHIPS[id].boss)):
			out.append(id)
	return out


## Names of the masters ever beaten, also of those that have no ship yet.
static func masters_beaten() -> Array[String]:
	if not RunState.is_saving:
		return _test_beaten
	var cfg := ConfigFile.new()
	cfg.load(RunState.save_path)
	var out: Array[String] = []
	for kind: int in Arena.BOSS_PATHS:
		if cfg.get_value(SECTION, _master(kind), false):
			out.append(_master(kind))
	return out


## Remembers a beaten master right away. Returns the ship that this unlocks, or nothing.
static func beat(kind: int) -> StringName:
	if DebugPicks.is_run_unsaved and RunState.is_saving:
		return &""   # a debug run unlocks nothing
	var master := _master(kind)
	if masters_beaten().has(master):
		return &""
	if RunState.is_saving:
		_save(master, true)
	else:
		_test_beaten.append(master)
	for id: StringName in SHIPS:
		if int(SHIPS[id].boss) == kind:
			return id
	return &""


## The ship flown last, marked when the next one is picked.
static func last() -> StringName:
	var id := _test_last
	if RunState.is_saving:
		var cfg := ConfigFile.new()
		cfg.load(RunState.save_path)
		id = StringName(cfg.get_value(SECTION, LAST, CORE))
	return id if unlocked().has(id) else CORE


static func remember(id: StringName) -> void:
	if RunState.may_save():
		_save(LAST, String(id))
	else:
		_test_last = id


static func unlock_for_test(names: PackedStringArray) -> void:
	for n in names:
		if not _test_beaten.has(n):
			_test_beaten.append(n)


## Gives a fresh ship its hull, its numbers, its look and its card.
static func outfit(player: Player, id: StringName) -> void:
	var inf := info(id)
	player.ship = id
	player.hull.max_health = inf.hull
	player.hull.health = inf.hull
	player.flight.max_speed *= float(inf.get("speed", 1.0))
	player.flight.turn_speed *= float(inf.get("turn", 1.0))
	player.dash.duration *= float(inf.get("dash", 1.0))
	player.look.wear(id)
	if inf.card != &"":
		Upgrades.apply(player, inf.card)
	player.hull.changed.emit()


static func _master(kind: int) -> String:
	return str(Arena.BOSS_PATHS[kind]).get_file().get_basename()


static func _save(key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(RunState.save_path)
	cfg.set_value(SECTION, key, value)
	cfg.save(RunState.save_path)
