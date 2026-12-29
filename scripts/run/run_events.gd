class_name RunEvents
extends RefCounted
## The small stories between fights: a question with two answers. The first one costs something
## and pays something, the second is always "no".

const IDS := ["derelict", "tinkerer", "beacon", "ion_storm"]
const DERELICT_SCRAP := 30
const DERELICT_DAMAGE := 15.0
const TINKERER_PRICE := 50
const STORM_DAMAGE := 20.0
const STORM_SCRAP := 20


static func pick(run: RunState) -> String:
	return IDS[run.rng.randi() % IDS.size()]


## What the screen shows: {title, text, options: [{label, desc, enabled}, ...]}
static func describe(id: String, run: RunState, player: Player) -> Dictionary:
	match id:
		"derelict":
			return _ask("DERELICT FREIGHTER",
				"A gutted freighter drifts in the clouds, its cargo bay still sealed. Cutting it open will be messy.",
				"Cut it open", "+%d scrap. Take %d hull damage." % [DERELICT_SCRAP, DERELICT_DAMAGE], "Fly on")
		"tinkerer":
			return _ask("BLACK-MARKET TINKERER",
				"A tinkerer in a patched-up skiff offers to bolt something experimental onto your hull. No refunds.",
				"Pay %d scrap" % TINKERER_PRICE, "Get a random rare upgrade. You have %d scrap." % run.scrap, "Decline",
				run.scrap >= TINKERER_PRICE)
		"beacon":
			return _ask("DISTRESS BEACON",
				"A beacon pings from a cloud bank. Could be survivors with something to trade. Could be bait.",
				"Answer it", "Fight an ambush. Win a rare upgrade pick.", "Ignore it")
	var prize := "Get Fast Recharge: charges refill 25% faster." if player.has_upgrade(&"fast_recharge") == 0 else "Get %d scrap." % STORM_SCRAP
	return _ask("ION STORM",
		"A charged storm front blocks the route. Riding through it would scorch the hull, but the charge could tune your capacitors.",
		"Ride it out", "Take %d hull damage. %s" % [STORM_DAMAGE, prize], "Go around")


static func _ask(title: String, text: String, yes: String, deal: String, no: String, can_pay: bool = true) -> Dictionary:
	return {"title": title, "text": text, "options": [
		{"label": yes, "desc": deal, "enabled": can_pay}, {"label": no, "desc": "Nothing happens."}]}


## The player said yes. Returns a line to show, "" if there is nothing to say.
static func accept(id: String, run: RunState, player: Player) -> String:
	match id:
		"derelict":
			run.add_scrap(DERELICT_SCRAP)
			player.hull.lose(DERELICT_DAMAGE)
		"tinkerer":
			run.scrap -= TINKERER_PRICE
			var found := Upgrades.roll(1, player.upgrades, 1.0, run.rng)
			if not found.is_empty():
				Upgrades.apply(player, found[0])
				return "%s: %s" % [Upgrades.info(found[0]).name, Upgrades.describe_owned(found[0], player.upgrades)]
		"ion_storm":
			player.hull.lose(STORM_DAMAGE)
			if player.has_upgrade(&"fast_recharge") == 0:
				Upgrades.apply(player, &"fast_recharge")
			else:
				run.add_scrap(STORM_SCRAP)
	return ""


## The beacon was bait: a short elite fight with a random upgrade type as the prize.
static func ambush(run: RunState) -> Dictionary:
	return {"kind": Encounters.FIGHTS[run.rng.randi() % Encounters.FIGHTS.size()], "elite": true,
		"reward": Upgrades.TYPES[run.rng.randi() % Upgrades.TYPES.size()]}
