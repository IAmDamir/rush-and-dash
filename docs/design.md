# Rush & Dash: design decisions

Decided in the design talks of 30-31 December 2026. Numbers are first guesses until they are playtested.

| Part | State |
|---|---|
| Energy, paths, cards, rewards, stop choice | Built, then changed by the playtest: the next build wins where they differ |
| Ship order, boss rewards, unlockable ships, hidden links | Built |
| **Next build, parts 1 to 3** | Built, not playtested yet |
| End cards and glossary (part 4) | Decided, waits for a playtest of parts 1 to 3 |
| Boss fights, the open window, new ships, the Carrier | Decided direction, later |

# Next build

After the playtest of 31 December 2026. One commit per item or small group, so that each can be dropped.

## Part 1: fixes from the playtest

### HUD

- Energy: each dash is one unit of three pips set close together, with a clear gap to the next unit. A complete unit is bright, the pips of an incomplete one are a darker blue, empty pips are a dim gray-blue.
- Hull marks, each only with its card:
  - Red Line: the missing hull that speeds up the refill, orange.
  - Blood Price: the last 8 hull, which it can't spend, red.
  - Torn Plating: where the next plate comes off, a tan line.

### Bosses

- Strain does not fill while a boss is open, and starts at zero when it shuts. Today it can buckle right after an opening and be hurt twice in a row.
- Furnace: 2 clashes from its second stage on (1 today). It brings 4 swarmers in every stage, plus a gunboat from the second.

### Menus

- The Details button goes. What a player needs to know moves onto the card, the rest is cut. Two short sentences stay the limit.
- The stop choice shows a boss by its model, its name and one line about the fight, not by the card it leaves.

### Cards

- Bullet Time: a ship destroyed by the phantom of Phantom Dash counts, if the dash itself hit perfectly.

### Difficulty

| Stops | Ships per fight today | Target |
|---|:-:|:-:|
| 1 | 34 | 18, in 3 waves instead of 4; the first wave is only swarmers |
| 2-3 | 36-40 | 26-32 |
| 4-5 | 42-45 | Same |
| 7-11 | 37-45 | 46-52 |
| 13-17 | 50-60 | 56-70 |

In sector 3 the share of veterans (anchored, jinking, volatile) goes from 42% to about 60%. No more hull for ships.

### Rocks and wrecks

- Rocks stay for the whole fight. A new wave only adds the missing ones, and they drift in from the edge. Today every new wave removes all rocks and wrecks, even in flight.
- Wrecks and plates keep their full time when a wave starts.
- Swarmers stop nothing: thrown rocks, wrecks and plates fly through them and still hurt them. They don't count as one of the ships a rock can hit. Rocks still break after two bigger ships.
- Rocks bounce off the arena edge once at full speed, turning slightly toward the nearest ship. Rocks that come to rest near the edge drift back toward the middle. Ships still fall off. The rocks a boss throws keep their own rules.
- A rock deals 52 (48 today), so it cripples a gunboat.

## Part 2: path rework

| Path | Kills | Triggered by | Weak against |
|---|---|---|---|
| Dash | One, now | A perfect hit | Packs |
| Fire | Several, a bit later | A perfect hit lights them, deaths spread it | Anything urgent |
| Hull | Several, now | Losing hull, ramming | Big ships |
| Wreck | A whole pack, with ammunition nearby | Crashes, wrecks, hazards | Big ships, empty space |
| Reflex | One after another, nonstop | A direct kill | Whatever survives the dash |

Rules for cards:

- A card has to make you do your path's thing more often, or in a new way.
- A path's main cards react only to that path's trigger, and can be stronger for it. No set bonus.
- A few bridges stay: Dash and Fire share perfect hits, Hull and Fire meet in Fuel Leak, Hull and Wreck in Torn Plating.

### Dash

- **First Strike** (new, common, starter) replaces Skewer: a perfect hit on an undamaged ship deals 65% more. 99 from the front kills a gunboat and cripples an early frigate. From behind (double damage) it is 198: kills any frigate, cripples any cruiser.
- Open Wound is no longer a starter, and is only offered from sector 2: it saves a dash on cruisers and late frigates, and does nothing on a first hit.
- Shockwave moves to Hull.

### Reflex

