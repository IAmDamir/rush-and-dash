class_name RunUp
extends PlayerPart
## Run-Up: a dash soon after a thrust hits harder, costs less, and no shield stops it.

const TIME := 1.0              ## seconds after the thrust
const BONUS := 1.35
const DISCOUNT := 1.0          ## pips

var left: float = 0.0          ## seconds in which a dash still gets it
var is_on: bool = false        ## the dash that is flying has it


func is_ready() -> bool:
	return left > 0.0


func thrust_started() -> void:
	if player.has_upgrade(&"run_up") > 0:
		left = TIME


## Called once the dash is paid for.
func dash_started() -> void:
	is_on = is_ready()
	left = 0.0
	if is_on:
		player.count("run_ups")
		Fx.ring(player, player.global_position, StateLook.tint(&"run_up"), 3.6, 0.24)


func tick(delta: float) -> void:
	if not player.is_boosting:
		left = maxf(left - delta, 0.0)
