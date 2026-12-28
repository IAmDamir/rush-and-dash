class_name BurnTrail
extends Node3D
## Burning Wake upgrade: patches of fire left along a dash that burn ships inside them.

const LIFETIME := 2.0
const RADIUS := 1.3
const TICK := 0.25

var _patches: Array[Dictionary] = []   # {pos, age, node, mat}
var _tick: float = 0.0
static var _mesh: CylinderMesh


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _mesh == null:
		_mesh = CylinderMesh.new()
		_mesh.top_radius = RADIUS
		_mesh.bottom_radius = RADIUS
		_mesh.height = 0.05
		_mesh.radial_segments = 10


func add_patch(pos: Vector3) -> void:
	pos.y = -0.3
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(2.2, 0.9, 0.3, 0.8)
	mi.material_override = mat
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	mi.global_position = pos
	_patches.append({"pos": pos, "age": 0.0, "node": mi, "mat": mat})


func _physics_process(delta: float) -> void:
	for p in _patches:
		p.age += delta
		var k: float = 1.0 - p.age / LIFETIME
		(p.mat as StandardMaterial3D).albedo_color.a = 0.8 * k * (0.75 + 0.25 * sin(p.age * 25.0))
	while not _patches.is_empty() and float(_patches[0].age) >= LIFETIME:
		(_patches.pop_front().node as Node).queue_free()
	_tick -= delta
	if _tick > 0.0 or _patches.is_empty():
		return
	_tick = TICK
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead:
			continue
		for p in _patches:
			var d := e.global_position - (p.pos as Vector3)
			d.y = 0.0
			if d.length() < RADIUS + e.hit_radius() - 0.2:
				e.set_burning()
				e.take_damage(float(Upgrades.DAMAGE[&"burn_trail"]) * TICK, &"fire")
				Fx.burst(self, e.global_position, Color(1.0, 0.55, 0.2), 4, 5.0, 0.1)
				break
