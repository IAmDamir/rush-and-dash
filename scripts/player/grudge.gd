class_name Grudge
extends PlayerPart
## Grudge: the ship that last hurt this one glows blue for a while, and any dash hit on it is perfect.

const TIME := 6.0

var _target: Enemy = null
var _until: float = -1.0       ## Game.time


func hurt_by(ship: Enemy) -> void:
	if player.has_upgrade(&"grudge") == 0 or not is_instance_valid(ship) or ship.is_dead or ship.is_huge():
		return
	_target = ship
	_until = Game.time + TIME
	player.count("grudges")
	Sound.play(&"mark", ship.global_position)
	Fx.ring(player, ship.global_position, StateLook.DASH_BLUE, ship.hit_radius() + 2.0, 0.3)


func is_on(ship: Enemy) -> bool:
	return ship == _target and time_left() > 0.0


func time_left() -> float:
	return maxf(_until - Game.time, 0.0) if is_instance_valid(_target) and not _target.is_dead else 0.0