- **Only direct kills count** for the kill chain, Siphon, Adrenaline, Chain Nova and Bullet Time:
  - Counts: a ship destroyed by the dash (or its phantom) or by a finishing touch, and a ship destroyed by the one you dashed.
  - Doesn't count: rocks, mines, wrecks, hazards, fire, blasts.
- **Siphon** becomes a starter: destroy a ship with your dash or a touch for 2 pips. Two swarmers count as one ship. Once per dash, and a dash still costs at least 1 pip. A dash that kills costs 1, so a full bar gives 4 dashes. This replaces the old rule that Siphon ignores swarmers.
- Near Miss and Turncoat go: early shots are too easy to dodge for close dodges to be fun. Magazine stays as the only card about shots, not as a starter, from sector 2.
- Starters: Siphon, Follow-Up.

### Hull

- Gets Shockwave, as a starter: a juggernaut's landing.
- Run-Up and Blood Price no longer add up: only the larger damage bonus counts.

### Fire

- Gets Chain Reaction. If the destroyed ship was burning, its explosion sets the ships around it on fire. On level I an explosion still never sets off the next one.
- Wildfire goes: Chain Reaction does its job.
- Limpet Charge goes.

### Wreck

- Heavy Prow goes. Ricochet (aim), Wrecking Ball (carry) and Rubber Hull (chaos) are enough ways to throw ships at each other.
- Crashes deal half damage to frigates and cruisers.

Pairs, so nobody balances one card without the others:

| Pair | Verdict |
|---|---|
| Dash + Fire, Fire + Wreck | Strong |
| Hull + Wreck, Fire + Hull, Reflex + Hull | Good |
| Dash + Reflex, Reflex + Wreck, Dash + Hull | Mixed |
| Dash + Wreck, Reflex + Fire | Clash |

Watch: Fire has three good partners.

## Part 3: hazards that bring chaos

Every normal fight has something to dash into. After stop 3, Swarm, Hunters and Armored Convoy have almost nothing today. **Blue means dash it.** Nothing goes off until the player dashes it or something thrown hits it. Things the player throws never hurt the player.

| Hazard | When dashed | Numbers | How often |
|---|---|---|---|
| Storm Buoy | Flies off, and its lightning stuns ships where it hits: no shots, dodges or shield | 4 ships, 2 s | 1-2 per wave |
| Wild Orb | Ricochets off ships, rocks and the arena edge | 14 damage a hit, 10 bounces | One every third wave |
| Hot rock, spat out by the vents | Hits like a rock and sets ships on fire | 52 damage, burns 3 s | 1-2 per wave |
| Elastic Knot | Bursts and flings nearby ships, which bounce off each other and the edge (like Rubber Hull; the two add up) | 8 m, 3 bounces, 5 s | 1-2 per wave |

They set each other off. They add up from sector to sector:

| Sector | You can dash into |
|---|---|
| Cloud Sea | Rocks, Storm Buoy, and the Wild Orb from stop 4 |
| Ember Reach | The same, plus hot rocks |
| The Loom | The same, plus the Elastic Knot |

- About 2 of them per wave, at most 6 at once and only one Wild Orb. The rocks a Rock Field brings come on top.
- Build the hot rock first: it is an existing rock plus fire.

# After a playtest of the next build

## Part 4: end cards and glossary

One card per path that pushes its fantasy to the limit.

| End card | Opened by any of | What it does |
|---|---|---|
| Perpetual Motion (Reflex) | Siphon, which it replaces | Destroy a ship with your dash or a touch to get back the energy you spent on it |
| All In (Dash) | Full Draw | Hold the draw longer for a stronger dash |
| Eternal Flame (Fire) | Firebrand, Burning Wake, Fuel Leak | Fires never go out, and jump to ships that come close. Numbers missing |
| Retaliation (Hull) | Shockwave, Reclaim, Blood Price | Being hit sets off a blast, twice as strong as Shockwave. Numbers missing |
| Landslide (Wreck) | Wreckage, Torn Plating | The arena throws in more to dash at. What you send flying knocks the next thing at a ship |

- Only after the first boss. If the player qualifies, one of the boss's three rare cards is an end card.
- They add to the build and replace nothing, except Siphon.
- A player can own two, from different paths.
- The game never hints at what leads to one. Once the player has it, the card says so: "Grew out of Siphon".
- Reflex and Dash have only one way in: they get a second end card first.

