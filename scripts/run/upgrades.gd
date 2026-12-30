class_name Upgrades
extends RefCounted
## The upgrade catalogue. Every upgrade belongs to one of five paths:
##  DASH    - precision: one perfect strike
##  REFLEX  - momentum: kill chains and close calls, slow motion
##  HULL    - mass: ships thrown into each other, and damage taken turned into power
##  FIRE    - spread: hit many ships once, the flames finish them
##  WRECK   - ammunition: what is destroyed gets thrown at the rest
## The plain numbers (more damage, range, charge, hull) are not in this pool: they are the prizes of
## trials, see Trials. Every boss of the first two sectors leaves a card of its own.
## Each path earns its charge in its own way: at once for a perfect hit (Clean Cut), more for every kill
## of a chain (Siphon), faster with hull missing (Red Line) or with ships on fire (Boiler), and for
## every wreck there is to throw (Spare Parts).
## A type is only a label: it says what a card is about and what an orb pays out. Collecting
## one type gives nothing extra. Builds come from cards that work together, and every way to
## earn dash charge is a card of its own. The second level of an upgrade adds something new.
## Immediate effects live in apply(); ongoing ones check player.has_upgrade(id).

enum Type { DASH, REFLEX, HULL, FIRE, WRECK }

const TYPES := [Type.DASH, Type.REFLEX, Type.HULL, Type.FIRE, Type.WRECK]
const SHOP_OFFERS := 4
const TYPE_NAMES := {Type.DASH: "DASH", Type.REFLEX: "REFLEX", Type.HULL: "HULL",
	Type.FIRE: "FIRE", Type.WRECK: "WRECK"}
## What a type is about, in the words the player reads.
const TYPE_PILLARS := {Type.DASH: "land one perfect strike", Type.REFLEX: "keep the kill chain going",
	Type.HULL: "throw ships, turn damage into power",
	Type.FIRE: "set ships on fire, move on", Type.WRECK: "throw what you destroy"}
const TYPE_COLORS := {Type.DASH: Color(0.45, 0.88, 1.0), Type.REFLEX: Color(0.82, 0.6, 1.0),
	Type.HULL: Color(0.5, 1.0, 0.62), Type.FIRE: Color(1.0, 0.56, 0.3), Type.WRECK: Color(0.93, 0.84, 0.66)}
const HIT_REFUND := 0.25   ## Clean Cut
## Siphon: charge for the first kill of a chain, and how much more for each one after it.
const SIPHON_STEP := 0.125
const SIPHON_MOST := 0.5
const RED_LINE := 0.01      ## faster refill for each point of hull missing
const RED_LINE_MAX := 0.6
const IRON_PROW_SHARE := 0.3
const HEAVY_PERFECT := 1.5  ## Heavy Prow: a perfect hit throws this much harder
## Slipstream: what it pays on top of what the thrust cost.
const PASS_BONUS := 0.1
const PASS_MORE := 0.15    ## for every further ship passed in one burn of a Ramjet
const PASS_SAFE := 0.4     ## seconds nothing can hurt the player after slipping past a ship
## Damage of one hit of each damaging upgrade. The game code and the cards both read this,
## so the numbers shown are always the real ones. {d} in a description is this value.
## They are chosen by what they do to a gunboat (72 hull, crippled at 21) and a tether ship (48):
## a hit, or a full set of hits, has to kill or cripple one of them.
const DAMAGE := {&"ricochet": 40.0, &"shockwave": 18.0, &"burn_trail": 18.0, &"chain_reaction": 20.0, &"nova": 75.0,
	&"drop_charges": 35.0, &"magazine": 12.0, &"crossfire": 36.0, &"firebrand": 6.0, &"wildfire": 6.0,
	&"wreckage": 36.0, &"powder_keg": 36.0, &"split": 24.0,
	&"momentum_plating": 12.0, &"ramjet": 36.0, &"wrecking_ball": 40.0, &"scrap_armor": 20.0,
	&"backdraft": 52.0, &"long_body": 30.0, &"tripwire": 24.0,
	&"crosscut": 40.0, &"turncoat": 36.0, &"flashover": 50.0}
