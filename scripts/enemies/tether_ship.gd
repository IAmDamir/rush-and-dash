class_name TetherShip
extends Enemy
## Keeps its distance, shows an aiming line, then fires a harpoon. A hit tethers the
## player: slowed, pulled in, and dashes are weaker unless aimed at this ship.
## Killing it breaks the tether. While the player is held, every other ship attacks faster
## and nearby drones dive at once. It takes position behind mines, so the pull drags the
## player over them.

const HARPOON_SCENE: PackedScene = preload("res://scenes/enemies/harpoon.tscn")

@export var hull_radius: float = 1.0
@export var hull_height: float = 0.7
@export var move_speed: float = 5.5
@export var preferred_range: float = 12.0
@export var fire_interval: float = 4.5
@export var aim_time: float = 0.7
@export var harpoon_speed: float = 60.0
@export var tether_duration: float = 3.5

var _fire_timer: float = 0.0
var _aiming: bool = false
var _glow: StandardMaterial3D
var _aim_line: MeshInstance3D
var _tether_line: MeshInstance3D
var _tethered_player: Player = null
var _strafe_sign: float = 1.0
var _mine: Mine = null          ## the mine it hides behind
var _mine_wait: float = 0.0


func _ready() -> void:
	super._ready()
	add_to_group("tether_ships")
	var shape := CylinderShape3D.new()
	shape.radius = hull_radius
	shape.height = hull_height
	$CollisionShape3D.shape = shape
	_fire_timer = randf_range(1.5, fire_interval)
	_strafe_sign = 1.0 if randf() < 0.5 else -1.0
	_aim_line = _make_line(Color(0.45, 1.0, 0.35, 0.6), 0.07)
	_tether_line = _make_line(Color(0.5, 1.0, 0.4, 0.9), 0.09)


func _build_visual() -> void:
	var parts := ShipMeshes.build_tether_ship(_visual, hull_radius, hull_height)
	_hull_material = (parts[0] as MeshInstance3D).material_override
	_glow = parts[1]


func _make_line(color: Color, width: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, width, 1.0)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r * 2.0, color.g * 2.0, color.b * 2.0, color.a)
	mi.material_override = mat
	mi.top_level = true
	mi.visible = false
	# Drawn between interpolated positions every frame: no physics interpolation.
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return mi


func _process(_delta: float) -> void:
	var from := get_global_transform_interpolated().origin
	var player := Game.player as Player
	_aim_line.visible = _aiming and not is_dead and is_instance_valid(player)
	if _aim_line.visible:
		_place_line(_aim_line, from, player.get_global_transform_interpolated().origin)
	var tethered := is_instance_valid(_tethered_player) and _tethered_player.is_tethered_to(self)
	_tether_line.visible = tethered and not is_dead
	if _tether_line.visible:
		_place_line(_tether_line, from, _tethered_player.get_global_transform_interpolated().origin)


func _place_line(line: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	a.y = 0.3
	b.y = 0.3
	var length := a.distance_to(b)
	if length < 0.01:
		return
	var basis := Basis.looking_at(b - a, Vector3.UP)
	basis.z *= length   # stretch the box along its own length axis
	line.global_transform = Transform3D(basis, (a + b) * 0.5)


func _ai(delta: float) -> void:
	var player := Game.player as Player
	if not is_instance_valid(player) or player.is_dead:
		_aiming = false
		_steer(Vector3.ZERO, 2.0)
		return
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	var dir := to_player / maxf(dist, 0.001)
	var tangent := Vector3(-dir.z, 0.0, dir.x) * _strafe_sign
	var desired: Vector3
	if dist > preferred_range + 3.0:
		desired = dir * move_speed
	elif dist < preferred_range - 3.0:
		desired = (-dir + tangent * 0.5).normalized() * move_speed
	else:
		desired = tangent * move_speed * 0.6
	_mine_wait -= delta
	if _mine_wait <= 0.0:
		_mine_wait = 0.5
		_mine = _find_mine(player.global_position)
	if is_instance_valid(_mine) and not _mine.exploded:
		var out := _mine.global_position - player.global_position
		out.y = 0.0
		var spot := player.global_position + out.normalized() * preferred_range - global_position
		spot.y = 0.0
		desired = spot.limit_length(1.0) * move_speed * 1.2
	var flat := Vector3(global_position.x, 0.0, global_position.z)
	if flat.length() > Game.ARENA_RADIUS - 4.0:
		desired += -flat.normalized() * move_speed
	if _aiming:
		desired *= 0.2
	_steer(desired, 3.0)
	_face(player.global_position, 5.0)

	_fire_timer -= delta * (1.0 if _aiming else Game.threat_rate)
	if not _aiming and _fire_timer <= aim_time and not player.is_tethered():
		_aiming = true
		_glow.albedo_color = Color(0.45, 1.0, 0.35) * 4.0
	if _fire_timer <= 0.0:
		_fire_timer = fire_interval
		if _aiming:
			_fire(dir)
		_aiming = false
		_glow.albedo_color = Color(0.45, 1.0, 0.35) * 1.5


## The mine nearest to the player that a pull could drag them over.
func _find_mine(at: Vector3) -> Mine:
	var best: Mine = null
	if not teamwork():
		return best
	var best_d := preferred_range - 2.0
	for n in get_tree().get_nodes_in_group("mines"):
		var m := n as Mine
		if m == null or m.friendly or m.exploded:
			continue
		var d := m.global_position.distance_to(at)
		if d > 2.5 and d < best_d:
			best_d = d
			best = m
	return best


func _fire(dir: Vector3) -> void:
	var harpoon: Harpoon = HARPOON_SCENE.instantiate()
	Sound.play(&"harpoon", global_position)
	harpoon.velocity = dir * harpoon_speed
	harpoon.source = self
	harpoon.tether_duration = tether_duration
	get_tree().current_scene.add_child(harpoon)
	harpoon.global_position = global_position + dir * (hull_radius + 0.8)
	harpoon.look_at(harpoon.global_position + dir, Vector3.UP)
	harpoon.reset_physics_interpolation()


func on_tether_attached(player: Player) -> void:
	_tethered_player = player
	if is_instance_valid(_mine):
		_note_team("hooked_behind_mine")
	if teamwork():
		_note_team("hook_dive")
		_call_drones(player.global_position, 22.0, 4, 0.1, 0.12, Color(0.5, 1.0, 0.4))


## After a hit it always aims for the full time again, and never much later.
func _knocked() -> void:
	_aiming = false
	_fire_timer = clampf(_fire_timer, aim_time + 0.2, aim_time + 1.2)


func take_ram(damage: float, knockback: Vector3, cause: StringName = &"ram") -> bool:
	_aiming = false
	return super.take_ram(damage, knockback, cause)


func die(cause: StringName) -> void:
	_aim_line.visible = false
	_tether_line.visible = false
	if is_instance_valid(_tethered_player):
		_tethered_player.clear_tether(self)
	super.die(cause)
