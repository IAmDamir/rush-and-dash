class_name Encounters
extends RefCounted
## The kinds of stops a run is made of. Before each stop the player dashes through one of a
## few orbs; each fight orb has a kind (what they will face) and an upgrade type (what they
## will win). Only the second one is shown. This file holds the kinds, the rules for what is offered, and the wave
## recipes of each kind.

enum Kind { SWARM, ROCKS, MINES, HUNTERS, ARMOR, STORM, SHOP, REPAIR, TRIAL, BOSS, MIRROR, WEAVER, FURNACE, WYRM, LODESTONE }

const FIGHTS := [Kind.SWARM, Kind.ROCKS, Kind.MINES, Kind.HUNTERS, Kind.ARMOR, Kind.STORM]
const STOPS := 6     ## stops in a sector; the last one is the boss
const SECTORS := 3
const TOTAL := STOPS * SECTORS   ## stops are counted 0..TOTAL-1 through the whole run
## Every sector has its own bosses. The player picks one of the two and the other stays unmet.
const BOSSES := [[Kind.BOSS, Kind.MIRROR], [Kind.FURNACE, Kind.WYRM], [Kind.WEAVER, Kind.LODESTONE]]
const TEACH_STOPS := 3      ## every fight of the first stops has rocks, so their blue light is learned early
const TEACH_ROCKS := 3
const TRIAL_BY := 3      ## the stop of a sector, 0-based, that offers a trial if none was flown yet
const JET_FROM := 2   ## the first fights of a run have no sector hazard

const INFO := {
	Kind.SWARM: {"name": "SWARM", "color": Color(1.0, 0.55, 0.4), "min_stop": 0,
		"desc": "Many small ships. Great for kill chains."},
	Kind.ROCKS: {"name": "ROCK FIELD", "color": Color(0.8, 0.74, 0.7), "min_stop": 0,
		"desc": "Dash into a rock to send it flying."},
	Kind.MINES: {"name": "MINEFIELD", "color": Color(1.0, 0.4, 0.3), "min_stop": 3,
		"desc": "Dash into a mine to knock it at ships."},
	Kind.HUNTERS: {"name": "HUNTERS", "color": Color(0.6, 1.0, 0.45), "min_stop": 1,
		"desc": "Harpoons drag you in. Kill the tether ships first."},
	Kind.ARMOR: {"name": "ARMORED CONVOY", "color": Color(0.86, 0.84, 0.8), "min_stop": 6,
		"desc": "Few but tough. Hit them from behind."},
	Kind.STORM: {"name": "STORM", "color": Color(0.72, 0.68, 1.0), "min_stop": 1,
		"desc": "Dash through a marked spot to steal its lightning."},
	Kind.SHOP: {"name": "SALVAGE TRADER", "color": Color(1.0, 0.85, 0.35), "min_stop": 1,
		"desc": "Spend scrap on upgrades. No fight."},
	Kind.REPAIR: {"name": "REPAIR DOCK", "color": Color(0.5, 1.0, 0.6), "min_stop": 1,
		"desc": "Repair 60%, add max hull or raise a card to II. No fight."},
	Kind.TRIAL: {"name": "TRIAL", "color": Color(0.8, 0.6, 1.0), "min_stop": 1,
		"desc": "A short test of skill. Nothing takes hull."},
	Kind.BOSS: {"name": "DREADNOUGHT", "color": Color(1.0, 0.3, 0.25), "min_stop": 7, "trophy": &"crossfire",
		"desc": "Dash into its charge head-on, then tear it apart."},
	Kind.MIRROR: {"name": "THE MIRROR", "color": Color(1.0, 0.4, 0.8), "min_stop": 7, "trophy": &"dash_row",
		"desc": "Your own ship. Meet its dash head-on, then chase it down."},
	Kind.WEAVER: {"name": "THE WEAVER", "color": Color(1.0, 0.36, 0.5), "min_stop": 7,
		"desc": "Destroy its escort, then cut out of its closing beams at the last moment."},
	Kind.FURNACE: {"name": "THE FURNACE", "color": Color(1.0, 0.55, 0.25), "min_stop": 7, "trophy": &"backdraft",
		"desc": "Dash in where it has no armor, just as its fire bursts."},
	Kind.WYRM: {"name": "THE WYRMS", "color": Color(1.0, 0.72, 0.3), "min_stop": 7, "trophy": &"long_body",
		"desc": "A pack that lunges from the dark. Dash into the blue one, it always comes last."},
	Kind.LODESTONE: {"name": "THE LODESTONE", "color": Color(0.75, 0.62, 1.0), "min_stop": 7,
		"desc": "Destroy its escort, then dash its rocks back at it."},
}