const STACKING_DAMAGE := [&"shockwave", &"chain_reaction"]   ## the second level hits this much harder:
const SECOND_LEVEL := 1.4
const ADRENALINE_BONUS := 1.25
const ADRENALINE_PACE := 0.06
const OVERCHARGE_BONUS := 0.25
## Bullet Time: how slow and how long, in real seconds.
const BULLET_TIME_SCALE := 0.5
const BULLET_TIME := 1.0
## Full Draw: a dash let go at the right moment.
const DRAW_DAMAGE := 2.25
const DRAW_REACH := 1.5
## Open Wound: for each perfect hit in a row on the same ship.
const WOUND_BONUS := 0.35
const WOUNDS_MOST := 3
## Skewer: for each ship the dash has gone through.
const SKEWER_BONUS := 0.2
const SKEWER_REACH := 2.0
const FLASHOVER_REACH := 4.0
## Phantom Dash: share of the damage of the dash. A gunboat (72) goes down to a plain 60 + 30.
const PHANTOM_SHARE := 0.5
## Rubber Hull: what is left of the dash's damage, how much harder it throws, and how often a
## thrown ship flies on after a crash.
const RUBBER_DAMAGE := 0.65
const RUBBER_THROW := 1.6
const RUBBER_BOUNCES := 3
## Cards about ships that are thrown. Not offered with a Phantom Dash, which throws none.
const THROWING := [&"heavy_prow", &"ricochet", &"wrecking_ball", &"scrap_armor", &"rubber_hull"]
## Blood Price: below this share of the hull.
const BLOOD_AT := 0.4
const BLOOD_BONUS := 1.4
const GLASS_COST := 30.0
const CHEAP_THRUST := 0.5      ## Crossfire
const HAZARD_POWER := 1.5      ## Long Body
## Follow-Up: how long after a dash hit a thrust is free.
const FOLLOW_TIME := 0.3
## Ramjet: share of the thrust speed, turn rate (radians per second), charges per second.
const RAMJET_SPEED := 0.8
const RAMJET_TURN := 10.0
const RAMJET_BURN := 0.6
const RAMJET_PULSE := 0.35   ## seconds of burning that count as another thrust
## Wildfire: how far flames jump from a ship that dies burning.
const WILDFIRE_REACH := 5.0
## Boiler: faster refill for each burning ship. A burning boss counts as several.
const BOILER_STEP := 0.15
const BOILER_MOST := 0.6
const BOILER_BOSS := 4
const MELT_BONUS := 1.25       ## Meltdown: a perfect hit on something that burns
const KEG_REACH := 4.0         ## Powder Keg
const SPARE_PARTS := 0.334     ## charge for every wreck that appears

