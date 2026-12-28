class_name DashTrail
extends MeshInstance3D
## Wake drawn along the path of the prow tip while dashing. It shows how strong the dash
## is at every point: a thin dim line where it is weak, a bright lane with hard rails
## where it hits at full strength. The lane is as wide as the full-strength core, so it
## marks exactly where ships take full damage. Lingers briefly after the dash, then fades.

const LINGER := 0.45
const WEAK_HALF := 0.16
const RAIL := 0.14

var ship: Node3D
var hull_length: float = 4.2
var weak: float = 0.45           ## strength at the very ends of a dash
var core: float = 1.2            ## half-width of the full-strength lane
var weak_color := Color(0.2, 0.45, 0.95)
var strong_color := Color(0.45, 1.0, 1.0)
var _legs: Array = []      # one Array of {pos, dir, strength, time} per straight part of a dash
var _drawing: bool = false
var _im := ImmediateMesh.new()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 10, 120))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.7, 1.7, 1.7)
	material_override = mat


## Starts a new straight part: a new dash, or a ricochet.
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
			_draw_leg(pts)


## The ship is drawn slightly behind its physics position: end the wake at the visible prow.
func _up_to_ship(pts: Array) -> Array:
	var last: Dictionary = pts[-1]
	var dir: Vector3 = last.dir
	var tip := ship.get_global_transform_interpolated().origin + dir * hull_length * 0.5
	tip.y = -0.35
	var out: Array = []
	for p: Dictionary in pts:
		if (tip - (p.pos as Vector3)).dot(dir) > 0.0:
			out.append(p)
	out.append({"pos": tip, "dir": dir, "strength": last.strength, "time": last.time})
	return out


func _draw_leg(pts: Array) -> void:
	# Center glow: soft edges. Rails: thin hard lines, only where the dash is strong.
	for band in 4:
		_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for p: Dictionary in pts:
			var s := clampf((float(p.strength) - weak) / maxf(1.0 - weak, 0.01), 0.0, 1.0)
			var fade := clampf(1.0 - (Game.time - float(p.time)) / LINGER, 0.0, 1.0)
			# Widens sharply near full strength, so the sweet zone has a clear start and end.
			var open := smoothstep(0.55, 1.0, s)
			var half := lerpf(WEAK_HALF, core, open)
			var side := Vector3(-(p.dir as Vector3).z, 0.0, (p.dir as Vector3).x)
			var mid := weak_color.lerp(strong_color, open)
			mid.a = lerpf(0.3, 0.75, open) * fade
			var edge := Color(mid, 0.12 * open * fade)
			var a: Vector3 = p.pos
			var b: Vector3 = p.pos
			var ca := mid
			var cb := edge
			match band:
				0:
					b = a - side * half
				1:
					b = a + side * half
				_:
					var sgn := -1.0 if band == 2 else 1.0
					b = a + side * sgn * (half + RAIL)
					a = a + side * sgn * half
					ca = Color(strong_color.lerp(Color.WHITE, 0.5), open * fade)
					cb = ca
			_im.surface_set_color(ca)
			_im.surface_add_vertex(a)
			_im.surface_set_color(cb)
			_im.surface_add_vertex(b)
		_im.surface_end()
