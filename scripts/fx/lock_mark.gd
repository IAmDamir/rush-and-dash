class_name LockMark
extends Node3D
## Three arrowheads turning around a ship marked by Target Lock, pointing at it.

const TURN := 2.4

var target: Enemy
var _age: float = 0.0
var _reach: float = 2.0
static var _material: StandardMaterial3D


static func put_on(ship: Enemy) -> LockMark:
	var m := LockMark.new()
	m.target = ship
	ship.add_child(m)
	return m


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _material == null:
		_material = ShipMeshes.make_glow_material(Color(1.0, 0.68, 0.25), 2.6)
	_reach = target.hit_radius() + 1.3
	for i in 3:
		var arm := Node3D.new()
		arm.rotation.y = TAU * float(i) / 3.0
		add_child(arm)
		var mi := MeshInstance3D.new()
		mi.name = "Tip"
		mi.mesh = ShipMeshes.wedge_mesh(0.95, 0.75, 0.12)
		mi.material_override = _material
		mi.position = Vector3(0.0, 0.4, _reach)
		arm.add_child(mi)
	_process(0.0)


func _process(delta: float) -> void:
	_age += delta
	global_position = target.get_global_transform_interpolated().origin
	rotation.y = _age * TURN
	# Snaps in from far out, then breathes.
	var k := 1.0 + 1.6 * maxf(1.0 - _age / 0.18, 0.0) + 0.07 * sin(_age * 9.0)
	scale = Vector3(k, 1.0, k)
	# It blinks before the mark runs out.
	visible = target.lock_left() > 1.5 or fmod(_age, 0.24) > 0.1