const CATALOGUE := {
	# --- Dash
	&"overcharge": {"name": "Overcharge", "type": Type.DASH, "rarity": "common", "max": 2, "from": "trial",
		"stat": "+25% damage",
		"desc": "Perfect dash hits deal 25% more damage.",
		"ii": {"stat": "+25% damage",
			"desc": "Perfect dash hits deal another 25% more damage and ignore a Shield Frigate's cover, which normally halves it."}},
	&"afterburners": {"name": "Afterburners", "type": Type.DASH, "rarity": "common", "max": 2, "from": "trial",
		"stat": "+25% range",
		"desc": "Your dash travels 25% further, so you can start from a safer distance.",
		"ii": {"stat": "+15% range",
			"desc": "Your dash travels another 15% further and stays at full strength until 95% of its path."}},
	&"fast_recharge": {"name": "Fast Recharge", "type": Type.DASH, "rarity": "common", "max": 2, "from": "trial",
		"stat": "+25% refill",
		"desc": "Dash charges refill 25% faster, and the refill starts again 0.3 s sooner after you use charge.",
		"ii": {"stat": "1/2 charge back",
			"desc": "A dash that hits no ship gives back 1/2 of its charge."}},
	&"focus_lens": {"name": "Focus Lens", "type": Type.DASH, "rarity": "rare", "max": 2, "from": "trial",
		"stat": "70% of the path",
		"desc": "The full-strength part of your dash grows from 50% to 70% of its path and is 0.8 m wider.",
		"ii": {"stat": "100% at the sides",
			"desc": "Ships clipped by the side of your dash take full damage instead of 55%."}},
	&"capacitor": {"name": "Capacitor", "type": Type.DASH, "rarity": "rare", "max": 1, "from": "trial",
		"stat": "+1 charge",
		"desc": "You can hold 1 more dash charge."},
	&"clean_cut": {"name": "Clean Cut", "type": Type.DASH, "rarity": "common", "max": 1,
		"stat": "+1/4 charge",
		"desc": "Every perfect dash hit gives back 1/4 of a charge, up to 1/2 a dash."},
	&"full_draw": {"name": "Full Draw", "type": Type.DASH, "rarity": "rare", "max": 1,
		"stat": "2.25x damage",
		"desc": "You dash when you let go of the button. Hold it and your ship stops while a triangle closes in. Let go within 0.35 s of it touching the hull to dash 50% further for 2.25x damage."},
	&"open_wound": {"name": "Open Wound", "type": Type.DASH, "rarity": "common", "max": 1,
		"stat": "up to +105% damage",
		"desc": "Each perfect hit on a ship adds 35% damage to your next perfect hit on it, up to +105%. A weaker hit closes the wound."},
	&"crosscut": {"name": "Crosscut", "type": Type.DASH, "rarity": "common", "max": 1,
		"stat": "{d} damage",
		"desc": "Every dash leaves a line for 2 s. Dash across one of your lines and the crossing bursts: {d} damage to every ship within 4 m."},
	&"skewer": {"name": "Skewer", "type": Type.DASH, "rarity": "common", "max": 1,
		"stat": "+20% damage a ship",
		"desc": "Every ship your dash goes through makes that same dash 2 m longer and 20% stronger."},
	&"phantom_dash": {"name": "Phantom Dash", "type": Type.DASH, "rarity": "rare", "max": 1,
		"stat": "+50% damage",
		"desc": "Ships you dash are no longer thrown: they stop where you hit them. After 0.6 s a phantom repeats your dash and hits them again for 50% of its damage."},
	&"shockwave": {"name": "Shockwave", "type": Type.DASH, "rarity": "rare", "max": 2,
		"stat": "{d} damage",
		"desc": "Every dash ends in a blast that deals {d} damage within 4.5 m and pushes ships away.",
		"ii": {"stat": "{d} damage",
			"desc": "The blast deals {d} damage, reaches 5.5 m and destroys enemy shots."}},
	&"dash_row": {"name": "Dash Row", "type": Type.DASH, "rarity": "rare", "max": 1, "from": "boss",
		"stat": "1/2 charge a dash",
		"desc": "A dash within 0.6 s after the last one costs 1/2 of a charge instead of 1, up to 3 times in a row."},
	&"crossfire": {"name": "Crossfire", "type": Type.DASH, "rarity": "rare", "max": 2, "from": "boss",
		"stat": "{d} damage a drone",
		"desc": "Thrusts cost half. Each leaves a drone where it started, up to 2. When you dash, they dash to where you land for {d} damage. They copy your trail, and your blast at half strength.",
		"ii": {"stat": "{d} damage a drone",
			"desc": "2 more drones, 4 in all, {d} damage each."}},
	# --- Reflex
	&"follow_up": {"name": "Follow-Up", "type": Type.REFLEX, "rarity": "rare", "max": 1,
		"stat": "Free thrust",
		"desc": "Thrust during a dash that hit something, or within 0.3 s after it: the thrust is free, and time slows while you glide. During the dash it also ends the dash."},
	&"siphon": {"name": "Siphon", "type": Type.REFLEX, "rarity": "common", "max": 1,
		"stat": "up to +1/2 charge",
		"desc": "A kill gives back 1/8 of a charge, plus 1/8 for each kill before it in the chain, up to 1/2 a dash. A chain ends after 2 s."},
	&"bullet_time": {"name": "Bullet Time", "type": Type.REFLEX, "rarity": "rare", "max": 2, "after_boss": 2,
		"stat": "{t} s of slow time",
		"desc": "When a perfect hit destroys a ship bigger than a drone, time runs at half speed for {t} s. You keep your own speed. Your next dash ends it.",
		"ii": {"stat": "+0.4 s a kill",
			"desc": "Every ship destroyed in slowed time makes it last 0.4 s longer."}},
	&"adrenaline": {"name": "Adrenaline", "type": Type.REFLEX, "rarity": "common", "max": 2,
		"stat": "up to +30%",
		"desc": "Each kill gives +6% speed and dash refill for 4 s, up to +30%.",
		"ii": {"stat": "+25% damage",
			"desc": "While you are at +30%, perfect dash hits deal 25% more damage."}},
	&"chain_reaction": {"name": "Chain Reaction", "type": Type.REFLEX, "rarity": "common", "max": 2,
		"stat": "{d} damage",
		"desc": "Ships destroyed by your dash or by a crash explode for {d} damage within 4 m.",
		"ii": {"stat": "{d} damage",
			"desc": "Ships destroyed by these explosions explode as well, each for {d} damage."}},
	&"near_miss": {"name": "Near Miss", "type": Type.REFLEX, "rarity": "rare", "max": 1,
		"stat": "+1/4 charge",
		"desc": "Dash or thrust with an enemy shot within 2 m: you get 1/4 of a charge back and time slows for 0.5 s. Each shot pays once."},
	&"singularity": {"name": "Singularity", "type": Type.REFLEX, "rarity": "common", "max": 1,
		"stat": "9 m pull",
		"desc": "Every dash kill opens a gravity well that pulls ships within 9 m together for 1.5 s."},
	&"nova": {"name": "Chain Nova", "type": Type.REFLEX, "rarity": "rare", "max": 2,
		"stat": "{d} damage",
		"desc": "Every 5th kill in a chain pulls ships within 9 m to where it died, then blasts them for {d} damage. A chain ends after 2 s.",
		"ii": {"stat": "{d} damage",
			"desc": "It pulls from 12 m and repairs 3 hull. {d} damage."}},
	&"turncoat": {"name": "Turncoat", "type": Type.REFLEX, "rarity": "common", "max": 1,
		"stat": "{d} damage a shot",
		"desc": "Enemy shots within 2 m of your dash or thrust turn round and hit the ship that fired them for {d} damage."},
	&"held_breath": {"name": "Held Breath", "type": Type.REFLEX, "rarity": "rare", "max": 1, "needs": [&"near_miss", &"follow_up", &"bullet_time"],
		"stat": "+50% damage",
		"desc": "Dash hits in slowed time are held back. When it ends they all land at once and deal 50% more damage. Dashing no longer ends slowed time."},
	&"magazine": {"name": "Magazine", "type": Type.REFLEX, "rarity": "common", "max": 2,
		"stat": "{d} damage a shot",
		"desc": "Enemy shots you thrust or dash through are caught and circle your ship, up to 8. Your next perfect hit fires them into that ship for {d} damage each. Spare ones fly at the nearest ships.",
		"ii": {"stat": "Holds 12",
			"desc": "You hold up to 12 shots and catch them 0.7 m further out. {d} damage each."}},
	&"slipstream": {"name": "Slipstream", "type": Type.REFLEX, "rarity": "common", "max": 1,
		"stat": "+0.1 charge",
		"desc": "Thrusting past a ship within 4.6 m pays the thrust back and 0.1 charge on top, once a thrust, and nothing can hurt you for the next 0.4 s."},
	&"long_nozzles": {"name": "Long Nozzles", "type": Type.REFLEX, "rarity": "common", "max": 1, "from": "trial",
		"stat": "+40% thrust",
		"desc": "Your thrusters carry you 40% further for the same charge."},
	# --- Hull
	&"heavy_prow": {"name": "Heavy Prow", "type": Type.HULL, "rarity": "common", "max": 2,
		"stat": "+30% force",
		"desc": "Ships you dash are thrown 30% harder, and 50% harder again by a perfect hit. They take 30% more damage when they crash.",
		"ii": {"stat": "1.5 s stun",
			"desc": "Perfect hits stun every ship bigger than a drone for 1.5 s, anchored ships too."}},
	&"ricochet": {"name": "Ricochet", "type": Type.HULL, "rarity": "rare", "max": 2,
		"stat": "{d} damage a crash",
		"desc": "A ship you dash flies into another ship within 12 m, on the side you hit it towards if one is there. Both take at least {d} damage. The second ship then flies into a third.",
		"ii": {"stat": "{d} damage a crash",
			"desc": "The throw is passed on 2 times instead of 1, for at least {d} damage a crash."}},
	&"rubber_hull": {"name": "Rubber Hull", "type": Type.HULL, "rarity": "rare", "max": 1,
		"stat": "3 bounces a ship",
		"desc": "Ships you dash are thrown 60% harder and bounce off each other, up to 3 times. Every crash hurts both ships in full. Your dash deals 35% less damage."},
	&"scrap_armor": {"name": "Scrap Armor", "type": Type.HULL, "rarity": "common", "max": 2,
		"stat": "40% off a hit",
		"desc": "When a ship you knocked away crashes into another, a plate bolts onto your hull, up to 3. A plate takes 40% off one hit, then breaks.",
		"ii": {"stat": "{d} damage",
			"desc": "A breaking plate bursts into shards: {d} damage to every ship within 4 m."}},
	&"iron_prow": {"name": "Iron Prow", "type": Type.HULL, "rarity": "common", "max": 1,
		"stat": "70% off shots",
		"desc": "Shots that hit the front of your ship do 70% less damage. Face the danger while you fly sideways."},
	&"reclaim": {"name": "Reclaim", "type": Type.HULL, "rarity": "rare", "max": 1,
		"stat": "+3 hull a hit",
		"desc": "Half of the hull a hit takes stays amber for 3 s. Every dash hit in that time wins back 3 hull of it."},
	&"red_line": {"name": "Red Line", "type": Type.HULL, "rarity": "common", "max": 1,
		"stat": "up to +60% refill",
		"desc": "Dash charges refill 10% faster for every 10 hull you are missing, up to 60%."},
	&"glass_reactor": {"name": "Glass Reactor", "type": Type.HULL, "rarity": "rare", "max": 1,
		"stat": "+1 charge",
		"desc": "You can hold 1 more dash charge. Your max hull drops by 30."},
	&"blood_price": {"name": "Blood Price", "type": Type.HULL, "rarity": "common", "max": 1,
		"stat": "+40% damage",
		"desc": "Below 40% hull your perfect dash hits deal 40% more damage."},
	&"reinforced_hull": {"name": "Reinforced Hull", "type": Type.HULL, "rarity": "common", "max": 2, "from": "trial",
		"stat": "+20 hull",
		"desc": "+20 max hull, and repairs 20 hull now.",
		"ii": {"stat": "+20 hull",
			"desc": "+20 max hull, repairs 20 hull now, and repairs 8 more hull after every fight."}},
	&"ramjet": {"name": "Ramjet", "type": Type.HULL, "rarity": "rare", "max": 1, "after_boss": 1,
		"stat": "{d} damage a touch",
		"desc": "Hold the thrust button to keep burning and steer, for 0.6 charges a second. Ships you touch take {d} damage. Shots can hit you once you hold on."},
	&"momentum_plating": {"name": "Momentum Plating", "type": Type.HULL, "rarity": "common", "max": 1,
		"stat": "Armored sides",
		"desc": "Flying fast, your side and rear deal {d} damage to ships you touch instead of hurting you. Flying slowly, touching them hurts 50% less."},
	&"last_stand": {"name": "Last Stand", "type": Type.HULL, "rarity": "rare", "max": 1,
		"stat": "Once per run",
		"desc": "Once per run, a fatal hit leaves you at 25% hull instead, deals 60 damage within 9 m and slows time for 1.4 s."},
	# --- Fire
	&"firebrand": {"name": "Firebrand", "type": Type.FIRE, "rarity": "common", "max": 1,
		"stat": "{d} damage a second",
		"desc": "Every perfect hit sets the ship on fire for 3 s: {d} damage a second. A boss burns for 12 s. Crashes spread the fire."},
	&"burn_trail": {"name": "Burning Wake", "type": Type.FIRE, "rarity": "rare", "max": 1,
		"stat": "{d} damage a second",
		"desc": "Your dash leaves a trail of fire for 2 s. Ships in it take {d} damage a second."},
	&"drop_charges": {"name": "Limpet Charge", "type": Type.FIRE, "rarity": "common", "max": 2,
		"stat": "{d} damage",
		"desc": "Your dash sticks a bomb on the first ship it hits. It goes off on a crash or after 0.9 s: {d} damage to every other ship within 5.5 m, or to the boss that carries it.",
		"ii": {"stat": "{d} damage each",
			"desc": "Every ship your dash hits gets a bomb, up to 4 at a time. {d} damage each."}},
	&"flashover": {"name": "Flashover", "type": Type.FIRE, "rarity": "common", "max": 1, "needs": [&"firebrand", &"burn_trail"],
		"stat": "{d} damage",
		"desc": "Dash a burning ship and its fire goes off: {d} damage to it and every ship within 4 m."},
	&"wildfire": {"name": "Wildfire", "type": Type.FIRE, "rarity": "common", "max": 1, "needs": [&"firebrand", &"burn_trail"],
		"stat": "5 m",
		"desc": "A ship destroyed while it burns sets every ship within 5 m on fire: {d} damage a second for 3 s."},
	&"boiler": {"name": "Boiler", "type": Type.FIRE, "rarity": "common", "max": 1, "needs": [&"firebrand", &"burn_trail"],
		"stat": "up to +60% refill",
		"desc": "Dash charges refill 15% faster for every ship on fire, up to 60%. A burning boss counts as 4."},
	&"meltdown": {"name": "Meltdown", "type": Type.FIRE, "rarity": "rare", "max": 1, "needs": [&"firebrand", &"burn_trail"],
		"stat": "+25% damage",
		"desc": "Perfect hits deal 25% more damage to anything on fire, and a burning ship's shield no longer stops your dash."},
	&"backdraft": {"name": "Backdraft", "type": Type.FIRE, "rarity": "rare", "max": 1, "from": "boss",
		"stat": "{d} damage a jet",
		"desc": "5 perfect hits heat up your ship. The next dash ends in 6 jets of fire that roll 9 m to all sides and deal {d} damage."},
	# --- Wreck
	&"wreckage": {"name": "Wreckage", "type": Type.WRECK, "rarity": "common", "max": 1,
		"stat": "{d} damage",
		"desc": "Ships bigger than a drone leave a wreck for 6 s, and parts torn off a boss for 12 s. It stops shots. Dash through it to send it flying for {d} damage."},
	&"wrecking_ball": {"name": "Wrecking Ball", "type": Type.WRECK, "rarity": "rare", "max": 1,
		"stat": "{d} damage a ram",
		"desc": "The first ship you dash, up to frigate size, sticks to your prow until the dash ends. It rams every ship in the way for {d} damage, then flies on ahead."},
	&"tripwire": {"name": "Tripwire", "type": Type.WRECK, "rarity": "rare", "max": 1,
		"stat": "{d} damage",
		"desc": "Two thrusts within 6 s string a wire between their starts for 6 s. Dash through it to fly 40% further at full strength and blow it up: {d} damage within 3 m. Thrown ships set it off too."},
	&"spare_parts": {"name": "Spare Parts", "type": Type.WRECK, "rarity": "common", "max": 1, "needs": [&"wreckage"],
		"stat": "+1/3 charge",
		"desc": "Every wreck that appears gives you 1/3 of a charge, up to 1/2 a dash."},
	&"powder_keg": {"name": "Powder Keg", "type": Type.WRECK, "rarity": "common", "max": 1, "needs": [&"wreckage", &"long_body"],
		"stat": "{d} damage",
		"desc": "Rocks and wrecks you send flying explode when they hit: {d} damage to every ship within 4 m."},
	&"split": {"name": "Break", "type": Type.WRECK, "rarity": "rare", "max": 1, "needs": [&"wreckage", &"long_body"],
		"stat": "2 x {d} damage",
		"desc": "Rocks and wrecks you send flying break in two when they hit. Both halves fly on at the nearest other ships for {d} damage."},
	&"long_body": {"name": "Long Body", "type": Type.WRECK, "rarity": "rare", "max": 1, "from": "boss",
		"stat": "+50% hazard damage",
		"desc": "Your dash leaves a wall of plates for 4 s. It stops shots, and thrown ships crash into it. Dash into a plate to send it flying for {d} damage. Rocks, mines, lightning and vents hurt ships 50% more."},
}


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
const COMBO_DAMAGE := {&"fireworks": 51.0}
const COMBOS := {
	&"fireworks": [&"ricochet", &"chain_reaction"],       # ships destroyed in a crash explode harder
	&"double_boom": [&"shockwave", &"afterburners"],       # the shockwave also goes off where the dash starts
	&"scorched_edge": [&"burn_trail", &"drop_charges"],   # a limpet charge leaves a ring of fire
	&"tracer_rounds": [&"magazine", &"firebrand"],        # shots sent back set ships on fire
	&"event_horizon": [&"singularity", &"drop_charges"],   # a ship with a charge drags others along
	&"borrowed_time": [&"bullet_time", &"fast_recharge"],  # charges refill twice as fast in slow motion
	&"reactive_armor": [&"scrap_armor", &"nova"],          # a breaking plate sets off a Chain Nova
	&"battering_ram": [&"heavy_prow", &"momentum_plating"], # prow bumps deal double damage and launch ships
}