**Perpetual Motion:**

- Returns only the energy really spent on that ship, by every dash that hit it. Each dash comes back only once. Two swarmers pay back the dash that killed them.
- Cards from other paths deal 1/4 damage. Cards show the reduced numbers.
- Never offered together with Blood Price: dashing on an empty bar removes the only way it can fail.
- The one exception to "a dash costs at least 1 pip".
- On a boss, tearing off a part pays back the dashes spent on it.
- Too strong if Siphon and this card alone win a run comfortably. Then it pays back 2 of every 3 pips.

**All In:**

| Let go at | Energy | Damage |
|---|:-:|:-:|
| First close, 0.5 s | 3 pips | 135 |
| Second, 0.9 s | 4 pips | 195 |
| Third, 1.3 s | 5 pips | 282 |

A dash that hits nothing delays the refill to 1.5 s instead of 0.6. A hit has no penalty.

**Landslide:** one more hazard every 5 seconds, up to 9 at once and two Wild Orbs. Rocks keep bouncing off the edge until they break.

**Look:** larger and pointed, a double frame in the path's color, the path's theme moving behind the text. The other cards dim when one appears, it has its own sound, and it adds a visible part to the ship.

**Glossary**, from the main menu: all cards by path, filled in once they were offered. A row on top for the end cards: a dark shape in the path's color and one teasing line until found, then the card and the way the player got there. Other ways in stay question marks.

## The Carrier replaces the Lodestone

Direction only. Needs the open window first.

- So big that it fills one side of the arena. It is the army.
- Three hangars: swarmers, gunboats, tether ships. A gate turns blue just before it launches. Dash in, the slow-motion wave lifts the roof off, and the open window happens inside the hangar, among parked ships and fuel tanks to throw.
- The player breaks only two. The third keeps launching to the end, so they choose which enemy stays.
- Then a broadside with frigates down marked lanes, then the bridge: everything launches at once, with a cruiser.

# Decided before the playtest

Where this differs from the next build, the next build wins.

## Principles

- **The mouse hits, the keys dodge.** A thrust has only eight directions on a keyboard. A thrust card may reward when or where you thrust, but never asks you to hit something with it.
- **Every card has one price:** energy, risk, timing or a condition.
- **A second tier crosses a breakpoint or changes how you play.** Otherwise a new card is always better.
- **Drawbacks stay on the card.**

## Breakpoints

A ship at 30% hull or less is crippled, and one touch finishes it. A plain dash deals 60. The player has 80 hull.

| Ship | Hull | Damage to cripple |
|---|:-:|:-:|
| Swarmer (drone) | 12 | dies outright |
| Tether ship | 48 | 34 |
| Gunboat, mine layer | 72 | 51 |
| Frigate | 132, later 178 | 93, later 125 |
| Cruiser | 192, later 278 | 135, later 195 |

Only frigates and cruisers grow during a run.

## Energy

- Unit: a **pip**, 1/3 of a charge. A dash costs 3, a thrust costs 1. You start with 6; Capacitor makes it 9.
- Clean Cut and Spare Parts pay 1 pip, Siphon 2. Two swarmers pay 1 pip.
- Refunds stack, but each source pays at most 1 pip per dash (Siphon: 2).
- A dash always costs at least 1 pip in the end.
- Pips are shown on the cards and in the in-game HUD.

Target: **burst, then breathe.** The pause should still leave a dodge.

| Build | Dashes from a full bar | During the pause |
|---|:-:|---|
| No cards | 2 | Dodge and line up |
| Dash | 2-3 | Waits, on purpose |
| Hull | 2-3 | Shorter the more hurt it is |
| Fire | 2-3 | Fire keeps killing |
| Wreck | 3 | Throws land, wrecks pay back |
| Reflex | 4, or 7 with Capacitor | Stops only when the chain breaks |

### Swarmers and the kill chain

- Swarmers add at most 1 kill point per dash (half a point each), including those killed by blasts and crashes before the next dash. This covers Adrenaline and Chain Nova. Bigger ships are not limited: 1 point, or 2 for a frigate or cruiser.
- Any swarmer kill still keeps the chain from running out.
- Bullet Time: swarmers don't make slow time longer.

