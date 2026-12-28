class_name ShipMeshes
extends RefCounted
## Procedural low-poly meshes for ships. Forward is -Z.


static func make_material(color: Color, emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.55
	mat.metallic = 0.25
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


static func make_glow_material(color: Color, energy: float = 2.5) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color * energy
	return mat


## Points of a wedge (triangular prism with a slightly smaller top face).
## Also used to build the matching convex collision shape.
static func wedge_points(length: float, width: float, height: float, top_inset: float = 0.75) -> PackedVector3Array:
	var tip := Vector3(0.0, 0.0, -length * 0.62)
	var rear_l := Vector3(-width * 0.5, 0.0, length * 0.38)
	var rear_r := Vector3(width * 0.5, 0.0, length * 0.38)
	var centroid := (tip + rear_l + rear_r) / 3.0
	var half := height * 0.5
	var pts := PackedVector3Array()
	for p: Vector3 in [tip, rear_l, rear_r]:
		pts.append(p + Vector3(0.0, -half, 0.0))
	for p: Vector3 in [tip, rear_l, rear_r]:
		var inset := centroid.lerp(p, top_inset)
		pts.append(inset + Vector3(0.0, half, 0.0))
	return pts


static func wedge_mesh(length: float, width: float, height: float, top_inset: float = 0.75) -> ArrayMesh:
	var p := wedge_points(length, width, height, top_inset)
	# Indices: bottom 0 tip, 1 rear_l, 2 rear_r; top 3 tip, 4 rear_l, 5 rear_r.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)  # flat shading
	var tris: Array[PackedInt32Array] = [
		PackedInt32Array([3, 5, 4]),  # top
		PackedInt32Array([0, 1, 2]),  # bottom
		PackedInt32Array([0, 3, 4]), PackedInt32Array([0, 4, 1]),  # left side
		PackedInt32Array([0, 2, 5]), PackedInt32Array([0, 5, 3]),  # right side
		PackedInt32Array([1, 4, 5]), PackedInt32Array([1, 5, 2]),  # rear
	]
	for t in tris:
		for i in t:
			st.add_vertex(p[i])
	st.generate_normals()
	var mesh := st.commit()
	_fix_winding(mesh)
	return mesh


## Makes every face point away from the mesh center, whatever the order above was.
static func _fix_winding(mesh: ArrayMesh) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var center := Vector3.ZERO
	for v in verts:
		center += v
	center /= float(verts.size())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in range(0, verts.size(), 3):
		var a := verts[i]
		var b := verts[i + 1]
		var c := verts[i + 2]
		var n := (b - a).cross(c - a)
		var face_center := (a + b + c) / 3.0
		# Godot uses clockwise winding for front faces, so the cross product points inward.
		if n.dot(face_center - center) > 0.0:
			st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
		else:
			st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
	st.generate_normals()
	mesh.clear_surfaces()
	st.commit(mesh)


## Builds the player's wedge ship under `parent`. Returns the hull MeshInstance3D.
static func build_player_ship(parent: Node3D, length: float, width: float, height: float,
		hull_color := Color(0.72, 0.76, 0.82), dark_color := Color(0.32, 0.35, 0.40), glow_color := Color(0.35, 0.85, 1.0)) -> MeshInstance3D:
	var hull_mat := make_material(hull_color)
	var dark_mat := make_material(dark_color)
	var glow := make_glow_material(glow_color, 3.0)

	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	hull.mesh = wedge_mesh(length, width, height)
	hull.material_override = hull_mat
	parent.add_child(hull)

	# Raised spine along the centerline.
	var spine := MeshInstance3D.new()
	spine.mesh = wedge_mesh(length * 0.7, width * 0.28, height * 0.6, 0.6)
	spine.position = Vector3(0.0, height * 0.55, length * 0.08)
	spine.material_override = dark_mat
	parent.add_child(spine)

	# Command tower near the rear.
	var tower := MeshInstance3D.new()
	var tower_mesh := BoxMesh.new()
	tower_mesh.size = Vector3(width * 0.22, height * 1.1, length * 0.14)
	tower.mesh = tower_mesh
	tower.position = Vector3(0.0, height * 0.95, length * 0.24)
	tower.material_override = hull_mat
	parent.add_child(tower)

	# Engine glow along the rear edge.
	for x: float in [-0.3, 0.0, 0.3]:
		var engine := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(width * 0.16, height * 0.45, 0.12)
		engine.mesh = em
		engine.position = Vector3(x * width, 0.0, length * 0.38 + 0.04)
		engine.material_override = glow
		parent.add_child(engine)

	# Prow highlight: the striking edge.
	var prow := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.35, 0.18, 0.6)
	prow.mesh = pm
	prow.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	prow.position = Vector3(0.0, height * 0.2, -length * 0.5)
	prow.material_override = make_glow_material(glow_color.lerp(Color.WHITE, 0.3), 1.6)
	parent.add_child(prow)
	return hull