static func has_combo(owned: Dictionary, combo: StringName) -> bool:
	for id: StringName in COMBOS[combo]:
		if int(owned.get(id, 0)) <= 0:
			return false
	return true


## Where a card comes from: "" for the pool every fight and trader draws from, "trial" for the prizes
## of trials, "boss" for the one card each boss leaves behind (Encounters.trophy).
static func source(id: StringName) -> String:
	return str(CATALOGUE[id].get("from", ""))


## Upgrades marked after_boss can only be found once that many bosses of the run are down.
static func is_unlocked(id: StringName) -> bool:
	return Game.run == null or Game.run.stops_cleared >= Encounters.STOPS * int(CATALOGUE[id].get("after_boss", 0))


## A card that builds on others is only offered to a ship that has one of them, and no card that
## would do nothing on it.
static func fits(id: StringName, owned: Dictionary) -> bool:
	if id in THROWING and int(owned.get(&"phantom_dash", 0)) > 0:
		return false
	if id == &"phantom_dash" and int(owned.get(&"rubber_hull", 0)) > 0:
		return false
	var needs: Array = CATALOGUE[id].get("needs", [])
	return needs.is_empty() or needs.any(func(n: StringName) -> bool: return int(owned.get(n, 0)) > 0)


## The cards for beating a sector boss: the one it leaves behind, and two rare ones.
static func roll_boss_reward(trophy: StringName, owned: Dictionary, rng: RandomNumberGenerator) -> Array[StringName]:
	var out: Array[StringName] = []
	if trophy != &"" and int(owned.get(trophy, 0)) < int(CATALOGUE[trophy].max):
		out.append(trophy)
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
		if int(owned.get(id, 0)) >= int(CATALOGUE[id].max) or exclude.has(id) or source(id) != "" or not is_unlocked(id) or not fits(id, owned):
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
	var damage := DashHits.BASE_DAMAGE * (1.0 + OVERCHARGE_BONUS * int(owned.get(&"overcharge", 0)))
	return damage * (RUBBER_DAMAGE if int(owned.get(&"rubber_hull", 0)) > 0 else 1.0)


