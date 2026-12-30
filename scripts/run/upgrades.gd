class_name Upgrades
extends RefCounted
## The upgrade catalogue. Every upgrade belongs to one of five paths:
##  DASH    - precision: one perfect strike, for frigates, cruisers and bosses
##  REFLEX  - momentum: kill chains and close calls, slow motion
##  HULL    - the juggernaut: damage taken becomes power
##  FIRE    - spread: hit many ships once, the flames finish them
##  WRECK   - everything is ammunition, alive or dead: for packs of small and medium ships
## The plain numbers (more damage, range, charge, hull) are not in this pool: they are the prizes of
## trials, see Trials. Every boss of the first two sectors leaves a card of its own.
## Each path has its own answer to an empty bar: a perfect hit (Clean Cut), a kill or a close call
## (Siphon, Near Miss), hull (Red Line, Blood Price), ships on fire (Boiler), a wreck (Spare Parts).
## A type is only a label: it says what a card is about and what an orb pays out. Collecting
## one type gives nothing extra. Builds come from cards that work together, and every way to
## earn energy is a card of its own. The second level of an upgrade adds something new.
## Immediate effects live in apply(); ongoing ones check player.has_upgrade(id).

enum Type { DASH, REFLEX, HULL, FIRE, WRECK }

const TYPES := [Type.DASH, Type.REFLEX, Type.HULL, Type.FIRE, Type.WRECK]
const SHOP_OFFERS := 4
const TYPE_NAMES := {Type.DASH: "DASH", Type.REFLEX: "REFLEX", Type.HULL: "HULL",
	Type.FIRE: "FIRE", Type.WRECK: "WRECK"}
## What a type is about, in the words the player reads.
const TYPE_PILLARS := {Type.DASH: "land one perfect strike", Type.REFLEX: "keep the kill chain going",
	Type.HULL: "turn damage into power",
	Type.FIRE: "set ships on fire, move on", Type.WRECK: "throw ships and wrecks"}
const TYPE_COLORS := {Type.DASH: Color(0.45, 0.88, 1.0), Type.REFLEX: Color(0.82, 0.6, 1.0),
	Type.HULL: Color(0.5, 1.0, 0.62), Type.FIRE: Color(1.0, 0.56, 0.3), Type.WRECK: Color(0.93, 0.84, 0.66)}
const PIP := 1.0           ## energy that Clean Cut, Near Miss, Spare Parts and Siphon give back
const MISS_REFUND := 1.0   ## Fast Recharge II: for a dash that hits nothing
const RED_LINE := 0.01      ## faster refill for each point of hull missing
const RED_LINE_MAX := 0.6
const IRON_PROW_SHARE := 0.3
const PASS_SAFE := 0.4     ## Slipstream: seconds nothing can hurt the player after slipping past a ship
## Damage of one hit of each damaging upgrade. The game code and the cards both read this,
## so the numbers shown are always the real ones. {d} in a description is this value.
## They are chosen by what they do to a gunboat (72 hull, crippled at 21) and a tether ship (48):
## a hit, or a full set of hits, has to kill or cripple one of them.
const DAMAGE := {&"ricochet": 40.0, &"shockwave": 18.0, &"burn_trail": 18.0, &"chain_reaction": 20.0, &"nova": 75.0,
	&"drop_charges": 35.0, &"magazine": 12.0, &"crossfire": 36.0, &"firebrand": 6.0, &"wildfire": 6.0,
	&"wreckage": 36.0, &"torn_plating": 36.0, &"powder_keg": 36.0, &"split": 24.0, &"fuel_leak": 6.0,
	&"momentum_plating": 12.0, &"wrecking_ball": 40.0,
	&"backdraft": 52.0, &"long_body": 30.0, &"tripwire": 24.0,
	&"crosscut": 40.0, &"turncoat": 51.0, &"flashover": 50.0}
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
const GLASS_COST := 30.0
const CHEAP_THRUST := 0.5      ## Crossfire
## Follow-Up: how long after a dash hit a thrust is free.
const FOLLOW_TIME := 0.3
## Wildfire: how far flames jump from a ship that dies burning.
const WILDFIRE_REACH := 5.0
## Boiler: faster refill for each burning ship. A burning boss counts as several.
const BOILER_STEP := 0.15
const BOILER_MOST := 0.6
const BOILER_BOSS := 4
const MELT_BONUS := 1.25       ## Meltdown: a perfect hit on something that burns
const KEG_REACH := 4.0         ## Powder Keg