const SC := SpawnGroup.Formation.SCATTERED
const CL := SpawnGroup.Formation.CLUSTER
const ED := SpawnGroup.Formation.EDGE

const SHIPS := {
	"drone": "res://data/enemies/drone.tres",
	"gunboat": "res://data/enemies/gunboat.tres",
	"mines": "res://data/enemies/mine_layer.tres",
	"tether": "res://data/enemies/tether_ship.tres",
	"frigate": "res://data/enemies/shield_frigate.tres",
	"cruiser": "res://data/enemies/heavy_cruiser.tres",
}
## The first stop each ship can appear at. New ships arrive one at a time: the tether ship and the mine
## layer during sector 1, the frigate with sector 2, the cruiser with sector 3.
const ARRIVES := {"drone": 0, "gunboat": 0, "tether": 1, "mines": 3, "frigate": STOPS, "cruiser": STOPS * 2}
## Threat level by stop. Every ship gets tougher, hits harder and attacks more often.
const THREAT := [
	{"name": "I", "hull": 1.0, "damage": 0.65, "rate": 0.85},
	{"name": "II", "hull": 1.15, "damage": 0.8, "rate": 1.05},
	{"name": "III", "hull": 1.25, "damage": 0.88, "rate": 1.2},
	{"name": "IV", "hull": 1.35, "damage": 0.92, "rate": 1.3},
	{"name": "V", "hull": 1.45, "damage": 1.0, "rate": 1.4},
]
const THREAT_BY_STOP := [
	0, 0, 0, 1, 1, 1,
	1, 1, 1, 1, 2, 2,
	2, 3, 3, 4, 4, 3,
]
const BOSS_HULL := [0.8, 0.95, 0.95]   ## by sector
const HEAVY := ["mines", "tether", "frigate", "cruiser"]