## Builds the gunboat under `parent`. Returns [hull MeshInstance3D, muzzle MeshInstance3D].
static func build_gunboat(parent: Node3D, radius: float, height: float) -> Array:
	var hull_mat := make_material(Color(0.36, 0.30, 0.30))
	var accent := make_glow_material(Color(1.0, 0.35, 0.15), 2.2)

	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.8
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 6
	cyl.rings = 1
	hull.mesh = cyl
	hull.material_override = hull_mat
	parent.add_child(hull)

	var turret := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = radius * 0.35
	tm.bottom_radius = radius * 0.45
	tm.height = height * 0.6
	tm.radial_segments = 8
	turret.mesh = tm
	turret.position = Vector3(0.0, height * 0.75, 0.0)
	turret.material_override = make_material(Color(0.25, 0.22, 0.22))
	parent.add_child(turret)

	var barrel := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.18, 0.18, radius * 1.1)
	barrel.mesh = bm
	barrel.position = Vector3(0.0, height * 0.75, -radius * 0.6)
	barrel.material_override = make_material(Color(0.2, 0.18, 0.18))
	parent.add_child(barrel)

	# Glowing band around the hull, the enemy's color cue.
	var band := MeshInstance3D.new()
	var band_mesh := CylinderMesh.new()
	band_mesh.top_radius = radius * 1.02
	band_mesh.bottom_radius = radius * 1.02
	band_mesh.height = height * 0.18
	band_mesh.radial_segments = 6
	band.mesh = band_mesh
	band.material_override = accent
	parent.add_child(band)

	var muzzle := MeshInstance3D.new()
	var mm := SphereMesh.new()
	mm.radius = 0.28
	mm.height = 0.56
	muzzle.mesh = mm
	muzzle.position = Vector3(0.0, height * 0.75, -radius * 1.2)
	muzzle.material_override = make_glow_material(Color(1.0, 0.55, 0.2), 3.0)
	muzzle.scale = Vector3.ZERO
	parent.add_child(muzzle)
	return [hull, muzzle]


## Curved wall in front of a ship (forward is -Z), spanning +-half_angle.
static func shield_arc_mesh(radius: float, height: float, half_angle_deg: float, segments: int = 18) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := deg_to_rad(half_angle_deg)
	var y0 := -height * 0.5
	var y1 := height * 0.5
	for i in segments:
		var a0 := lerpf(-half, half, float(i) / segments)
		var a1 := lerpf(-half, half, float(i + 1) / segments)
		var p0 := Vector3(sin(a0) * radius, 0.0, -cos(a0) * radius)
		var p1 := Vector3(sin(a1) * radius, 0.0, -cos(a1) * radius)
		var q := [p0 + Vector3(0, y0, 0), p1 + Vector3(0, y0, 0), p1 + Vector3(0, y1, 0), p0 + Vector3(0, y1, 0)]
		for idx: int in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(q[idx])
	st.generate_normals()
	return st.commit()


## Shield frigate: long narrow hull, side pods, forward shield arc.
## Returns [hull MeshInstance3D, shield MeshInstance3D, shield StandardMaterial3D].
static func build_frigate(parent: Node3D, length: float, width: float, height: float, shield_radius: float, shield_half_angle: float) -> Array:
	var hull_mat := make_material(Color(0.33, 0.29, 0.36))
	var accent := make_glow_material(Color(0.75, 0.45, 1.0), 2.2)

	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	hull.mesh = wedge_mesh(length, width, height, 0.7)
	hull.material_override = hull_mat
	parent.add_child(hull)

	for side: float in [-1.0, 1.0]:
		var pod := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(width * 0.35, height * 0.9, length * 0.45)
		pod.mesh = pm
		pod.position = Vector3(side * width * 0.45, 0.0, length * 0.18)
		pod.material_override = make_material(Color(0.26, 0.23, 0.29))
		parent.add_child(pod)
		var light := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(width * 0.37, height * 0.18, length * 0.4)
		light.mesh = lm
		light.position = pod.position
		light.material_override = accent
		parent.add_child(light)

	var emitter := MeshInstance3D.new()
	var em := SphereMesh.new()
	em.radius = 0.22
	em.height = 0.44
	emitter.mesh = em
	emitter.position = Vector3(0.0, height * 0.5, -length * 0.35)
	emitter.material_override = accent
	parent.add_child(emitter)

	var shield := MeshInstance3D.new()
	shield.name = "Shield"
	shield.mesh = shield_arc_mesh(shield_radius, height * 1.8, shield_half_angle)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	smat.albedo_color = Color(0.7, 0.45, 1.0, 0.45)
	shield.material_override = smat
	shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(shield)
	return [hull, shield, smat]