## A card. "desc" says what to do and what happens, in two short sentences at most. The other numbers
## have their own places and are not repeated in it:
##  stat     the numbers line: damage, pips
##  range, time, stacks    the corners: how far, how long, how many at most
##  more     fine print for the details view. A drawback never goes there
## "ii" holds what is different on level II. "starter": it changes how the ship plays on its own, so the
## first fight of a run can offer it.
const CATALOGUE := {
	# --- Dash
	&"overcharge": {"name": "Overcharge", "type": Type.DASH, "rarity": "common", "max": 2, "from": "trial",
		"stat": "+25% perfect damage", "desc": "Your perfect hits deal more damage.",
		"ii": {"desc": "Perfect hits deal even more damage, and no other ship can cover the one you hit.",
			"more": "Some ships halve the damage to the ships near them."}},
	&"afterburners": {"name": "Afterburners", "type": Type.DASH, "rarity": "common", "max": 2, "from": "trial",
		"stat": "+25% dash length", "desc": "Your dash flies further, so you can start from a safer distance.",
		"ii": {"stat": "+15% dash length", "desc": "Your dash flies further, and stays strong almost to its end.",
			"more": "Full strength until 95% of the path."}},
	&"fast_recharge": {"name": "Fast Recharge", "type": Type.DASH, "rarity": "common", "max": 2, "from": "trial",
		"stat": "+25% refill", "desc": "Your energy refills faster, and starts again sooner after each use.",
		"more": "The pause after each use is 0.3 s shorter.",
		"ii": {"stat": "+1 pip", "desc": "A dash that hits no ship gives energy back.", "more": ""}},
	&"focus_lens": {"name": "Focus Lens", "type": Type.DASH, "rarity": "rare", "max": 2, "from": "trial",
		"stat": "Full strength for 70% of the path", "desc": "The full-strength part of your dash gets longer and wider.",
		"more": "Without this card it is 50% of the path. It also gets 0.8 m wider.",
		"ii": {"stat": "+45% at the sides", "desc": "Ships you clip with the side of your dash take full damage.",
			"more": "Without this card they take 55%."}},
	&"capacitor": {"name": "Capacitor", "type": Type.DASH, "rarity": "rare", "max": 1, "from": "trial",
		"stat": "+3 pips", "desc": "You can hold energy for one more dash."},
	&"glass_reactor": {"name": "Glass Reactor", "type": Type.DASH, "rarity": "rare", "max": 1,
		"stat": "+3 pips, -30 max hull", "desc": "You can hold energy for one more dash, but your hull gets smaller."},
	&"clean_cut": {"name": "Clean Cut", "type": Type.DASH, "rarity": "common", "max": 1,
		"stat": "+1 pip", "desc": "Land a perfect hit to get energy back.",
		"more": "Once a dash."},
	&"full_draw": {"name": "Full Draw", "type": Type.DASH, "rarity": "rare", "max": 1, "starter": true,
		"stat": "2.25x damage, +50% dash length",
		"desc": "Hold dash to stop and draw. Let go when the closing triangle meets your ship.",
		"more": "You have 0.35 s to let go. At any other moment it is a normal dash."},
	&"open_wound": {"name": "Open Wound", "type": Type.DASH, "rarity": "common", "max": 1, "starter": true, "stacks": "3 wounds",
		"stat": "+35% damage a wound",
		"desc": "Each perfect hit wounds a ship, and the next one hurts it more. A weak hit heals it."},
	&"crosscut": {"name": "Crosscut", "type": Type.DASH, "rarity": "common", "max": 1, "range": "4 m", "time": "2 s",
		"stat": "{d} damage", "desc": "Your dash leaves a line. Dash across it, and the crossing blows up."},
	&"skewer": {"name": "Skewer", "type": Type.DASH, "rarity": "common", "max": 1,
		"stat": "+2 m, +20% damage a ship", "desc": "Every ship your dash goes through makes that dash longer and stronger."},
	&"grudge": {"name": "Grudge", "type": Type.DASH, "rarity": "common", "max": 1, "time": "6 s",
		"stat": "Always a perfect hit", "desc": "The ship that last hurt you glows blue. Any dash hit on it is perfect.",
		"more": "Never a boss."},
	&"phantom_dash": {"name": "Phantom Dash", "type": Type.DASH, "rarity": "rare", "max": 1, "starter": true,
		"stat": "+50% of the dash's damage",
		"desc": "Ships you dash stay put. A phantom repeats your dash and hits them again.",
		"more": "It follows after 0.6 s."},
	&"shockwave": {"name": "Shockwave", "type": Type.DASH, "rarity": "rare", "max": 2, "range": "4.5 m",
		"stat": "{d} damage", "desc": "Every dash ends in a blast that pushes ships away.",
		"ii": {"range": "5.5 m", "desc": "The blast is bigger, and destroys enemy shots."}},
	&"crossfire": {"name": "Crossfire", "type": Type.DASH, "rarity": "rare", "max": 1, "from": "boss", "stacks": "2 drones",
		"stat": "{d} damage a drone, thrusts cost half",
		"desc": "Each thrust leaves a drone behind. When you dash, the drones dash to you.",
		"more": "Drones copy your trail, and your blast at half strength."},
	# --- Reflex
	&"dash_row": {"name": "Dash Row", "type": Type.REFLEX, "rarity": "rare", "max": 1, "from": "boss", "starter": true,
		"time": "0.6 s", "stacks": "3 dashes",
		"stat": "Half the energy", "desc": "Dash again right after a dash, and it costs less.",
		"more": "A dash always costs at least 1 pip in the end."},
	&"follow_up": {"name": "Follow-Up", "type": Type.REFLEX, "rarity": "rare", "max": 1, "starter": true,
		"stat": "Free thrust", "desc": "After a dash hit, your next thrust is free and slows time.",
		"more": "Thrust within 0.3 s of the dash, or during it to end it early."},
	&"siphon": {"name": "Siphon", "type": Type.REFLEX, "rarity": "common", "max": 1,
		"stat": "+1 pip", "desc": "Destroy a ship bigger than a swarmer to get energy back.",
		"more": "Once a dash."},
	&"bullet_time": {"name": "Bullet Time", "type": Type.REFLEX, "rarity": "rare", "max": 1, "after_boss": 2, "time": "{t} s",
		"stat": "Half speed, +0.4 s a kill",
		"desc": "Destroy a ship with a perfect hit to slow time. Your next dash ends it.",
		"more": "Swarmers do not count. You keep your own speed."},
	&"adrenaline": {"name": "Adrenaline", "type": Type.REFLEX, "rarity": "common", "max": 2, "time": "4 s", "stacks": "5 kills",
		"stat": "+6% speed and refill a kill", "desc": "Each kill makes you and your energy refill faster.",
		"more": "Big ships count double. Swarmers count half, and at most as one kill a dash.",
		"ii": {"stat": "+25% perfect damage", "desc": "With all kills counted, your perfect hits deal more damage."}},
	&"chain_reaction": {"name": "Chain Reaction", "type": Type.REFLEX, "rarity": "common", "max": 2, "range": "4 m",
		"stat": "{d} damage", "desc": "Ships destroyed by your dash or by a crash explode.",
		"ii": {"desc": "Ships destroyed by these explosions explode as well."}},
	&"near_miss": {"name": "Near Miss", "type": Type.REFLEX, "rarity": "rare", "max": 1, "starter": true, "range": "2 m", "time": "0.5 s",
		"stat": "+1 pip", "desc": "Dash or thrust close to an enemy shot to get energy back and slow time.",
		"more": "It pays once a dash, and once for each shot."},
	&"singularity": {"name": "Singularity", "type": Type.REFLEX, "rarity": "common", "max": 1, "range": "9 m", "time": "1.5 s",
		"stat": "", "desc": "Every ship your dash destroys leaves a gravity well that pulls ships together."},
	&"nova": {"name": "Chain Nova", "type": Type.REFLEX, "rarity": "rare", "max": 2, "range": "9 m",
		"stat": "{d} damage",
		"desc": "Every 5th kill in a chain pulls ships together and blasts them. Your ship shows the count.",
		"more": "A chain ends after 2 s without a kill. Big ships count double. Swarmers count half, and at most as one kill a dash. The blast reaches 6 m.",
		"ii": {"desc": "Every 3rd kill in a chain now sets it off."}},
	&"turncoat": {"name": "Turncoat", "type": Type.REFLEX, "rarity": "common", "max": 1, "range": "2 m",
		"stat": "{d} damage a shot", "desc": "Dash or thrust close to enemy shots to send them back at their shooter."},
	&"held_breath": {"name": "Held Breath", "type": Type.REFLEX, "rarity": "rare", "max": 1, "needs": [&"near_miss", &"follow_up", &"bullet_time"],
		"stat": "+50% damage", "desc": "Dash hits in slow time all land at its end, and harder. Dashing no longer ends it."},
	&"magazine": {"name": "Magazine", "type": Type.REFLEX, "rarity": "common", "max": 2, "starter": true, "stacks": "8 shots",
		"stat": "{d} damage a shot",
		"desc": "Dash or thrust through enemy shots to catch them. Your next perfect hit fires them.",
		"more": "The shots fly at the ship you hit. Spare ones fly at the nearest ships.",
		"ii": {"desc": "Any dash hit fires your shots, not only a perfect one."}},
	&"slipstream": {"name": "Slipstream", "type": Type.REFLEX, "rarity": "common", "max": 1, "range": "4.6 m", "time": "0.4 s",
		"stat": "Free thrust", "desc": "Thrust past a ship and the thrust is free. Nothing can hurt you for a moment.",
		"more": "The same ship counts again after 2 s."},
	&"long_nozzles": {"name": "Long Nozzles", "type": Type.REFLEX, "rarity": "common", "max": 1, "from": "trial",
		"stat": "+40% thrust length", "desc": "Your thrusts carry you further for the same energy."},
	# --- Hull
	&"iron_prow": {"name": "Iron Prow", "type": Type.HULL, "rarity": "common", "max": 1,
		"stat": "-70% shot damage", "desc": "Shots that hit the front of your ship hurt less. Face the danger."},
	&"reclaim": {"name": "Reclaim", "type": Type.HULL, "rarity": "rare", "max": 1, "starter": true, "time": "3 s",
		"stat": "+3 hull a hit", "desc": "Half of the hull a hit takes stays amber. Dash hits win it back."},
	&"red_line": {"name": "Red Line", "type": Type.HULL, "rarity": "common", "max": 1,
		"stat": "+10% refill per 10 hull", "desc": "The more hull you are missing, the faster your energy refills.",
		"more": "Up to +60%."},
	&"blood_price": {"name": "Blood Price", "type": Type.HULL, "rarity": "common", "max": 1, "starter": true,
		"stat": "8 hull, +40% dash damage",
		"desc": "Out of energy? Dash anyway: it costs hull and hits harder. Kill a big ship to win the hull back.",
		"more": "Any ship bigger than a swarmer counts. On a boss, tear off a part. It never takes your last 8 hull."},
	&"run_up": {"name": "Run-Up", "type": Type.HULL, "rarity": "rare", "max": 1, "starter": true, "time": "1 s",
		"stat": "+35% damage, 1 pip less", "desc": "Thrust, then dash: it hits harder, costs less, and shields cannot stop it."},
	&"reinforced_hull": {"name": "Reinforced Hull", "type": Type.HULL, "rarity": "common", "max": 2, "from": "trial",
		"stat": "+20 max hull", "desc": "Your hull gets bigger, and is repaired by as much.",
		"ii": {"stat": "+20 max hull, +8 hull a fight", "desc": "Your hull gets bigger again. Every fight you win repairs more of it."}},
	&"momentum_plating": {"name": "Momentum Plating", "type": Type.HULL, "rarity": "common", "max": 1, "starter": true,
		"stat": "{d} damage a touch", "desc": "When you fly fast, your sides and rear hurt the ships you touch, not you."},
	&"last_stand": {"name": "Last Stand", "type": Type.HULL, "rarity": "rare", "max": 1, "range": "9 m", "time": "1.4 s",
		"stat": "60 damage, 25% hull left",
		"desc": "Once per run, a fatal hit doesn't kill you. It sets off a blast and slows time."},
	# --- Fire
	&"firebrand": {"name": "Firebrand", "type": Type.FIRE, "rarity": "common", "max": 1, "starter": true, "time": "3 s",
		"stat": "{d} damage a second", "desc": "Perfect hits set ships on fire. Crashes spread the fire.",
		"more": "A boss burns for 12 s."},
	&"burn_trail": {"name": "Burning Wake", "type": Type.FIRE, "rarity": "rare", "max": 1, "starter": true, "time": "2 s",
		"stat": "{d} damage a second", "desc": "Your dash leaves a trail of fire. Ships inside it burn."},
	&"drop_charges": {"name": "Limpet Charge", "type": Type.FIRE, "rarity": "common", "max": 2, "starter": true, "range": "5.5 m", "time": "0.9 s",
		"stat": "{d} damage", "desc": "Your dash sticks a bomb on the first ship it hits.",
		"more": "A crash sets it off early. It hurts the ships around the carrier, or a boss that carries it.",
		"ii": {"stacks": "3 bombs", "desc": "Your dash sticks a bomb on every ship it hits."}},
	&"fuel_leak": {"name": "Fuel Leak", "type": Type.FIRE, "rarity": "common", "max": 1, "range": "2 m", "time": "5 s",
		"stat": "{d} damage a second", "desc": "Losing hull sets you ablaze. Dash or thrust past ships to set them on fire.",
		"more": "The fire does not hurt you. Ships burn for 3 s."},
	&"flashover": {"name": "Flashover", "type": Type.FIRE, "rarity": "common", "max": 1, "needs": [&"firebrand", &"burn_trail", &"fuel_leak"], "range": "4 m",
		"stat": "{d} damage", "desc": "Dash a burning ship, and its fire blows up.",
		"more": "It hurts that ship and the ones around it, and puts the fire out."},
	&"wildfire": {"name": "Wildfire", "type": Type.FIRE, "rarity": "common", "max": 1, "needs": [&"firebrand", &"burn_trail", &"fuel_leak"], "range": "5 m", "time": "3 s",
		"stat": "{d} damage a second", "desc": "A ship destroyed while it burns sets the ships around it on fire."},
	&"boiler": {"name": "Boiler", "type": Type.FIRE, "rarity": "common", "max": 1, "needs": [&"firebrand", &"burn_trail", &"fuel_leak"],
		"stat": "+15% refill a ship", "desc": "The more ships burn, the faster your energy refills.",
		"more": "Up to +60%. A burning boss counts as 4 ships."},
	&"meltdown": {"name": "Meltdown", "type": Type.FIRE, "rarity": "rare", "max": 1, "needs": [&"firebrand", &"burn_trail"],
		"stat": "+25% perfect damage", "desc": "Perfect hits hurt burning ships more, and their shields no longer stop you."},
	&"backdraft": {"name": "Backdraft", "type": Type.FIRE, "rarity": "rare", "max": 1, "from": "boss", "range": "9 m", "stacks": "5 hits",
		"stat": "{d} damage a jet", "desc": "Perfect hits heat up your ship. Once it is hot, your next dash ends in jets of fire.",
		"more": "6 jets, to all sides."},
	# --- Wreck
	&"wreckage": {"name": "Wreckage", "type": Type.WRECK, "rarity": "common", "max": 1, "starter": true, "time": "6 s",
		"stat": "{d} damage", "desc": "Ships you destroy leave wrecks. Dash through a wreck to send it flying.",
		"more": "Swarmers leave none. Wrecks stop shots. Parts torn off a boss last 12 s."},
	&"torn_plating": {"name": "Torn Plating", "type": Type.WRECK, "rarity": "common", "max": 1, "time": "6 s",
		"stat": "{d} damage, a plate per 15 hull", "desc": "Losing hull tears plates off your ship. Dash through a plate to send it flying.",
		"more": "A plate counts as a wreck, and stops shots."},
	&"wrecking_ball": {"name": "Wrecking Ball", "type": Type.WRECK, "rarity": "rare", "max": 1, "starter": true,
		"stat": "{d} damage a ram", "desc": "The first ship you dash sticks to your prow and rams every ship in the way.",
		"more": "Works up to frigate size. The ship flies on when the dash ends."},
	&"heavy_prow": {"name": "Heavy Prow", "type": Type.WRECK, "rarity": "common", "max": 2,
		"stat": "+30% throw, +30% crash damage", "desc": "Ships you dash are thrown harder and crash harder.",
		"ii": {"stat": "", "time": "1.5 s", "desc": "Perfect hits stun ships bigger than a swarmer.",
			"more": "Anchored ships too."}},
	&"ricochet": {"name": "Ricochet", "type": Type.WRECK, "rarity": "rare", "max": 2, "starter": true, "range": "12 m",
		"stat": "{d} damage a crash", "desc": "A ship you dash flies into another one. That one flies into a third.",
		"more": "Only ships on the side you threw towards.",
		"ii": {"desc": "The third ship flies on too, into a fourth."}},
	&"rubber_hull": {"name": "Rubber Hull", "type": Type.WRECK, "rarity": "rare", "max": 1, "starter": true, "stacks": "3 bounces",
		"stat": "+60% throw, -35% dash damage", "desc": "Ships you dash fly off harder and bounce off each other.",
		"more": "Every crash hurts both ships in full."},
	&"scrap_armor": {"name": "Scrap Armor", "type": Type.WRECK, "rarity": "common", "max": 2, "stacks": "3 plates",
		"stat": "-40% damage from a hit", "desc": "When a ship you threw crashes into another, you gain a plate. It softens one hit.",
		"ii": {"range": "5 m", "stat": "", "desc": "A breaking plate throws the ships around you away."}},
	&"tripwire": {"name": "Tripwire", "type": Type.WRECK, "rarity": "rare", "max": 1, "range": "3 m", "time": "6 s",
		"stat": "{d} damage, +40% dash length",
		"desc": "Thrust twice to string a wire. Dash through it to fly further and blow it up.",
		"more": "The thrusts must be within 6 s. The dash hits at full strength. Thrown ships set the wire off too."},
	&"spare_parts": {"name": "Spare Parts", "type": Type.WRECK, "rarity": "common", "max": 1, "needs": [&"wreckage", &"torn_plating"],
		"stat": "+1 pip", "desc": "Every wreck that appears gives you energy.",
		"more": "Once a dash."},
	&"powder_keg": {"name": "Powder Keg", "type": Type.WRECK, "rarity": "common", "max": 1, "needs": [&"wreckage", &"torn_plating", &"long_body"], "range": "4 m",
		"stat": "{d} damage", "desc": "Rocks and wrecks you send flying explode when they hit."},
	&"split": {"name": "Break", "type": Type.WRECK, "rarity": "rare", "max": 1, "needs": [&"wreckage", &"torn_plating", &"long_body"],
		"stat": "{d} damage a half", "desc": "Rocks and wrecks you send flying break in two. Both halves fly on at other ships."},
	&"long_body": {"name": "Long Body", "type": Type.WRECK, "rarity": "rare", "max": 1, "from": "boss", "time": "4 s",
		"stat": "{d} damage a plate", "desc": "Your dash leaves a wall of plates. Dash into a plate to send it flying.",
		"more": "The wall stops shots. Thrown ships crash into it."},
}