## Wave recipes: title, stops it can appear at (from, to), groups of
## [ship, count, formation, delay], rocks, storms. Counts grow along the route. A recipe also waits for
## all of its ships to have arrived (can_appear).
const RECIPES := {
	Kind.SWARM: [
		["First wing", 0, 3, [["drone", 6, CL, 0.0], ["gunboat", 2, SC, 1.5]], 0, 0],
		["Pincer", 0, 11, [["drone", 4, CL, 0.0], ["drone", 4, CL, 0.6], ["gunboat", 2, ED, 3.0]], 0, 0],
		["Gun line", 0, 11, [["gunboat", 4, ED, 0.0], ["drone", 4, CL, 3.0]], 0, 0],
		["Flood", 2, 99, [["drone", 7, CL, 0.0], ["drone", 6, CL, 3.0], ["gunboat", 2, SC, 5.0]], 0, 0],
		["Hive", 3, 99, [["drone", 6, ED, 0.0], ["drone", 6, CL, 2.0], ["gunboat", 3, ED, 4.0]], 0, 0],
		["Reel and rush", 4, 99, [["tether", 1, ED, 0.0], ["drone", 6, CL, 0.5], ["gunboat", 2, SC, 2.5]], 0, 0],
		["Covered swarm", 6, 99, [["frigate", 1, SC, 0.0], ["drone", 7, CL, 0.5], ["gunboat", 2, SC, 2.0]], 0, 0],
		["Queen ship", 12, 99, [["cruiser", 1, SC, 0.0], ["drone", 6, CL, 0.5], ["drone", 5, ED, 5.0]], 0, 0],
		["Royal guard", 12, 99, [["cruiser", 1, SC, 0.0], ["frigate", 1, SC, 0.5], ["drone", 8, CL, 1.5]], 0, 0],
	],
	Kind.ROCKS: [
		["Debris field", 0, 3, [["gunboat", 4, SC, 0.0]], 5, 0],
		["Hide and seek", 0, 11, [["gunboat", 3, SC, 0.0], ["drone", 5, CL, 2.5]], 7, 0],
		["Pinball", 0, 11, [["drone", 6, CL, 0.0], ["gunboat", 3, ED, 2.0]], 8, 0],
		["Rolling stones", 1, 11, [["drone", 5, ED, 0.0], ["drone", 4, CL, 2.0], ["gunboat", 2, SC, 3.5]], 7, 0],
		["Snagged", 2, 11, [["tether", 1, ED, 0.0], ["gunboat", 2, SC, 1.0], ["drone", 5, CL, 3.0]], 6, 0],
		["Quarry", 6, 99, [["gunboat", 4, ED, 0.0], ["frigate", 1, SC, 2.0]], 6, 0],
		["Grinder", 12, 99, [["cruiser", 1, SC, 0.0], ["drone", 7, CL, 2.0]], 7, 0],
		["Tow line", 6, 99, [["tether", 2, ED, 0.0], ["gunboat", 3, SC, 1.0], ["drone", 5, CL, 4.0]], 7, 0],
		["Crusher", 12, 99, [["cruiser", 1, SC, 0.0], ["frigate", 1, SC, 1.0], ["gunboat", 3, ED, 3.0]], 7, 0],
	],
	Kind.MINES: [
		["Seeding", 3, 6, [["mines", 1, ED, 0.0], ["gunboat", 3, SC, 2.0]], 0, 0],
		["Trigger happy", 3, 11, [["mines", 1, ED, 0.0], ["drone", 6, CL, 3.0]], 2, 0],
		["Crossfire", 3, 11, [["mines", 2, ED, 0.0], ["gunboat", 2, ED, 2.5]], 0, 0],
		["Bowling alley", 3, 99, [["mines", 2, ED, 0.0], ["drone", 6, CL, 2.0], ["gunboat", 2, SC, 4.0]], 4, 0],
		["Shooting gallery", 3, 99, [["mines", 2, ED, 0.0], ["gunboat", 4, SC, 1.5]], 0, 0],
		["Dragged in", 3, 99, [["mines", 2, ED, 0.0], ["tether", 2, ED, 2.5], ["gunboat", 1, SC, 3.0]], 0, 0],
		["Dead zone", 6, 99, [["mines", 3, ED, 0.0], ["frigate", 1, SC, 2.0], ["drone", 5, CL, 4.0]], 0, 0],
		["Spider hole", 11, 99, [["mines", 2, ED, 0.0], ["tether", 2, ED, 1.5], ["frigate", 1, SC, 3.0]], 0, 0],
	],
	Kind.HUNTERS: [
		["Hooked", 1, 11, [["tether", 1, ED, 0.0], ["gunboat", 2, SC, 1.0], ["drone", 4, CL, 3.0]], 0, 0],
		["Hunting pack", 1, 11, [["tether", 2, ED, 0.0], ["drone", 5, CL, 2.5]], 0, 0],
		["Rocks and hooks", 1, 11, [["tether", 2, ED, 0.0], ["gunboat", 3, SC, 1.0]], 4, 0],
		["Drag net", 3, 99, [["tether", 3, ED, 0.0], ["gunboat", 2, ED, 2.0], ["drone", 5, CL, 4.0]], 0, 0],
		["Firing squad", 3, 99, [["tether", 2, ED, 0.0], ["gunboat", 4, ED, 1.5]], 0, 0],
		["Bodyguard", 6, 99, [["frigate", 1, SC, 0.0], ["tether", 2, CL, 0.8], ["gunboat", 2, SC, 2.0]], 0, 0],
		["Anchor", 12, 99, [["tether", 2, ED, 0.0], ["cruiser", 1, SC, 1.0], ["drone", 4, CL, 4.0]], 0, 0],
		["Kill team", 12, 99, [["tether", 2, ED, 0.0], ["frigate", 1, SC, 1.0], ["cruiser", 1, SC, 2.5]], 0, 0],
	],
	Kind.ARMOR: [
		["Shields up", 6, 9, [["frigate", 1, SC, 0.0], ["gunboat", 2, SC, 0.5]], 0, 0],
		["Escort", 6, 11, [["frigate", 1, SC, 0.0], ["drone", 6, CL, 1.0]], 0, 0],
		["Shield wall", 6, 99, [["frigate", 2, CL, 0.0], ["gunboat", 2, ED, 2.0]], 0, 0],
		["Hook escort", 6, 99, [["frigate", 1, SC, 0.0], ["tether", 1, SC, 0.5], ["drone", 5, CL, 2.0]], 0, 0],
		["Covered layers", 6, 11, [["frigate", 1, SC, 0.0], ["mines", 1, SC, 0.8], ["gunboat", 3, SC, 2.0]], 0, 0],
		["Heavy metal", 12, 99, [["cruiser", 1, SC, 0.0], ["drone", 6, CL, 2.0]], 2, 0],
		["Command group", 12, 99, [["cruiser", 1, SC, 0.0], ["frigate", 1, SC, 1.0], ["drone", 7, CL, 2.0]], 0, 0],
		["Battle line", 12, 99, [["cruiser", 1, SC, 0.0], ["frigate", 2, ED, 1.5], ["gunboat", 2, SC, 4.0]], 0, 0],
		["Fortress", 12, 99, [["cruiser", 2, ED, 0.0], ["frigate", 1, SC, 1.5], ["drone", 5, CL, 4.0]], 0, 0],
	],
	Kind.STORM: [
		["Storm front", 0, 11, [["gunboat", 4, SC, 0.0], ["drone", 4, CL, 3.0]], 0, 1],
		["Eye wall", 0, 11, [["drone", 7, CL, 0.0], ["gunboat", 2, ED, 2.0]], 0, 1],
		["Downpour", 1, 11, [["drone", 5, ED, 0.0], ["gunboat", 3, SC, 2.0], ["drone", 3, CL, 4.0]], 0, 1],
		["Thunderhead", 2, 99, [["gunboat", 3, SC, 0.0], ["tether", 1, ED, 1.0], ["drone", 4, CL, 3.0]], 0, 2],
		["Tempest", 6, 99, [["frigate", 1, SC, 0.0], ["mines", 1, ED, 1.0], ["drone", 6, CL, 3.0]], 0, 2],
		["Lightning rod", 12, 99, [["cruiser", 1, SC, 0.0], ["tether", 2, ED, 1.5], ["drone", 4, CL, 4.0]], 0, 2],
	],
}


