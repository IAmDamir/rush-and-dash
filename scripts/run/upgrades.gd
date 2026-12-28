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
const DRIVE_DESC := {Type.DASH: "perfect hits refund 1/4 charge", Type.REFLEX: "every kill refunds 1/4 charge",
	Type.ARSENAL: "thrusting close past a ship refunds the thrust", Type.HULL: "charges refill 40% faster"}
const MASTERY_DESC := {Type.DASH: "+15% dash damage", Type.REFLEX: "+10% speed, longer slow motion",
	Type.ARSENAL: "+25% dash damage within 1 s of thrusting", Type.HULL: "repair 6 more hull after each fight"}

const CATALOGUE := {
	# --- Dash
	&"overcharge": {"name": "Overcharge", "type": Type.DASH, "rarity": "common", "max": 2,
		"short": "Perfect dashes hit harder.", "stat": "+20% damage",
		"desc": "Perfect dash hits deal +20% damage.",
		"ii": {"short": "Perfect hits ignore a frigate's cover.", "stat": "+20% damage",
			"desc": "Perfect dash hits deal another +20%, and Shield Frigates no longer halve them."}},
	&"afterburners": {"name": "Afterburners", "type": Type.DASH, "rarity": "common", "max": 2,
		"short": "Dash further.", "stat": "+25% range",
		"desc": "Dashes travel 25% further.",
		"ii": {"short": "Full strength right to the end.", "stat": "+15% range",
			"desc": "Dashes travel 15% further, and their full-strength zone reaches almost to the end of the path."}},
	&"fast_recharge": {"name": "Fast Recharge", "type": Type.DASH, "rarity": "common", "max": 2,
		"short": "Dash charges refill faster.", "stat": "+25% refill",
		"desc": "Dash charges refill 25% faster.",
		"ii": {"short": "A dash that hits nothing costs half.", "stat": "1/2 charge back",
			"desc": "A dash that hits no ship gives half its charge back."}},
	&"heavy_prow": {"name": "Heavy Prow", "type": Type.DASH, "rarity": "common", "max": 2,
		"short": "Launch ships harder.", "stat": "+30% force",
		"desc": "+30% dash knockback. Ships you launch deal +30% crash damage.",
		"ii": {"short": "Perfect hits stagger bigger ships.", "stat": "1.5 s",
			"desc": "Any ship bigger than a drone is stunned for 1.5 s by a perfect hit, anchored ones too."}},
	&"focus_lens": {"name": "Focus Lens", "type": Type.DASH, "rarity": "rare", "max": 2,
		"short": "Perfect dashes are easier to land.", "stat": "Wider sweet spot",
		"desc": "The dash's full-strength zone is longer and wider.",
		"ii": {"short": "The sides of your dash hit at full strength.", "stat": "Full width",
			"desc": "Ships clipped by the side of your dash take full damage."}},
	&"capacitor": {"name": "Capacitor", "type": Type.DASH, "rarity": "rare", "max": 1,
		"short": "Hold one more dash.", "stat": "+1 charge",
		"desc": "+1 dash charge."},
	&"ricochet": {"name": "Ricochet", "type": Type.DASH, "rarity": "rare", "max": 2,
		"short": "Ships you dash crash into the next one.", "stat": "{d} damage each",
		"desc": "A ship you dash crashes into the nearest ship within 12 m for at least {d} damage to both. That ship then hits one more.",
		"ii": {"short": "Thrown ships hit two more.", "stat": "{d} damage each",
			"desc": "A ship you dash crashes into the nearest ship, and the throw is passed on twice instead of once."}},
	&"shockwave": {"name": "Shockwave", "type": Type.DASH, "rarity": "rare", "max": 2,
		"short": "Each dash ends in a blast.", "stat": "{d} damage",
		"desc": "When a dash ends, a blast hits nearby ships for {d} damage and throws them back.",
		"ii": {"short": "The blast destroys enemy shots too.", "stat": "{d} damage",
			"desc": "The blast at the end of a dash is bigger, hits for {d} damage and wipes out enemy shots."}},
	&"burn_trail": {"name": "Burning Wake", "type": Type.DASH, "rarity": "rare", "max": 1,
		"short": "Dashes leave a trail of fire.", "stat": "{d} damage a second",
		"desc": "Dashes leave a fire trail for 2 s that burns ships for {d} damage per second."},
	# --- Reflex
	&"bullet_time": {"name": "Bullet Time", "type": Type.REFLEX, "rarity": "rare", "max": 2, "after_boss": true,
		"short": "Perfect hits on bigger ships slow time.", "stat": "{t} s, every 4 s",
		"desc": "A perfect hit on anything bigger than a drone slows time for 0.6 s while you keep your speed, once every 4 s. Your next dash ends it.",
		"ii": {"short": "Kills in slow motion make it last.", "stat": "+0.4 s a kill",
			"desc": "Every ship destroyed while time is slowed adds 0.4 s."}},
	&"adrenaline": {"name": "Adrenaline", "type": Type.REFLEX, "rarity": "common", "max": 2,
		"short": "Kills speed you up.", "stat": "+5% each, up to 5",
		"desc": "Each kill: +5% speed and dash recharge for 4 s, stacking 5 times.",
		"ii": {"short": "At 5 kills, perfect hits hurt more.", "stat": "+25% damage",
			"desc": "With all 5 speed stacks, perfect dash hits deal +25% damage."}},
	&"chain_reaction": {"name": "Chain Reaction", "type": Type.REFLEX, "rarity": "common", "max": 2,
		"short": "Ships you destroy explode.", "stat": "{d} damage",
		"desc": "Ships destroyed by your dash or by a crash explode for {d} damage around them.",
		"ii": {"short": "Explosions set off more explosions.", "stat": "{d} damage",
			"desc": "Ships destroyed by an explosion now explode as well, for {d} damage."}},
	&"near_miss": {"name": "Near Miss", "type": Type.REFLEX, "rarity": "rare", "max": 1,
		"short": "Dash past a shot to slow time.", "stat": "+1/3 charge",
		"desc": "Dash or thrust past a shot at close range: time slows and you get 1/3 charge back."},
	&"singularity": {"name": "Singularity", "type": Type.REFLEX, "rarity": "common", "max": 1,
		"short": "Dash kills pull ships together.", "stat": "Gravity well",
		"desc": "A dash kill leaves a gravity well that drags ships together, ready for your next dash."},
	&"nova": {"name": "Chain Nova", "type": Type.REFLEX, "rarity": "rare", "max": 2,
		"short": "Every 5th kill in a chain sets off a blast.", "stat": "{d} damage",
		"desc": "Every 5th kill in a chain sets off a huge blast around you for {d} damage.",
		"ii": {"short": "The blast also repairs you.", "stat": "3 hull",
			"desc": "Every Chain Nova repairs 3 hull and hits for {d} damage."}},
	# --- Arsenal
	&"drop_charges": {"name": "Limpet Charge", "type": Type.ARSENAL, "rarity": "common", "max": 2,
		"short": "The first ship you dash carries a bomb away.", "stat": "{d} damage",
		"desc": "Your dash sticks a charge on the first ship it hits. It goes off when that ship crashes, or after 0.9 s, for {d} damage to every ship around it.",
		"ii": {"short": "Every ship you dash carries one.", "stat": "{d} damage",
			"desc": "Every ship your dash hits gets a charge, up to four at a time."}},
	&"deflector": {"name": "Deflector", "type": Type.ARSENAL, "rarity": "common", "max": 2,
		"short": "Dashing through shots throws them back.", "stat": "{d} damage each",
		"desc": "Enemy shots you dash through fly ahead of you and hit ships for {d} damage.",
		"ii": {"short": "Shots you throw back pass through ships.", "stat": "{d} damage each",
			"desc": "Thrown-back shots fly on through every ship in their way, and you catch shots further to the side."}},
	&"broadside": {"name": "Broadside", "type": Type.ARSENAL, "rarity": "common", "max": 2,
		"short": "Perfect hits fire shots from both sides.", "stat": "{d} damage each",
		"desc": "A perfect dash hit fires three shots straight out of each side of your ship, {d} damage each. The angle of your dash is the aim.",
		"ii": {"short": "Also fires ahead and behind.", "stat": "{d} damage each",
			"desc": "A perfect hit also fires one shot straight ahead and one straight back."}},
	&"wing_formation": {"name": "Wing Formation", "type": Type.ARSENAL, "rarity": "rare", "max": 2,
		"short": "Two drones dash beside you.", "stat": "{d} damage",
		"desc": "Two drones fly at your sides. When you dash they dash too, hitting ships beside your path for {d} damage.",
		"ii": {"short": "Two more drones join.", "stat": "{d} damage",
			"desc": "Four drones fly in formation and dash with you."}},
	&"target_lock": {"name": "Target Lock", "type": Type.ARSENAL, "rarity": "rare", "max": 1,
		"short": "Thrust past a ship to mark it.", "stat": "Next dash is perfect",
		"desc": "Thrusting close past a ship marks it for 6 s. Your next dash on it counts as perfect wherever it lands. Each mark works once."},
	# --- Hull
	&"reinforced_hull": {"name": "Reinforced Hull", "type": Type.HULL, "rarity": "common", "max": 2,
		"short": "A bigger hull, and repair 20.", "stat": "+20 hull",
		"desc": "+20 max hull, and repair 20.",
		"ii": {"short": "Repairs after every fight.", "stat": "+20 hull",
			"desc": "+20 max hull, repair 20 now, and repair 4 more after every fight."}},
	&"momentum_plating": {"name": "Momentum Plating", "type": Type.HULL, "rarity": "common", "max": 1,
		"short": "Side hits hurt half as much.", "stat": "-50% damage",
		"desc": "Side contacts hurt you half as much. At speed they deal {d} damage to the enemy instead."},
	&"salvager": {"name": "Salvager", "type": Type.HULL, "rarity": "common", "max": 1,
		"short": "More scrap. Kills repair a little.", "stat": "+25% scrap",
		"desc": "Every 5th kill repairs 1 hull. +25% scrap."},
	&"barrier": {"name": "Barrier", "type": Type.HULL, "rarity": "rare", "max": 2,
		"short": "Absorbs one hit, then recharges.", "stat": "Every 16 s",
		"desc": "A shield absorbs one hit completely, then recharges in 16 s.",
		"ii": {"short": "When it breaks, it throws ships back.", "stat": "Every 11 s",
			"desc": "The shield recharges in 11 s, and absorbing a hit throws every ship near you away."}},
	&"last_stand": {"name": "Last Stand", "type": Type.HULL, "rarity": "rare", "max": 1,
		"short": "Survive a fatal hit.", "stat": "Once per run",
		"desc": "Once per run, a fatal hit leaves you at 25% hull with a huge blast and slowed time."},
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


## A card text for the level the player would get: "short", "stat" or "desc".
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
	return text(id, "desc", owned).format({"d": roundi(hit_damage(id, after))})


## Damage of a perfect dash with the given upgrades, before weak points and cover.
static func perfect_dash(owned: Dictionary) -> float:
	var damage := Player.BASE_DASH_DAMAGE * (1.0 + OVERCHARGE_BONUS * int(owned.get(&"overcharge", 0)))
	if count_of_type(owned, Type.DASH) >= MASTERY_AT:
		damage *= DASH_MASTERY
	return damage


## What taking an upgrade means in hits, against ships at the given threat level.
static func numbers(id: StringName, owned: Dictionary, threat: int) -> Array[String]:
	var after := owned.duplicate()
	after[id] = int(after.get(id, 0)) + 1
	var out: Array[String] = []
	var dash_now := roundi(perfect_dash(owned))
	var dash_after := roundi(perfect_dash(after))
	var damage := hit_damage(id, after)
	if dash_after != dash_now and damage <= 0.0:
		out.append("Perfect dash %d, now %d" % [dash_after, dash_now])
		var hits: Array[String] = []
		for ship: String in ["gunboat", "tether", "frigate"]:
			var hull := Encounters.ship_hull(ship, threat)
			var a := ceili(hull / dash_after)
			var b := ceili(hull / dash_now)
			hits.append("%s %d%s" % [Encounters.ship_name(ship), a, "" if a == b else " (now %d)" % b])
		out.append("Dashes to kill: " + ", ".join(hits))
	if damage <= 0.0:
		return out
	var list: Array[String] = []
	for ship: String in ["drone", "gunboat", "frigate"]:
		list.append("%s %d" % [Encounters.ship_name(ship), ceili(Encounters.ship_hull(ship, threat) / damage)])
	out.append("%s to kill: %s" % ["Seconds" if id == &"burn_trail" else "Hits", ", ".join(list)])
	var finishes: Array[String] = []
	for ship: String in ["gunboat", "tether", "mines", "frigate"]:
		var left := Encounters.ship_hull(ship, threat) - dash_after
		if left > 0.0 and left <= damage:
			finishes.append(Encounters.ship_name(ship))
	if not finishes.is_empty():
		out.append("Finishes after a perfect dash: " + ", ".join(finishes))
	return out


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