Every path has its own answer to an empty bar, so players choose how to earn energy, not whether to:

| Path | Answer |
|---|---|
| Dash | Clean Cut: hit perfectly |
| Reflex | Siphon: keep killing directly |
| Hull | Red Line, Blood Price: pay with hull |
| Fire | Boiler: keep ships burning |
| Wreck | Spare Parts: make wrecks |

To playtest first: the jump from 2 dashes to 4 when two refunds stack.

## Paths

- **Hull** is the juggernaut: damage taken becomes power.
- **Wreck**: everything is ammunition, alive or dead. It owns packs of small and medium ships.
- **Dash** owns frigates, cruisers and bosses.

Cards that move:

| Card | From | To |
|---|---|---|
| Ricochet, Rubber Hull, Scrap Armor | Hull | Wreck |
| Glass Reactor | Hull | Dash |
| Shockwave | Dash | Hull |
| Chain Reaction | Reflex | Fire |

### Starters and engines

- **Starters** change how you play. Only these are offered in the first fight.
- **Engines** make a starter pay off, and come later.

| Path | Starters | Engines |
|---|---|---|
| Dash | Full Draw, First Strike, Phantom Dash | Open Wound |
| Reflex | Siphon, Follow-Up, Dash Row (boss card, so never in the first reward) | Chain Nova, Bullet Time, Magazine |
| Hull | Reclaim, Momentum Plating, Run-Up, Blood Price, Shockwave | Red Line |
| Fire | Firebrand, Burning Wake | Chain Reaction |
| Wreck | Wreckage, Wrecking Ball, Ricochet, Rubber Hull | |

## Rewards and stop choice

- The first fight of a run offers three starters from three different paths.
- The path just taken is not offered at the next stop.
- The stop choice shows the reward, not the fight. Exceptions: a trial shows its task (kill X enemies, survive N seconds), and a boss shows itself.

## New and changed cards

| Card | Path | What it does |
|---|---|---|
| Grudge (new, common) | Dash | The ship that last hurt you glows blue for 6 s. Any dash hit on it is perfect. Never a boss. |
| Fuel Leak (new, common) | Fire | When you lose hull, your ship burns for 5 s. Ships you dash or thrust past within 2 m catch fire: 6 a second for 3 s. Also opens Boiler and Flashover. |
| Torn Plating (new, common) | Wreck | Every 15 hull lost tears off a plate that floats for 6 s. Dash through it to send it flying for 36. Counts as a wreck. |
| Run-Up (replaces Ramjet, rare) | Hull | Thrust, then dash within 1 s: the dash deals +35% damage (81, still kills a gunboat), costs 1 pip less and shields can't stop it. No boss gate. |
| Ricochet | Wreck | Flies only at ships on the side you threw towards. No nearest-ship fallback. |
| Blood Price (redesign, common) | Hull | Out of energy, you can still dash: it costs 8 hull and deals +40% damage. Destroying a ship bigger than a swarmer with that dash wins the hull back; on a boss, tearing off a part does. It can't kill you, and Reclaim can't win that hull back. |
| Chain Nova | Reflex | Same rule, but the ship shows the kill count, so the player can choose where the last kill lands. |
| Long Body | Wreck | Loses the +50% hazard damage. |
| Momentum Plating | Hull | Loses the slow-flying half. |

Watch: Torn Plating with Reclaim, in case players take hits on purpose.

### Second tiers

| Card II | Change |
|---|---|
| Chain Nova | Every 3rd kill instead of every 5th |
| Magazine | Any dash hit fires the shots, not only a perfect one |
| Scrap Armor | A breaking plate throws nearby ships away |
| Bullet Time | Folded into level I |
| Crossfire | Removed: the Dreadnought comes once a run, so it can't be reached |
| Ricochet, Chain Reaction, Adrenaline, Shockwave, trial cards | No change |

## Card layout

- **Top left:** range. **Top right:** how long the effect lasts. **Bottom left:** most stacks. **Bottom right:** rarity. Each has a small icon and stays empty if unused.
- **Middle, top to bottom:** path (small line), name, explanation, then the numbers (damage, damage per second, pips).
- **Text:** at most two short sentences, about 15 words: what you do, then what happens. No number is repeated from a corner or the numbers line. A number stays in the text only if the player acts on it.
- No details view: what a player needs is on the card.

