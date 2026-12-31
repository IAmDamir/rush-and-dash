class_name HotRock
extends FloatingRock
## A rock out of a fire vent. It hits like any other and sets what it hits on fire. A dash sends it off,
## and so does anything else that is thrown at it.

const FIRE := 3.0              ## seconds a ship burns
const CRUST := 0.8            ## size of the facets of its crust
const LAVA := Color(1.0, 0.42, 0.08)

var _lava: StandardMaterial3D
var _age: float = randf() * 9.0


func _ready() -> void:
	super()
	add_to_group("loose")


func _build() -> void:
	# A glowing stone, and over it the same one as a crust: every facet a little smaller, so that the
	# fire shows between them.
	var core := ShipMeshes.build_rock(_visual, radius)
	_lava = MeshKit.glow(LAVA, 1.8)
	core.material_override = _lava
	var faces := core.mesh.get_faces()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in range(0, faces.size(), 3):
		var middle := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		for k in 3:
			st.add_vertex(middle.lerp(faces[i + k], CRUST) * 1.05)
	st.generate_normals()
	var crust := MeshInstance3D.new()
	crust.mesh = st.commit()
	crust.material_override = MeshKit.stone(Color(0.2, 0.15, 0.16))
	crust.rotation = core.rotation
	_visual.add_child(crust)


func glow() -> Dictionary:
	if is_thrown():
		return {"radius": 5.0 + radius, "color": LAVA, "energy": 0.6}
	return super()


func _physics_process(delta: float) -> void:
	super(delta)
	if _gone:
		return
	_age += delta
	_lava.albedo_color = LAVA * (1.6 + 0.5 * sin(_age * 4.0))
	if is_thrown():
		Fx.burst(self, global_position, LAVA, 2, 5.0, 0.22)
	else:
		_look_out()


## Thrown ships knock it off as well. Other rocks do that by themselves, see FloatingRock.
func _look_out() -> void:
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and (e.is_flying() or e.is_wreck()) and Geo.to(global_position, e.global_position).length() < radius + e.hit_radius() + 0.4:
			_hit.clear()
			punt(Geo.flat(e.linear_velocity) if e.linear_velocity.length() > 1.0 else Geo.to(e.global_position, global_position))
			_hit[e.get_instance_id()] = true
			Game.count("hazards_set_off")
			return


func _smash(e: Enemy, to: Vector3, dir: Vector3) -> void:
	super(e, to, dir)
	Fx.burst(self, e.global_position, LAVA, 18, 12.0, 0.2)
	Fx.flash(self, e.global_position, LAVA, 5.0, 9.0, 0.3)
	e.marks.ignite(FIRE)


func _vanish() -> void:
	super()
	remove_from_group("loose")


func _half() -> FloatingRock:
	var half := (load("res://scenes/hazards/hot_rock.tscn") as PackedScene).instantiate() as FloatingRock
	half.radius = radius * 0.62
	return half
