class_name DashTrail
extends MeshInstance3D
## The trace of a dash on the ground, along the path of the prow tip: a long triangle that starts in
## a point and ends in the wedge of the hull (dash_wake.gdshader). Its base is as wide as the lane
## where ships take full damage, and its white heart runs only where the dash is at full strength.
## Afterwards the point runs after the ship until the triangle has closed.

const WAKE: Shader = preload("res://shaders/dash_wake.gdshader")
const LINGER := 0.8

var ship: Node3D
var hull_length: float = 4.2
var weak: float = 0.45           ## strength at the very ends of a dash
var core: float = 1.2            ## half-width of the full-strength lane
var _legs: Array = []      # one Array of {pos, dir, strength, time} per straight part of a dash
var _drawing: bool = false
var _im := ImmediateMesh.new()
var _mats: Array[ShaderMaterial] = []     # one per leg on show: each closes at its own time
var _deep := Color(0.05, 0.25, 0.95)
var _hot := Color(0.3, 0.88, 1.0)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 10, 120))


## Other colors than the player's.
func paint(deep: Color, hot: Color) -> void:
	_deep = deep
	_hot = hot


## Starts a new straight part: a new dash, or a turn.
func begin_leg() -> void:
	_legs.append([])
	_drawing = true


func add_point(tip: Vector3, dir: Vector3, strength: float) -> void:
	if _drawing:
		_legs[-1].append({"pos": Vector3(tip.x, -0.35, tip.z), "dir": dir, "strength": strength, "time": Game.time})


func finish() -> void:
	_drawing = false


func _process(_delta: float) -> void:
	_im.clear_surfaces()
	while not _legs.is_empty() and not (_drawing and _legs.size() == 1):
		var old: Array = _legs[0]
		if old.is_empty() or Game.time - float(old[-1].time) > LINGER:
			_legs.pop_front()
		else:
			break
	for i in _legs.size():
		var pts: Array = _legs[i]
		if _drawing and i == _legs.size() - 1 and pts.size() >= 2:
			pts = _up_to_ship(pts)
		if pts.size() >= 2:
			var shown := _im.get_surface_count()
			_draw_leg(pts)
			if _im.get_surface_count() > shown:
				_dress(shown, 0.0 if _drawing and i == _legs.size() - 1 else (Game.time - float(pts[-1].time)) / LINGER)


func _dress(surface: int, age: float) -> void:
	while _mats.size() <= surface:
		var mat := ShaderMaterial.new()
		mat.shader = WAKE
		_mats.append(mat)
	var m := _mats[surface]
	m.set_shader_parameter("core", core)
	m.set_shader_parameter("deep", _deep)
	m.set_shader_parameter("hot", _hot)
	m.set_shader_parameter("age", clampf(age, 0.0, 1.0))
	_im.surface_set_material(surface, m)


## The ship is drawn slightly behind its physics position: end the wake at the visible prow.
func _up_to_ship(pts: Array) -> Array:
	var last: Dictionary = pts[-1]
	var dir: Vector3 = last.dir
	var tip := ship.get_global_transform_interpolated().origin + dir * hull_length * 0.5
	tip.y = -0.35
	var out: Array = []
	for i in pts.size():
		# Only the newest points can be ahead of the visible prow. In a turn older ones may
		# seem to be, because the way there was different.
		if i < pts.size() - 4 or (tip - (pts[i].pos as Vector3)).dot(dir) > 0.0:
			out.append(pts[i])
	out.append({"pos": tip, "dir": dir, "strength": last.strength, "time": last.time})
	return out


func _draw_leg(pts: Array) -> void:
	var total := 0.0
	for i in range(1, pts.size()):
		total += (pts[i].pos as Vector3).distance_to(pts[i - 1].pos)
	if total < 0.1:
		return
	var half := core * 1.45 + 0.1
	var along := 0.0
	var before: Vector3 = pts[0].pos
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for p: Dictionary in pts:
		var at: Vector3 = p.pos
		along += at.distance_to(before)
		before = at
		var strong := clampf((float(p.strength) - weak) / maxf(1.0 - weak, 0.01), 0.0, 1.0)
		var side := Geo.right_of(p.dir)
		for x: float in [-half, half]:
			_im.surface_set_color(Color(strong, 0.0, 0.0))
			_im.surface_set_uv(Vector2(x, along))
			_im.surface_set_uv2(Vector2(along / total, total - along))
			_im.surface_add_vertex(at + side * x)
	_im.surface_end()