## True if a fight at this stop can use the recipe.
static func can_appear(recipe: Array, stop: int) -> bool:
	return stop >= int(recipe[1]) and stop <= int(recipe[2]) \
		and (recipe[3] as Array).all(func(g: Array) -> bool: return stop >= int(ARRIVES[g[0]]))


static func sector_of(stop: int) -> int:
	return clampi(stop / STOPS, 0, SECTORS - 1)


## Position inside its sector, 0-based.
static func local_stop(stop: int) -> int:
	return stop - sector_of(stop) * STOPS


static func is_boss_stop(stop: int) -> bool:
	return local_stop(stop) == STOPS - 1


## How far the number of ships has grown. Steps back a little when a new sector starts.
static func growth_step(stop: int) -> float:
	return local_stop(stop) + 2.0 * sector_of(stop)


static func has_sector_hazard(kind: int, stop: int) -> bool:
	return (is_fight(kind) and kind != Kind.STORM and stop >= JET_FROM) or kind in BOSSES[1]


## Veterans by sector: how many of the bigger ships are one, and which kinds (see Enemy).
const VETERANS := [[0.0, []], [0.16, [&"anchored", &"jinking"]], [0.6, [&"anchored", &"jinking", &"volatile"]]]
const VETERAN_DESC := {&"anchored": "ANCHORED SHIPS: they cannot be thrown", &"jinking": "JINKING SHIPS: get close, they dodge long dashes",
	&"volatile": "VOLATILE SHIPS: their wrecks explode"}


