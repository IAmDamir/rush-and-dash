class_name LongBody
extends PlayerPart
## Long Body, taken from The Wyrms: every dash leaves a row of plates along its path. They are rocks
## to everyone else, and the next dash through one sends it flying.

const SCENE: PackedScene = preload("res://scenes/hazards/scale_plate.tscn")
const MOST := 5
const SPACING := 2.3

var _from: Vector3 = Vector3.ZERO


func dash_started() -> void:
	_from = Geo.flat(player.global_position)


func dash_ended() -> void:
	if player.has_upgrade(&"long_body") == 0:
		return
	var way := Geo.to(_from, player.global_position)
	var gap := maxf(SPACING, way.length() / MOST)
	for i in mini(int(way.length() / gap), MOST):
		_shed(_from + way.normalized() * gap * i, way)


func _shed(at: Vector3, way: Vector3) -> void:
	for e in Enemy.alive(self):
		if Geo.to(at, e.global_position).length() < ScalePlate.SIZE + e.hit_radius() + 0.2:
			return   # nothing appears inside a ship
	var plate: ScalePlate = SCENE.instantiate()
	plate.radius = ScalePlate.SIZE
	plate.ship_damage = player.power(&"long_body")
	plate.rotation.y = Geo.yaw(way)
	plate.position = at
	get_tree().current_scene.add_child(plate)
	plate.reset_physics_interpolation()
	plate.let_through(player)
	for boss in Boss.all(self):
		plate.let_through(boss)