## What an upgrade changes about the ship itself: [what, now, then], or [] if it adds an effect.
static func change(id: StringName, player: Player) -> Array[String]:
	var level := int(player.upgrades.get(id, 0)) + 1
	match id:
		&"overcharge", &"rubber_hull":
			var after := player.upgrades.duplicate()
			after[id] = level
			return ["Perfect dash", str(roundi(perfect_dash(player.upgrades))), str(roundi(perfect_dash(after)))]
		&"afterburners":
			var length := player.dash.speed * player.dash.duration
			return ["Dash length", "%.1f" % length, "%.1f m" % (length * (1.25 if level == 1 else 1.15))]
		&"fast_recharge":
			if level == 1:
				return ["Refill", "%.1f" % player.energy.recharge_time, "%.1f s" % (player.energy.recharge_time * 0.8)]
		&"long_nozzles":
			var reach := player.thrusters.speed * player.thrusters.duration
			return ["Thrust length", "%.1f" % reach, "%.1f m" % (reach * 1.4)]
		&"capacitor", &"glass_reactor":
			return ["Charges", str(player.energy.max_charges), str(player.energy.max_charges + 1)]
		&"reinforced_hull":
			return ["Max hull", str(roundi(player.hull.max_health)), str(roundi(player.hull.max_health + 20.0))]
	return []


