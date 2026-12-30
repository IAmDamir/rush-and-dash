class_name BloodPrice
extends PlayerPart
## Blood Price: without the energy for a dash, hull pays for it. Such a dash hits harder, and the hull
## comes back if it destroys a ship bigger than a swarmer or tears a part off a boss.

const COST := 8.0
const BONUS := 1.4

var is_on: bool = false        ## hull paid for the last dash
var _owed: float = 0.0         ## hull that dash can still win back


## Never the last of the hull, and nothing takes hull in a trial.
func can_pay() -> bool:
	return player.has_upgrade(&"blood_price") > 0 and player.hull.health > COST and not player.hull.is_sparring


## True while a dash started now would cost hull.
func is_next() -> bool:
	return can_pay() and not player.energy.has(player.energy.dash_cost())


func pay() -> void:
	player.count("blood_dashes")
	player.hull.lose(COST)
	Sound.play(&"hurt", null, -8.0, 1.3)
	Fx.number(player, player.global_position, COST, StateLook.tint(&"bloodied"))
	Fx.ring(player, player.global_position, StateLook.tint(&"bloodied"), 3.6, 0.24)


func dash_started(paid_in_hull: bool) -> void:
	is_on = paid_in_hull
	_owed = COST if paid_in_hull else 0.0


## The dash destroyed a big enough ship, or tore off a part.
func win_back() -> void:
	if _owed <= 0.0:
		return
	player.hull.heal(_owed)
	_owed = 0.0
	player.count("blood_won_back")
	Sound.play(&"heal", null, -4.0, 1.2)
	Fx.ring(player, player.global_position, PlayerHull.COLOR, 3.6, 0.28)