## Small drone: a dark mini-wedge with a glowing nose.
## Returns [hull MeshInstance3D, eye MeshInstance3D].
static func build_drone(parent: Node3D, size: float) -> Array:
	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	hull.mesh = wedge_mesh(size * 2.0, size * 1.5, size * 0.6)
	hull.material_override = make_material(Color(0.75, 0.32, 0.22), Color(1.0, 0.3, 0.15), 0.35)
	parent.add_child(hull)
	var eye := MeshInstance3D.new()
	var em := SphereMesh.new()
	em.radius = size * 0.38
	em.height = size * 0.76
	em.radial_segments = 8
	em.rings = 4
	eye.mesh = em
	eye.position = Vector3(0.0, size * 0.25, -size * 0.6)
	eye.material_override = make_glow_material(Color(1.0, 0.4, 0.15), 2.5)
	parent.add_child(eye)
	return [hull, eye]


## Mine layer: wide flat hull with a glowing rear hatch. Returns the hull MeshInstance3D.
static func build_mine_layer(parent: Node3D, radius: float, height: float) -> MeshInstance3D:
	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.75
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 8
	cyl.rings = 1
	hull.mesh = cyl
	hull.scale = Vector3(1.0, 1.0, 1.3)
	hull.material_override = make_material(Color(0.34, 0.32, 0.24))
	parent.add_child(hull)
	var hatch := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(radius * 0.9, height * 0.5, 0.3)
	hatch.mesh = hm
	hatch.position = Vector3(0.0, 0.0, radius * 1.28)
	hatch.material_override = make_glow_material(Color(1.0, 0.8, 0.2), 2.2)
	parent.add_child(hatch)
	var dome := MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = radius * 0.35
	dm.height = radius * 0.4
	dm.is_hemisphere = true
	dome.mesh = dm
	dome.position = Vector3(0.0, height * 0.5, -radius * 0.2)
	dome.material_override = make_material(Color(0.25, 0.24, 0.2))
	parent.add_child(dome)
	return hull


## Spiked mine. Returns [body MeshInstance3D, light StandardMaterial3D].
static func build_mine(parent: Node3D, radius: float) -> Array:
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 10
	sm.rings = 5
	body.mesh = sm
	body.material_override = make_material(Color(0.22, 0.2, 0.2))
	parent.add_child(body)
	var spike_mesh := CylinderMesh.new()
	spike_mesh.top_radius = 0.0
	spike_mesh.bottom_radius = radius * 0.25
	spike_mesh.height = radius * 0.8
	spike_mesh.radial_segments = 5
	var spike_mat := make_material(Color(0.4, 0.38, 0.36))
	var dirs := [Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK,
		Vector3(1, 1, 1).normalized(), Vector3(-1, 1, -1).normalized(), Vector3(1, 1, -1).normalized(), Vector3(-1, 1, 1).normalized()]
	for d: Vector3 in dirs:
		var spike := MeshInstance3D.new()
		spike.mesh = spike_mesh
		spike.material_override = spike_mat
		spike.position = d * radius * 1.05
		spike.basis = Basis(Quaternion(Vector3.UP, d))
		parent.add_child(spike)
	var light := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = radius * 0.32
	lm.height = radius * 0.64
	light.mesh = lm
	light.position = Vector3(0.0, radius * 0.95, 0.0)
	var lmat := make_glow_material(Color(1.0, 0.2, 0.1), 0.5)
	light.material_override = lmat
	parent.add_child(light)
	return [body, lmat]


