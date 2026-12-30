class_name Trials
extends RefCounted
## The trials a run can offer, once a sector: a short test of one skill. The prizes are the plain
## numbers of the ship (damage, range, charge, hull), and they are won nowhere else.
## Passing gives a prize one level, a flawless try two.

const BONUS_SCRAP := 30        ## for a flawless try whose prize cannot rise any further

const ALL := {
	&"storm_run": {"name": "STORM RUN", "prizes": [&"fast_recharge"],
		"task": "Dash through %d rings",
		"goal": "Your energy does not refill. Each blue ring you dash through pays for the next dash. Lightning takes 1 pip.",
		"flawless": "never dash past a ring"},
	&"bullseye": {"name": "BULLSEYE", "prizes": [&"overcharge", &"focus_lens"],
		"task": "Land %d perfect hits in a row",
		"goal": "Land perfect hits in a row. A miss, a weak hit or a hit on you starts the row over.",
		"flawless": "never start over"},
	&"long_shot": {"name": "LONG SHOT", "prizes": [&"afterburners", &"long_nozzles"],
		"task": "Destroy %d swarmers",
		"goal": "Swarmers race across the arena. Destroy them before they get away.",
		"flawless": "let none get away"},
	&"hold_out": {"name": "HOLD OUT", "prizes": [&"reinforced_hull", &"capacitor"],
		"task": "Survive %d seconds",
		"goal": "Ships keep coming. Last until the time is up. The third hit on you ends it.",
		"flawless": "do not get hit"},
}


## What to do, in a few words and with the numbers of a sector.
static func task(id: StringName, sector: int) -> String:
	var needs: Array
	match id:
		&"storm_run": needs = StormRun.NEEDS
		&"bullseye": needs = Bullseye.NEEDS
		&"long_shot": needs = LongShot.NEEDS
		_: needs = HoldOut.SECONDS
	return str(ALL[id].task) % needs[clampi(sector, 0, needs.size() - 1)]


## A trial with something left to win, one the run has not seen yet if there is any.
## {trial, prize}, or {} when the ship has every prize.
static func roll(owned: Dictionary, seen: Array, rng: RandomNumberGenerator) -> Dictionary:
	var fresh: Array[Dictionary] = []
	var again: Array[Dictionary] = []
	for id: StringName in ALL:
		var open: Array = ALL[id].prizes.filter(func(p: StringName) -> bool: return _level(owned, p) < _most(p))
		if open.is_empty():
			continue
		var pick := {"trial": id, "prize": open[rng.randi() % open.size()]}
		(again if id in seen else fresh).append(pick)
	var pool := fresh if not fresh.is_empty() else again
	return {} if pool.is_empty() else pool[rng.randi() % pool.size()]


static func create(id: StringName) -> Trial:
	var trial: Trial
	match id:
		&"storm_run": trial = StormRun.new()
		&"bullseye": trial = Bullseye.new()
		&"long_shot": trial = LongShot.new()
		_: trial = HoldOut.new()
	trial.id = id
	return trial


## How many levels a try wins.
static func levels_won(prize: StringName, owned: Dictionary, flawless: bool) -> int:
	return mini(2 if flawless else 1, _most(prize) - _level(owned, prize))


## What a flawless try pays, in words.
static func flawless_prize(prize: StringName, owned: Dictionary) -> String:
	if levels_won(prize, owned, true) < 2:
		return "+%d scrap as well" % BONUS_SCRAP
	return Upgrades.name_of(prize, _level(owned, prize) + 2)


static func _level(owned: Dictionary, prize: StringName) -> int:
	return int(owned.get(prize, 0))


static func _most(prize: StringName) -> int:
	return int(Upgrades.info(prize).max)
