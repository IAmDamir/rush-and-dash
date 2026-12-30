class_name FurnaceWays
extends Node3D
## The floor around the Furnace while its fire builds up: one wedge for every open side, as far out
## as the player's dash reaches. Pale while the hatch is shut, blue while a dash gets in, and the
## wedge the player stands in shines brightest. It turns with the armor.

const WAITING := Color(1.0, 0.84, 0.62)
const DEPTH := -0.38
const EDGE := 0.3              ## width of the bright rim
const STEPS := 12

var _wedges: Array[MeshInstance3D] = []
var _mats: Array[StandardMaterial3D] = []
var _far: float = 0.0


## One wedge around every angle in `middles`, `halves` to both sides.
func build(middles: Array[float], halves: Array[float]) -> void:
	for i in middles.size():
		var mat := MeshKit.light(WAITING)
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var wedge := MeshInstance3D.new()
		wedge.material_override = mat
		wedge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wedge.rotation.y = -middles[i]
		wedge.position.y = DEPTH
		wedge.visible = false
		wedge.set_meta("half", halves[i])
		add_child(wedge)
		_wedges.append(wedge)
		_mats.append(mat)


## `open`: the sides that take a dash. `mine`: the one the player is at, or -1.
func show_ways(open: Array[bool], near: float, far: float, mine: int, blue: bool, now: bool) -> void:
	if absf(far - _far) > 0.1:
		_far = far
		for w in _wedges:
			w.mesh = _wedge(float(w.get_meta("half")), near, far)
	for i in _wedges.size():
		_wedges[i].visible = open[i]
		var strength := 0.34
		if blue:
			strength = 1.0 if now and i == mine else 0.62
		elif i == mine:
			strength = 0.5
		_mats[i].albedo_color = Color((StateLook.DASH_BLUE if blue else WAITING) * (1.2 if blue else 0.9), strength)


func hide_ways() -> void:
	for w in _wedges:
		w.visible = false


static func _wedge(half: float, near: float, far: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in STEPS:
		var a := lerpf(-half, half, float(k) / STEPS)
		var b := lerpf(-half, half, float(k + 1) / STEPS)
		_strip(tool, a, b, near, far - EDGE, 0.05, 0.42)
		_strip(tool, a, b, far - EDGE, far, 1.0, 1.0)
	return tool.commit()


static func _strip(tool: SurfaceTool, a: float, b: float, near: float, far: float, faint: float, strong: float) -> void:
	for corner: Array in [[a, near, faint], [b, near, faint], [b, far, strong], [a, near, faint], [b, far, strong], [a, far, strong]]:
		tool.set_color(Color(1.0, 1.0, 1.0, corner[2]))
		tool.set_normal(Vector3.UP)
		tool.add_vertex(Vector3(cos(corner[0]), 0.0, sin(corner[0])) * float(corner[1]))