## Heavy cruiser: broad armored wedge, stacked superstructure, big rear engines,
## and a turret ring that glows before it fires. Returns [hull, ring StandardMaterial3D].
static func build_cruiser(parent: Node3D, length: float, width: float, height: float) -> Array:
	var hull_mat := make_material(Color(0.42, 0.30, 0.26))
	var dark := make_material(Color(0.28, 0.22, 0.2))
	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	hull.mesh = wedge_mesh(length, width, height, 0.8)
	hull.material_override = hull_mat
	parent.add_child(hull)
	for i in 3:
		var block := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(width * (0.42 - i * 0.1), height * 0.55, length * (0.3 - i * 0.06))
		block.mesh = bm
		block.position = Vector3(0.0, height * (0.6 + i * 0.5), length * (0.12 + i * 0.03))
		block.material_override = dark if i % 2 == 0 else hull_mat
		parent.add_child(block)
	var engine_glow := make_glow_material(Color(1.0, 0.5, 0.15), 2.8)
	for x: float in [-0.32, -0.12, 0.12, 0.32]:
		var e := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(width * 0.14, height * 0.55, 0.2)
		e.mesh = em
		e.position = Vector3(x * width, 0.0, length * 0.38 + 0.08)
		e.material_override = engine_glow
		parent.add_child(e)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = width * 0.22
	tm.outer_radius = width * 0.3
	tm.rings = 24
	tm.ring_segments = 6
	ring.mesh = tm
	ring.position = Vector3(0.0, height * 0.65, -length * 0.08)
	var ring_mat := make_glow_material(Color(1.0, 0.35, 0.15), 0.6)
	ring.material_override = ring_mat
	parent.add_child(ring)
	return [hull, ring_mat]


## Tether ship: small hull with a harpoon spike and a green glow. Returns [hull, glow material].
static func build_tether_ship(parent: Node3D, radius: float, height: float) -> Array:
	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	var cm := CylinderMesh.new()
	cm.top_radius = radius * 0.6
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 5
	cm.rings = 1
	hull.mesh = cm
	hull.material_override = make_material(Color(0.26, 0.32, 0.26))
	parent.add_child(hull)
	var spike := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.0
	sm.bottom_radius = 0.22
	sm.height = radius * 1.6
	sm.radial_segments = 4
	spike.mesh = sm
	spike.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	spike.position = Vector3(0.0, height * 0.3, -radius * 1.1)
	spike.material_override = make_material(Color(0.55, 0.6, 0.55))
	parent.add_child(spike)
	var glow_mat := make_glow_material(Color(0.45, 1.0, 0.35), 1.5)
	var band := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = radius * 1.03
	bm.bottom_radius = radius * 1.03
	bm.height = height * 0.2
	bm.radial_segments = 5
	band.mesh = bm
	band.material_override = glow_mat
	parent.add_child(band)
	return [hull, glow_mat]


