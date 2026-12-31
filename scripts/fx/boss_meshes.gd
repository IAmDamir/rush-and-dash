class_name BossMeshes
extends RefCounted
## Procedural low-poly meshes for the sector bosses, and the parts that can be torn off them.
## Forward is -Z.


## Dreadnought boss: a long armored wedge with nine parts that can be torn off it.
## "parts": one entry each, in the order of Dreadnought.PARTS: {pos, nodes, glow}.
## "shells": armor over the second and third set of parts, blown off when a set is gone.
## A small model of a boss (Encounters.Kind) that is about `side` meters across, for the choice of the
## next stop. The nose points to -Z.
static func build_small(parent: Node3D, kind: int, side: float) -> void:
	var on := Node3D.new()
	parent.add_child(on)
	var across := 7.0
	match kind:
		Encounters.Kind.BOSS:
			build_dreadnought(on, 13.5, 8.0, 1.6)
			across = 13.0
		Encounters.Kind.MIRROR:
			ShipMeshes.build_player_ship(on, 6.6, 4.3, 1.05, Color(0.42, 0.18, 0.4), Color(0.16, 0.08, 0.18), Mirror.TINT)
			build_mirror_parts(on, 6.6, 4.3, 1.05, Mirror.TINT)
			across = 6.4
		Encounters.Kind.FURNACE:
			build_furnace(on, Furnace.RING, Furnace.PLATES, Furnace.PLATE_HALF)
			across = Furnace.RING * 2.2
		Encounters.Kind.WYRM:   # a train that bends round
			for i in 5:
				var turn := -0.75 + 0.42 * i
				var car := Node3D.new()
				car.position = Vector3(cos(turn) * 5.0 - 4.0, 0.0, sin(turn) * 5.0 - 0.4)
				car.rotation.y = -turn
				on.add_child(car)
				if i == 0:
					build_wyrm_head(car)
				else:
					build_wyrm_car(car, i == 4)
			across = 8.0
		Encounters.Kind.WEAVER:
			for i in 3:
				var turn := TAU * float(i) / 3.0
				var ship := Node3D.new()
				ship.position = Vector3(sin(turn), 0.0, cos(turn)) * 3.6
				ship.rotation.y = turn
				on.add_child(ship)
				build_spindle(ship, 5.4, 2.3, Weaver.HULL_COLOR, Weaver.THREAD)
			across = 10.5
		Encounters.Kind.LODESTONE:
			build_lodestone(on, Lodestone.CORE_RADIUS)
			var frame := Node3D.new()
			on.add_child(frame)
			build_lodestone_parts(frame, Lodestone.OUTER, Lodestone.INNER, Lodestone.TINT)
			across = Lodestone.OUTER * 2.3
	on.scale = Vector3.ONE * side / across