## One field of a card ("desc", "stat", "range"...) for the level the player would get, with the real
## numbers filled in. "" if the card has none.
static func text(id: StringName, field: String, owned: Dictionary) -> String:
	var after := owned.duplicate()
	after[id] = int(after.get(id, 0)) + 1
	return _filled(id, field, after)


## The same for a card at the level in `owned`.
static func _filled(id: StringName, field: String, owned: Dictionary) -> String:
	var inf: Dictionary = CATALOGUE[id]
	var plain := str(inf.get(field, ""))
	if int(owned.get(id, 0)) >= 2:
		plain = str(inf.get("ii", {}).get(field, plain))
	return plain.format({"d": roundi(hit_damage(id, owned)), "t": "%.1f" % BULLET_TIME})


static func name_of(id: StringName, level: int) -> String:
	return str(CATALOGUE[id].name) + (" II" if level >= 2 else "")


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


## How special a card is, which decides its frame: &"common", &"rare" or &"boss".
static func tier(id: StringName) -> StringName:
	return &"boss" if source(id) == "boss" else StringName(CATALOGUE[id].rarity)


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


## The pick after a sector boss: rare cards, at least two of them from the two paths the ship has
## most cards of.
static func roll_boss_reward(owned: Dictionary, rng: RandomNumberGenerator) -> Array[StringName]:
	var weight := {}
	for t: int in TYPES:
		weight[t] = count_of_type(owned, t) + 0.5 * rng.randf()   # chance decides between equal paths
	var paths := TYPES.duplicate()
	paths.sort_custom(func(a: int, b: int) -> bool: return weight[a] > weight[b])
	var out: Array[StringName] = []
	for t: int in [paths[0], paths[1], paths[0], paths[1]]:   # one of each, or two if the other has none
		var pool := _open_cards(owned, t, out, "rare")
		if out.size() < 2 and not pool.is_empty():
			out.append(pool[rng.randi() % pool.size()])
	for id in roll(3 - out.size(), owned, 1.0, rng, -1, out):
		out.insert(rng.randi() % (out.size() + 1), id)
	return out