## The veteran kind a newly arrived ship gets, or "".
static func roll_veteran(ship: StringName, stop: int) -> StringName:
	var row: Array = VETERANS[sector_of(stop)]
	if ship == &"drone" or (row[1] as Array).is_empty() or randf() > float(row[0]):
		return &""
	# Big slow ships don't dodge.
	if ship == &"heavy_cruiser" or ship == &"shield_frigate":
		return &"volatile" if &"volatile" in row[1] and randf() < 0.4 else &"anchored"
	return row[1][randi() % (row[1] as Array).size()]


## How ships in the same fight help each other, most dangerous first. The behavior lives in
## the ships' own scripts and starts at threat II (Teamwork.FROM_THREAT).
const TEAMWORK := [
	["tether", "mines", "Tether ships pull you over the mines"],
	["frigate", "tether", "Frigates guard the tether ships"],
	["cruiser", "gunboat", "Gunboats and swarmers attack with the cruiser"],
	["cruiser", "drone", "Swarmers dive with every cruiser volley"],
	["mines", "gunboat", "Gunboats shoot the mines next to you"],
	["tether", "drone", "Once you are hooked, the swarmers dive"],
	["frigate", "drone", "Frigates halve damage to ships near them"],
	["frigate", "gunboat", "Frigates halve damage to ships near them"],
	["gunboat", "drone", "Swarmers dive with every gunboat shot"],
]


## The main way ships of this fight work together at a stop, or "".
static func teamwork(kind: int, stop: int) -> String:
	if threat_level(stop) < Teamwork.FROM_THREAT:
		return ""
	for t: Array in TEAMWORK:
		for recipe: Array in RECIPES.get(kind, []):
			if not can_appear(recipe, stop):
				continue
			var ships: Array = recipe[3].map(func(g: Array) -> String: return g[0])
			if t[0] in ships and t[1] in ships:
				return t[2]
	return ""


static func threat_level(stop: int) -> int:
	return THREAT_BY_STOP[clampi(stop, 0, THREAT_BY_STOP.size() - 1)]


static func ship_data(ship: String) -> EnemyData:
	return load(SHIPS[ship]) as EnemyData


## The ship types a fight can bring at a stop, most common first.
static func ships_of(kind: int, stop: int) -> Array[String]:
	var counts := {}
	for r: Array in RECIPES.get(kind, []):
		if can_appear(r, stop):
			for g: Array in r[3]:
				counts[g[0]] = int(counts.get(g[0], 0)) + 1
	var out: Array[String] = []
	out.assign(counts.keys())
	out.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b])
	return out


static func is_fight(kind: int) -> bool:
	return kind in FIGHTS


static func is_boss(kind: int) -> bool:
	return BOSSES.any(func(pool: Array) -> bool: return kind in pool)


## The upgrade a boss leaves behind, or "". Those of the last sector end the run.
static func trophy(kind: int) -> StringName:
	return INFO[kind].get("trophy", &"")


## The boss that leaves an upgrade behind, by name.
static func trophy_from(id: StringName) -> String:
	for kind: int in INFO:
		if trophy(kind) == id:
			return INFO[kind].name
	return ""


static func is_service(kind: int) -> bool:
	return kind in [Kind.SHOP, Kind.REPAIR]


