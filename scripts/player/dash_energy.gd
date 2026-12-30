class_name DashEnergy
extends PlayerPart
## Dash charges, a fraction at a time. Charges are scarce: every use stops the refill for a moment,
## so spending in one go and then pausing pays more than spending all the time. Upgrades open other
## supplies.

## Something was pressed without enough charge.
signal denied
## Charge gained from something other than the slow refill.
signal refunded

## The most charge that hits and kills can give back per dash, so no dash is ever free.
const REFUND_PER_DASH := 0.5
## However many upgrades speed up the refill, together they never do more than this.
const FASTEST := 2.0

@export var max_charges: int = 2
@export var recharge_time: float = 1.2       ## seconds per charge once it refills
@export var pause: float = 0.6               ## seconds without refill after every use

var is_cut_off: bool = false                 ## a trial: no refill at all
var charge: float                            ## 0..max_charges

var _wait: float = 0.0
var _budget: float = REFUND_PER_DASH         ## what hits and kills can still give back


func _ready() -> void:
	charge = float(max_charges)


func has(amount: float) -> bool:
	return charge >= amount


## What a dash started now costs.
func dash_cost() -> float:
	return player.dash_row.cost()


func can_dash() -> bool:
	return has(dash_cost())


func is_refilling() -> bool:
	return _wait <= 0.0 and not is_cut_off


## Every use of charge also stops the refill for a moment.
func spend(amount: float) -> void:
	charge = maxf(charge - amount, 0.0)
	hold_refill()


func hold_refill() -> void:
	_wait = pause


func deny() -> void:
	denied.emit()
	Sound.play(&"empty")


func fill() -> void:
	charge = float(max_charges)


## Charge earned by playing well, on top of the slow refill.
func refund(amount: float) -> void:
	if amount <= 0.0 or player.is_dead or charge >= float(max_charges):
		return
	_add(amount)
	player.stats["refunded"] = snappedf(float(player.stats.get("refunded", 0.0)) + amount, 0.01)
	Sound.play(&"refund", null, -4.0)
	Fx.ring(player, player.global_position, Color(0.4, 0.95, 1.0), 2.4, 0.18)
	refunded.emit()


## Refunds from hits and kills share one budget per dash.
func earn(amount: float) -> void:
	var paid := minf(amount, _budget)
	_budget -= paid
	refund(paid)


func renew_budget() -> void:
	_budget = REFUND_PER_DASH


func tick(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	if is_cut_off or not is_refilling() or charge >= float(max_charges):
		return
	# Slow motion makes the ship faster, not its refill.
	var rate := minf(player.reflexes.haste() * (1.0 + red_line()) * (1.0 + boiler()), FASTEST)
	if Game.is_focused() and player.has_combo(&"borrowed_time"):
		rate *= 2.0
	_add(delta * rate / recharge_time)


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
	var full := int(charge)
	charge = minf(charge + amount, float(max_charges))
	if int(charge) > full:
		Sound.play(&"ready")   # one more whole charge
