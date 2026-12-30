class_name Fx
extends RefCounted
## One-shot visual effects. Every effect frees itself when done.

const RING: Shader = preload("res://shaders/shock_ring.gdshader")
const SLASH: Shader = preload("res://shaders/slash.gdshader")

static var _shard_mesh: ArrayMesh = null
static var _spark_mesh: BoxMesh = null

## Active light flashes, read by EnvLighting to light the grid and the cloud sea.
## Each: {pos: Vector3, color: Color, energy: float, radius: float, t0: float, dur: float}
static var flashes: Array[Dictionary] = []
const MAX_FLASHES := 8

## Bends in the floor grid and the clouds, read by EnvLighting.
## Each: {pos: Vector3, radius: float, strength: float, t0: float, dur: float}
static var warps: Array[Dictionary] = []
const MAX_WARPS := 4
const MAX_FLASH_LIGHTS := 10
static var _live_lights: int = 0


static func _world(from: Node) -> Node:
	var scene := from.get_tree().current_scene
	return scene if scene != null else from.get_tree().root


## Adds an effect node to the world. Effects are static or tweened every rendered
## frame, so they opt out of physics interpolation (otherwise they would lag or slide in).
static func _add(from: Node, node: Node3D, pos: Variant = null) -> void:
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var world := _world(from)
	if pos != null:
		# Place the node before it enters the tree, so nothing (particles above all)
		# ever runs a frame at the world origin.
		var at: Vector3 = pos
		if world is Node3D:
			at = (world as Node3D).global_transform.affine_inverse() * at
		node.position = at
	world.add_child(node)


## A flat triangle that lies on the plane the ships fly on: what everything here breaks into.
static func shard_mesh() -> ArrayMesh:
	if _shard_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p: Vector3 in [Vector3(0.0, 0.0, -1.0), Vector3(0.62, 0.0, 0.62), Vector3(-0.62, 0.0, 0.62)]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
		_shard_mesh = st.commit()
	return _shard_mesh


## Burst of glowing shards.
static func burst(from: Node, pos: Vector3, color: Color, amount: int = 24, speed: float = 12.0, size: float = 0.22) -> void:
	_scatter(from, pos, MeshKit.glow(color, 2.0), amount, speed, size, 0.6)


## A ship breaks up: big plates of its own color that spin away and shrink.
static func wreckage(from: Node, pos: Vector3, color: Color, amount: int, speed: float, size: float) -> void:
	_scatter(from, pos, MeshKit.glow(color, 0.95), amount, speed, size, 1.1)
	_scatter(from, pos, MeshKit.glow(color.lerp(Color.WHITE, 0.25), 1.1), ceili(amount * 0.5), speed * 0.7, size * 0.6, 0.9)


static func _scatter(from: Node, pos: Vector3, mat: Material, amount: int, speed: float, size: float, lifetime: float) -> void:
	var p := CPUParticles3D.new()
	p.mesh = shard_mesh()
	p.material_override = mat
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3(0, 0.3, 0)
	p.spread = 180.0
	p.flatness = 0.6
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.damping_min = speed * 0.72 / lifetime
	p.damping_max = speed * 1.08 / lifetime
	p.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ROTATE_Y, true)
	p.angle_max = 360.0
	p.angular_velocity_min = -500.0
	p.angular_velocity_max = 500.0
	p.scale_amount_min = size * 0.5
	p.scale_amount_max = size * 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = curve
	p.emitting = false   # CPUParticles3D starts emitting by default; wait until placed
	_add(from, p, pos)
	p.restart()
	p.finished.connect(p.queue_free)


