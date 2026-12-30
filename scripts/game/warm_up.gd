class_name WarmUp
extends Node3D
## Draws one of everything behind a loading screen when the game starts. The graphics card builds a
## program the first time it draws a kind of material, and in a browser that freezes the game for a
## tenth of a second or more. Here it happens before there is anything to miss.
## A new kind of material (another blend mode, another shader) belongs in _materials().

const FLOOR := 1.0
const GAP := 2.6
const COLUMNS := 9

## The programs go away with the last material that uses them, so one of each stays.
static var _kept: Array[Material] = []
static var _loaded: Array[Resource] = []

var _bar: ProgressBar


static func is_needed(args: PackedStringArray) -> bool:
	return _kept.is_empty() and DisplayServer.get_name() != "headless" and (args.is_empty() or "--warm" in args)


func run() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cover()
	await get_tree().process_frame
	WyrmCoil.prepare()
	var things := _gallery()
	_bar.max_value = things.size() * 2 + Encounters.SHIPS.size() + Arena.BOSS_PATHS.size()
	# Once in the dark, once lit by a lamp: those are different programs.
	for lit: bool in [false, true]:
		for t in things:
			t.hide()
		if lit:
			var lamp := OmniLight3D.new()
			lamp.omni_range = 45.0
			lamp.light_energy = 0.05
			add_child(lamp)
		for t in things:
			t.show()
			await _step()
	# A ship puts its hull together from many parts the first time. Bosses are only loaded.
	for path: String in Encounters.SHIPS.values():
		var data := load(path) as EnemyData
		_loaded.append(data)
		var ship := data.scene.instantiate() as Enemy
		ship.data = data
		ship.process_mode = Node.PROCESS_MODE_DISABLED
		ship.position.y = -60.0
		add_child(ship)
		ship.free()
		await _step()
	for path: String in Arena.BOSS_PATHS.values():
		_loaded.append(load(path))
		await _step()
	queue_free()


func _step() -> void:
	_bar.value += 1.0
	await get_tree().process_frame


func _cover() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var line := Control.new()   # lines on the HUD have a program too
	line.draw.connect(func() -> void: line.draw_line(Vector2.ZERO, Vector2(50, 50), Color.WHITE, 2.0))
	layer.add_child(line)
	var back := ColorRect.new()
	back.color = Color(0.02, 0.03, 0.06)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(back)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(middle)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	middle.add_child(column)
	column.add_child(UiKit.label("RUSH & DASH", 52, Color.WHITE, true))
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(420, 8)
	_bar.add_theme_stylebox_override("background", UiKit.box(Color(1, 1, 1, 0.1), Color.TRANSPARENT, 0, 4, 0))
	_bar.add_theme_stylebox_override("fill", UiKit.box(UiKit.LINE, Color.TRANSPARENT, 0, 4, 0))
	column.add_child(_bar)


func _gallery() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for mat in _materials():
		_kept.append(mat)
		out.append(MeshKit.floor_plane(Vector2.ONE, mat))
	# The ones that particles and the long Wyrm use, drawn as a swarm.
	for mat: Material in [MeshKit.glow(Color.WHITE), _painted(MeshKit.light(Color.WHITE)), _engine_dot(), MeshKit.solid(Color.WHITE)]:
		_kept.append(mat)
		var swarm := MultiMeshInstance3D.new()
		swarm.multimesh = MultiMesh.new()
		swarm.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		swarm.multimesh.use_colors = true
		swarm.multimesh.mesh = Fx.shard_mesh()
		swarm.multimesh.instance_count = 2
		for i in 2:
			swarm.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(i, 0, 0)))
			swarm.multimesh.set_instance_color(i, Color.WHITE)
		swarm.material_override = mat
		out.append(swarm)
	for on_top: bool in [false, true]:
		var words := Label3D.new()
		words.text = "0123456789"
		words.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		words.no_depth_test = on_top
		out.append(words)
	for i in out.size():
		# Up the screen, out of reach of the lamp on the player's engine.
		out[i].position = Vector3((i % COLUMNS - COLUMNS * 0.5) * GAP, FLOOR, -8.0 - floorf(float(i) / COLUMNS) * GAP)
		add_child(out[i])
	return out


func _materials() -> Array[Material]:
	var hull := _painted(MeshKit.solid(Color.WHITE))
	hull.vertex_color_is_srgb = true
	var out: Array[Material] = [
		MeshKit.solid(Color.WHITE), hull,
		MeshKit.glow(Color.WHITE), _two_sided(_painted(MeshKit.glow(Color.WHITE))),
		_haze(), _two_sided(_haze()), _two_sided(_painted(_haze())), _on_top(_haze()), _on_top(_two_sided(_haze())),
		MeshKit.light(Color.WHITE, true), _two_sided(MeshKit.light(Color.WHITE, true)),
	]
	for shader: Shader in [Fx.RING, Fx.SLASH, StateLook.OVERLAY, WarningLane.SHADER, DashTrail.WAKE, PlayerLook.BOW,
			EncounterOrb.SHADER, JetStream.SHADER, WeaverWeb.SHADER]:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		out.append(mat)
	return out


static func _haze() -> StandardMaterial3D:
	return MeshKit.light(Color(1.0, 1.0, 1.0, 0.5))


static func _painted(mat: StandardMaterial3D) -> StandardMaterial3D:
	mat.vertex_color_use_as_albedo = true
	return mat


static func _two_sided(mat: StandardMaterial3D) -> StandardMaterial3D:
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func _on_top(mat: StandardMaterial3D) -> StandardMaterial3D:
	mat.no_depth_test = true
	return mat


static func _engine_dot() -> StandardMaterial3D:
	var mat := _painted(MeshKit.light(Color.WHITE, true))
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return mat