## Everything of one rarity that can be offered to this ship.
static func _open_cards(owned: Dictionary, type: int, exclude: Array[StringName], rarity: String) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in CATALOGUE:
		var inf: Dictionary = CATALOGUE[id]
		if inf.rarity == rarity and (type < 0 or inf.type == type) and int(owned.get(id, 0)) < int(inf.max) \
				and not exclude.has(id) and source(id) == "" and is_unlocked(id) and fits(id, owned):
			out.append(id)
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
	var commons := _open_cards(owned, type, exclude, "common")
	var rares := _open_cards(owned, type, exclude, "rare")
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


## Everything an owned upgrade does in one text, fine print and second level included.
static func describe_owned(id: StringName, owned: Dictionary) -> String:
	var first := owned.duplicate()
	first[id] = 1
	var out := _in_full(id, first)
	if int(owned.get(id, 0)) >= 2:
		out += " Level II: " + _in_full(id, owned)
	return out


static func _in_full(id: StringName, owned: Dictionary) -> String:
	var facts: Array[String] = []
	var out: Array[String] = [_filled(id, "desc", owned)]
	for field: String in ["stat", "range", "time", "stacks"]:
		var fact := _filled(id, field, owned)
		if fact != "":
			facts.append(fact)
	if not facts.is_empty():
		out.append(", ".join(facts) + ".")
	var more := _filled(id, "more", owned)
	if more != "":
		out.append(more)
	return " ".join(out)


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
				return ["Refill", "%.2f" % player.energy.pip_time, "%.2f s a pip" % (player.energy.pip_time * 0.8)]
		&"long_nozzles":
			var reach := player.thrusters.speed * player.thrusters.duration
			return ["Thrust length", "%.1f" % reach, "%.1f m" % (reach * 1.4)]
		&"capacitor", &"glass_reactor":
			return ["Pips", str(player.energy.max_pips), str(player.energy.max_pips + int(DashEnergy.DASH))]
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