static func build_dreadnought(parent: Node3D, length: float, width: float, height: float) -> Dictionary:
	var hull_mat := MeshKit.solid(Color(0.36, 0.3, 0.34))
	var deck_mat := MeshKit.solid(Color(0.24, 0.2, 0.25))
	var plate_mat := MeshKit.solid(Color(0.44, 0.37, 0.4))
	var pod_mat := MeshKit.solid(Color(0.5, 0.33, 0.28))
	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	hull.mesh = ShipMeshes.wedge_mesh(length, width, height, 0.78)
	hull.material_override = hull_mat
	parent.add_child(hull)
	# A dark trench down the middle: the road a run takes from bow to stern.
	var top := height * 0.5
	MeshKit.box(parent, Vector3(1.5, 0.12, length * 0.72), Vector3(0.0, top, -length * 0.02), deck_mat)
	MeshKit.box(parent, Vector3(width * 0.7, height * 0.5, length * 0.08), Vector3(0.0, top, length * 0.3), deck_mat)
	var parts: Array[Dictionary] = []

	# Mortar turret on the foredeck.
	var at := Vector3(0.0, top, -length * 0.3)
	var glow := MeshKit.glow(Color(1.0, 0.35, 0.15), 0.6)
	var base := MeshKit.cylinder(parent, 1.05, 1.2, 0.55, at + Vector3(0.0, 0.25, 0.0), pod_mat)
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
		glow = MeshKit.glow(Color(1.0, 0.4, 0.2), 0.6)
		var nodes: Array = [MeshKit.box(parent, Vector3(1.7, height * 0.9, 3.8), at, pod_mat)]
		for k in 3:
			nodes.append(MeshKit.box(parent, Vector3(1.0, 0.34, 0.4), at + Vector3(side * 1.1, 0.2, -1.2 + 1.2 * k), glow))
		parts.append({"pos": at, "nodes": nodes, "glow": glow})

	# The bridge: a tower with a lit window band.
	at = Vector3(0.0, top, length * 0.235)
	glow = MeshKit.glow(Color(1.0, 0.8, 0.4), 1.6)
	parts.append({"pos": at, "glow": glow, "nodes": [
		MeshKit.box(parent, Vector3(2.4, 0.9, 1.7), at + Vector3(0.0, 0.5, 0.0), hull_mat),
		MeshKit.box(parent, Vector3(1.7, 0.8, 1.2), at + Vector3(0.0, 1.3, 0.0), pod_mat),
		MeshKit.box(parent, Vector3(1.8, 0.2, 1.3), at + Vector3(0.0, 1.35, 0.0), glow)]})

	# Bow guns, under the bow plates at first.
	for side: float in [-1.0, 1.0]:
		at = Vector3(side * width * 0.15, top * 0.8, -length * 0.26)
		glow = MeshKit.glow(Color(1.0, 0.45, 0.2), 1.0)
		parts.append({"pos": at, "glow": glow, "nodes": [
			MeshKit.box(parent, Vector3(1.0, 0.8, 2.0), at, pod_mat),
			MeshKit.box(parent, Vector3(0.4, 0.34, 2.2), at + Vector3(0.0, 0.2, -1.4), glow)]})

	# Two big engines at the stern.
	for side: float in [-1.0, 1.0]:
		at = Vector3(side * width * 0.31, height * 0.2, length * 0.37)
		glow = MeshKit.glow(Color(1.0, 0.6, 0.2), 3.0)
		var nozzle := MeshKit.cylinder(parent, width * 0.12, width * 0.12, 0.6, at + Vector3(0.0, 0.1, 1.15), glow)
		nozzle.rotation_degrees.x = 90.0
		parts.append({"pos": at, "glow": glow, "nodes": [
			MeshKit.box(parent, Vector3(width * 0.28, height * 1.15, 2.1), at, deck_mat), nozzle]})

	# The reactor core amidships.
	at = Vector3(0.0, top, length * 0.05)
	glow = MeshKit.glow(Color(1.0, 0.45, 0.15), 2.5)
	var core := MeshKit.ball(parent, 1.45, at - Vector3(0.0, 0.35, 0.0), glow, 20)
	parts.append({"pos": at, "nodes": [core], "glow": glow})

	var shells: Array = [[], []]
	for side: float in [-1.0, 1.0]:
		# Slanted bow plates and engine covers go first, the reactor doors last.
		var bow := MeshKit.box(parent, Vector3(1.5, 0.35, length * 0.24), Vector3(side * width * 0.15, top + 0.35, -length * 0.28), plate_mat)
		bow.rotation.y = side * -0.14
		(shells[0] as Array).append(bow)
		(shells[0] as Array).append(MeshKit.box(parent, Vector3(width * 0.32, 0.35, 2.6), Vector3(side * width * 0.31, height * 0.9, length * 0.35), plate_mat))
		(shells[1] as Array).append(MeshKit.box(parent, Vector3(1.65, height * 1.3, 3.8), Vector3(side * 0.82, top + 0.35, length * 0.05), hull_mat))
	return {"hull_mat": hull_mat, "parts": parts, "shells": shells}


