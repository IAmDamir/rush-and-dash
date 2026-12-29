class_name Upgrades
extends RefCounted
## The upgrade catalogue. Every upgrade belongs to one of four types:
##  DASH    - changes the dash itself
##  REFLEX  - time and kill triggers: slow motion, chains, gravity
##  ARSENAL - thrusters set up the dash, and the dash sets off the weapons
##  HULL    - staying alive and earning scrap
## The type owned most is the MAIN PATH. Only it pays dash charges back (its drive), so a run
## has one way to earn dashes, not four. The second level of an upgrade adds something new.
## Owning MASTERY_AT upgrades of one type unlocks that type's mastery bonus.
## Immediate effects live in apply(); ongoing ones check player.has_upgrade(id).

enum Type { DASH, REFLEX, ARSENAL, HULL }

const TYPES := [Type.DASH, Type.REFLEX, Type.ARSENAL, Type.HULL]
const TYPE_NAMES := {Type.DASH: "DASH", Type.REFLEX: "REFLEX", Type.ARSENAL: "ARSENAL", Type.HULL: "HULL"}
const TYPE_COLORS := {Type.DASH: Color(0.45, 0.88, 1.0), Type.REFLEX: Color(0.82, 0.6, 1.0),
	Type.ARSENAL: Color(1.0, 0.68, 0.35), Type.HULL: Color(0.5, 1.0, 0.62)}
const TYPE_DESC := {Type.DASH: "changes your dash", Type.REFLEX: "time and kill effects",
	Type.ARSENAL: "thrusters and weapons", Type.HULL: "survival and scrap"}
const MASTERY_AT := 3
const DRIVE_REFUND := 0.25
## Arsenal: a little more than the thrust costs (1/3).
const PASS_REFUND := 0.4
const PASS_SAFE := 0.4     ## seconds nothing can hurt the player after slipping past a ship
## Damage of one hit of each damaging upgrade. The game code and the cards both read this,
## so the numbers shown are always the real ones. {d} in a description is this value.
const DAMAGE := {&"ricochet": 40.0, &"shockwave": 18.0, &"burn_trail": 18.0, &"chain_reaction": 20.0, &"nova": 30.0,
	&"drop_charges": 35.0, &"deflector": 30.0, &"broadside": 20.0, &"wing_formation": 30.0,
	&"momentum_plating": 12.0}
const STACKING_DAMAGE := [&"shockwave", &"chain_reaction", &"nova", &"deflector"]   ## the second level hits this much harder:
const SECOND_LEVEL := 1.4
const ADRENALINE_BONUS := 1.25
const OVERCHARGE_BONUS := 0.2
const DASH_MASTERY := 1.15
## Bullet Time: how slow, how long (real seconds per stack count) and how often.
const BULLET_TIME_SCALE := 0.5
const BULLET_TIME_WAIT := 4.0
## Three Arsenal upgrades: a dash this soon after the thrusters stop hits harder.
const ARSENAL_MASTERY := 1.25
const PRIMED_TIME := 1.0
const LOCK_TIME := 6.0
const DRIVE_DESC := {Type.DASH: "perfect hits give back 1/4 charge", Type.REFLEX: "every kill gives back 1/4 charge",
	Type.ARSENAL: "thrusting past a ship gives back 0.4 charge", Type.HULL: "charges refill 40% faster"}
const MASTERY_DESC := {Type.DASH: "+15% dash damage", Type.REFLEX: "+10% speed, slow time lasts 40% longer",
	Type.ARSENAL: "+25% dash damage for 1 s after thrusting", Type.HULL: "+6 hull repaired after each fight"}

