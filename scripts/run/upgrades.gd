class_name Upgrades
extends RefCounted
## The upgrade catalogue. Every upgrade belongs to one of four types:
##  DASH    - changes the dash itself
##  REFLEX  - time and kill triggers: slow motion, chains, gravity
##  ARSENAL - things that fight on their own or with the thrusters
##  HULL    - staying alive and earning scrap
## The first upgrade of a type opens that type's own supply of dash charges (its drive).
## Owning MASTERY_AT upgrades of one type unlocks that type's mastery bonus.
## Immediate effects live in apply(); ongoing ones check player.has_upgrade(id).

enum Type { DASH, REFLEX, ARSENAL, HULL }

const TYPES := [Type.DASH, Type.REFLEX, Type.ARSENAL, Type.HULL]
const TYPE_NAMES := {Type.DASH: "DASH", Type.REFLEX: "REFLEX", Type.ARSENAL: "ARSENAL", Type.HULL: "HULL"}
const TYPE_COLORS := {Type.DASH: Color(0.45, 0.88, 1.0), Type.REFLEX: Color(0.82, 0.6, 1.0),
	Type.ARSENAL: Color(1.0, 0.68, 0.35), Type.HULL: Color(0.5, 1.0, 0.62)}
const TYPE_DESC := {Type.DASH: "changes your dash", Type.REFLEX: "time and kill effects",
	Type.ARSENAL: "extra weapons", Type.HULL: "survival and scrap"}
const MASTERY_AT := 3
const DRIVE_REFUND := 0.25
## Damage of one hit of each damaging upgrade. The game code and the cards both read this,
## so the numbers shown are always the real ones. {d} in a description is this value.
const DAMAGE := {&"ricochet": 40.0, &"shockwave": 18.0, &"burn_trail": 18.0, &"chain_reaction": 20.0, &"nova": 30.0,
	&"drop_charges": 35.0, &"wingmen": 12.0, &"seekers": 20.0,
	&"thruster_blades": 24.0, &"momentum_plating": 12.0}
const STACKING_DAMAGE := [&"shockwave", &"chain_reaction", &"nova", &"drop_charges"]   ## each stack adds the damage again
const OVERCHARGE_BONUS := 0.2
const ECHO_SHARE := 0.4
const DASH_MASTERY := 1.15
## Bullet Time: how slow, how long (real seconds per stack count) and how often.
const BULLET_TIME_SCALE := 0.5
const BULLET_TIME_WAIT := 4.0
const ARSENAL_MASTERY := 1.3
const DRIVE_DESC := {Type.DASH: "perfect hits refund 1/4 charge", Type.REFLEX: "every kill refunds 1/4 charge",
	Type.ARSENAL: "charges refill 40% faster", Type.HULL: "+1 charge, refill 15% faster"}
const MASTERY_DESC := {Type.DASH: "+15% dash damage", Type.REFLEX: "+10% speed, longer slow motion",
	Type.ARSENAL: "+30% arsenal damage", Type.HULL: "repair 6 more hull after each fight"}