## The Weaver's ships: a long double-ended needle through a turning hoop, with a glowing eye.
static func build_spindle(parent: Node3D, length: float, width: float, hull: Color, glow: Color) -> Dictionary:
	var hull_mat := MeshKit.solid(hull)
	var dark := MeshKit.solid(hull.darkened(0.62))
	var core_mat := MeshKit.glow(glow, 1.7)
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
		var fin := MeshKit.box(parent, Vector3(width * 0.62, 0.1, 0.42), Vector3(side * width * 0.42, 0.0, 0.32), dark)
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
	var spool_glow := MeshKit.glow(glow, 1.3)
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
	var hoop_glow := MeshKit.glow(glow, 1.5)
	for k in 4:
		var stud := MeshKit.box(hoop, Vector3(0.24, 0.24, 0.3), Vector3(cos(TAU * k / 4.0), sin(TAU * k / 4.0), 0.0) * width * 0.56, hoop_glow)
		stud.rotation.z = TAU * k / 4.0
	return {"hull_mat": hull_mat, "core_mat": core_mat, "hoop": hoop, "hoop_glow": hoop_glow,
		"spool": spool, "spool_glow": spool_glow, "eye": eye}


## The Furnace: a ribbed drum with a burning core, smokestacks and a fan, inside a ring of
## curved armor plates. "armor" is the part that turns.
static func build_furnace(parent: Node3D, ring: float, plates: int, half: float) -> Dictionary:
	var hull_mat := MeshKit.solid(Color(0.4, 0.34, 0.33))
	var dark := MeshKit.solid(Color(0.2, 0.17, 0.18))
	var core_mat := MeshKit.glow(Color(1.0, 0.5, 0.18), 1.6)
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
		var rib := MeshKit.box(parent, Vector3(0.95, 0.75, 0.34), out * 1.55 + Vector3(0.0, 0.05, 0.0), dark)
		rib.rotation.y = -a
		if i % 2 == 0:
			MeshKit.cylinder(parent, 0.24, 0.3, 1.1, Vector3(cos(a + 0.52), 0.25, sin(a + 0.52)) * 1.6 + Vector3(0.0, 0.2, 0.0), hull_mat, 8)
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
		var blade := MeshKit.box(fan, Vector3(1.9, 0.08, 0.2), Vector3.ZERO, dark)
		blade.rotation.y = PI * float(i) / 3.0
	var armor := Node3D.new()
	parent.add_child(armor)
	var plate_nodes: Array[Node3D] = []
	var plate_mats: Array[StandardMaterial3D] = []
	var plate_glows: Array[StandardMaterial3D] = []
	for i in plates:
		var plate := Node3D.new()
		armor.add_child(plate)
		var mat := MeshKit.solid(Color(0.72, 0.68, 0.66))
		var trim := MeshKit.glow(Color(1.0, 0.5, 0.2), 1.2)
		var middle := TAU * float(i) / float(plates)
		var steps := 6
		for k in steps:
			var a := middle + lerpf(-half, half, (float(k) + 0.5) / float(steps))
			var out := Vector3(cos(a), 0.0, sin(a))
			var length := 2.0 * half * ring / float(steps) * 1.12
			var slab := MeshKit.box(plate, Vector3(0.6, 1.15, length), out * ring, mat)
			slab.rotation.y = -a
		# Bright ends mark where the gaps begin.
		for end: float in [-1.0, 1.0]:
			var a := middle + half * end
			var cap := MeshKit.box(plate, Vector3(0.8, 0.3, 0.16), Vector3(cos(a), 0.2, sin(a)) * ring, trim)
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
		var arm := MeshKit.box(armor, Vector3(ring * 0.8, 0.3, 0.4), out * ring * 0.45 + Vector3(0.0, -0.3, 0.0), dark)
		arm.rotation.y = -a
		var cell := Node3D.new()
		cell.position = out * ring * 0.82
		cell.rotation.y = -a
		armor.add_child(cell)
		var tank := MeshKit.cylinder(cell, 0.6, 0.6, 2.0, Vector3.ZERO, hull_mat, 10)
		tank.rotation.x = PI * 0.5
		var glow := MeshKit.glow(Color(1.0, 0.5, 0.18), 1.6)
		MeshKit.box(cell, Vector3(0.5, 0.16, 1.5), Vector3(0.0, 0.6, 0.0), glow)
		for end: float in [-1.0, 1.0]:
			MeshKit.box(cell, Vector3(1.35, 1.35, 0.16), Vector3(0.0, 0.0, end * 0.75), dark)
		cells.append(cell)
		cell_glows.append(glow)
	return {"hull_mat": hull_mat, "core_mat": core_mat, "core": core, "fan": fan, "armor": armor,
		"plates": plate_nodes, "plate_mats": plate_mats, "plate_glows": plate_glows, "cells": cells, "cell_glows": cell_glows}


