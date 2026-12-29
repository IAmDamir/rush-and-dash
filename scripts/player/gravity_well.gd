class_name GravityWell
extends Node3D
## Drags ships toward a spot. Singularity opens one where a dash killed something. A Chain Nova is
## a harder pull over a short time, with a blast at its end.

const RADIUS := 9.0
const PULL := 38.0
const LIFETIME := 1.5
const COLLAPSE_TIME := 0.55
const COLLAPSE_SPEED := 5.0     ## meters a second for each meter from the middle

var _life: float = LIFETIME
var _left: float = LIFETIME
var _reach: float = RADIUS
var _then: Callable                ## Chain Nova: what happens when it has pulled everything in
var _rings: Array[MeshInstance3D] = []


static func open(from: Node, at: Vector3) -> void:
	# One at a time: a newer kill moves the pull there.
	for n in from.get_tree().get_nodes_in_group("gravity_wells"):
		n.queue_free()
	var w := GravityWell.new()
	w.add_to_group("gravity_wells")
	w._start(from, at)


## Pulls every ship within `reach` to the middle, then calls `then`.
static func collapse(from: Node, at: Vector3, reach: float, then: Callable) -> void:
	var w := GravityWell.new()
	w._life = COLLAPSE_TIME
	w._left = COLLAPSE_TIME
	w._reach = reach
	w._then = then
	w._start(from, at)


func _start(from: Node, at: Vector3) -> void:
	from.get_tree().current_scene.add_child(self)
	global_position = Geo.flat(at)
	Fx.warp(global_position, _reach, -2.2, _life)   # the floor and the clouds sink in too
	Fx.flash(self, global_position, Color(0.7, 0.4, 1.0), 4.0, _reach, _life)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var torus := TorusMesh.new()
	torus.inner_radius = 0.95
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 4
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = torus
		var mat := MeshKit.light(Color(1.3, 0.7, 2.2, 0.0))
		mi.material_override = mat
		mi.position.y = -0.3
		add_child(mi)
		_rings.append(mi)


func _process(_delta: float) -> void:
	# Rings shrink toward the center, one after another.
	for i in _rings.size():
		var k := fposmod(_left * 1.6 + float(i) / 3.0, 1.0)
		if _then.is_valid():
			k = clampf(_left / _life + float(i) * 0.12, 0.0, 1.0)   # closes in once: the blast comes when it is shut
		var r := lerpf(0.4, _reach * (0.8 if not _then.is_valid() else 1.0), k)
		_rings[i].scale = Vector3(r, 0.3, r)
		var a := (1.0 - k) * minf(_left * 3.0, 1.0) if not _then.is_valid() else 1.0 - 0.5 * k
		(_rings[i].material_override as StandardMaterial3D).albedo_color.a = a * 0.8


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		if _then.is_valid():
			_then.call()
		return
	for e in Enemy.alive(self):
		if e.is_huge():
			continue
		var to := Geo.to(e.global_position, global_position)
		var d := to.length()
		if d > _reach + e.hit_radius():
			continue
		var weight := e.mass / sqrt(e.knockback_resistance)
		if _then.is_valid():
			e.marks.pull()
			e.throwing.lock_control(0.1)
			e.apply_central_force((to * COLLAPSE_SPEED - e.linear_velocity) * 12.0 * weight)
		elif d > 1.0:
			e.marks.pull()
			e.apply_central_force(to / d * PULL * weight)