const CATALOGUE := {
	# --- Dash
	&"overcharge": {"name": "Overcharge", "type": Type.DASH, "rarity": "common", "max": 2,
		"stat": "+20% damage",
		"desc": "Perfect dash hits deal 20% more damage.",
		"ii": {"stat": "+20% damage",
			"desc": "Perfect dash hits deal another 20% more damage and ignore a Shield Frigate's cover, which normally halves it."}},
	&"afterburners": {"name": "Afterburners", "type": Type.DASH, "rarity": "common", "max": 2,
		"stat": "+25% range",
		"desc": "Your dash travels 25% further, so you can start from a safer distance.",
		"ii": {"stat": "+15% range",
			"desc": "Your dash travels another 15% further and stays at full strength until 95% of its path."}},
	&"fast_recharge": {"name": "Fast Recharge", "type": Type.DASH, "rarity": "common", "max": 2,
		"stat": "+25% refill",
		"desc": "Dash charges refill 25% faster.",
		"ii": {"stat": "1/2 charge back",
			"desc": "A dash that hits no ship gives back 1/2 of its charge."}},
	&"heavy_prow": {"name": "Heavy Prow", "type": Type.DASH, "rarity": "common", "max": 2,
		"stat": "+30% force",
		"desc": "Ships you dash are thrown 30% harder and take 30% more damage when they crash.",
		"ii": {"stat": "1.5 s stun",
			"desc": "Perfect hits stun every ship bigger than a drone for 1.5 s, anchored ships too."}},
	&"focus_lens": {"name": "Focus Lens", "type": Type.DASH, "rarity": "rare", "max": 2,
		"stat": "70% of the path",
		"desc": "The full-strength part of your dash grows from 50% to 70% of its path and is 0.8 m wider.",
		"ii": {"stat": "100% at the sides",
			"desc": "Ships clipped by the side of your dash take full damage instead of 55%."}},
	&"capacitor": {"name": "Capacitor", "type": Type.DASH, "rarity": "rare", "max": 1,
		"stat": "+1 charge",
		"desc": "You can hold 1 more dash charge."},
	&"ricochet": {"name": "Ricochet", "type": Type.DASH, "rarity": "rare", "max": 2,
		"stat": "{d} damage a crash",
		"desc": "A ship you dash flies into the nearest ship within 12 m and deals at least {d} damage to both. The second ship then flies into a third.",
		"ii": {"stat": "{d} damage a crash",
			"desc": "The throw is passed on 2 times instead of 1, for at least {d} damage a crash."}},
	&"shockwave": {"name": "Shockwave", "type": Type.DASH, "rarity": "rare", "max": 2,
		"stat": "{d} damage",
		"desc": "Every dash ends in a blast that deals {d} damage within 4.5 m and pushes ships away.",
		"ii": {"stat": "{d} damage",
			"desc": "The blast deals {d} damage, reaches 5.5 m and destroys enemy shots."}},
	&"burn_trail": {"name": "Burning Wake", "type": Type.DASH, "rarity": "rare", "max": 1,
		"stat": "{d} damage a second",
		"desc": "Your dash leaves a trail of fire for 2 s. Ships in it take {d} damage a second."},
	# --- Reflex
	&"bullet_time": {"name": "Bullet Time", "type": Type.REFLEX, "rarity": "rare", "max": 2, "after_boss": true,
		"stat": "{t} s of slow time",
		"desc": "A perfect hit on any ship bigger than a drone halves the speed of time for {t} s. You keep your own speed. Works once every 4 s, and your next dash ends it.",
		"ii": {"stat": "+0.4 s a kill",
			"desc": "Every ship destroyed in slowed time makes it last 0.4 s longer."}},
	&"adrenaline": {"name": "Adrenaline", "type": Type.REFLEX, "rarity": "common", "max": 2,
		"stat": "up to +25%",
		"desc": "Each kill gives +5% speed and dash refill for 4 s. Adds up 5 times.",
		"ii": {"stat": "+25% damage",
			"desc": "While you hold all 5 stacks, perfect dash hits deal 25% more damage."}},
	&"chain_reaction": {"name": "Chain Reaction", "type": Type.REFLEX, "rarity": "common", "max": 2,
		"stat": "{d} damage",
		"desc": "Ships destroyed by your dash or by a crash explode for {d} damage within 4 m.",
		"ii": {"stat": "{d} damage",
			"desc": "Ships destroyed by these explosions explode as well, each for {d} damage."}},
	&"near_miss": {"name": "Near Miss", "type": Type.REFLEX, "rarity": "rare", "max": 1,
		"stat": "+1/3 charge",
		"desc": "Dash or thrust with an enemy shot within 4 m: time slows for 0.9 s and you get 1/3 of a charge back. Works once every 3 s."},
	&"singularity": {"name": "Singularity", "type": Type.REFLEX, "rarity": "common", "max": 1,
		"stat": "9 m pull",
		"desc": "Every dash kill opens a gravity well that pulls ships within 9 m together for 1.5 s."},
	&"nova": {"name": "Chain Nova", "type": Type.REFLEX, "rarity": "rare", "max": 2,
		"stat": "{d} damage",
		"desc": "Every 5th kill in a chain sets off a blast around you: {d} damage within 8 m. A chain ends after 2 s without a kill.",
		"ii": {"stat": "{d} damage",
			"desc": "The blast deals {d} damage and repairs 3 hull."}},
	# --- Arsenal
	&"drop_charges": {"name": "Limpet Charge", "type": Type.ARSENAL, "rarity": "common", "max": 2,
		"stat": "{d} damage",
		"desc": "Your dash sticks a bomb on the first ship it hits. It goes off when that ship crashes or after 0.9 s: {d} damage to every other ship within 5.5 m.",
		"ii": {"stat": "{d} damage each",
			"desc": "Every ship your dash hits gets a bomb, up to 4 at a time. {d} damage each."}},
	&"deflector": {"name": "Deflector", "type": Type.ARSENAL, "rarity": "common", "max": 2,
		"stat": "{d} damage a shot",
		"desc": "Enemy shots you dash through fly on ahead of you and hit ships for {d} damage.",
		"ii": {"stat": "{d} damage a shot",
			"desc": "Shots you throw back deal {d} damage, pass through every ship in their way, and you catch them 0.7 m further to the side."}},
	&"broadside": {"name": "Broadside", "type": Type.ARSENAL, "rarity": "common", "max": 2,
		"stat": "6 shots, {d} damage",
		"desc": "A perfect hit fires 3 shots out of each side of your ship, {d} damage each. The angle of your dash is the aim.",
		"ii": {"stat": "8 shots, {d} damage",
			"desc": "A perfect hit also fires 1 shot ahead and 1 back, {d} damage each."}},
	&"wing_formation": {"name": "Wing Formation", "type": Type.ARSENAL, "rarity": "rare", "max": 2,
		"stat": "{d} damage a drone",
		"desc": "2 drones fly beside you and dash when you dash. They hit ships next to your path for {d} damage.",
		"ii": {"stat": "{d} damage a drone",
			"desc": "2 more drones join, 4 in all, {d} damage each."}},
	&"target_lock": {"name": "Target Lock", "type": Type.ARSENAL, "rarity": "rare", "max": 1,
		"stat": "Always perfect",
		"desc": "Thrusting past a ship within 4.6 m marks it for 6 s. Your next dash on it always counts as perfect."},
	# --- Hull
	&"reinforced_hull": {"name": "Reinforced Hull", "type": Type.HULL, "rarity": "common", "max": 2,
		"stat": "+20 hull",
		"desc": "+20 max hull, and repairs 20 hull now.",
		"ii": {"stat": "+20 hull",
			"desc": "+20 max hull, repairs 20 hull now, and repairs 4 more hull after every fight."}},
	&"momentum_plating": {"name": "Momentum Plating", "type": Type.HULL, "rarity": "common", "max": 1,
		"stat": "Armored sides",
		"desc": "Flying fast, your side and rear deal {d} damage to ships you touch instead of hurting you. Flying slowly, touching them hurts 50% less."},
	&"salvager": {"name": "Salvager", "type": Type.HULL, "rarity": "common", "max": 1,
		"stat": "+25% scrap",
		"desc": "You earn 25% more scrap from kills, and every 5th kill repairs 1 hull."},
	&"barrier": {"name": "Barrier", "type": Type.HULL, "rarity": "rare", "max": 2,
		"stat": "1 hit every 16 s",
		"desc": "A shield absorbs one hit completely, then needs 16 s to recharge.",
		"ii": {"stat": "1 hit every 11 s",
			"desc": "The shield recharges in 11 s, and when it absorbs a hit it throws every ship within 8 m back."}},
	&"last_stand": {"name": "Last Stand", "type": Type.HULL, "rarity": "rare", "max": 1,
		"stat": "Once per run",
		"desc": "Once per run, a fatal hit leaves you at 25% hull instead, deals 60 damage within 9 m and slows time for 1.4 s."},
}


