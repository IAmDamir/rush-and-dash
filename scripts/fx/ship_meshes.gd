class_name ShipMeshes
extends RefCounted
## Procedural low-poly meshes for ships. Forward is -Z.
## Every ship type is built from simple shapes once. Then everything that does not move is melted
## into one mesh, painted with vertex colors, and later ships of the type only point at it.

## key -> {hull, tint, glows}: see _ship().
static var _melted: Dictionary = {}


## Puts a ship under `parent`: `build` adds its parts to the node it is given, but it runs only for
## the first ship of a `key`. Returns the hull. Lamps that change are added by the caller.
static func _ship(parent: Node3D, key: String, build: Callable) -> MeshInstance3D:
	if not _melted.has(key):
		var model := Node3D.new()
		build.call(model)
		_melted[key] = _melt(model)
		model.free()
	var made: Dictionary = _melted[key]
	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	hull.mesh = made.hull
	var paint := MeshKit.solid(Color.WHITE)
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.set_meta(&"tint", made.tint)   # the color of its wreckage
	hull.material_override = paint
	parent.add_child(hull)
	for g: Array in made.glows:
		var lamp := MeshInstance3D.new()
		lamp.mesh = g[0]
		lamp.material_override = g[1]
		parent.add_child(lamp)
	return hull


