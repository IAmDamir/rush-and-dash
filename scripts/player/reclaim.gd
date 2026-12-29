class_name Reclaim
extends PlayerPart
## Reclaim: half of what a hit takes stays amber on the gauge for a moment. Dash hits win it back.

const SHARE := 0.5
const TIME := 3.0
const PER_HIT := 3.0

var amount: float = 0.0       ## hull that can still be won back
var left: float = 0.0


func tick(delta: float) -> void:
	if amount <= 0.0:
		return
	PlayerLook.warn_ending(left, delta)
	left -= delta
	if left <= 0.0:
		amount = 0.0


func hull_lost(lost: float) -> void:
	if player.has_upgrade(&"reclaim") == 0:
		return
	amount += lost * SHARE
	left = TIME


func dash_landed() -> void:
	if amount <= 0.0:
		return
	var back := minf(PER_HIT, amount)
	amount -= back
	player.hull.heal(back)
	player.stats["reclaimed"] = snappedf(float(player.stats.get("reclaimed", 0.0)) + back, 0.1)
	Sound.play(&"heal", null, -6.0, 1.3)
	Fx.ring(player, player.global_position, Color(1.0, 0.75, 0.3), 3.2, 0.22)