### Texts for the heavy cards

| Card | Corners | Explanation | Numbers | Fine print (on the card if needed, else cut) |
|---|---|---|---|---|
| Crossfire | 2 drones | Each thrust leaves a drone behind. When you dash, the drones dash to you. | 36 damage a drone, thrusts cost half | Drones copy your trail, and your blast at half strength. |
| Long Body | 4 s | Your dash leaves a wall of plates. Dash into a plate to send it flying. | 30 damage a plate | The wall stops shots. Thrown ships crash into it. |
| Tripwire | 3 m, 6 s | Thrust twice to string a wire. Dash through it to fly further and blow it up. | 24 damage, +40% dash length | The thrusts must be within 6 s. The dash hits at full strength. Thrown ships set the wire off too. |
| Phantom Dash | | Ships you dash stay put. A phantom repeats your dash and hits them again. | +50% of the dash's damage | It follows after 0.6 s. |
| Follow-Up | | After a dash hit, your next thrust is free and slows time. | Free thrust | Thrust within 0.3 s of the dash, or during it to end it early. |
| Ricochet | 12 m | A ship you dash flies into another one. That one flies into a third. | 40 damage a crash | Only ships on the side you threw towards. |
| Rubber Hull | 3 bounces | Ships you dash fly off harder and bounce off each other. | +60% throw, -35% dash damage | Every crash hurts both ships in full. |
| Wrecking Ball | | The first ship you dash sticks to your prow and rams every ship in the way. | 40 damage a ram | Works up to frigate size. The ship flies on when the dash ends. |
| Blood Price | | Out of energy? Dash anyway: it costs hull and hits harder. Kill a big ship to win the hull back. | 8 hull, +40% dash damage | |
| Momentum Plating | | When you fly fast, your sides and rear hurt the ships you touch, not you. | 12 damage a touch | |
| Last Stand | 9 m, 1.4 s | Once per run, a fatal hit doesn't kill you. It sets off a blast and slows time. | 60 damage, 25% hull left | |

## Open problems, no decision yet

1. Difficulty is tuned to one player and a bot. Test with newcomers and consider an easier mode.

## Pitched, not confirmed

- Rewards of two cards from the path plus one that fits from elsewhere.
- No new starters from normal fights after two.
- Keep the ELITE mark on the stop choice.
- Long Body's hazard bonus as its own Wreck card.

## Enemies: ship order (built)

Decided on 31 December 2026. New ships arrive one at a time:

| When | New ship |
|---|---|
| First fight | Swarmer, gunboat |
| Later in sector 1 | Tether ship, then mine layer |
| Sector 2 | Frigate |
| Sector 3 | Cruiser |

## Boss rewards (built)

Decided on 31 December 2026. The bosses of sectors 1 and 2 pay all three, on top of today's repair and scrap:

1. **The ship grows:** +20 max hull and a visible new part on the ship. Always.
2. **The master's piece:** the boss's own card, always given, no choice. So it has to work alone, have no drawback and change how you play.
3. **One rare card:** pick 1 of 3, at least 2 of them from the two paths the player owns most of.

- No extra energy as a boss prize: three more pips would break the energy target.
- Watch the power: 2 extra cards and +40 hull before the last sector. Sector 3 may need to get harder.
- Pieces still to sort out: the Dreadnought drops Crossfire, a Dash card. The Weaver and the Lodestone drop nothing, because beating them ends the run.

## Unlockable ships (built: Mirror, Furnace, Wyrm)

Decided on 31 December 2026. The first time a player ever beats a master, they unlock a ship built around its piece, even if the run is lost later.

- The ship is picked before each run and starts with that piece on it.
- Each ship has slightly different stats, its own model and its own effects.
- Ships are different, not stronger: a new player with only the first ship must not be worse off. An unlocked ship could start with 60 hull instead of 80.
- The first fight still offers three starters.
- Beating the master whose piece the ship already carries gives a second rare card pick instead of a copy.

| Ship | Starts with |
|---|---|
| Core (from the start) | Nothing, the most hull |
| Mirror | Dash Row |
| Furnace | Backdraft |
| Wyrm | Long Body |
| Dreadnought, Weaver, Lodestone | Piece still to be designed |

