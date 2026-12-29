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


## Dreadnought boss: a long armored wedge with nine parts that can be torn off it.
## "parts": one entry each, in the order of Dreadnought.PARTS: {pos, nodes, glow}.
## "shells": armor over the second and third set of parts, blown off when a set is gone.
static func build_dreadnought(parent: Node3D, length: float, width: float, height: float) -> Dictionary:
	var hull_mat := make_material(Color(0.36, 0.3, 0.34))
	var deck_mat := make_material(Color(0.24, 0.2, 0.25))
	var plate_mat := make_material(Color(0.44, 0.37, 0.4))
	var pod_mat := make_material(Color(0.5, 0.33, 0.28))
	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	hull.mesh = wedge_mesh(length, width, height, 0.78)
	hull.material_override = hull_mat
	parent.add_child(hull)
	# A dark trench down the middle: the road a run takes from bow to stern.
	var top := height * 0.5
	_box(parent, Vector3(1.5, 0.12, length * 0.72), Vector3(0.0, top, -length * 0.02), deck_mat)
	_box(parent, Vector3(width * 0.7, height * 0.5, length * 0.08), Vector3(0.0, top, length * 0.3), deck_mat)
	var parts: Array[Dictionary] = []

	# Mortar turret on the foredeck.
	var at := Vector3(0.0, top, -length * 0.3)
	var glow := make_glow_material(Color(1.0, 0.35, 0.15), 0.6)
	var base := _cylinder(parent, 1.05, 1.2, 0.55, at + Vector3(0.0, 0.25, 0.0), pod_mat)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.5
	tm.outer_radius = 0.85
	tm.rings = 20
	tm.ring_segments = 6
	ring.mesh = tm
	ring.position = at + Vector3(0.0, 0.6, 0.0)
	ring.material_override = glow
	parent.add_child(ring)
	parts.append({"pos": at, "nodes": [base, ring], "glow": glow})

	# Two gun batteries on sponsons at the flanks: left, then right.
	for side: float in [-1.0, 1.0]:
		at = Vector3(side * width * 0.34, top * 0.7, length * 0.1)
		glow = make_glow_material(Color(1.0, 0.4, 0.2), 0.6)
		var nodes: Array = [_box(parent, Vector3(1.7, height * 0.9, 3.8), at, pod_mat)]
		for k in 3:
			nodes.append(_box(parent, Vector3(1.0, 0.34, 0.4), at + Vector3(side * 1.1, 0.2, -1.2 + 1.2 * k), glow))
		parts.append({"pos": at, "nodes": nodes, "glow": glow})

	# The bridge: a tower with a lit window band.
	at = Vector3(0.0, top, length * 0.235)
	glow = make_glow_material(Color(1.0, 0.8, 0.4), 1.6)
	parts.append({"pos": at, "glow": glow, "nodes": [
		_box(parent, Vector3(2.4, 0.9, 1.7), at + Vector3(0.0, 0.5, 0.0), hull_mat),
		_box(parent, Vector3(1.7, 0.8, 1.2), at + Vector3(0.0, 1.3, 0.0), pod_mat),
		_box(parent, Vector3(1.8, 0.2, 1.3), at + Vector3(0.0, 1.35, 0.0), glow)]})

	# Bow guns, under the bow plates at first.
	for side: float in [-1.0, 1.0]:
		at = Vector3(side * width * 0.15, top * 0.8, -length * 0.26)
		glow = make_glow_material(Color(1.0, 0.45, 0.2), 1.0)
		parts.append({"pos": at, "glow": glow, "nodes": [
			_box(parent, Vector3(1.0, 0.8, 2.0), at, pod_mat),
			_box(parent, Vector3(0.4, 0.34, 2.2), at + Vector3(0.0, 0.2, -1.4), glow)]})

	# Two big engines at the stern.
	for side: float in [-1.0, 1.0]:
		at = Vector3(side * width * 0.31, height * 0.2, length * 0.37)
		glow = make_glow_material(Color(1.0, 0.6, 0.2), 3.0)
		var nozzle := _cylinder(parent, width * 0.12, width * 0.12, 0.6, at + Vector3(0.0, 0.1, 1.15), glow)
		nozzle.rotation_degrees.x = 90.0
		parts.append({"pos": at, "glow": glow, "nodes": [
			_box(parent, Vector3(width * 0.28, height * 1.15, 2.1), at, deck_mat), nozzle]})

	# The reactor core amidships.
	at = Vector3(0.0, top, length * 0.05)
	glow = make_glow_material(Color(1.0, 0.45, 0.15), 2.5)
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.45
	sphere.height = 2.9
	sphere.radial_segments = 20
	sphere.rings = 10
	core.mesh = sphere
	core.position = at - Vector3(0.0, 0.35, 0.0)
	core.material_override = glow
	parent.add_child(core)
	parts.append({"pos": at, "nodes": [core], "glow": glow})

	var shells: Array = [[], []]
	for side: float in [-1.0, 1.0]:
		# Slanted bow plates and engine covers go first, the reactor doors last.
		var bow := _box(parent, Vector3(1.5, 0.35, length * 0.24), Vector3(side * width * 0.15, top + 0.35, -length * 0.28), plate_mat)
		bow.rotation.y = side * -0.14
		(shells[0] as Array).append(bow)
		(shells[0] as Array).append(_box(parent, Vector3(width * 0.32, 0.35, 2.6), Vector3(side * width * 0.31, height * 0.9, length * 0.35), plate_mat))
		(shells[1] as Array).append(_box(parent, Vector3(1.65, height * 1.3, 3.8), Vector3(side * 0.82, top + 0.35, length * 0.05), hull_mat))
	return {"hull_mat": hull_mat, "parts": parts, "shells": shells}