const CATALOGUE := {
	# --- Dash
	&"overcharge": {"name": "Overcharge", "type": Type.DASH, "rarity": "common", "max": 3,
		"short": "Perfect dashes hit harder.", "stat": "+20% damage",
		"desc": "Perfect dash hits deal +20% damage."},
	&"afterburners": {"name": "Afterburners", "type": Type.DASH, "rarity": "common", "max": 2,
		"short": "Dash further.", "stat": "+25% range",
		"desc": "Dashes travel 25% further."},
	&"fast_recharge": {"name": "Fast Recharge", "type": Type.DASH, "rarity": "common", "max": 2,
		"short": "Dash charges refill faster.", "stat": "+25% refill",
		"desc": "Dash charges refill 25% faster."},
	&"heavy_prow": {"name": "Heavy Prow", "type": Type.DASH, "rarity": "common", "max": 2,
		"short": "Launch ships harder.", "stat": "+30% force",
		"desc": "+30% dash knockback. Ships you launch deal +30% crash damage."},
	&"focus_lens": {"name": "Focus Lens", "type": Type.DASH, "rarity": "rare", "max": 2,
		"short": "Perfect dashes are easier to land.", "stat": "Wider sweet spot",
		"desc": "The dash's full-strength zone is longer and wider."},
	&"capacitor": {"name": "Capacitor", "type": Type.DASH, "rarity": "rare", "max": 1,
		"short": "Hold one more dash.", "stat": "+1 charge",
		"desc": "+1 dash charge."},
	&"ricochet": {"name": "Ricochet", "type": Type.DASH, "rarity": "rare", "max": 2,
		"short": "Ships you dash crash into the next one.", "stat": "{d} damage each",
		"desc": "A ship you dash crashes into the nearest ship within 12 m for at least {d} damage to both. That ship then hits one more. Each stack adds a crash."},
	&"shockwave": {"name": "Shockwave", "type": Type.DASH, "rarity": "rare", "max": 2,
		"short": "Each dash ends in a blast.", "stat": "{d} damage",
		"desc": "When a dash ends, a blast hits nearby ships for {d} damage and throws them back."},
	&"burn_trail": {"name": "Burning Wake", "type": Type.DASH, "rarity": "rare", "max": 1,
		"short": "Dashes leave a trail of fire.", "stat": "{d} damage a second",
		"desc": "Dashes leave a fire trail for 2 s that burns ships for {d} damage per second."},
	&"echo": {"name": "Phase Echo", "type": Type.DASH, "rarity": "rare", "max": 1,
		"short": "A ghost ship repeats your dash.", "stat": "40% damage",
		"desc": "Half a second after a dash, a ghost of your ship repeats it for 40% damage."},
	# --- Reflex
	&"bullet_time": {"name": "Bullet Time", "type": Type.REFLEX, "rarity": "rare", "max": 2, "after_boss": true,
		"short": "Perfect hits on bigger ships slow time.", "stat": "{t} s, every 4 s",
		"desc": "A perfect hit on anything bigger than a drone slows time for 0.6 s while you keep your speed, once every 4 s. Your next dash ends it. A second stack: 0.9 s."},
	&"adrenaline": {"name": "Adrenaline", "type": Type.REFLEX, "rarity": "common", "max": 2,
		"short": "Kills speed you up.", "stat": "+5% each, up to 5",
		"desc": "Each kill: +5% speed and dash recharge for 4 s, stacking 5 times."},
	&"chain_reaction": {"name": "Chain Reaction", "type": Type.REFLEX, "rarity": "common", "max": 2,
		"short": "Ships you destroy explode.", "stat": "{d} damage",
		"desc": "Ships destroyed by your dash or by a crash explode for {d} damage around them."},
	&"near_miss": {"name": "Near Miss", "type": Type.REFLEX, "rarity": "rare", "max": 1,
		"short": "Dash past a shot to slow time.", "stat": "+1/3 charge",
		"desc": "Dash or thrust past a shot at close range: time slows and you get 1/3 charge back."},
	&"singularity": {"name": "Singularity", "type": Type.REFLEX, "rarity": "common", "max": 1,
		"short": "Dash kills pull ships together.", "stat": "Gravity well",
		"desc": "A dash kill leaves a gravity well that drags ships together, ready for your next dash."},
	&"nova": {"name": "Chain Nova", "type": Type.REFLEX, "rarity": "rare", "max": 2,
		"short": "Every 5th kill in a chain sets off a blast.", "stat": "{d} damage",
		"desc": "Every 5th kill in a chain sets off a huge blast around you for {d} damage."},
	# --- Arsenal
	&"drop_charges": {"name": "Drop Charges", "type": Type.ARSENAL, "rarity": "common", "max": 2,
		"short": "Thrusters drop a mine.", "stat": "{d} damage",
		"desc": "Thruster sidesteps drop a mine that only enemies set off, for up to {d} damage."},
	&"point_defense": {"name": "Point Defense", "type": Type.ARSENAL, "rarity": "common", "max": 2,
		"short": "Shoots down enemy shots.", "stat": "1 every 1.4 s",
		"desc": "A small laser shoots down an enemy shot near you every 1.4 s."},
	&"wingmen": {"name": "Wingmen", "type": Type.ARSENAL, "rarity": "rare", "max": 2,
		"short": "Two drones orbit you and ram ships.", "stat": "{d} damage",
		"desc": "Two escort drones orbit you and ram ships they touch for {d} damage."},
	&"seekers": {"name": "Seeker Missiles", "type": Type.ARSENAL, "rarity": "rare", "max": 2,
		"short": "Perfect dashes launch a missile.", "stat": "{d} damage",
		"desc": "Every perfect dash hit launches a homing missile at another ship for {d} damage."},
	&"thruster_blades": {"name": "Thruster Blades", "type": Type.ARSENAL, "rarity": "common", "max": 1,
		"short": "Thrusters cut through ships.", "stat": "{d} damage",
		"desc": "Thruster sidesteps pass through ships and cut them for {d} damage."},
	# --- Hull
	&"reinforced_hull": {"name": "Reinforced Hull", "type": Type.HULL, "rarity": "common", "max": 3,
		"short": "A bigger hull, and repair 20.", "stat": "+20 hull",
		"desc": "+20 max hull, and repair 20."},
	&"momentum_plating": {"name": "Momentum Plating", "type": Type.HULL, "rarity": "common", "max": 1,
		"short": "Side hits hurt half as much.", "stat": "-50% damage",
		"desc": "Side contacts hurt you half as much. At speed they deal {d} damage to the enemy instead."},
	&"salvager": {"name": "Salvager", "type": Type.HULL, "rarity": "common", "max": 1,
		"short": "More scrap. Kills repair a little.", "stat": "+25% scrap",
		"desc": "Every 5th kill repairs 1 hull. +25% scrap."},
	&"barrier": {"name": "Barrier", "type": Type.HULL, "rarity": "rare", "max": 2,
		"short": "Absorbs one hit, then recharges.", "stat": "Every 16 s",
		"desc": "A shield absorbs one hit completely, then recharges in 16 s. A second stack: 11 s."},
	&"last_stand": {"name": "Last Stand", "type": Type.HULL, "rarity": "rare", "max": 1,
		"short": "Survive a fatal hit.", "stat": "Once per run",
		"desc": "Once per run, a fatal hit leaves you at 25% hull with a huge blast and slowed time."},
}


