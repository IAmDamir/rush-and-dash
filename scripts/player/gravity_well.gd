class_name GravityWell
extends Node3D
## Singularity upgrade: drags ships toward the spot of a dash kill for a moment.

const RADIUS := 9.0
const PULL := 38.0
const LIFETIME := 1.5

var _left: float = LIFETIME
var _rings: Array[MeshInstance3D] = []


static func open(from: Node, at: Vector3) -> void:
	# One at a time: a newer kill moves the pull there.
	for n in from.get_tree().get_nodes_in_group("gravity_wells"):
		n.queue_free()
	var w := GravityWell.new()
	from.get_tree().current_scene.add_child(w)
	w.global_position = Vector3(at.x, 0.0, at.z)
	Fx.warp(w.global_position, RADIUS, -2.2, LIFETIME)   # the floor and the clouds sink in too
	Fx.flash(w, w.global_position, Color(0.7, 0.4, 1.0), 4.0, RADIUS, LIFETIME)


func _ready() -> void:
	add_to_group("gravity_wells")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var torus := TorusMesh.new()
	torus.inner_radius = 0.95
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 4
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.3, 0.7, 2.2, 0.0)
		mi.material_override = mat
		mi.position.y = -0.3
		add_child(mi)
		_rings.append(mi)


func _process(_delta: float) -> void:
	# Rings shrink toward the center, one after another.
	for i in _rings.size():
		var k := fposmod(_left * 1.6 + float(i) / 3.0, 1.0)
		var r := lerpf(0.4, RADIUS * 0.8, k)
		_rings[i].scale = Vector3(r, 0.3, r)
		var a := (1.0 - k) * minf(_left * 3.0, 1.0)
		(_rings[i].material_override as StandardMaterial3D).albedo_color.a = a * 0.8


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or e.is_huge():
			continue
		var to := global_position - e.global_position
		to.y = 0.0
		var d := to.length()
		if d > 1.0 and d < RADIUS:
			e.set_pulled()
			e.apply_central_force(to / d * PULL * e.mass / sqrt(e.knockback_resistance))
