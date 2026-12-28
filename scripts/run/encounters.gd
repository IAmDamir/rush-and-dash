class_name Encounters
extends RefCounted
## The kinds of stops a run is made of. Before each stop the player dashes through one of a
## few orbs; each fight orb has a kind (what they will face) and an upgrade type (what they
## will win). This file holds the kinds, the rules for what is offered, and the wave
## recipes of each kind.

enum Kind { SWARM, ROCKS, MINES, HUNTERS, ARMOR, STORM, SHOP, REPAIR, EVENT, BOSS, MIRROR }

const FIGHTS := [Kind.SWARM, Kind.ROCKS, Kind.MINES, Kind.HUNTERS, Kind.ARMOR, Kind.STORM]
const STOPS := 8   ## stops in a sector; the last one is the boss

const INFO := {
	Kind.SWARM: {"name": "SWARM", "color": Color(1.0, 0.55, 0.4), "min_stop": 0,
		"desc": "Lots of small ships at once. Great for long kill chains.", "combo": "Shield frigates may cover the swarm: half damage near them", "combo_from": 3},
	Kind.ROCKS: {"name": "ROCK FIELD", "color": Color(0.8, 0.74, 0.7), "min_stop": 0,
		"desc": "Drifting rocks everywhere. They stop your dash, and smash ships you fling into them.", "combo": "Cruisers may lead the drones: they dive with every volley", "combo_from": 3},
	Kind.MINES: {"name": "MINEFIELD", "color": Color(1.0, 0.4, 0.3), "min_stop": 0,
		"desc": "Mine layers fill the arena. Knock ships into the mines.", "combo": "Tether ships may drag you over the mines", "combo_from": 3},
	Kind.HUNTERS: {"name": "HUNTERS", "color": Color(0.6, 1.0, 0.45), "min_stop": 1,
		"desc": "Tether ships harpoon you and drag you down while the rest close in.", "combo": "While you are hooked, every ship attacks 60% faster"},
	Kind.ARMOR: {"name": "ARMORED CONVOY", "color": Color(0.6, 0.78, 1.0), "min_stop": 1,
		"desc": "Few but tough ships. Flank the shields and strike the engines.", "combo": "Frigates halve damage to ships near them. Cruisers send drones in with every volley."},
	Kind.STORM: {"name": "STORM", "color": Color(0.72, 0.68, 1.0), "min_stop": 1,
		"desc": "Wind and lightning across the arena. Lightning hurts everyone.", "combo": "Tether ships may hold you under the lightning", "combo_from": 3},
	Kind.SHOP: {"name": "SALVAGE TRADER", "color": Color(1.0, 0.85, 0.35), "min_stop": 1,
		"desc": "Spend scrap on upgrades, one of each type. No fight."},
	Kind.REPAIR: {"name": "REPAIR DOCK", "color": Color(0.5, 1.0, 0.6), "min_stop": 1,
		"desc": "Repair 30% of your hull, or refit for more max hull. No fight."},
	Kind.EVENT: {"name": "UNKNOWN SIGNAL", "color": Color(0.8, 0.6, 1.0), "min_stop": 1,
		"desc": "Something is out there. Could be a deal, could be trouble."},
	Kind.BOSS: {"name": "DREADNOUGHT", "color": Color(1.0, 0.3, 0.25), "min_stop": 7,
		"desc": "Dash through its hull to cut its guns and engines. Then bait its charge into the arena edge and strike the open core."},
	Kind.MIRROR: {"name": "THE MIRROR", "color": Color(1.0, 0.4, 0.8), "min_stop": 7,
		"desc": "Your own ship, turned against you. It dashes by your rules: bait out its charges, then strike while it is winded. It copies your best upgrades."},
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
const REAR_WEAK := ["frigate", "cruiser"]   ## double damage from behind
## Threat level by stop. Every ship gets tougher, hits harder and attacks more often.
const THREAT := [
	{"name": "I", "hull": 1.0, "damage": 0.65, "rate": 0.85},
	{"name": "II", "hull": 1.15, "damage": 0.8, "rate": 1.0},
	{"name": "III", "hull": 1.3, "damage": 1.0, "rate": 1.15},
]
const THREAT_BY_STOP := [0, 0, 0, 1, 1, 2, 2, 1]   ## the boss stop: its own numbers, drones at II
## From this stop on (0-based), the next wave arrives while the last ships still fly.
const OVERLAP_FROM := 4
const OVERLAP_SHIPS := 2
const HEAVY := ["mines", "tether", "frigate", "cruiser"]

## Wave recipes: title, stops it can appear at (from, to), groups of
## [ship, count, formation, delay], rocks, storms. Counts grow along the route.
const RECIPES := {
	Kind.SWARM: [
		["First wing", 0, 3, [["drone", 6, CL, 0.0], ["gunboat", 2, SC, 1.5]], 0, 0],
		["Pincer", 0, 9, [["drone", 4, CL, 0.0], ["drone", 4, CL, 0.6], ["gunboat", 2, ED, 3.0]], 0, 0],
		["Gun line", 0, 9, [["gunboat", 4, ED, 0.0], ["drone", 4, CL, 3.0]], 0, 0],
		["Flood", 2, 9, [["drone", 7, CL, 0.0], ["drone", 6, CL, 3.0], ["gunboat", 2, SC, 5.0]], 0, 0],
		["Hive", 3, 9, [["drone", 6, ED, 0.0], ["drone", 6, CL, 2.0], ["gunboat", 3, ED, 4.0]], 0, 0],
		["Covered swarm", 3, 9, [["frigate", 1, SC, 0.0], ["drone", 7, CL, 0.5], ["gunboat", 2, SC, 2.0]], 0, 0],
		["Queen ship", 4, 9, [["cruiser", 1, SC, 0.0], ["drone", 6, CL, 0.5], ["drone", 5, ED, 5.0]], 0, 0],
	],
	Kind.ROCKS: [
		["Debris field", 0, 3, [["gunboat", 4, SC, 0.0]], 5, 0],
		["Hide and seek", 0, 9, [["gunboat", 3, SC, 0.0], ["drone", 5, CL, 2.5]], 7, 0],
		["Pinball", 0, 9, [["drone", 6, CL, 0.0], ["gunboat", 3, ED, 2.0]], 8, 0],
		["Quarry", 2, 9, [["gunboat", 4, ED, 0.0], ["frigate", 1, SC, 2.0]], 6, 0],
		["Grinder", 4, 9, [["cruiser", 1, SC, 0.0], ["drone", 7, CL, 2.0]], 7, 0],
	],
	Kind.MINES: [
		["Seeding", 0, 3, [["mines", 1, ED, 0.0], ["gunboat", 3, SC, 2.0]], 0, 0],
		["Trigger happy", 0, 9, [["mines", 1, ED, 0.0], ["drone", 6, CL, 3.0]], 2, 0],
		["Crossfire", 0, 9, [["mines", 2, ED, 0.0], ["gunboat", 2, ED, 2.5]], 0, 0],
		["Bowling alley", 2, 9, [["mines", 2, ED, 0.0], ["drone", 6, CL, 2.0], ["gunboat", 2, SC, 4.0]], 4, 0],
		["Dragged in", 3, 9, [["mines", 2, ED, 0.0], ["tether", 2, ED, 2.5], ["gunboat", 1, SC, 3.0]], 0, 0],
		["Dead zone", 4, 9, [["mines", 3, ED, 0.0], ["frigate", 1, SC, 2.0], ["drone", 5, CL, 4.0]], 0, 0],
	],
	Kind.HUNTERS: [
		["Hooked", 0, 9, [["tether", 1, ED, 0.0], ["gunboat", 2, SC, 1.0], ["drone", 4, CL, 3.0]], 0, 0],
		["Hunting pack", 0, 9, [["tether", 2, ED, 0.0], ["drone", 5, CL, 2.5]], 0, 0],
		["Rocks and hooks", 0, 9, [["tether", 2, ED, 0.0], ["gunboat", 3, SC, 1.0]], 4, 0],
		["Drag net", 3, 9, [["tether", 3, ED, 0.0], ["gunboat", 2, ED, 2.0], ["drone", 5, CL, 4.0]], 0, 0],
		["Firing squad", 3, 9, [["tether", 2, ED, 0.0], ["gunboat", 4, ED, 1.5]], 0, 0],
		["Bodyguard", 4, 9, [["frigate", 1, SC, 0.0], ["tether", 2, CL, 0.8], ["gunboat", 2, SC, 2.0]], 0, 0],
		["Anchor", 4, 9, [["tether", 2, ED, 0.0], ["cruiser", 1, SC, 1.0], ["drone", 4, CL, 4.0]], 0, 0],
	],
	Kind.ARMOR: [
		["Shields up", 0, 3, [["frigate", 1, SC, 0.0], ["gunboat", 2, SC, 0.5]], 0, 0],
		["Escort", 0, 9, [["frigate", 1, SC, 0.0], ["drone", 6, CL, 1.0]], 0, 0],
		["Shield wall", 1, 9, [["frigate", 2, CL, 0.0], ["gunboat", 2, ED, 2.0]], 0, 0],
		["Heavy metal", 2, 9, [["cruiser", 1, SC, 0.0], ["drone", 6, CL, 2.0]], 2, 0],
		["Command group", 3, 9, [["cruiser", 1, SC, 0.0], ["frigate", 1, SC, 1.0], ["drone", 7, CL, 2.0]], 0, 0],
		["Battle line", 4, 9, [["cruiser", 1, SC, 0.0], ["frigate", 2, ED, 1.5], ["gunboat", 2, SC, 4.0]], 0, 0],
	],
	Kind.STORM: [
		["Storm front", 0, 9, [["gunboat", 4, SC, 0.0], ["drone", 4, CL, 3.0]], 0, 1],
		["Eye wall", 0, 9, [["drone", 7, CL, 0.0], ["gunboat", 2, ED, 2.0]], 0, 1],
		["Thunderhead", 2, 9, [["gunboat", 3, SC, 0.0], ["tether", 1, ED, 1.0], ["drone", 4, CL, 3.0]], 0, 2],
		["Tempest", 3, 9, [["frigate", 1, SC, 0.0], ["mines", 1, ED, 1.0], ["drone", 6, CL, 3.0]], 0, 2],
	],
}


static func threat_level(stop: int) -> int:
	return THREAT_BY_STOP[clampi(stop, 0, THREAT_BY_STOP.size() - 1)]


static func ship_data(ship: String) -> EnemyData:
	return load(SHIPS[ship]) as EnemyData


static func ship_name(ship: String) -> String:
	return ship_data(ship).display_name


static func ship_hull(ship: String, threat: int) -> float:
	return roundf(ship_data(ship).max_health * float(THREAT[threat].hull))


## The ship types a fight can bring at a stop, most common first.
static func ships_of(kind: int, stop: int) -> Array[String]:
	var counts := {}
	for r: Array in RECIPES.get(kind, []):
		if stop >= int(r[1]) and stop <= int(r[2]):
			for g: Array in r[3]:
				counts[g[0]] = int(counts.get(g[0], 0)) + 1
	var out: Array[String] = []
	out.assign(counts.keys())
	out.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b])
	return out


