class_name WarningLane
extends MeshInstance3D
## A strip on the floor that warns of an attack. Arrows run along it the way the attack comes.
##  red          danger
##  faint blue   this one takes a dash, later
##  blue         it can be broken now, from the right place
##  bright blue  a dash from where you are breaks it

const SHADER: Shader = preload("res://shaders/lane.gdshader")
const HEIGHT := -0.55
## How clearly a lane asks for a dash:
const MARKED := 0.4
const READY := 0.7
const NOW := 1.0

var arrows: bool = true

var _mat := ShaderMaterial.new()


static func put_on(parent: Node3D) -> WarningLane:
	var lane := WarningLane.new()
	parent.add_child(lane)
	return lane


func _init() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	mesh = plane
	_mat.shader = SHADER
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false


## `locked`: the attack comes any moment. `blue`: 0, or MARKED, READY, NOW.
func lay(from: Vector3, dir: Vector3, length: float, width: float, locked: bool, blue: float = 0.0) -> void:
	visible = true
	var mid := from + dir * length * 0.5
	var turn := Basis(Vector3.UP, Geo.yaw(dir)).scaled_local(Vector3(width, 1.0, maxf(length, 0.1)))
	global_transform = Transform3D(turn, Vector3(mid.x, HEIGHT, mid.z))
	var blink := 0.5 + 0.5 * sin(Game.time * (40.0 if locked else 14.0))
	var color := Color(1.6, 0.3, 0.14, (0.24 if locked else 0.12) + 0.12 * blink)
	if blue > 0.0:
		var c := StateLook.DASH_BLUE
		color = Color(c.r, c.g * 1.15, c.b * 1.5, 0.6 if blue >= NOW else (0.4 if blue >= READY else 0.2 + 0.05 * blink))
	_mat.set_shader_parameter("tint", color)
	_mat.set_shader_parameter("size", Vector2(width, length))
	_mat.set_shader_parameter("arrows", 1.0 if arrows else 0.0)
	# Counted from the far end, so the arrows do not jump while the attack eats up its lane.
	_mat.set_shader_parameter("run", length + Game.time * (22.0 if locked else 11.0))