static func bullet_time_length(stacks: int) -> float:
	return 0.3 + 0.3 * stacks


## The one number a card shows, for the stack the player would get.
static func stat(id: StringName, owned: Dictionary) -> String:
	var after := owned.duplicate()
	after[id] = int(after.get(id, 0)) + 1
	return str(CATALOGUE[id].stat).format({"d": roundi(hit_damage(id, after)),
		"t": "%.1f" % bullet_time_length(int(after[id]))})


## Damage of one hit of an upgrade, with stacks and Arsenal mastery.
static func hit_damage(id: StringName, owned: Dictionary) -> float:
	if id == &"echo":
		return perfect_dash(owned) * ECHO_SHARE
	var damage := float(DAMAGE.get(id, 0.0))
	if id in STACKING_DAMAGE:
		damage *= int(owned.get(id, 1))
	if CATALOGUE[id].type == Type.ARSENAL and count_of_type(owned, Type.ARSENAL) >= MASTERY_AT:
		damage *= ARSENAL_MASTERY
	return damage


## Two upgrades that do something new together. {d} is the combo's own damage.
const COMBO_DAMAGE := {&"powder_keg": 50.0}
const COMBOS := {
	&"powder_keg": {"name": "Powder Keg", "needs": [&"ricochet", &"chain_reaction"],
		"desc": "Ships destroyed in a crash explode for {d} damage."},
	&"phantom_break": {"name": "Phantom Break", "needs": [&"ricochet", &"echo"],
		"desc": "Ships the ghost hits ricochet too."},
	&"double_boom": {"name": "Double Boom", "needs": [&"shockwave", &"afterburners"],
		"desc": "The shockwave also goes off where the dash starts."},
	&"scorched_edge": {"name": "Scorched Edge", "needs": [&"burn_trail", &"thruster_blades"],
		"desc": "Thrusters leave a fire trail too."},
	&"wolf_pack": {"name": "Wolf Pack", "needs": [&"wingmen", &"seekers"],
		"desc": "Wingmen launch a missile when they ram, once a second each."},
	&"return_to_sender": {"name": "Return to Sender", "needs": [&"point_defense", &"seekers"],
		"desc": "Every shot your laser destroys launches a missile."},
	&"event_horizon": {"name": "Event Horizon", "needs": [&"singularity", &"drop_charges"],
		"desc": "Gravity wells hold one of your mines at the center."},
	&"borrowed_time": {"name": "Borrowed Time", "needs": [&"bullet_time", &"fast_recharge"],
		"desc": "Charges refill twice as fast while time is slowed."},
	&"reactive_shield": {"name": "Reactive Shield", "needs": [&"barrier", &"nova"],
		"desc": "Your Barrier sets off a Chain Nova when it absorbs a hit."},
	&"battering_ram": {"name": "Battering Ram", "needs": [&"heavy_prow", &"momentum_plating"],
		"desc": "Bumping ships with your prow deals double damage and launches them."},
}