static func is_fight(kind: int) -> bool:
	return kind in FIGHTS


static func is_boss(kind: int) -> bool:
	return kind in [Kind.BOSS, Kind.MIRROR]


static func is_service(kind: int) -> bool:
	return kind in [Kind.SHOP, Kind.REPAIR, Kind.EVENT]


## The choices for a stop (0-based). `history` holds the stops already visited.
## A choice is {kind, elite, reward}; reward is an Upgrades.Type or -1.
static func offers(stop: int, history: Array[Dictionary], rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if stop >= STOPS - 1:
		out.append({"kind": Kind.BOSS, "elite": false, "reward": -1})
		out.append({"kind": Kind.MIRROR, "elite": false, "reward": -1})
		return out
	var last_kind: int = history[-1].kind if not history.is_empty() else -1
	var last_stop := stop == STOPS - 2
	# Fights: different kinds, never the one just fought, each with a different upgrade type.
	var kinds: Array = []
	for k: int in FIGHTS:
		if k != last_kind and int(INFO[k].min_stop) <= stop:
			kinds.append(k)
	_shuffle(kinds, rng)
	var rewards: Array = Upgrades.TYPES.duplicate()
	_shuffle(rewards, rng)
	var fights := 2 if last_stop else 3
	for i in mini(fights, kinds.size()):
		out.append({"kind": kinds[i], "elite": false, "reward": rewards[i]})
	# From the fourth stop on, one of the fights is often an elite version.
	if stop >= 3 and rng.randf() < 0.7:
		out[rng.randi() % out.size()].elite = true
	# A stop without a fight, but never two of those in a row (except before the boss).
	if last_stop:
		out.append({"kind": Kind.SHOP, "elite": false, "reward": -1})
		out.append({"kind": Kind.REPAIR, "elite": false, "reward": -1})
	elif stop >= 1 and (last_kind < 0 or is_fight(last_kind)):
		var service: int = [Kind.SHOP, Kind.REPAIR, Kind.EVENT][rng.randi() % 3]
		out.append({"kind": service, "elite": false, "reward": -1})
	return out


static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t


static func wave_count(stop: int, elite: bool) -> int:
	return 3 if stop <= 2 and not elite else 4


## Builds the waves of one fight from its recipes.
static func build_waves(kind: int, stop: int, elite: bool, count: int, rng: RandomNumberGenerator) -> Array[WaveData]:
	var pool: Array = []
	for r: Array in RECIPES[kind]:
		if stop >= int(r[1]) and stop <= int(r[2]):
			pool.append(r)
	var out: Array[WaveData] = []
	var bag: Array = []
	for i in count:
		if bag.is_empty():
			bag = pool.duplicate()
			_shuffle(bag, rng)
		var r: Array = bag.pop_back()
		var wave := WaveData.new()
		wave.title = r[0]
		wave.rocks = r[4]
		wave.storms = r[5]
		var light := (1.0 + 0.07 * stop + 0.05 * i) * (1.3 if elite else 1.0)
		var heavy := (1.0 + 0.05 * stop) * (1.4 if elite else 1.0)
		for g: Array in r[3]:
			var group := SpawnGroup.new()
			group.enemy = load(SHIPS[g[0]])
			group.count = roundi(int(g[1]) * (heavy if g[0] in HEAVY else light))
			group.formation = g[2]
			group.delay = g[3]
			wave.groups.append(group)
		out.append(wave)
	return out
