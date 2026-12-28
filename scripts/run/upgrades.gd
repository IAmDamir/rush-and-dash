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
const DRIVE_REFUND := 0.34
const DRIVE_DESC := {Type.DASH: "perfect hits refund 1/3 charge", Type.REFLEX: "every kill refunds 1/3 charge",
	Type.ARSENAL: "charges refill 80% faster", Type.HULL: "+1 charge, refill 40% faster"}
const MASTERY_DESC := {Type.DASH: "+30% dash damage", Type.REFLEX: "+15% speed, longer slow motion",
	Type.ARSENAL: "+60% arsenal damage", Type.HULL: "repair 8 more hull after each wave"}

const CATALOGUE := {
	# --- Dash
	&"overcharge": {"name": "Overcharge", "type": Type.DASH, "rarity": "common", "max": 3,
		"desc": "Full-strength dash hits deal +50% damage."},
	&"afterburners": {"name": "Afterburners", "type": Type.DASH, "rarity": "common", "max": 2,
		"desc": "Dashes travel 25% further."},
	&"fast_recharge": {"name": "Fast Recharge", "type": Type.DASH, "rarity": "common", "max": 2,
		"desc": "Dash charges refill 35% faster."},
	&"heavy_prow": {"name": "Heavy Prow", "type": Type.DASH, "rarity": "common", "max": 2,
		"desc": "+50% dash knockback. Ships you launch deal +50% crash damage."},
	&"focus_lens": {"name": "Focus Lens", "type": Type.DASH, "rarity": "rare", "max": 2,
		"desc": "The dash's full-strength zone is longer and wider."},
	&"capacitor": {"name": "Capacitor", "type": Type.DASH, "rarity": "rare", "max": 2,
		"desc": "+1 dash charge."},
	&"ricochet": {"name": "Ricochet", "type": Type.DASH, "rarity": "rare", "max": 2,
		"desc": "A dash kill bends the dash toward the next ship within 10 m."},
	&"shockwave": {"name": "Shockwave", "type": Type.DASH, "rarity": "rare", "max": 2,
		"desc": "When a dash ends, a blast hits nearby ships for 25 damage and throws them back."},
	&"burn_trail": {"name": "Burning Wake", "type": Type.DASH, "rarity": "rare", "max": 1,
		"desc": "Dashes leave a fire trail for 2 s that burns ships for 25 damage per second."},
	&"echo": {"name": "Phase Echo", "type": Type.DASH, "rarity": "rare", "max": 1,
		"desc": "Half a second after a dash, a ghost of your ship repeats it for half damage."},
	# --- Reflex
	&"bullet_time": {"name": "Bullet Time", "type": Type.REFLEX, "rarity": "common", "max": 2,
		"desc": "After a dash that kills, time slows while you keep your speed. Your next dash ends it."},
	&"adrenaline": {"name": "Adrenaline", "type": Type.REFLEX, "rarity": "common", "max": 2,
		"desc": "Each kill: +6% speed and dash recharge for 4 s, stacking 5 times."},
	&"chain_reaction": {"name": "Chain Reaction", "type": Type.REFLEX, "rarity": "common", "max": 2,
		"desc": "Ships killed by your dash explode for 30 damage around them."},
	&"near_miss": {"name": "Near Miss", "type": Type.REFLEX, "rarity": "rare", "max": 1,
		"desc": "Dash or thrust past a shot at close range: time slows and you get half a charge back."},
	&"singularity": {"name": "Singularity", "type": Type.REFLEX, "rarity": "rare", "max": 1,
		"desc": "A dash kill leaves a gravity well that drags ships together, ready for your next dash."},
	&"nova": {"name": "Chain Nova", "type": Type.REFLEX, "rarity": "rare", "max": 2,
		"desc": "Every 5th kill in a chain sets off a huge blast around you for 40 damage."},
	# --- Arsenal
	&"arc_coil": {"name": "Arc Coil", "type": Type.ARSENAL, "rarity": "common", "max": 3,
		"desc": "Every 2 s, lightning zaps the nearest ship within 9 m for 18. More stacks, more targets."},
	&"drop_charges": {"name": "Drop Charges", "type": Type.ARSENAL, "rarity": "common", "max": 2,
		"desc": "Thruster sidesteps drop a mine that only enemies set off."},
	&"point_defense": {"name": "Point Defense", "type": Type.ARSENAL, "rarity": "common", "max": 2,
		"desc": "A small laser shoots down an enemy shot near you every 1.4 s."},
	&"wingmen": {"name": "Wingmen", "type": Type.ARSENAL, "rarity": "rare", "max": 2,
		"desc": "Two escort drones orbit you and ram ships they touch."},
	&"seekers": {"name": "Seeker Missiles", "type": Type.ARSENAL, "rarity": "rare", "max": 2,
		"desc": "Every full-strength dash hit launches a homing missile at another ship for 25 damage."},
	&"thruster_blades": {"name": "Thruster Blades", "type": Type.ARSENAL, "rarity": "rare", "max": 1,
		"desc": "Thruster sidesteps pass through ships and cut them for 30 damage."},
	# --- Hull
	&"reinforced_hull": {"name": "Reinforced Hull", "type": Type.HULL, "rarity": "common", "max": 3,
		"desc": "+30 max hull, and repair 30."},
	&"momentum_plating": {"name": "Momentum Plating", "type": Type.HULL, "rarity": "common", "max": 1,
		"desc": "Side contacts hurt you half as much, and at speed they hurt the enemy instead."},
	&"salvager": {"name": "Salvager", "type": Type.HULL, "rarity": "common", "max": 1,
		"desc": "Kills repair 1.5 hull. +25% scrap."},
	&"barrier": {"name": "Barrier", "type": Type.HULL, "rarity": "rare", "max": 2,
		"desc": "A shield absorbs one hit completely, then recharges in 12 s. A second stack: 7 s."},
	&"last_stand": {"name": "Last Stand", "type": Type.HULL, "rarity": "rare", "max": 1,
		"desc": "Once per run, a fatal hit leaves you at 30% hull with a huge blast and slowed time."},
}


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
		if int(owned.get(id, 0)) >= int(CATALOGUE[id].max) or exclude.has(id):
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
			break
		var pick: StringName = pool[rng.randi() % pool.size()]
		pool.erase(pick)
		out.append(pick)
	if type >= 0 and out.size() < count:
		out.append_array(roll(count - out.size(), owned, rare_chance, rng, -1, out + exclude))
	return out


## One offer of each type, for the shop.
static func roll_each_type(owned: Dictionary, rare_chance: float, rng: RandomNumberGenerator) -> Array[StringName]:
	var out: Array[StringName] = []
	for t: int in TYPES:
		out.append_array(roll(1, owned, rare_chance, rng, t, out))
	return out


## Applies the immediate part of an upgrade. Ongoing effects check player.upgrades.
static func apply(player: Player, id: StringName) -> void:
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
			player.dash_recharge_time *= 0.65
		&"heavy_prow":
			player.dash_knockback *= 1.5
			Game.launch_damage_multiplier += 0.5
		&"reinforced_hull":
			player.max_health += 30.0
			player.heal(30.0)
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
