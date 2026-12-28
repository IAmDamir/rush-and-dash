class_name FireWave
extends Node3D
## The fire of a vent, pushed out by the player's dash: rolls ahead and burns the ships it meets.

const SPEED := 21.0
const REACH := 14.0
const RADIUS := 2.1
const DAMAGE := 42.0

var _dir: Vector3 = Vector3.FORWARD
var _gone: float = 0.0
var _hit: Dictionary = {}
var _flames: Array[MeshInstance3D] = []
var _spark_wait: float = 0.0
var _age: float = 0.0


static func roll(from: Node, at: Vector3, dir: Vector3) -> void:
	var w := FireWave.new()
	w._dir = dir
	w.position = Vector3(at.x, 0.0, at.z)
	from.get_tree().current_scene.add_child(w)
	w.reset_physics_interpolation()


func _ready() -> void:
	add_to_group("glows")
	rotation.y = atan2(-_dir.x, -_dir.z)
	for k in 5:
		var f := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.bottom_radius = 0.95 if k % 2 == 0 else 0.7
		cone.top_radius = 0.1
		cone.height = 2.6 if k == 2 else 1.9
		cone.radial_segments = 8
		f.mesh = cone
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(2.3, 1.0, 0.25, 0.7) if k % 2 == 0 else Color(2.6, 1.8, 0.7, 0.7)
		f.material_override = m
		var x := float(k - 2)
		# A crescent leaning into the way it rolls.
		f.position = Vector3(x * 0.85, 0.6, absf(x) * 0.7)
		f.rotation.x = -0.75
		add_child(f)
		_flames.append(f)


## Light thrown on the floor and the clouds, see EnvLighting.
func glow() -> Dictionary:
	return {"radius": 6.0, "color": Color(1.0, 0.5, 0.18), "energy": 0.6}


## Big ships burn part by part.
func _burn_boss(boss: Boss) -> void:
	for i in boss.burnable_points():
		var key := "part%d" % i
		var at := boss.point_position(i)
		if _hit.has(key) or at.distance_to(global_position) > RADIUS + boss.point_radius(i):
			continue
		_hit[key] = true
		Fx.number(self, at, DAMAGE, Color(1.0, 0.65, 0.3))
		Fx.flash(self, at, Color(1.0, 0.5, 0.2), 4.0, 8.0, 0.25)
		boss.burn_point(i, DAMAGE)


func _physics_process(delta: float) -> void:
	_age += delta
	_gone += SPEED * delta
	global_position += _dir * SPEED * delta
	var fade := smoothstep(REACH, REACH - 4.0, _gone)
	for k in _flames.size():
		_flames[k].scale = Vector3.ONE * maxf(fade * (1.0 + 0.2 * sin(_age * 34.0 + k * 1.9)), 0.05)
	_spark_wait -= delta
	if _spark_wait <= 0.0:
		_spark_wait = 0.07
		Fx.burst(self, global_position, Color(1.0, 0.55, 0.18), 5, 5.0, 0.2)
	if _gone >= REACH:
		queue_free()
		return
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e is Boss:
			_burn_boss(e as Boss)
			continue
		if e == null or e.is_dead or _hit.has(e.get_instance_id()):
			continue
		var off := e.global_position - global_position
		off.y = 0.0
		if off.length() > RADIUS + e.hit_radius() * 0.7:
			continue
		_hit[e.get_instance_id()] = true
		e.set_burning()
		Fx.number(self, e.global_position, e.shown_damage(DAMAGE), Color(1.0, 0.65, 0.3))
		Fx.flash(self, e.global_position, Color(1.0, 0.5, 0.2), 4.0, 8.0, 0.25)
		e.take_ram(DAMAGE, _dir * 15.0, &"vent")