const BULLET_TIME := 0.6


## The type that pays charges back: the one owned most. On a tie the old one stays.
static func main_path(owned: Dictionary, current: int) -> int:
	var best := current
	var most := count_of_type(owned, current) if current >= 0 else 0
	for t: int in TYPES:
		var n := count_of_type(owned, t)
		if n > most:
			most = n
			best = t
	return best


## A card text for the level the player would get: "stat" or "desc".
static func text(id: StringName, field: String, owned: Dictionary) -> String:
	var inf: Dictionary = CATALOGUE[id]
	if int(owned.get(id, 0)) >= 1 and inf.has("ii"):
		return str(inf.ii[field])
	return str(inf[field])


static func name_of(id: StringName, level: int) -> String:
	return str(CATALOGUE[id].name) + (" II" if level >= 2 else "")


## The one number a card shows, for the stack the player would get.
static func stat(id: StringName, owned: Dictionary) -> String:
	var after := owned.duplicate()
	after[id] = int(after.get(id, 0)) + 1
	return text(id, "stat", owned).format({"d": roundi(hit_damage(id, after)), "t": "%.1f" % BULLET_TIME})


## Damage of one hit of an upgrade, with stacks.
static func hit_damage(id: StringName, owned: Dictionary) -> float:
	var damage := float(DAMAGE.get(id, 0.0))
	if id in STACKING_DAMAGE and int(owned.get(id, 1)) >= 2:
		damage *= SECOND_LEVEL
	return damage