static func _cylinder(parent: Node3D, top: float, bottom: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = height
	cm.radial_segments = 12
	mi.mesh = cm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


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
	# The spool: a fat drum of glowing thread behind the hoop.
	var spool_glow := make_glow_material(glow, 1.3)
	var spool := Node3D.new()
	spool.position = Vector3(0.0, 0.05, length * 0.2)
	parent.add_child(spool)
	for k in 3:
		var disc := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = width * (0.42 if k == 1 else 0.5)
		dm.bottom_radius = dm.top_radius
		dm.height = 0.34 if k == 1 else 0.1
		dm.radial_segments = 14
		disc.mesh = dm
		disc.rotation.x = PI * 0.5
		disc.position.z = (float(k) - 1.0) * 0.26
		disc.material_override = spool_glow if k == 1 else dark
		spool.add_child(disc)
	var hoop_glow := make_glow_material(glow, 1.5)
	for k in 4:
		var stud := _box(hoop, Vector3(0.24, 0.24, 0.3), Vector3(cos(TAU * k / 4.0), sin(TAU * k / 4.0), 0.0) * width * 0.56, hoop_glow)
		stud.rotation.z = TAU * k / 4.0
	return {"hull_mat": hull_mat, "core_mat": core_mat, "hoop": hoop, "hoop_glow": hoop_glow,
		"spool": spool, "spool_glow": spool_glow, "eye": eye}


## The Furnace: a ribbed drum with a burning core, smokestacks and a fan, inside a ring of
## curved armor plates. "armor" is the part that turns.
static func build_furnace(parent: Node3D, ring: float, plates: int, half: float) -> Dictionary:
	var hull_mat := make_material(Color(0.4, 0.34, 0.33))
	var dark := make_material(Color(0.2, 0.17, 0.18))
	var core_mat := make_glow_material(Color(1.0, 0.5, 0.18), 1.6)
	var drum := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 1.75
	dm.bottom_radius = 2.05
	dm.height = 0.9
	dm.radial_segments = 12
	drum.mesh = dm
	drum.position.y = -0.35
	drum.material_override = hull_mat
	parent.add_child(drum)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var rib := _box(parent, Vector3(0.95, 0.75, 0.34), out * 1.55 + Vector3(0.0, 0.05, 0.0), dark)
		rib.rotation.y = -a
		if i % 2 == 0:
			var stack := MeshInstance3D.new()
			var sm := CylinderMesh.new()
			sm.top_radius = 0.24
			sm.bottom_radius = 0.3
			sm.height = 1.1
			sm.radial_segments = 8
			stack.mesh = sm
			stack.position = Vector3(cos(a + 0.52), 0.25, sin(a + 0.52)) * 1.6 + Vector3(0.0, 0.2, 0.0)
			stack.material_override = hull_mat
			parent.add_child(stack)
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.1
	sphere.height = 2.0
	sphere.radial_segments = 18
	sphere.rings = 9
	core.mesh = sphere
	core.position.y = 0.2
	core.material_override = core_mat
	parent.add_child(core)
	var fan := Node3D.new()
	fan.position.y = 1.15
	parent.add_child(fan)
	for i in 3:
		var blade := _box(fan, Vector3(1.9, 0.08, 0.2), Vector3.ZERO, dark)
		blade.rotation.y = PI * float(i) / 3.0
	var armor := Node3D.new()
	parent.add_child(armor)
	var plate_nodes: Array[Node3D] = []
	var plate_mats: Array[StandardMaterial3D] = []
	var plate_glows: Array[StandardMaterial3D] = []
	for i in plates:
		var plate := Node3D.new()
		armor.add_child(plate)
		var mat := make_material(Color(0.72, 0.68, 0.66))
		var trim := make_glow_material(Color(1.0, 0.5, 0.2), 1.2)
		var middle := TAU * float(i) / float(plates)
		var steps := 6
		for k in steps:
			var a := middle + lerpf(-half, half, (float(k) + 0.5) / float(steps))
			var out := Vector3(cos(a), 0.0, sin(a))
			var length := 2.0 * half * ring / float(steps) * 1.12
			var slab := _box(plate, Vector3(0.6, 1.15, length), out * ring, mat)
			slab.rotation.y = -a
		# Bright ends mark where the gaps begin.
		for end: float in [-1.0, 1.0]:
			var a := middle + half * end
			var cap := _box(plate, Vector3(0.8, 0.3, 0.16), Vector3(cos(a), 0.2, sin(a)) * ring, trim)
			cap.position.y = 0.5
			cap.rotation.y = -a
		plate_nodes.append(plate)
		plate_mats.append(mat)
		plate_glows.append(trim)
	# Fuel cells on arms below the plates: bare once the plates are gone.
	var cells: Array[Node3D] = []
	var cell_glows: Array[StandardMaterial3D] = []
	for i in plates:
		var a := TAU * float(i) / float(plates)
		var out := Vector3(cos(a), 0.0, sin(a))
		var arm := _box(armor, Vector3(ring * 0.8, 0.3, 0.4), out * ring * 0.45 + Vector3(0.0, -0.3, 0.0), dark)
		arm.rotation.y = -a
		var cell := Node3D.new()
		cell.position = out * ring * 0.82
		cell.rotation.y = -a
		armor.add_child(cell)
		var tank := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.6
		tm.bottom_radius = 0.6
		tm.height = 2.0
		tm.radial_segments = 10
		tank.mesh = tm
		tank.rotation.x = PI * 0.5
		tank.material_override = hull_mat
		cell.add_child(tank)
		var glow := make_glow_material(Color(1.0, 0.5, 0.18), 1.6)
		_box(cell, Vector3(0.5, 0.16, 1.5), Vector3(0.0, 0.6, 0.0), glow)
		for end: float in [-1.0, 1.0]:
			_box(cell, Vector3(1.35, 1.35, 0.16), Vector3(0.0, 0.0, end * 0.75), dark)
		cells.append(cell)
		cell_glows.append(glow)
	return {"hull_mat": hull_mat, "core_mat": core_mat, "core": core, "fan": fan, "armor": armor,
		"plates": plate_nodes, "plate_mats": plate_mats, "plate_glows": plate_glows, "cells": cells, "cell_glows": cell_glows}


## The Wyrm's engine: a split armored prow with two horns over a burning boiler. Faces -Z.
static func build_wyrm_head(parent: Node3D) -> Dictionary:
	var hull_mat := make_material(Color(0.55, 0.47, 0.42))
	var dark := make_material(Color(0.22, 0.18, 0.18))
	var core_mat := make_glow_material(Color(1.0, 0.5, 0.18), 2.0)
	_box(parent, Vector3(1.7, 0.95, 2.1), Vector3(0.0, 0.0, 0.55), hull_mat)
	_box(parent, Vector3(1.15, 0.35, 1.4), Vector3(0.0, 0.62, 0.75), dark)
	for side: float in [-1.0, 1.0]:
		# Two jaws with fire between them.
		var jaw := MeshInstance3D.new()
		jaw.mesh = wedge_mesh(2.7, 0.95, 0.8, 0.8)
		jaw.position = Vector3(side * 0.62, 0.0, -1.2)
		jaw.rotation.y = side * 0.14
		jaw.material_override = hull_mat
		parent.add_child(jaw)
		var horn := _box(parent, Vector3(0.22, 0.22, 1.7), Vector3(side * 1.15, 0.45, 0.35), dark)
		horn.rotation.y = side * -0.42
		_box(parent, Vector3(0.3, 0.3, 0.3), Vector3(side * 0.5, 0.55, -0.55), core_mat)
	_box(parent, Vector3(0.34, 0.5, 1.5), Vector3(0.0, 0.1, -1.0), core_mat)
	_box(parent, Vector3(0.7, 0.14, 0.7), Vector3(0.0, 0.84, 0.75), core_mat)
	return {"hull_mat": hull_mat, "core_mat": core_mat}


## One car of the Wyrm's train: ribs and side fins around a glowing boiler. The last has a tail.
static func build_wyrm_car(parent: Node3D, last: bool) -> Dictionary:
	var hull_mat := make_material(Color(0.62, 0.56, 0.52))
	var dark := make_material(Color(0.24, 0.2, 0.2))
	var core_mat := make_glow_material(Color(1.0, 0.48, 0.16), 1.4)
	_box(parent, Vector3(1.35, 0.8, 1.75), Vector3.ZERO, hull_mat)
	_box(parent, Vector3(0.75, 0.16, 1.05), Vector3(0.0, 0.44, 0.0), core_mat)
	_box(parent, Vector3(0.4, 0.35, 0.8), Vector3(0.0, 0.0, -1.1), dark)
	for side: float in [-1.0, 1.0]:
		for k in 2:
			var fin := _box(parent, Vector3(0.75, 0.16, 0.3), Vector3(side * 0.95, 0.1, -0.35 + 0.75 * k), dark)
			fin.rotation.y = side * -0.5
	if last:
		var tail := MeshInstance3D.new()
		tail.mesh = wedge_mesh(1.8, 1.1, 0.5, 0.8)
		tail.rotation.y = PI
		tail.position.z = 1.5
		tail.material_override = hull_mat
		parent.add_child(tail)
	return {"hull_mat": hull_mat, "core_mat": core_mat}


## The Lodestone: a dark drum with a glowing core between the two arms of a horseshoe magnet,
## one red, one violet. "poles" is the part that turns.
static func build_lodestone(parent: Node3D, radius: float) -> Dictionary:
	var hull_mat := make_material(Color(0.4, 0.4, 0.48))
	var dark := make_material(Color(0.18, 0.18, 0.24))
	var core_mat := make_glow_material(Color(0.62, 0.5, 1.0), 1.7)
	var drum := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = radius * 0.68
	dm.bottom_radius = radius * 0.9
	dm.height = 0.9
	dm.radial_segments = 8
	drum.mesh = dm
	drum.position.y = -0.3
	drum.material_override = dark
	parent.add_child(drum)
	var core := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = radius * 0.42
	ball.height = radius * 0.84
	ball.radial_segments = 14
	ball.rings = 7
	core.mesh = ball
	core.position.y = 0.35
	core.material_override = core_mat
	parent.add_child(core)
	var poles := Node3D.new()
	parent.add_child(poles)
	var tip := make_material(Color(0.9, 0.9, 0.94))
	for side: float in [-1.0, 1.0]:
		var paint := make_material(Color(0.85, 0.2, 0.24) if side < 0.0 else Color(0.5, 0.3, 0.85))
		# Half of the bend, then a straight arm ending in a pale pole.
		for k in 4:
			var a := PI * 0.5 + side * (float(k) + 0.5) / 4.0 * PI * 0.5
			var slab := _box(poles, Vector3(0.72, 0.8, radius * 0.5), Vector3(cos(a), 0.12, sin(a)) * radius * Vector3(1.0, 1.0, 1.0), paint if k > 0 else hull_mat)
			slab.position.y = 0.2
			slab.rotation.y = -a
		_box(poles, Vector3(0.72, 0.8, radius * 0.75), Vector3(-side * radius, 0.2, -radius * 0.36), paint)
		_box(poles, Vector3(0.8, 0.88, 0.55), Vector3(-side * radius, 0.2, -radius * 0.86), tip)
	return {"hull_mat": hull_mat, "core_mat": core_mat, "poles": poles}


## What marks a veteran ship on its hull: clamps, side jets or glowing fuel cells.
static func build_veteran(parent: Node3D, kind: StringName, radius: float) -> void:
	match kind:
		&"anchored":
			var steel := make_material(Color(0.36, 0.35, 0.36))
			var tip := make_glow_material(Color(0.95, 0.92, 0.85), 1.4)
			for i in 4:
				var a := TAU * (float(i) + 0.5) / 4.0
				var out := Vector3(cos(a), 0.0, sin(a))
				var claw := _box(parent, Vector3(radius * 0.75, 0.42, 0.42), out * radius * 0.95, steel)
				claw.rotation.y = -a
				var end := _box(parent, Vector3(0.24, 0.75, 0.6), out * radius * 1.35, tip)
				end.rotation.y = -a
		&"jinking":
			var pod := make_material(Color(0.24, 0.36, 0.34))
			var jet := make_glow_material(Color(0.4, 1.0, 0.75), 1.9)
			for side: float in [-1.0, 1.0]:
				_box(parent, Vector3(0.6, 0.35, radius * 0.9), Vector3(side * radius, 0.1, 0.0), pod)
				_box(parent, Vector3(0.18, 0.26, radius * 0.7), Vector3(side * (radius + 0.36), 0.1, 0.0), jet)
		&"volatile":
			var cell := make_glow_material(Color(1.0, 0.25, 0.12), 1.9)
			for i in 3:
				var a := TAU * float(i) / 3.0 + 0.5
				var mi := MeshInstance3D.new()
				var ball := SphereMesh.new()
				ball.radius = 0.4
				ball.height = 0.8
				ball.radial_segments = 10
				ball.rings = 5
				mi.mesh = ball
				mi.material_override = cell
				mi.position = Vector3(cos(a), 0.0, sin(a)) * radius * 0.75 + Vector3(0.0, 0.45, 0.0)
				parent.add_child(mi)


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi



## What can be torn off The Mirror: two swept wings, a tail fin, three crystals along the spine
## and the heart below them. In the order of Mirror.Part: [{pos, nodes, glow}, ...].
static func build_mirror_parts(parent: Node3D, length: float, width: float, height: float, tint: Color) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var dark := make_material(Color(0.24, 0.1, 0.25))
	for side: float in [-1.0, 1.0]:
		var glow := make_glow_material(tint, 1.8)
		var wing := Node3D.new()
		wing.position = Vector3(side * width * 0.52, 0.0, length * 0.22)
		parent.add_child(wing)
		var blade := _box(wing, Vector3(width * 0.42, height * 0.4, length * 0.3), Vector3.ZERO, dark)
		blade.rotation.y = side * -0.5
		var edge := _box(wing, Vector3(width * 0.42, 0.12, 0.2), Vector3(0.0, height * 0.26, -length * 0.1), glow)
		edge.rotation.y = side * -0.5
		out.append({"pos": wing.position, "nodes": [wing], "glow": glow})
	var tail_glow := make_glow_material(tint, 1.8)
	var tail := Node3D.new()
	tail.position = Vector3(0.0, height * 0.3, length * 0.5)
	parent.add_child(tail)
	_box(tail, Vector3(width * 0.3, height * 0.9, length * 0.16), Vector3.ZERO, dark)
	_box(tail, Vector3(width * 0.5, 0.14, length * 0.08), Vector3(0.0, height * 0.5, 0.1), tail_glow)
	out.append({"pos": Vector3(0.0, 0.0, tail.position.z), "nodes": [tail], "glow": tail_glow})
	for spot: Vector2 in [Vector2(0.0, -0.22), Vector2(-0.2, 0.2), Vector2(0.2, 0.2)]:
		var glow := make_glow_material(tint, 1.4)
		var gem := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(0.7, 1.3, 0.7)
		gem.mesh = prism
		gem.material_override = glow
		gem.position = Vector3(spot.x * width, height * 1.15, spot.y * length)
		parent.add_child(gem)
		out.append({"pos": Vector3(gem.position.x, 0.0, gem.position.z), "nodes": [gem], "glow": glow})
	var heart_glow := make_glow_material(tint.lerp(Color.WHITE, 0.3), 2.0)
	var heart := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.62
	ball.height = 1.24
	ball.radial_segments = 14
	ball.rings = 7
	heart.mesh = ball
	heart.material_override = heart_glow
	heart.position = Vector3(0.0, height * 0.75, length * 0.05)
	parent.add_child(heart)
	out.append({"pos": Vector3(0.0, 0.0, heart.position.z), "nodes": [heart], "glow": heart_glow})
	return out


## What can be torn off The Lodestone: four pylons, three coils. Laid out on `frame`, which
## turns: [{pos, nodes, glow}, ...].
static func build_lodestone_parts(frame: Node3D, outer: float, inner: float, tint: Color) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var steel := make_material(Color(0.36, 0.35, 0.44))
	var dark := make_material(Color(0.18, 0.18, 0.24))
	for i in 7:
		var pylon := i < 4
		var a := TAU * float(i) / 4.0 if pylon else TAU * float(i - 4) / 3.0
		var node := Node3D.new()
		node.position = Vector3(cos(a), 0.0, sin(a)) * (outer if pylon else inner)
		node.rotation.y = -a
		frame.add_child(node)
		var glow := make_glow_material(tint, 1.6)
		if pylon:
			_box(node, Vector3(1.0, 1.2, 1.9), Vector3.ZERO, steel)
			_box(node, Vector3(outer - inner - 0.6, 0.22, 0.34), Vector3(-(outer - inner) * 0.5, -0.3, 0.0), dark)
			for side: float in [-1.0, 1.0]:
				var horn := _box(node, Vector3(1.3, 0.5, 0.4), Vector3(0.7, 0.2, side * 0.75), dark)
				horn.rotation.y = side * 0.35
			_box(node, Vector3(0.5, 0.2, 1.3), Vector3(0.0, 0.7, 0.0), glow)
		else:
			for k in 3:
				var ring := MeshInstance3D.new()
				var torus := TorusMesh.new()
				torus.inner_radius = 0.5
				torus.outer_radius = 0.82
				torus.rings = 14
				torus.ring_segments = 6
				ring.mesh = torus
				ring.position.y = -0.3 + 0.35 * k
				ring.material_override = glow if k == 1 else steel
				node.add_child(ring)
		out.append({"pos": Vector3(node.position.x, 0.0, node.position.z), "nodes": [node], "glow": glow})
	return out
