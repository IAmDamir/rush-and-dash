class_name Upgrades
extends RefCounted
## The upgrade catalogue. Most upgrades change the dash. Each entry:
## name, description, rarity ("common"/"rare"), max stacks. Effects live in
## apply() and in the player code that checks `player.has_upgrade(id)`.

const CATALOGUE := {
	&"overcharge": {"name": "Overcharge", "rarity": "common", "max": 3,
		"desc": "Full-strength dash hits deal +40% damage."},
	&"focus_lens": {"name": "Focus Lens", "rarity": "rare", "max": 2,
		"desc": "The dash's full-strength zone is longer and wider."},
	&"afterburners": {"name": "Afterburners", "rarity": "common", "max": 2,
		"desc": "Dashes travel 25% further."},
	&"capacitor": {"name": "Capacitor", "rarity": "rare", "max": 2,
		"desc": "+1 dash charge."},
	&"fast_recharge": {"name": "Fast Recharge", "rarity": "common", "max": 2,
		"desc": "Dash charges refill 30% faster."},
	&"shockwave": {"name": "Shockwave", "rarity": "rare", "max": 2,
		"desc": "When a dash ends, a blast hits nearby ships for 25 damage and throws them back."},
	&"ricochet": {"name": "Ricochet", "rarity": "rare", "max": 2,
		"desc": "A dash kill bends the dash toward the next ship within 10 m."},
	&"burn_trail": {"name": "Burning Wake", "rarity": "rare", "max": 1,
		"desc": "Dashes leave a fire trail for 2 s that burns ships for 25 damage per second."},
	&"momentum_plating": {"name": "Momentum Plating", "rarity": "common", "max": 1,
		"desc": "Side contacts hurt you half as much, and at speed they hurt the enemy instead."},
	&"wingmen": {"name": "Wingmen", "rarity": "rare", "max": 2,
		"desc": "Two escort drones orbit you and ram ships they touch."},
	&"heavy_prow": {"name": "Heavy Prow", "rarity": "common", "max": 2,
		"desc": "+50% dash knockback. Ships you launch deal +50% crash damage."},
	&"thruster_blades": {"name": "Thruster Blades", "rarity": "rare", "max": 1,
		"desc": "Thruster sidesteps pass through ships and cut them for 30 damage."},
	&"reinforced_hull": {"name": "Reinforced Hull", "rarity": "common", "max": 3,
		"desc": "+25 max hull, and repair 25."},
	&"salvager": {"name": "Salvager", "rarity": "common", "max": 1,
		"desc": "Kills repair 1.5 hull. +25% scrap."},
}


static func info(id: StringName) -> Dictionary:
	return CATALOGUE.get(id, {})


## Up to `count` different upgrades the player can still take. `rare_chance` is the
## chance each pick comes from the rare pool (elite fights and shops raise it).
static func roll(count: int, owned: Dictionary, rare_chance: float, rng: RandomNumberGenerator) -> Array[StringName]:
	var commons: Array[StringName] = []
	var rares: Array[StringName] = []
	for id: StringName in CATALOGUE:
		if int(owned.get(id, 0)) >= int(CATALOGUE[id].max):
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
			player.dash_recharge_time *= 0.7
		&"heavy_prow":
			player.dash_knockback *= 1.5
			Game.launch_damage_multiplier += 0.5
		&"reinforced_hull":
			player.max_health += 25.0
			player.heal(25.0)
		&"wingmen":
			player.add_wingmen(2)
	player.refresh_signals()
