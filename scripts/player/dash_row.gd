class_name DashRow
extends PlayerPart
## Dash Row, taken from The Mirror: a dash right after the last one costs half, a few times in a row.

const WINDOW := 0.6
const MOST := 3
const COST := DashEnergy.DASH * 0.5

var left: float = 0.0          ## seconds in which the next dash is still cheap
var used: int = 0              ## cheap dashes of this row so far


func cost() -> float:
	return COST if is_on() else DashEnergy.DASH


func is_on() -> bool:
	return left > 0.0 and used < MOST


## Called before the dash is paid for.
func dash_started() -> void:
	if is_on():
		used += 1
		player.count("row_dashes")
		Fx.ring(player, player.global_position, StateLook.tint(&"dash_row"), 3.4, 0.22)
	else:
		used = 0
	left = 0.0


func dash_ended() -> void:
	if player.has_upgrade(&"dash_row") > 0 and used < MOST:
		left = WINDOW


func tick(delta: float) -> void:
	left = maxf(left - delta, 0.0)