## The cards for the first fight of a run: starters, each from another path.
static func roll_starters(count: int, owned: Dictionary, rng: RandomNumberGenerator) -> Array[StringName]:
	var by_type := {}
	for id: StringName in CATALOGUE:
		if CATALOGUE[id].get("starter", false) and int(owned.get(id, 0)) == 0 and source(id) == "" and is_unlocked(id) and fits(id, owned):
			(by_type.get_or_add(type_of(id), []) as Array).append(id)
	var out: Array[StringName] = []
	var types: Array = by_type.keys()
	while out.size() < count and not types.is_empty():
		var pool: Array = by_type[types.pop_at(rng.randi() % types.size())]
		out.append(pool[rng.randi() % pool.size()])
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
			player.energy.max_pips += int(DashEnergy.DASH)
			player.energy.pips += DashEnergy.DASH
		&"fast_recharge":
			if level == 1:
				player.energy.pip_time *= 0.8
				player.energy.pause -= 0.3
		&"long_nozzles":
			player.thrusters.duration *= 1.4
		&"heavy_prow":
			if level == 1:
				player.hits.knockback *= 1.3
				Game.launch_damage_multiplier += 0.3
		&"glass_reactor":
			player.energy.max_pips += int(DashEnergy.DASH)
			player.energy.pips += DashEnergy.DASH
			player.hull.shrink(GLASS_COST)
		&"reinforced_hull":
			player.hull.grow(20.0)
		&"crossfire":
			player.bay.add_pair()
			player.thrusters.cost *= CHEAP_THRUST
