class_name DashTrail
extends MeshInstance3D
## The wake of a dash, drawn along the path of the prow tip: a white-hot cut that burns out into
## streaks (dash_wake.gdshader). It shows how strong the dash is at every point: thin where it is
## weak, a wide lane with hard edges where it hits at full strength. The lane is as wide as the
## full-strength core, so it marks exactly where ships take full damage.

const WAKE: Shader = preload("res://shaders/dash_wake.gdshader")
const LINGER := 0.8
const AROUND := 2.2            ## room beside the lane for the waves that peel off it
const TAPER := 1.6             ## meters over which a wake that starts at full strength opens

var ship: Node3D
var hull_length: float = 4.2
var weak: float = 0.45           ## strength at the very ends of a dash
var core: float = 1.2            ## half-width of the full-strength lane
var _legs: Array = []      # one Array of {pos, dir, strength, time} per straight part of a dash
var _drawing: bool = false
var _im := ImmediateMesh.new()
var _mat := ShaderMaterial.new()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 10, 120))
	_mat.shader = WAKE
	material_override = _mat


## Other colors than the player's.
func paint(deep: Color, hot: Color) -> void:
	_mat.set_shader_parameter("deep", deep)
	_mat.set_shader_parameter("hot", hot)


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
	_mat.set_shader_parameter("core", core)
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
			_draw_leg(pts)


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
	var half := core + AROUND
	var along := 0.0
	var before: Vector3 = pts[0].pos
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for p: Dictionary in pts:
		var at: Vector3 = p.pos
		along += at.distance_to(before)
		before = at
		var s := clampf((float(p.strength) - weak) / maxf(1.0 - weak, 0.01), 0.0, 1.0)
		# Widens sharply near full strength, so the sweet zone has a clear start and end.
		var open := lerpf(0.3, 1.0, smoothstep(0.55, 1.0, s)) * clampf(along / TAPER, 0.0, 1.0)
		var age := clampf((Game.time - float(p.time)) / LINGER, 0.0, 1.0)
		var side := Geo.right_of(p.dir)
		for x: float in [-half, half]:
			_im.surface_set_color(Color(open, age, 0.0))
			_im.surface_set_uv(Vector2(x, along))
			_im.surface_add_vertex(at + side * x)
	_im.surface_end()