## The Wyrm's engine: a split armored prow with two horns over a burning boiler. Faces -Z.
static func build_wyrm_head(parent: Node3D) -> Dictionary:
	var hull_mat := MeshKit.solid(Color(0.55, 0.47, 0.42))
	var dark := MeshKit.solid(Color(0.22, 0.18, 0.18))
	var core_mat := MeshKit.glow(Color(1.0, 0.5, 0.18), 2.0)
	MeshKit.box(parent, Vector3(1.7, 0.95, 2.1), Vector3(0.0, 0.0, 0.55), hull_mat)
	MeshKit.box(parent, Vector3(1.15, 0.35, 1.4), Vector3(0.0, 0.62, 0.75), dark)
	for side: float in [-1.0, 1.0]:
		# Two jaws with fire between them.
		var jaw := MeshInstance3D.new()
		jaw.mesh = ShipMeshes.wedge_mesh(2.7, 0.95, 0.8, 0.8)
		jaw.position = Vector3(side * 0.62, 0.0, -1.2)
		jaw.rotation.y = side * 0.14
		jaw.material_override = hull_mat
		parent.add_child(jaw)
		var horn := MeshKit.box(parent, Vector3(0.22, 0.22, 1.7), Vector3(side * 1.15, 0.45, 0.35), dark)
		horn.rotation.y = side * -0.42
		MeshKit.box(parent, Vector3(0.3, 0.3, 0.3), Vector3(side * 0.5, 0.55, -0.55), core_mat)
	MeshKit.box(parent, Vector3(0.34, 0.5, 1.5), Vector3(0.0, 0.1, -1.0), core_mat)
	MeshKit.box(parent, Vector3(0.7, 0.14, 0.7), Vector3(0.0, 0.84, 0.75), core_mat)
	return {"hull_mat": hull_mat, "core_mat": core_mat}


## One car of the Wyrm's train: ribs and side fins around a glowing boiler. The last has a tail.
static func build_wyrm_car(parent: Node3D, last: bool) -> Dictionary:
	var hull_mat := MeshKit.solid(Color(0.62, 0.56, 0.52))
	var dark := MeshKit.solid(Color(0.24, 0.2, 0.2))
	var core_mat := MeshKit.glow(Color(1.0, 0.48, 0.16), 1.4)
	MeshKit.box(parent, Vector3(1.35, 0.8, 1.75), Vector3.ZERO, hull_mat)
	MeshKit.box(parent, Vector3(0.75, 0.16, 1.05), Vector3(0.0, 0.44, 0.0), core_mat)
	MeshKit.box(parent, Vector3(0.4, 0.35, 0.8), Vector3(0.0, 0.0, -1.1), dark)
	for side: float in [-1.0, 1.0]:
		for k in 2:
			var fin := MeshKit.box(parent, Vector3(0.75, 0.16, 0.3), Vector3(side * 0.95, 0.1, -0.35 + 0.75 * k), dark)
			fin.rotation.y = side * -0.5
	if last:
		var tail := MeshInstance3D.new()
		tail.mesh = ShipMeshes.wedge_mesh(1.8, 1.1, 0.5, 0.8)
		tail.rotation.y = PI
		tail.position.z = 1.5
		tail.material_override = hull_mat
		parent.add_child(tail)
	return {"hull_mat": hull_mat, "core_mat": core_mat}