## Streaks of light thrown along `dir`, `spread` degrees to each side.
static func sparks(from: Node, pos: Vector3, dir: Vector3, color: Color, amount: int, speed: float, spread: float = 30.0, size: float = 1.0) -> void:
	if _spark_mesh == null:
		_spark_mesh = BoxMesh.new()
		_spark_mesh.size = Vector3(0.09, 1.0, 0.09)
	var p := CPUParticles3D.new()
	p.mesh = _spark_mesh
	p.material_override = MeshKit.glow(color.lerp(Color.WHITE, 0.35), 2.2)
	p.amount = amount
	p.lifetime = 0.42
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = dir
	p.spread = spread
	p.flatness = 0.8
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.damping_min = speed * 1.6
	p.damping_max = speed * 2.2
	p.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.7
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = curve
	p.emitting = false
	_add(from, p, pos)
	p.restart()
	p.finished.connect(p.queue_free)


## A blade of light along `dir`, centered on `pos`, that snaps shut.
static func slash(from: Node, pos: Vector3, dir: Vector3, color: Color, length: float, width: float, duration: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SLASH
	mat.set_shader_parameter("tint", color)
	var mi := MeshKit.floor_plane(Vector2(length, width), mat)
	mi.rotation.y = Geo.yaw(dir) + PI * 0.5
	_add(from, mi, pos + Vector3(0.0, 0.9, 0.0))
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void: mat.set_shader_parameter("age", t), 0.0, 1.0, duration)
	tw.tween_callback(mi.queue_free)


## A pressure wave that runs outward over the floor, e.g. at a ram impact.
static func ring(from: Node, pos: Vector3, color: Color, max_radius: float = 3.0, duration: float = 0.3) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = RING
	mat.set_shader_parameter("tint", Vector3(color.r, color.g, color.b) * 1.5)
	var mi := MeshKit.floor_plane(Vector2(2.0, 2.0), mat)
	_add(from, mi, pos + Vector3(0, 0.1, 0))
	mi.scale = Vector3.ONE * max_radius * 0.25
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * max_radius, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(t: float) -> void: mat.set_shader_parameter("age", t), 0.0, 1.0, duration)
	tw.chain().tween_callback(mi.queue_free)


## Floating damage number.
static func number(from: Node, pos: Vector3, value: float, color: Color = Color.WHITE, big: bool = false) -> void:
	var label := Label3D.new()
	label.text = str(roundi(value))
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 96 if big else 64
	label.outline_size = 18
	label.pixel_size = 0.01
	label.modulate = color
	label.outline_modulate = Color(0, 0, 0, 0.8)
	_add(from, label, pos + Vector3(randf_range(-0.4, 0.4), 1.5, 0))
	var tw := label.create_tween().set_parallel(true)
	tw.tween_property(label, "global_position:y", label.global_position.y + 1.6, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(label, "modulate:a", 0.0, 0.35).set_delay(0.35)
	tw.tween_property(label, "outline_modulate:a", 0.0, 0.35).set_delay(0.35)
	tw.chain().tween_callback(label.queue_free)


## Translucent copy of a mesh that fades out: used for the dash trail.
static func afterimage(from: Node, mesh: Mesh, xform: Transform3D, color: Color, duration: float = 0.25) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := MeshKit.light(Color(color.r, color.g, color.b, 0.45))
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(from, mi, xform.origin)
	mi.global_transform = xform
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.tween_callback(mi.queue_free)


## Expanding ring on the ground to warn where an enemy is about to appear.
static func spawn_marker(from: Node, pos: Vector3, duration: float) -> void:
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 4
	mi.mesh = torus
	var mat := MeshKit.light(Color(1.6, 0.5, 0.25, 0.0))
	mi.material_override = mat
	_add(from, mi, pos)
	mi.scale = Vector3(2.5, 0.2, 2.5)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.2, 0.2, 1.2), duration)
	tw.tween_property(mat, "albedo_color:a", 0.9, duration * 0.5)
	tw.chain().tween_callback(mi.queue_free)