## Owned upgrades a dock can raise to level II. The prizes of trials are raised by trials.
static func raisable(owned: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in owned:
		if CATALOGUE.has(id) and int(owned[id]) < int(CATALOGUE[id].max) and source(id) != "trial":
			out.append(id)
	return out


## One offer each of four types, for the shop.
static func roll_each_type(owned: Dictionary, rare_chance: float, rng: RandomNumberGenerator) -> Array[StringName]:
	var out: Array[StringName] = []
	var types := TYPES.duplicate()
	while types.size() > SHOP_OFFERS:
		types.remove_at(rng.randi() % types.size())
	for t: int in types:
		out.append_array(roll(1, owned, rare_chance, rng, t, out))
	return out


## Applies the immediate part of an upgrade. Ongoing effects check player.upgrades.
static func apply(player: Player, id: StringName) -> void:
	var level := int(player.upgrades.get(id, 0)) + 1
	player.upgrades[id] = level
	match id:
		&"focus_lens":
			if level == 1:
				player.strength.ramp_end = maxf(player.strength.ramp_end - 0.08, 0.04)
				player.strength.fade_start = minf(player.strength.fade_start + 0.12, 0.95)
				player.strength.core_half += 0.4
			else:
				player.strength.side = 1.0
		&"afterburners":
			player.dash.duration *= 1.25 if level == 1 else 1.15
			if level == 2:
				player.strength.fade_start = 0.95
		&"capacitor":
			player.energy.max_charges += 1
			player.energy.charge += 1.0
		&"fast_recharge":
			if level == 1:
				player.energy.recharge_time *= 0.8
				player.energy.pause -= 0.3
		&"long_nozzles":
			player.thrusters.duration *= 1.4
		&"heavy_prow":
			if level == 1:
				player.hits.knockback *= 1.3
				Game.launch_damage_multiplier += 0.3
		&"glass_reactor":
			player.energy.max_charges += 1
			player.energy.charge += 1.0
			player.hull.shrink(GLASS_COST)
		&"reinforced_hull":
			player.hull.grow(20.0)
		&"crossfire":
			player.bay.add_pair()
			if level == 1:
				player.thrusters.cost *= CHEAP_THRUST
		&"long_body":
			Game.hazard_power = HAZARD_POWER