## The choices for a stop (0-based). `history` holds the stops already visited, `last_path` is the path
## just taken, which is left out this time (-1 for none).
## A choice is {kind, elite, reward}; reward is an Upgrades.Type or -1.
static func offers(stop: int, history: Array[Dictionary], rng: RandomNumberGenerator, last_path: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if is_boss_stop(stop):
		for b: int in BOSSES[sector_of(stop)]:
			out.append({"kind": b, "elite": false, "reward": -1})
		return out
	var last_kind: int = history[-1].kind if not history.is_empty() else -1
	var last_stop := is_boss_stop(stop + 1)
	# Fights: different kinds, never the one just fought, each with a different upgrade type.
	var kinds: Array = []
	for k: int in FIGHTS:
		if k != last_kind and int(INFO[k].min_stop) <= stop:
			kinds.append(k)
	_shuffle(kinds, rng)
	if stop == 0:
		# Every first fight pays the same (Upgrades.roll_starters), so there is nothing to choose yet.
		out.append({"kind": kinds[0], "elite": false, "reward": -1})
		return out
	var rewards: Array = Upgrades.TYPES.filter(func(t: int) -> bool: return t != last_path)
	_shuffle(rewards, rng)
	var fights := 2 if last_stop else 3
	for i in mini(fights, kinds.size()):
		out.append({"kind": kinds[i], "elite": false, "reward": rewards[i]})
	# From the fourth stop on, one of the fights is often an elite version.
	if stop >= 3 and rng.randf() < 0.7:
		out[rng.randi() % out.size()].elite = true
	# A stop without a fight, but never two of those in a row (except before the boss). A trial takes
	# its place until one was flown in this sector, and the fourth stop has one for sure.
	var had_trial := history.any(func(h: Dictionary) -> bool:
		return h.kind == Kind.TRIAL and sector_of(int(h.stop)) == sector_of(stop))
	if last_stop:
		out.append({"kind": Kind.SHOP, "elite": false, "reward": -1})
		out.append({"kind": Kind.REPAIR, "elite": false, "reward": -1})
	elif stop >= 1 and not had_trial and (local_stop(stop) == TRIAL_BY or rng.randf() < 0.5):
		out.append({"kind": Kind.TRIAL, "elite": false, "reward": -1})   # RunState says which
	elif stop >= 1 and not is_service(last_kind):
		out.append({"kind": [Kind.SHOP, Kind.REPAIR][rng.randi() % 2], "elite": false, "reward": -1})
	return out


static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t


static func wave_count(stop: int) -> int:
	if stop == 0:
		return 3
	return 5 if sector_of(stop) == SECTORS - 1 else 4


## The very first wave of a run, whatever the kind of fight: swarmers only.
const OPENING := ["First contact", 0, 0, [["drone", 5, CL, 0.0]], 0, 0]
## How crowded a stop is: swarmers and gunboats of its recipes, times this. The first fights are small,
## later sectors full. Heavier ships are not multiplied.
const CROWD := [
	0.8, 0.72, 0.72, 1.0, 1.0, 1.0,
	1.34, 1.27, 1.24, 1.21, 1.18, 1.0,
	1.18, 1.18, 1.19, 1.2, 1.18, 1.0,
]


## Builds the waves of one fight from its recipes.
static func build_waves(kind: int, stop: int, elite: bool, count: int, rng: RandomNumberGenerator) -> Array[WaveData]:
	var pool: Array = []
	for r: Array in RECIPES[kind]:
		if can_appear(r, stop):
			pool.append(r)
	if pool.is_empty():   # only in a debug run: this fight comes earlier than it ever does, so the first ones it has
		var from: int = RECIPES[kind].map(func(r: Array) -> int: return r[1]).min()
		pool = RECIPES[kind].filter(func(r: Array) -> bool: return int(r[1]) == from)
	var out: Array[WaveData] = []
	var bag: Array = []
	for i in count:
		if bag.is_empty():
			bag = pool.duplicate()
			_shuffle(bag, rng)
		var r: Array = OPENING if stop == 0 and i == 0 else bag.pop_back()
		var wave := WaveData.new()
		wave.title = r[0]
		wave.rocks = maxi(int(r[4]), TEACH_ROCKS) if stop < TEACH_STOPS else int(r[4])
		wave.storms = r[5]
		var first := sector_of(stop) == 0   # elites go easier on a young build
		var light: float = CROWD[clampi(stop, 0, CROWD.size() - 1)] * (1.0 + 0.07 * growth_step(stop) + 0.05 * i) * ((1.15 if first else 1.3) if elite else 1.0)
		var heavy := (1.0 + 0.035 * growth_step(stop)) * ((1.2 if first else 1.4) if elite else 1.0)
		for g: Array in r[3]:
			var group := SpawnGroup.new()
			group.enemy = load(SHIPS[g[0]])
			group.count = maxi(roundi(int(g[1]) * (heavy if g[0] in HEAVY else light)), 1)
			group.formation = g[2]
			group.delay = g[3]
			wave.groups.append(group)
		out.append(wave)
	return out