## Hidden links between cards (built)

Links come from **shared events, not special pairs**: a card causes an event, and every card that listens reacts. The UI never points them out.

| Event | Caused by | Who reacts |
|---|---|---|
| You lose hull | Enemy hits, Blood Price | Fuel Leak, Torn Plating, Red Line |
| A wreck appears | Wreckage, Torn Plating, a broken Scrap Armor plate (new) | Spare Parts |
| Ships crash | Wreck cards | Scrap Armor, spreading fire |
| A ship dies burning | Fire cards, Fuel Leak | Chain Reaction |

Balance rules:

1. **No loops.** A link never gives back what started it. Reclaim can't return Blood Price's hull.
2. **Each card works alone.** The link is a bonus.
3. **A link adds about half a dash:** 30 damage, or 1 pip.
4. **Limits count per dash.**

## Boss fights: decided direction, not built

- **Killing ships brings the boss's clash sooner.** Kills never open the boss or tear off parts themselves: the clash still does that, then the dashes.
- **Each sector's bosses keep their own character:**
  - Sector 1 shows the clash and how boss fights work, with only a few ships.
  - Sector 2 adds chaos.
  - Sector 3 brings the whole army.
- Sectors 1 and 2: each kill skips one attack before the clash. Bosses there already bring 2 to 4 ships (`BossWing`), but killing them changes nothing yet.
- Sector 3 stays as it is: with the escort down, the Weaver and Lodestone already go straight to the clash, or almost.
- Only dashes tear parts off, and a chunk the player throws with a dash counts as that dash. Fire, blasts and ships dying nearby tear nothing off.

### The open window

Replaces today's chain of dashes, where time slows, nothing can hurt the player and every perfect hit is free.

1. **The clash sends out a slow-motion wave.** It clears shots, hazards and leftover ships from the screen, and the set pieces appear.
2. **Time stays slow for a moment**, so the player can look and plan.
3. **Then about 6 seconds of normal combat** at full speed: free flight, and the boss's remaining guns fire.

The set pieces are the same for every build:

- A full energy bar.
- 3 loose chunks of its guard, glowing blue like any rock that can be thrown.
- At least 3 swarmers.
- Each part torn off gives back a full dash (3 pips).

Rules:

- A part that was hit seals for about 1 second, not until the next opening.
- One dash can tear off a whole part. The half-part limit stays only on the core.
- Rough estimate for a sector 1 boss: about 3 parts per window without damage cards, all 3 or 4 with one strong hit per part.

Try it on the Dreadnought first. All numbers here are guesses.

Pitched, not confirmed:

- Practise any master already met from the menu, without a reward.

## New ships: decided, not built, not part of the ship order build

Three new ships, so that every sector brings something new. Build the Stalker first. Numbers are first guesses.

| Sector | New ships |
|---|---|
| 1 | Swarmer, gunboat, tether ship, mine layer |
| 2 | Frigate, Tug, Stalker |
| 3 | Cruiser, Scavenger |

- **Stalker** (48 hull): waits at the edge and lunges when the player's energy bar is empty. If it misses, it lies stunned. The question: keep a dodge, or empty the bar on purpose to bait it?
  - Its eyes brighten as the bar empties.
  - Its warning lasts over a second: after emptying the bar, the player needs about 1 s before a thrust is possible again.
- **Tug** (72 hull): drags a chain of three rocks that swings behind it. Dash into a rock and it breaks off and flies. The question: can you get past the swing and use its rocks yourself? It prepares the player for the Wyrms.
- **Scavenger**: feeds on ships that die near it, and grows. Destroyed, it throws out everything it ate as chunks the player can throw. The question: kill it first, fight away from it, or fatten it on purpose?
  - Only ships bigger than a swarmer feed it, and only within about 8 m.
  - Debris is pulled into it, and it visibly grows.

| Meals | Scavenger's hull | Its attack | Chunks when it dies |
|:-:|:-:|---|:-:|
| 0 | 48 | A few shots | 0 |
| 1 | 88 | A small ring | 1 |
| 2 | 128 | A bigger ring | 2 |
| 3 (most) | 168 | A full ring | 3 |

Dropped: the Mender, which repaired crippled ships. They don't live long enough to be repaired, and it would only hurt the builds that kill slowly.
