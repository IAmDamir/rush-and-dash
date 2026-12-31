class_name DashEnergy
extends PlayerPart
## The energy of the ship, in pips. A dash costs three, a thrust one. Energy is scarce: every use stops
## the refill for a moment, so a burst and then a pause pays more than spending all the time. Upgrades
## open other supplies.

## Something was pressed without enough energy.
signal denied
## Energy gained from something other than the slow refill.
signal refunded

const DASH := 3.0
## What one source (a card, or the swarmers) can give back per dash. Siphon gives more.
const PER_SOURCE := 1.0
## No card makes a dash cheaper than this, counting everything it gives back.
const LEAST := 1.0
## However many upgrades speed up the refill, together they never do more than this.
const FASTEST := 2.0

@export var max_pips: int = 6
@export var pip_time: float = 0.4            ## seconds per pip once it refills
@export var pause: float = 0.6               ## seconds without refill after every use

var is_cut_off: bool = false                 ## a trial: no refill at all
var pips: float                              ## 0..max_pips

var _wait: float = 0.0
var _budget: float = DASH - LEAST            ## what cards can still give back for the last dash
var _earned: Dictionary = {}                 ## source -> pips it gave back for the last dash


func _ready() -> void:
	pips = float(max_pips)


func has(amount: float) -> bool:
	return pips >= amount


## What a dash started now costs.
func dash_cost() -> float:
	return maxf(player.dash_row.cost() - (RunUp.DISCOUNT if player.run_up.is_ready() else 0.0), LEAST)


## With Blood Price, hull pays when the energy does not.
func can_dash() -> bool:
	return has(dash_cost()) or player.blood.can_pay()


func is_refilling() -> bool:
	return _wait <= 0.0 and not is_cut_off


## Every use of energy also stops the refill for a moment.
func spend(amount: float) -> void:
	pips = maxf(pips - amount, 0.0)
	_wait = pause


## Pays for a dash, and starts a new count of what may come back for it.
func spend_dash(cost: float) -> void:
	spend(cost)
	_budget = maxf(cost - LEAST, 0.0)
	_earned.clear()


func deny() -> void:
	denied.emit()
	Sound.play(&"empty")


func fill() -> void:
	pips = float(max_pips)


## Energy won outright: from a boss, or at the end of a fight.
func refund(amount: float) -> void:
	if amount <= 0.0 or player.is_dead or pips >= float(max_pips):
		return
	_add(amount)
	player.stats["refunded"] = snappedf(float(player.stats.get("refunded", 0.0)) + amount, 0.01)
	Sound.play(&"refund", null, -4.0)
	Fx.ring(player, player.global_position, Color(0.4, 0.95, 1.0), 2.4, 0.18)
	refunded.emit()


## Energy a card gives back. Different sources add up, each up to `most` a dash, and together they
## leave the dash its least cost.
func earn(amount: float, source: StringName, most: float = PER_SOURCE) -> void:
	var had := float(_earned.get(source, 0.0))
	var paid := minf(minf(amount, most - had), minf(_budget, float(max_pips) - pips))
	if paid <= 0.0 or player.is_dead:
		return
	_earned[source] = had + paid
	_budget -= paid
	refund(paid)


func tick(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	if not is_refilling() or pips >= float(max_pips):
		return
	# Slow motion makes the ship faster, not its refill.
	var rate := minf(player.reflexes.haste() * (1.0 + red_line()) * (1.0 + boiler()), FASTEST)
	if Game.is_focused() and player.has_combo(&"borrowed_time"):
		rate *= 2.0
	_add(delta * rate / pip_time)


## Red Line: the more hull is missing, the faster the refill. 0.3 = 30% faster.
func red_line() -> float:
	if player.has_upgrade(&"red_line") == 0:
		return 0.0
	return minf((player.hull.max_health - player.hull.health) * Upgrades.RED_LINE, Upgrades.RED_LINE_MAX)


## Boiler: the more ships burn, the faster the refill. 0.3 = 30% faster.
func boiler() -> float:
	if player.has_upgrade(&"boiler") == 0:
		return 0.0
	var fires := 0
	for e in Enemy.alive(self):
		if e.marks.is_burning():
			fires += Upgrades.BOILER_BOSS if e.is_huge() else 1
	return minf(fires * Upgrades.BOILER_STEP, Upgrades.BOILER_MOST)


func _add(amount: float) -> void:
	var dashes := int(pips / DASH)
	pips = minf(pips + amount, float(max_pips))
	if int(pips / DASH) > dashes:
		Sound.play(&"ready")   # enough for one more dash