## One plate a dash sheds with Long Body: a curved scale in the metal of the Wyrms.
static func build_scale(parent: Node3D, radius: float) -> void:
	var hull_mat := MeshKit.solid(Color(0.62, 0.56, 0.52))
	var dark := MeshKit.solid(Color(0.24, 0.2, 0.2))
	MeshKit.box(parent, Vector3(radius * 1.5, 0.9, radius * 1.7), Vector3.ZERO, hull_mat)
	MeshKit.box(parent, Vector3(radius * 0.7, 0.2, radius * 1.1), Vector3(0.0, 0.5, 0.0), dark)
	for side: float in [-1.0, 1.0]:
		var fin := MeshKit.box(parent, Vector3(radius * 0.7, 0.3, radius * 0.5), Vector3(side * radius * 0.85, 0.1, 0.0), dark)
		fin.rotation.y = side * -0.5


## The Lodestone: a dark drum with a glowing core between the two arms of a horseshoe magnet,
## one red, one violet. "poles" is the part that turns.
static func build_lodestone(parent: Node3D, radius: float) -> Dictionary:
	var hull_mat := MeshKit.solid(Color(0.4, 0.4, 0.48))
	var dark := MeshKit.solid(Color(0.18, 0.18, 0.24))
	var core_mat := MeshKit.glow(Color(0.62, 0.5, 1.0), 1.7)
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
	var tip := MeshKit.solid(Color(0.9, 0.9, 0.94))
	for side: float in [-1.0, 1.0]:
		var paint := MeshKit.solid(Color(0.85, 0.2, 0.24) if side < 0.0 else Color(0.5, 0.3, 0.85))
		# Half of the bend, then a straight arm ending in a pale pole.
		for k in 4:
			var a := PI * 0.5 + side * (float(k) + 0.5) / 4.0 * PI * 0.5
			var slab := MeshKit.box(poles, Vector3(0.72, 0.8, radius * 0.5), Vector3(cos(a), 0.12, sin(a)) * radius * Vector3(1.0, 1.0, 1.0), paint if k > 0 else hull_mat)
			slab.position.y = 0.2
			slab.rotation.y = -a
		MeshKit.box(poles, Vector3(0.72, 0.8, radius * 0.75), Vector3(-side * radius, 0.2, -radius * 0.36), paint)
		MeshKit.box(poles, Vector3(0.8, 0.88, 0.55), Vector3(-side * radius, 0.2, -radius * 0.86), tip)
	return {"hull_mat": hull_mat, "core_mat": core_mat, "poles": poles}


## What can be torn off The Mirror: two swept wings, a tail fin, three crystals along the spine
## and the heart below them. In the order of Mirror.Part: [{pos, nodes, glow}, ...].
static func build_mirror_parts(parent: Node3D, length: float, width: float, height: float, tint: Color) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var dark := MeshKit.solid(Color(0.24, 0.1, 0.25))
	for side: float in [-1.0, 1.0]:
		var glow := MeshKit.glow(tint, 1.8)
		var wing := Node3D.new()
		wing.position = Vector3(side * width * 0.52, 0.0, length * 0.22)
		parent.add_child(wing)
		var blade := MeshKit.box(wing, Vector3(width * 0.42, height * 0.4, length * 0.3), Vector3.ZERO, dark)
		blade.rotation.y = side * -0.5
		var edge := MeshKit.box(wing, Vector3(width * 0.42, 0.12, 0.2), Vector3(0.0, height * 0.26, -length * 0.1), glow)
		edge.rotation.y = side * -0.5
		out.append({"pos": wing.position, "nodes": [wing], "glow": glow})
	var tail_glow := MeshKit.glow(tint, 1.8)
	var tail := Node3D.new()
	tail.position = Vector3(0.0, height * 0.3, length * 0.5)
	parent.add_child(tail)
	MeshKit.box(tail, Vector3(width * 0.3, height * 0.9, length * 0.16), Vector3.ZERO, dark)
	MeshKit.box(tail, Vector3(width * 0.5, 0.14, length * 0.08), Vector3(0.0, height * 0.5, 0.1), tail_glow)
	out.append({"pos": Vector3(0.0, 0.0, tail.position.z), "nodes": [tail], "glow": tail_glow})
	for spot: Vector2 in [Vector2(0.0, -0.22), Vector2(-0.2, 0.2), Vector2(0.2, 0.2)]:
		var glow := MeshKit.glow(tint, 1.4)
		var gem := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(0.7, 1.3, 0.7)
		gem.mesh = prism
		gem.material_override = glow
		gem.position = Vector3(spot.x * width, height * 1.15, spot.y * length)
		parent.add_child(gem)
		out.append({"pos": Geo.flat(gem.position), "nodes": [gem], "glow": glow})
	var heart_glow := MeshKit.glow(tint.lerp(Color.WHITE, 0.3), 2.0)
	var heart := MeshKit.ball(parent, 0.62, Vector3(0.0, height * 0.75, length * 0.05), heart_glow, 14)
	out.append({"pos": Vector3(0.0, 0.0, heart.position.z), "nodes": [heart], "glow": heart_glow})
	return out