## One mesh for everything that is lit, and one for each glowing material.
static func _melt(model: Node3D) -> Dictionary:
	var solids := SurfaceTool.new()
	solids.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glows: Dictionary = {}   # material -> SurfaceTool
	var tint := Color.BLACK
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var part := n as MeshInstance3D
		var mat := part.material_override as StandardMaterial3D
		var place := part.transform
		var up: Node = part.get_parent()
		while up != model:
			place = (up as Node3D).transform * place
			up = up.get_parent()
		if mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			if not glows.has(mat):
				glows[mat] = SurfaceTool.new()
				(glows[mat] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
			_pour(glows[mat], part.mesh, place, Color.WHITE)
		else:
			if tint == Color.BLACK:
				tint = mat.albedo_color
			_pour(solids, part.mesh, place, mat.albedo_color)
	var lamps: Array = []
	for mat: StandardMaterial3D in glows:
		lamps.append([(glows[mat] as SurfaceTool).commit(), mat])
	return {"hull": solids.commit(), "tint": tint, "glows": lamps}


static func _pour(into: SurfaceTool, mesh: Mesh, place: Transform3D, color: Color) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var order := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		order = arrays[Mesh.ARRAY_INDEX]
	else:
		order.append_array(range(verts.size()))
	var turn := place.basis.inverse().transposed()
	for i in order:
		into.set_color(color)
		into.set_normal((turn * normals[i]).normalized())
		into.add_vertex(place * verts[i])


# --- Paint ----------------------------------------------------------------------------------

const PAINT_LIFT := 0.02


## A flat patch of color on top of a hull. `points`: x and z, in order around it.
static func _patch(to: Node3D, points: Array[Vector2], y: float, color: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, points.size() - 1):
		var tri: Array[Vector2] = [points[0], points[i], points[i + 1]]
		if (tri[1] - tri[0]).cross(tri[2] - tri[0]) < 0.0:
			tri = [points[0], points[i + 1], points[i]]
		for p in tri:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(p.x, y + PAINT_LIFT, p.y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = MeshKit.solid(color)
	to.add_child(mi)


## A band across the deck of a wedge, from share `a` to share `b` of the way from tip to stern.
static func _band(to: Node3D, length: float, width: float, height: float, inset: float, a: float, b: float, color: Color) -> void:
	var p := wedge_points(length, width, height, inset)
	var tip := Vector2(p[3].x, p[3].z)
	var left := Vector2(p[4].x, p[4].z)
	var right := Vector2(p[5].x, p[5].z)
	_patch(to, [tip.lerp(left, a), tip.lerp(right, a), tip.lerp(right, b), tip.lerp(left, b)], height * 0.5, color)


## Triangles that point inward from every `every`-th edge of a round deck.
static func _teeth(to: Node3D, radius: float, sides: int, y: float, color: Color, every: int = 2, depth: float = 0.55, stretch: float = 1.0) -> void:
	for i in range(0, sides, every):
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var from := Vector2(sin(a), cos(a) * stretch) * radius * 0.96
		var till := Vector2(sin(b), cos(b) * stretch) * radius * 0.96
		_patch(to, [from, till, (from + till) * 0.5 * (1.0 - depth)], y, color)


## An enemy shot: a small dart, `thick` to each side of its middle, white-hot at the point.
static func dart_mesh(thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3(0.0, 0.0, -thick * 1.9)
	var tail := Vector3(0.0, 0.0, thick * 2.1)
	var ring: Array[Vector3] = [Vector3(thick, 0.0, 0.0), Vector3(0.0, thick * 0.8, 0.0), Vector3(-thick, 0.0, 0.0), Vector3(0.0, -thick * 0.8, 0.0)]
	for i in 4:
		var a := ring[i]
		var b := ring[(i + 1) % 4]
		for v: Array in [[tip, 1.0], [b, 0.72], [a, 0.72], [tail, 0.3], [a, 0.72], [b, 0.72]]:
			var heat := float(v[1])
			st.set_color(Color(1.0, heat, heat * heat))
			st.add_vertex(v[0])
	return st.commit()


## The flame behind a ship: a flat triangle one meter wide and long that fades toward its end.
static func flame_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Array in [[Vector3(-0.5, 0.0, 0.0), 1.0], [Vector3(0.5, 0.0, 0.0), 1.0], [Vector3(0.0, 0.0, 1.0), 0.0]]:
		st.set_color(Color(1.0, 1.0, 1.0, float(v[1])))
		st.add_vertex(v[0])
	return st.commit()


# --- Shapes ---------------------------------------------------------------------------------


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
	return _ship(parent, "player %s %s" % [length, hull_color], func(to: Node3D) -> void:
		var hull_mat := MeshKit.solid(hull_color)
		var dark_mat := MeshKit.solid(dark_color)
		var glow := MeshKit.glow(glow_color, 3.0)
		var hull := MeshInstance3D.new()
		hull.mesh = wedge_mesh(length, width, height)
		hull.material_override = hull_mat
		to.add_child(hull)
		var trim := glow_color.lerp(dark_color, 0.45)
		_band(to, length, width, height, 0.75, 0.0, 0.2, dark_color)
		_band(to, length, width, height, 0.75, 0.24, 0.29, trim)
		_band(to, length, width, height, 0.75, 0.86, 1.0, dark_color)
		# Raised spine along the centerline.
		var spine := MeshInstance3D.new()
		spine.mesh = wedge_mesh(length * 0.7, width * 0.28, height * 0.6, 0.6)
		spine.position = Vector3(0.0, height * 0.55, length * 0.08)
		spine.material_override = dark_mat
		to.add_child(spine)
		# Command tower near the rear.
		MeshKit.box(to, Vector3(width * 0.22, height * 1.1, length * 0.14), Vector3(0.0, height * 0.95, length * 0.24), hull_mat)
		# Engine glow along the rear edge.
		for x: float in [-0.3, 0.0, 0.3]:
			MeshKit.box(to, Vector3(width * 0.16, height * 0.45, 0.12), Vector3(x * width, 0.0, length * 0.38 + 0.04), glow)
		# Prow highlight: the striking edge.
		var prow := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.35, 0.18, 0.6)
		prow.mesh = pm
		prow.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		prow.position = Vector3(0.0, height * 0.2, -length * 0.5)
		prow.material_override = MeshKit.glow(glow_color.lerp(Color.WHITE, 0.3), 1.6)
		to.add_child(prow))


## Builds the gunboat under `parent`. Returns [hull MeshInstance3D, muzzle MeshInstance3D].
static func build_gunboat(parent: Node3D, radius: float, height: float) -> Array:
	var hull := _ship(parent, "gunboat %s" % radius, func(to: Node3D) -> void:
		MeshKit.cylinder(to, radius * 0.8, radius, height, Vector3.ZERO, MeshKit.solid(Color(0.42, 0.33, 0.32)), 6)
		_teeth(to, radius * 0.8, 6, height * 0.5, Color(0.72, 0.52, 0.44))
		MeshKit.cylinder(to, radius * 0.35, radius * 0.45, height * 0.6, Vector3(0.0, height * 0.75, 0.0), MeshKit.solid(Color(0.25, 0.22, 0.22)), 8)
		MeshKit.box(to, Vector3(0.18, 0.18, radius * 1.1), Vector3(0.0, height * 0.75, -radius * 0.6), MeshKit.solid(Color(0.2, 0.18, 0.18)))
		# Glowing band around the hull, the enemy's color cue.
		MeshKit.cylinder(to, radius * 1.02, radius * 1.02, height * 0.18, Vector3.ZERO, MeshKit.glow(Color(1.0, 0.35, 0.15), 2.2), 6))
	var muzzle := MeshKit.ball(parent, 0.28, Vector3(0.0, height * 0.75, -radius * 1.2), MeshKit.glow(Color(1.0, 0.55, 0.2), 3.0), 10)
	muzzle.scale = Vector3.ZERO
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
	var hull := _ship(parent, "frigate %s" % length, func(to: Node3D) -> void:
		var accent := MeshKit.glow(Color(0.75, 0.45, 1.0), 2.2)
		var body := MeshInstance3D.new()
		body.mesh = wedge_mesh(length, width, height, 0.7)
		body.material_override = MeshKit.solid(Color(0.38, 0.33, 0.43))
		to.add_child(body)
		_band(to, length, width, height, 0.7, 0.0, 0.3, Color(0.7, 0.62, 0.8))
		_band(to, length, width, height, 0.7, 0.42, 0.52, Color(0.7, 0.62, 0.8))
		for side: float in [-1.0, 1.0]:
			var at := Vector3(side * width * 0.45, 0.0, length * 0.18)
			MeshKit.box(to, Vector3(width * 0.35, height * 0.9, length * 0.45), at, MeshKit.solid(Color(0.26, 0.23, 0.29)))
			MeshKit.box(to, Vector3(width * 0.37, height * 0.18, length * 0.4), at, accent)
		MeshKit.ball(to, 0.22, Vector3(0.0, height * 0.5, -length * 0.35), accent, 10))

	var shield := MeshInstance3D.new()
	shield.name = "Shield"
	shield.mesh = shield_arc_mesh(shield_radius, height * 1.8, shield_half_angle)
	var smat := MeshKit.light(Color(0.7, 0.45, 1.0, 0.45))
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shield.material_override = smat
	shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(shield)
	return [hull, shield, smat]


## Small drone: a dark mini-wedge with a glowing nose.
## Returns [hull MeshInstance3D, eye MeshInstance3D].
static func build_drone(parent: Node3D, size: float) -> Array:
	var hull := _ship(parent, "drone %s" % size, func(to: Node3D) -> void:
		var body := MeshInstance3D.new()
		body.mesh = wedge_mesh(size * 2.0, size * 1.5, size * 0.6)
		body.material_override = MeshKit.solid(Color(0.82, 0.36, 0.24))
		to.add_child(body)
		_band(to, size * 2.0, size * 1.5, size * 0.6, 0.75, 0.62, 1.0, Color(0.36, 0.14, 0.12)))
	return [hull, MeshKit.ball(parent, size * 0.38, Vector3(0.0, size * 0.25, -size * 0.6), _drone_eye(), 8)]


static var _eye_mat: StandardMaterial3D


static func _drone_eye() -> StandardMaterial3D:
	if _eye_mat == null:
		_eye_mat = MeshKit.glow(Color(1.0, 0.4, 0.15), 2.5)
	return _eye_mat


## Mine layer: wide flat hull with a glowing rear hatch. Returns the hull MeshInstance3D.
static func build_mine_layer(parent: Node3D, radius: float, height: float) -> MeshInstance3D:
	return _ship(parent, "mine layer %s" % radius, func(to: Node3D) -> void:
		var hull := MeshKit.cylinder(to, radius * 0.75, radius, height, Vector3.ZERO, MeshKit.solid(Color(0.38, 0.35, 0.25)), 8)
		hull.scale = Vector3(1.0, 1.0, 1.3)
		_teeth(to, radius * 0.75, 8, height * 0.5, Color(0.72, 0.62, 0.32), 2, 0.4, 1.3)
		MeshKit.box(to, Vector3(radius * 0.9, height * 0.5, 0.3), Vector3(0.0, 0.0, radius * 1.28), MeshKit.glow(Color(1.0, 0.8, 0.2), 2.2))
		var dome := MeshInstance3D.new()
		var dm := SphereMesh.new()
		dm.radius = radius * 0.35
		dm.height = radius * 0.4
		dm.is_hemisphere = true
		dm.radial_segments = 12
		dm.rings = 4
		dome.mesh = dm
		dome.position = Vector3(0.0, height * 0.5, -radius * 0.2)
		dome.material_override = MeshKit.solid(Color(0.25, 0.24, 0.2))
		to.add_child(dome))


## Spiked mine. Returns [body MeshInstance3D, light StandardMaterial3D].
static func build_mine(parent: Node3D, radius: float) -> Array:
	var body := _ship(parent, "mine %s" % radius, func(to: Node3D) -> void:
		MeshKit.ball(to, radius, Vector3.ZERO, MeshKit.solid(Color(0.22, 0.2, 0.2)), 10)
		var spike_mat := MeshKit.solid(Color(0.4, 0.38, 0.36))
		for d: Vector3 in [Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK,
				Vector3(1, 1, 1).normalized(), Vector3(-1, 1, -1).normalized(), Vector3(1, 1, -1).normalized(), Vector3(-1, 1, 1).normalized()]:
			var spike := MeshKit.cylinder(to, 0.0, radius * 0.25, radius * 0.8, d * radius * 1.05, spike_mat, 5)
			spike.basis = Basis(Quaternion(Vector3.UP, d)))
	var lmat := MeshKit.glow(Color(1.0, 0.2, 0.1), 0.5)
	MeshKit.ball(parent, radius * 0.32, Vector3(0.0, radius * 0.95, 0.0), lmat, 8)
	return [body, lmat]


## Heavy cruiser: broad armored wedge, stacked superstructure, big rear engines,
## and a turret ring that glows before it fires. Returns [hull, ring StandardMaterial3D].
static func build_cruiser(parent: Node3D, length: float, width: float, height: float) -> Array:
	var hull := _ship(parent, "cruiser %s" % length, func(to: Node3D) -> void:
		var hull_mat := MeshKit.solid(Color(0.46, 0.32, 0.27))
		var dark := MeshKit.solid(Color(0.28, 0.22, 0.2))
		var pale := Color(0.8, 0.62, 0.48)
		var body := MeshInstance3D.new()
		body.mesh = wedge_mesh(length, width, height, 0.8)
		body.material_override = hull_mat
		to.add_child(body)
		_band(to, length, width, height, 0.8, 0.0, 0.16, pale)
		_band(to, length, width, height, 0.8, 0.22, 0.28, pale)
		_band(to, length, width, height, 0.8, 0.9, 1.0, dark.albedo_color)
		for i in 3:
			MeshKit.box(to, Vector3(width * (0.42 - i * 0.1), height * 0.55, length * (0.3 - i * 0.06)), Vector3(0.0, height * (0.6 + i * 0.5), length * (0.12 + i * 0.03)), dark if i % 2 == 0 else hull_mat)
		var engine_glow := MeshKit.glow(Color(1.0, 0.5, 0.15), 2.8)
		for x: float in [-0.32, -0.12, 0.12, 0.32]:
			MeshKit.box(to, Vector3(width * 0.14, height * 0.55, 0.2), Vector3(x * width, 0.0, length * 0.38 + 0.08), engine_glow))
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = width * 0.22
	tm.outer_radius = width * 0.3
	tm.rings = 24
	tm.ring_segments = 6
	ring.mesh = tm
	ring.position = Vector3(0.0, height * 0.65, -length * 0.08)
	var ring_mat := MeshKit.glow(Color(1.0, 0.35, 0.15), 0.6)
	ring.material_override = ring_mat
	parent.add_child(ring)
	return [hull, ring_mat]


## Tether ship: small hull with a harpoon spike and a green glow. Returns [hull, glow material].
static func build_tether_ship(parent: Node3D, radius: float, height: float) -> Array:
	var hull := _ship(parent, "tether %s" % radius, func(to: Node3D) -> void:
		MeshKit.cylinder(to, radius * 0.6, radius, height, Vector3.ZERO, MeshKit.solid(Color(0.3, 0.38, 0.3)), 5)
		_teeth(to, radius * 0.6, 5, height * 0.5, Color(0.58, 0.74, 0.5), 1, 0.5)
		var spike := MeshKit.cylinder(to, 0.0, 0.22, radius * 1.6, Vector3(0.0, height * 0.3, -radius * 1.1), MeshKit.solid(Color(0.55, 0.6, 0.55)), 4)
		spike.rotation_degrees = Vector3(-90.0, 0.0, 0.0))
	var glow_mat := MeshKit.glow(Color(0.45, 1.0, 0.35), 1.5)
	MeshKit.cylinder(parent, radius * 1.03, radius * 1.03, height * 0.2, Vector3.ZERO, glow_mat, 5)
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
	mi.material_override = MeshKit.stone(Color(0.46, 0.44, 0.52))
	mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	parent.add_child(mi)
	return mi


## A slab of armor bolted to a hull side. Pale and lit so it reads as "extra".
static func armor_plate(parent: Node3D, size: Vector3, pos: Vector3, yaw_deg: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = MeshKit.solid(Color(0.78, 0.7, 0.58), Color(1.0, 0.75, 0.4), 0.25)
	mi.position = pos
	mi.rotation_degrees.y = yaw_deg
	parent.add_child(mi)
	return mi


## What marks a veteran ship on its hull: clamps, side jets or glowing fuel cells.
static func build_veteran(parent: Node3D, kind: StringName, radius: float) -> void:
	match kind:
		&"anchored":
			var steel := MeshKit.solid(Color(0.36, 0.35, 0.36))
			var tip := MeshKit.glow(Color(0.95, 0.92, 0.85), 1.4)
			for i in 4:
				var a := TAU * (float(i) + 0.5) / 4.0
				var out := Vector3(cos(a), 0.0, sin(a))
				var claw := MeshKit.box(parent, Vector3(radius * 0.75, 0.42, 0.42), out * radius * 0.95, steel)
				claw.rotation.y = -a
				var end := MeshKit.box(parent, Vector3(0.24, 0.75, 0.6), out * radius * 1.35, tip)
				end.rotation.y = -a
		&"jinking":
			var pod := MeshKit.solid(Color(0.24, 0.36, 0.34))
			var jet := MeshKit.glow(Color(0.4, 1.0, 0.75), 1.9)
			for side: float in [-1.0, 1.0]:
				MeshKit.box(parent, Vector3(0.6, 0.35, radius * 0.9), Vector3(side * radius, 0.1, 0.0), pod)
				MeshKit.box(parent, Vector3(0.18, 0.26, radius * 0.7), Vector3(side * (radius + 0.36), 0.1, 0.0), jet)
		&"volatile":
			var cell := MeshKit.glow(Color(1.0, 0.25, 0.12), 1.9)
			for i in 3:
				var a := TAU * float(i) / 3.0 + 0.5
				MeshKit.ball(parent, 0.4, Vector3(cos(a), 0.0, sin(a)) * radius * 0.75 + Vector3(0.0, 0.45, 0.0), cell, 10)
