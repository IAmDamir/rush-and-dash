class_name WarningLane
extends MeshInstance3D
## A strip on the floor that warns of an attack.
##  red          danger
##  faint blue   this one takes a dash
##  bright blue  now

const HEIGHT := -0.55

var _mat: StandardMaterial3D = null


static func put_on(parent: Node3D) -> WarningLane:
	var lane := WarningLane.new()
	parent.add_child(lane)
	return lane


func _init() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	mesh = plane
	_mat = MeshKit.light(Color.WHITE)
	material_override = _mat
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false


## `locked`: the attack comes any moment. `blue`: 0 to 1, how clearly it asks for a dash.
func lay(from: Vector3, dir: Vector3, length: float, width: float, locked: bool, blue: float = 0.0) -> void:
	visible = true
	var mid := from + dir * length * 0.5
	var turn := Basis(Vector3.UP, Geo.yaw(dir)).scaled_local(Vector3(width, 1.0, maxf(length, 0.1)))
	global_transform = Transform3D(turn, Vector3(mid.x, HEIGHT, mid.z))
	var blink := 0.5 + 0.5 * sin(Game.time * (40.0 if locked else 14.0))
	if blue > 0.0:
		var c := StateLook.DASH_BLUE
		_mat.albedo_color = Color(c.r, c.g * 1.15, c.b * 1.5, 0.55 if blue >= 1.0 else 0.27 + 0.07 * blink)
	else:
		_mat.albedo_color = Color(1.6, 0.3, 0.14, (0.24 if locked else 0.12) + 0.12 * blink)