## Irregular low-poly rock. Returns the MeshInstance3D.
static func build_rock(parent: Node3D, radius: float) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 1.6
	sm.radial_segments = 7
	sm.rings = 4
	var arrays := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# Jitter each distinct position the same way so the surface stays closed.
	var offsets := {}
	for i in verts.size():
		var key := verts[i].snapped(Vector3.ONE * 0.001)
		if not offsets.has(key):
			offsets[key] = randf_range(0.78, 1.15)
		verts[i] *= offsets[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in idx:
		st.add_vertex(verts[i])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = make_material(Color(0.42, 0.40, 0.48))
	mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	parent.add_child(mi)
	return mi


## A slab of armor bolted to a hull side. Pale and lit so it reads as "extra".
static func armor_plate(parent: Node3D, size: Vector3, pos: Vector3, yaw_deg: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = make_material(Color(0.78, 0.7, 0.58), Color(1.0, 0.75, 0.4), 0.25)
	mi.position = pos
	mi.rotation_degrees.y = yaw_deg
	parent.add_child(mi)
	return mi


## Dreadnought boss: a long armored wedge with stepped decks and four engines at the
## rear. Returns [hull, engines: Array[MeshInstance3D], side_light material, ring material].
static func build_dreadnought(parent: Node3D, length: float, width: float, height: float) -> Dictionary:
	var hull_mat := make_material(Color(0.36, 0.3, 0.34))
	var deck_mat := make_material(Color(0.26, 0.22, 0.27))
	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	hull.mesh = wedge_mesh(length, width, height, 0.78)
	hull.material_override = hull_mat
	parent.add_child(hull)
	_box(parent, Vector3(0.5, height * 0.5, length * 0.4), Vector3(0.0, height * 0.55, -length * 0.2), deck_mat)
	_box(parent, Vector3(width * 0.62, height * 0.6, length * 0.12), Vector3(0.0, height * 0.6, length * 0.38), deck_mat)
	_box(parent, Vector3(width * 0.3, height * 0.8, length * 0.07), Vector3(0.0, height * 1.1, length * 0.39), hull_mat)
	var points: Array[Vector3] = []
	var point_mats: Array[StandardMaterial3D] = []
	# Two gun batteries on sponsons at the flanks: left, then right.
	var gun_mats: Array[StandardMaterial3D] = []
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * width * 0.36, height * 0.35, length * 0.06)
		var pod_mat := make_material(Color(0.5, 0.33, 0.28))
		_box(parent, Vector3(1.5, height * 0.9, 3.4), at, pod_mat)
		var glow := make_glow_material(Color(1.0, 0.4, 0.2), 0.6)
		for k in 3:
			_box(parent, Vector3(0.9, 0.3, 0.35), at + Vector3(side * 0.95, 0.15, -1.1 + 1.1 * k), glow)
		points.append(at)
		point_mats.append(pod_mat)
		gun_mats.append(glow)
	# Two big engines at the stern: left, then right.
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * width * 0.3, height * 0.25, length * 0.5)
		_box(parent, Vector3(width * 0.3, height * 1.15, 1.8), at + Vector3(0.0, 0.0, -0.4), deck_mat)
		var nozzle := MeshInstance3D.new()
		var nm := CylinderMesh.new()
		nm.top_radius = width * 0.12
		nm.bottom_radius = width * 0.12
		nm.height = 0.5
		nm.radial_segments = 12
		nozzle.mesh = nm
		nozzle.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		nozzle.position = at + Vector3(0.0, 0.0, 0.7)
		var nozzle_mat := make_glow_material(Color(1.0, 0.6, 0.2), 3.0)
		nozzle.material_override = nozzle_mat
		parent.add_child(nozzle)
		points.append(at)
		point_mats.append(nozzle_mat)
	# The reactor core amidships, under two armor doors until phase 2.
	var core_at := Vector3(0.0, height * 0.6, length * 0.12)
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.15
	sphere.height = 2.3
	sphere.radial_segments = 20
	sphere.rings = 10
	core.mesh = sphere
	core.position = core_at
	var core_mat := make_glow_material(Color(1.0, 0.45, 0.15), 2.5)
	core.material_override = core_mat
	parent.add_child(core)
	points.append(core_at)
	point_mats.append(core_mat)
	var shell: Array = []
	for side: float in [-1.0, 1.0]:
		shell.append(_box(parent, Vector3(1.4, height * 1.5, 3.2), core_at + Vector3(side * 0.7, 0.15, 0.0), hull_mat))
	# Mortar turret on the foredeck: glows before shells.
	var turret := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.45
	tm.outer_radius = 0.75
	tm.rings = 24
	tm.ring_segments = 6
	turret.mesh = tm
	turret.position = Vector3(0.0, height * 0.95, -length * 0.16)
	var turret_mat := make_glow_material(Color(1.0, 0.35, 0.15), 0.5)
	turret.material_override = turret_mat
	parent.add_child(turret)
	return {"hull_mat": hull_mat, "gun_mats": gun_mats, "turret_mat": turret_mat, "core_mat": core_mat,
		"shell": shell, "points": points, "point_mats": point_mats}


## The Weaver's ships: a long double-ended needle through a turning hoop, with a glowing eye.
static func build_spindle(parent: Node3D, length: float, width: float, hull: Color, glow: Color) -> Dictionary:
	var hull_mat := make_material(hull)
	var dark := make_material(hull.darkened(0.62))
	var core_mat := make_glow_material(glow, 1.7)
	for end: float in [-1.0, 1.0]:
		var needle := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.02
		cone.bottom_radius = width * 0.3
		cone.height = length * (0.58 if end < 0.0 else 0.42)
		cone.radial_segments = 5
		cone.rings = 1
		needle.mesh = cone
		needle.material_override = hull_mat
		needle.rotation.x = PI * 0.5 * end
		needle.position.z = cone.height * 0.5 * end
		parent.add_child(needle)
	# Swept fins at the thick middle.
	for side: float in [-1.0, 1.0]:
		var fin := _box(parent, Vector3(width * 0.62, 0.1, 0.42), Vector3(side * width * 0.42, 0.0, 0.32), dark)
		fin.rotation.y = side * -0.5
	var hoop := Node3D.new()
	parent.add_child(hoop)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = width * 0.46
	torus.outer_radius = width * 0.58
	torus.rings = 8
	torus.ring_segments = 4
	ring.mesh = torus
	ring.rotation.x = PI * 0.5
	ring.material_override = dark
	hoop.add_child(ring)
	var eye := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = width * 0.27
	sphere.height = width * 0.54
	sphere.radial_segments = 12
	sphere.rings = 6
	eye.mesh = sphere
	eye.position.y = width * 0.2
	eye.material_override = core_mat
	parent.add_child(eye)
	return {"hull_mat": hull_mat, "core_mat": core_mat, "hoop": hoop}


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