## What can be torn off The Lodestone: four pylons, three coils. Laid out on `frame`, which
## turns: [{pos, nodes, glow}, ...].
static func build_lodestone_parts(frame: Node3D, outer: float, inner: float, tint: Color) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var steel := MeshKit.solid(Color(0.36, 0.35, 0.44))
	var dark := MeshKit.solid(Color(0.18, 0.18, 0.24))
	for i in 7:
		var pylon := i < 4
		var a := TAU * float(i) / 4.0 if pylon else TAU * float(i - 4) / 3.0
		var node := Node3D.new()
		node.position = Vector3(cos(a), 0.0, sin(a)) * (outer if pylon else inner)
		node.rotation.y = -a
		frame.add_child(node)
		var glow := MeshKit.glow(tint, 1.6)
		if pylon:
			MeshKit.box(node, Vector3(1.0, 1.2, 1.9), Vector3.ZERO, steel)
			MeshKit.box(node, Vector3(outer - inner - 0.6, 0.22, 0.34), Vector3(-(outer - inner) * 0.5, -0.3, 0.0), dark)
			for side: float in [-1.0, 1.0]:
				var horn := MeshKit.box(node, Vector3(1.3, 0.5, 0.4), Vector3(0.7, 0.2, side * 0.75), dark)
				horn.rotation.y = side * 0.35
			MeshKit.box(node, Vector3(0.5, 0.2, 1.3), Vector3(0.0, 0.7, 0.0), glow)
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
		out.append({"pos": Geo.flat(node.position), "nodes": [node], "glow": glow})
	return out


## A glowing hoop around a round boss: one for every layer of guard that still stands.
static func guard_hoop(on: Node3D, radius: float, y: float, mat: Material) -> MeshInstance3D:
	var hoop := MeshKit.ring(radius + 0.16, 0.16, mat)
	hoop.position.y = y
	on.add_child(hoop)
	return hoop


## One of the shells that close around a boss's core: a curved piece of armor, shell `k` of `count`.
static func core_shell(on: Node3D, pos: Vector3, radius: float, k: int, count: int) -> Node3D:
	var shell := Node3D.new()
	shell.position = pos + Vector3.UP * 0.35
	on.add_child(shell)
	var steel := MeshKit.solid(Color(0.6, 0.56, 0.58))
	var steps := 4
	var span := TAU / count * 0.82
	for s in steps:
		var a := TAU * k / count + span * ((float(s) + 0.5) / steps - 0.5)
		var slab := MeshKit.box(shell, Vector3(radius * 0.28, radius * 0.62, radius * span / steps * 1.15), Vector3(cos(a), 0.0, sin(a)) * radius, steel)
		slab.rotation = Vector3(0.0, -a, 0.35)
	return shell


## A glowing chevron ahead of a prow: one for every layer of guard that still stands.
static func guard_chevron(on: Node3D, z: float, size: float) -> Node3D:
	var wave := Node3D.new()
	on.add_child(wave)
	var mat := MeshKit.light(Color(1.7, 0.75, 0.35, 0.65), true)
	for side: float in [-1.0, 1.0]:
		MeshKit.box(wave, Vector3(0.3, 0.35, 2.6) * size, Vector3(side * 0.75, 0.3, 1.1) * size, mat).rotation.y = side * 0.55
	wave.position = Vector3(0.0, 0.0, z)
	return wave