## Pairs of upgrades that do something new together. The game never points these out: the
## player finds them by playing.
const COMBO_DAMAGE := {&"powder_keg": 50.0}
const COMBOS := {
	&"powder_keg": [&"ricochet", &"chain_reaction"],       # ships destroyed in a crash explode harder
	&"double_boom": [&"shockwave", &"afterburners"],       # the shockwave also goes off where the dash starts
	&"scorched_edge": [&"burn_trail", &"drop_charges"],   # a limpet charge leaves a ring of fire
	&"wolf_pack": [&"wing_formation", &"broadside"],       # a drone that hits fires outward too
	&"return_to_sender": [&"deflector", &"target_lock"],   # deflected shots home in on a marked ship
	&"event_horizon": [&"singularity", &"drop_charges"],   # a ship with a charge drags others along
	&"borrowed_time": [&"bullet_time", &"fast_recharge"],  # charges refill twice as fast in slow motion
	&"reactive_shield": [&"barrier", &"nova"],             # Barrier sets off a Chain Nova when it absorbs a hit
	&"battering_ram": [&"heavy_prow", &"momentum_plating"], # prow bumps deal double damage and launch ships
}


static func has_combo(owned: Dictionary, combo: StringName) -> bool:
	for id: StringName in COMBOS[combo]:
		if int(owned.get(id, 0)) <= 0:
			return false
	return true


## Upgrades marked after_boss can only be found once the run's first boss is down.
static func is_unlocked(id: StringName) -> bool:
	return not CATALOGUE[id].get("after_boss", false) or Game.run == null or Game.run.stops_cleared >= Encounters.STOPS


## Three rare cards for beating a sector boss. One is always an after_boss upgrade,
## until the player owns them.
static func roll_boss_reward(owned: Dictionary, rng: RandomNumberGenerator) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in CATALOGUE:
		if CATALOGUE[id].get("after_boss", false) and is_unlocked(id) and int(owned.get(id, 0)) == 0:
			out.append(id)
	out.append_array(roll(3 - out.size(), owned, 1.0, rng, -1, out))
	return out


static func info(id: StringName) -> Dictionary:
	return CATALOGUE.get(id, {})


static func type_of(id: StringName) -> int:
	return CATALOGUE[id].type


## How many upgrades of a type are owned, counting stacks.
static func count_of_type(owned: Dictionary, type: int) -> int:
	var n := 0
	for id: StringName in owned:
		if CATALOGUE.has(id) and CATALOGUE[id].type == type:
			n += int(owned[id])
	return n


## Up to `count` different upgrades the player can still take. `rare_chance` is the
## chance each pick comes from the rare pool. With a `type`, picks come from that type
## first and only fall back to others when it runs out.
static func roll(count: int, owned: Dictionary, rare_chance: float, rng: RandomNumberGenerator, type: int = -1, exclude: Array[StringName] = []) -> Array[StringName]:
	var commons: Array[StringName] = []
	var rares: Array[StringName] = []
	for id: StringName in CATALOGUE:
		if int(owned.get(id, 0)) >= int(CATALOGUE[id].max) or exclude.has(id) or not is_unlocked(id):
			continue
		if type >= 0 and CATALOGUE[id].type != type:
			continue
		if CATALOGUE[id].rarity == "rare":
			rares.append(id)
		else:
			commons.append(id)
	var out: Array[StringName] = []
	for i in count:
		var pool := rares if (rng.randf() < rare_chance and not rares.is_empty()) or commons.is_empty() else commons
		if pool.is_empty():
			continue
		var pick: StringName = pool[rng.randi() % pool.size()]
		pool.erase(pick)
		out.append(pick)
	if type >= 0 and out.size() < count:
		out.append_array(roll(count - out.size(), owned, rare_chance, rng, -1, out + exclude))
	return out


