class_name FuelLeak
extends PlayerPart
## Fuel Leak: after losing hull the ship burns for a while, and lights every ship it dashes or thrusts
## past. The fire never hurts the player.

const TIME := 5.0
const REACH := 2.0             ## between the two hulls

var left: float = 0.0
var _last: Vector3 = Vector3.ZERO
var _spark_wait: float = 0.0


func _ready() -> void:
	add_to_group("fires")


## See FireHum.
func fire_heat() -> float:
	return smoothstep(0.0, 0.5, left)


func hull_lost() -> void:
	if player.has_upgrade(&"fuel_leak") == 0:
		return
	left = TIME
	player.count("leaks")
	Sound.play(&"ignite")
	Fx.burst(player, player.global_position, StateLook.tint(&"burning"), 16, 9.0, 0.2)


## Called while the ship dashes or thrusts, after it moved. A ship still ahead is not passed yet.
func sweep() -> void:
	if left <= 0.0:
		return
	var at := player.global_position
	var way := Geo.to(_last, at).normalized()
	for e in Enemy.alive(self):
		var ship_at := Geo.flat(e.global_position)
		if (ship_at - at).dot(way) > e.hit_radius():
			continue
		var near := Geometry3D.get_closest_point_to_segment(ship_at, _last, at)
		if near.distance_to(ship_at) < REACH + player.hull_width * 0.5 + e.hit_radius():
			e.marks.ignite(EnemyMarks.FIRE_TIME)


func tick(delta: float) -> void:
	_last = Geo.flat(player.global_position)
	if left <= 0.0:
		return
	PlayerLook.warn_ending(left, delta)
	left -= delta
	_spark_wait -= delta
	if _spark_wait <= 0.0:
		_spark_wait = 0.08
		Fx.burst(player, player.global_position - player.get_forward() * 1.4, Color(1.0, 0.55, 0.2), 4, 4.0, 0.14)