## A thin bright line between two points: lightning (jagged) or a laser.
static func beam(from: Node, a: Vector3, b: Vector3, color: Color, duration: float = 0.15, jagged: bool = false) -> void:
	var root := Node3D.new()
	_add(from, root, Vector3.ZERO)
	var mat := MeshKit.light(Color(color.r * 3.0, color.g * 3.0, color.b * 3.0, 1.0))
	var steps := 5 if jagged else 1
	var prev := a
	for i in steps:
		var next := a.lerp(b, float(i + 1) / float(steps))
		if jagged and i < steps - 1:
			next += Vector3(randf_range(-0.7, 0.7), 0.0, randf_range(-0.7, 0.7))
		var length := prev.distance_to(next)
		if length > 0.02:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.12, 0.12, length)
			mi.mesh = bm
			mi.material_override = mat
			mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			root.add_child(mi)
			mi.global_transform = Transform3D(Basis.looking_at(next - prev, Vector3.UP), (prev + next) * 0.5 + Vector3(0, 0.6, 0))
		prev = next
	var tw := root.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.tween_callback(root.queue_free)


## Red ground disc that fills up over `duration`: something lands here when it is full.
static func danger_zone(from: Node, pos: Vector3, radius: float, duration: float) -> void:
	var root := Node3D.new()
	_add(from, root, Vector3(pos.x, -0.4, pos.z))
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = radius
	disc_mesh.bottom_radius = radius
	disc_mesh.height = 0.04
	disc_mesh.radial_segments = 32
	for k in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = disc_mesh
		var mat := MeshKit.light(Color(1.7, 0.35, 0.15, 0.22 if k == 0 else 0.4))
		mi.material_override = mat
		mi.position.y = 0.05 * k
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		root.add_child(mi)
		if k == 1:
			mi.scale = Vector3(0.05, 1.0, 0.05)
			mi.create_tween().tween_property(mi, "scale", Vector3.ONE, duration)
	root.create_tween().tween_callback(root.queue_free).set_delay(duration)


## A short burst of real light: lights nearby ships (OmniLight3D) and, through
## EnvLighting, the grid and the clouds below. `energy` ~1 small, ~6 big, ~10 huge.
static func flash(from: Node, pos: Vector3, color: Color, energy: float, radius: float, duration: float) -> void:
	flashes.append({"pos": pos, "color": color, "energy": energy, "radius": radius, "t0": Game.time, "dur": duration})
	if flashes.size() > MAX_FLASHES:
		flashes.pop_front()
	if _live_lights >= MAX_FLASH_LIGHTS:
		return
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = radius
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	light.light_specular = 0.6
	_add(from, light, pos + Vector3(0.0, 1.6, 0.0))
	_live_lights += 1
	light.tree_exited.connect(func() -> void: _live_lights -= 1)
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(light.queue_free)


## Bends the floor and the clouds. `strength` above 0 sends a wave outward to `radius`;
## below 0 pulls everything toward `pos` for `duration`.
static func warp(pos: Vector3, radius: float, strength: float, duration: float) -> void:
	warps.append({"pos": pos, "radius": radius, "strength": strength, "t0": Game.time, "dur": duration})
	if warps.size() > MAX_WARPS:
		warps.pop_front()


## Pushes ships near an explosion away from it (no damage): blasts move the world.
static func shockwave(from: Node, pos: Vector3, radius: float, strength: float, exclude: Node = null) -> void:
	warp(pos, radius * 1.3, clampf(strength * 0.14, 0.6, 2.4), 0.45)
	for e in Enemy.alive(from):
		if e == exclude:
			continue
		var d := Geo.to(pos, e.global_position)
		var l := d.length()
		if l < 0.01 or l > radius:
			continue
		e.apply_central_impulse(d / l * strength * (1.0 - l / radius) * e.mass / e.knockback_resistance)
	var player := Game.player as Player
	if is_instance_valid(player):
		var d := Geo.to(pos, player.global_position)
		var l := d.length()
		if l > 0.01 and l < radius:
			player.apply_push(d / l * strength * 0.6 * (1.0 - l / radius))