static func has_combo(owned: Dictionary, combo: StringName) -> bool:
	for id: StringName in COMBOS[combo].needs:
		if int(owned.get(id, 0)) <= 0:
			return false
	return true


static func describe_combo(combo: StringName) -> String:
	return str(COMBOS[combo].desc).format({"d": roundi(float(COMBO_DAMAGE.get(combo, 0.0)))})


## The other upgrade of a combo.
static func partner(combo: StringName, id: StringName) -> StringName:
	var needs: Array = COMBOS[combo].needs
	return needs[1] if needs[0] == id else needs[0]


## Combos that use this upgrade.
static func combos_with(id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for c: StringName in COMBOS:
		if id in COMBOS[c].needs:
			out.append(c)
	return out


## Combos that taking this upgrade would complete.
static func completes(id: StringName, owned: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	if int(owned.get(id, 0)) > 0:
		return out
	for c in combos_with(id):
		if int(owned.get(partner(c, id), 0)) > 0:
			out.append(c)
	return out


## Combos that an upgrade of this type could complete right now.
static func combos_open_to(type: int, owned: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in CATALOGUE:
		if CATALOGUE[id].type == type and is_unlocked(id):
			for c in completes(id, owned):
				if not out.has(c):
					out.append(c)
	return out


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
## first and only fall back to others when it runs out, and if that type can complete a
## combo, one of the picks always does. Players can plan a route around that.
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
	var partners: Array[StringName] = []
	if type >= 0:
		for id: StringName in commons + rares:
			if not completes(id, owned).is_empty():
				partners.append(id)
	var partner_slot := rng.randi() % count if not partners.is_empty() else -1
	if partner_slot >= 0:
		var chosen: StringName = partners[rng.randi() % partners.size()]
		commons.erase(chosen)
		rares.erase(chosen)
		partners = [chosen]
	for i in count:
		if i == partner_slot:
			out.append(partners[0])
			continue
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
static func describe(id: StringName) -> String:
	return str(CATALOGUE[id].desc).format({"d": roundi(float(DAMAGE.get(id, 0.0)))})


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
	var made := completes(id, player.upgrades)
	player.upgrades[id] = int(player.upgrades.get(id, 0)) + 1
	match id:
		&"focus_lens":
			player.dash_ramp_end = maxf(player.dash_ramp_end - 0.08, 0.04)
			player.dash_fade_start = minf(player.dash_fade_start + 0.12, 0.95)
			player.dash_core_half += 0.4
		&"afterburners":
			player.dash_duration *= 1.25
		&"capacitor":
			player.max_dash_charges += 1
			player.dash_energy += 1.0
		&"fast_recharge":
			player.dash_recharge_time *= 0.8
		&"heavy_prow":
			player.dash_knockback *= 1.3
			Game.launch_damage_multiplier += 0.3
		&"reinforced_hull":
			player.max_health += 20.0
			player.heal(20.0)
		&"wingmen":
			player.add_wingmen(2)
	var type := type_of(id)
	if count_of_type(player.upgrades, type) == 1:
		if type == Type.HULL:
			player.max_dash_charges += 1
			player.dash_energy += 1.0
		player.type_started.emit(type)
	player.refresh_signals()
	if count_of_type(player.upgrades, type) == MASTERY_AT:
		player.type_mastered.emit(type)
	for c in made:
		player.combo_made.emit(c)