## The card text, with the real damage filled in.
static func describe(id: StringName, owned: Dictionary) -> String:
	var after := owned.duplicate()
	after[id] = int(after.get(id, 0)) + 1
	return text(id, "desc", owned).format({"d": roundi(hit_damage(id, after)), "t": "%.1f" % BULLET_TIME})


## Everything an owned upgrade does, second level included.
static func describe_owned(id: StringName, owned: Dictionary) -> String:
	var values := {"d": roundi(hit_damage(id, owned)), "t": "%.1f" % BULLET_TIME}
	var out := str(CATALOGUE[id].desc).format(values)
	if int(owned.get(id, 0)) >= 2:
		out += " Level II: " + str(CATALOGUE[id].ii.desc).format(values)
	return out


## Damage of a perfect dash with the given upgrades, before weak points and cover.
static func perfect_dash(owned: Dictionary) -> float:
	var damage := Player.BASE_DASH_DAMAGE * (1.0 + OVERCHARGE_BONUS * int(owned.get(&"overcharge", 0)))
	if count_of_type(owned, Type.DASH) >= MASTERY_AT:
		damage *= DASH_MASTERY
	return damage


## What an upgrade changes about the ship itself: [what, now, then], or [] if it adds an effect.
static func change(id: StringName, player: Player) -> Array[String]:
	var level := int(player.upgrades.get(id, 0)) + 1
	match id:
		&"overcharge":
			var after := player.upgrades.duplicate()
			after[id] = level
			return ["Perfect dash", str(roundi(perfect_dash(player.upgrades))), str(roundi(perfect_dash(after)))]
		&"afterburners":
			var length := player.dash_speed * player.dash_duration
			return ["Dash length", "%.1f" % length, "%.1f m" % (length * (1.25 if level == 1 else 1.15))]
		&"fast_recharge":
			if level == 1:
				return ["Refill", "%.1f" % player.dash_recharge_time, "%.1f s" % (player.dash_recharge_time * 0.8)]
		&"capacitor":
			return ["Charges", str(player.max_dash_charges), str(player.max_dash_charges + 1)]
		&"reinforced_hull":
			return ["Max hull", str(roundi(player.max_health)), str(roundi(player.max_health + 20.0))]
	return []


## One offer of each type, for the shop.
static func roll_each_type(owned: Dictionary, rare_chance: float, rng: RandomNumberGenerator) -> Array[StringName]:
	var out: Array[StringName] = []
	for t: int in TYPES:
		out.append_array(roll(1, owned, rare_chance, rng, t, out))
	return out


## Applies the immediate part of an upgrade. Ongoing effects check player.upgrades.
static func apply(player: Player, id: StringName) -> void:
	var level := int(player.upgrades.get(id, 0)) + 1
	player.upgrades[id] = level
	match id:
		&"focus_lens":
			if level == 1:
				player.dash_ramp_end = maxf(player.dash_ramp_end - 0.08, 0.04)
				player.dash_fade_start = minf(player.dash_fade_start + 0.12, 0.95)
				player.dash_core_half += 0.4
			else:
				player.dash_side_strength = 1.0
		&"afterburners":
			player.dash_duration *= 1.25 if level == 1 else 1.15
			if level == 2:
				player.dash_fade_start = 0.95
		&"capacitor":
			player.max_dash_charges += 1
			player.dash_energy += 1.0
		&"fast_recharge":
			if level == 1:
				player.dash_recharge_time *= 0.8
		&"heavy_prow":
			if level == 1:
				player.dash_knockback *= 1.3
				Game.launch_damage_multiplier += 0.3
		&"reinforced_hull":
			player.max_health += 20.0
			player.heal(20.0)
		&"wing_formation":
			player.add_wingmen()
	var type := type_of(id)
	var path := main_path(player.upgrades, player.main_type)
	if path != player.main_type:
		player.main_type = path
		player.type_started.emit(path)
	player.refresh_signals()
	if count_of_type(player.upgrades, type) == MASTERY_AT:
		player.type_mastered.emit(type)
	player.upgrades_changed.emit()
