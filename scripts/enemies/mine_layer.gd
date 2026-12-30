class_name MineLayer
extends Enemy
## Wanders the arena keeping away from the player and drops mines behind it.

const MINE_SCENE: PackedScene = preload("res://scenes/enemies/mine.tscn")

@export var hull_radius: float = 1.4
@export var hull_height: float = 0.7
@export var move_speed: float = 4.5
@export var keep_away: float = 9.0
@export var drop_interval: float = 2.2
@export var max_mines: int = 6

var _waypoint: Vector3 = Vector3.ZERO
var _drop_timer: float = 0.0
var _mines: Array[Mine] = []


func _ready() -> void:
	super._ready()
	var shape := CylinderShape3D.new()
	shape.radius = hull_radius
	shape.height = hull_height
	$CollisionShape3D.shape = shape
	_drop_timer = drop_interval
	_pick_waypoint()


func _build_visual() -> void:
	var hull := ShipMeshes.build_mine_layer(visual, hull_radius, hull_height)
	look.hull_material = hull.material_override


func _pick_waypoint() -> void:
	var player := Game.player
	for attempt in 10:
		var a := randf() * TAU
		var r := randf_range(Game.ARENA_RADIUS * 0.3, Game.ARENA_RADIUS * 0.75)
		_waypoint = Vector3(cos(a) * r, 0.0, sin(a) * r)
		if not is_instance_valid(player) or _waypoint.distance_to(player.global_position) > keep_away:
			return


func _ai(delta: float) -> void:
	var to_wp := Geo.to(global_position, _waypoint)
	if to_wp.length() < 2.0:
		_pick_waypoint()
	var desired := to_wp.normalized() * move_speed
	var player := Game.player as Player
	if is_instance_valid(player) and not player.is_dead:
		var away := Geo.to(player.global_position, global_position)
		if away.length() < keep_away:
			desired += away.normalized() * move_speed * 1.2
	_steer(desired, 2.0)
	if linear_velocity.length() > 0.5:
		_face(global_position + linear_velocity, 2.5)

	_drop_timer -= delta * attack_rate()
	for i in range(_mines.size() - 1, -1, -1):
		if not is_instance_valid(_mines[i]) or _mines[i].exploded:
			_mines.remove_at(i)
	if _drop_timer <= 0.0:
		_drop_timer = drop_interval
		if _mines.size() < max_mines:
			_drop_mine()


func _drop_mine() -> void:
	var mine: Mine = MINE_SCENE.instantiate()
	get_tree().current_scene.add_child(mine)
	mine.global_position = global_position + global_basis.z * (hull_radius * 1.6)
	mine.global_position.y = 0.0
	mine.layer = self
	_mines.append(mine)
