class_name World
extends Node3D
## The place a sector is in: its light, the ground, the rim and the sky below. Between two sectors
## it does not move: the ground dissolves around the ship, and the next one takes shape there.

## The jump: the new sector has begun to appear.
signal arrived

const CLOUDS: Texture2D = preload("res://textures/clouds.png")
const SKY_SHADER: Shader = preload("res://shaders/cloud_sea.gdshader")
const GROUND_SHADER: Shader = preload("res://shaders/ground.gdshader")
const GROUND_Y := -1.0
const SKY_Y := -12.0
const BUOYS := 36

const LEAVE_TIME := 1.0
const ARRIVE_TIME := 1.2
const JUMP_REACH := 75.0       ## the front has then passed everything the camera can see

var _look: Dictionary = {}
var _env: Environment
var _sun: DirectionalLight3D
var _sky: ShaderMaterial
var _ground: ShaderMaterial
var _rim_mat: StandardMaterial3D
var _buoy_mat: StandardMaterial3D


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build_light()
	_sky = _build_plane(SKY_SHADER, Vector2(500, 500), SKY_Y)
	_sky.set_shader_parameter("clouds_map", CLOUDS)
	_sky.set_shader_parameter("arena_radius", Game.ARENA_RADIUS)
	_ground = _build_plane(GROUND_SHADER, Vector2.ONE * Game.ARENA_RADIUS * 2.0, GROUND_Y)
	_ground.set_shader_parameter("radius", Game.ARENA_RADIUS)
	_ground.render_priority = -10   # under every lane, ring and trap that lies on it
	_build_rim()
	var lighting := EnvLighting.new()
	lighting.materials = [_sky, _ground]
	add_child(lighting)
	set_look(Sectors.info(0).look)


# --- Looks ------------------------------------------------------------------------------

## Colors and materials of a sector, see Sectors.TABLE.
func set_look(look: Dictionary) -> void:
	_look = look
	_env.background_color = look.background
	_env.ambient_light_color = look.ambient
	_sun.light_color = look.sun
	for key: String in ["deep_color", "mid_color", "light_color", "vein_color", "thread_color"]:
		_sky.set_shader_parameter(key, look[key])
	for key: String in ["ground_color", "grid_color", "crack_color", "cover", "haze", "columns", "weave"]:
		_ground.set_shader_parameter(key, look[key])
	if look.has("dust_color"):
		_ground.set_shader_parameter("dust_color", look.dust_color)
	_rim_mat.albedo_color = Color(look.rim, 0.55)
	_buoy_mat.albedo_color = look.buoy


# --- The jump ---------------------------------------------------------------------------

## The world falls apart from the ship outward, down to the bare grid, and another one takes shape
## the same way. The ship and the rim stay where they are.
func jump_to(look: Dictionary) -> void:
	var at := Geo.flat(Game.player.global_position)
	var old_glow: Color = _look.grid_color
	Sound.play(&"dissolve")
	Fx.ring(self, at, old_glow, 7.0, 0.5)
	Fx.warp(at, 16.0, 1.6, 0.8)
	Game.shake(0.25)
	await _sweep(at, old_glow, -1.0, LEAVE_TIME)
	set_look(look)
	at = Geo.flat(Game.player.global_position)
	Sound.play(&"arrive")
	Fx.ring(self, at, look.grid_color, 10.0, 0.5)
	Fx.flash(self, at, look.grid_color, 5.0, 16.0, 0.6)
	Fx.warp(at, 18.0, 1.8, 0.9)
	Game.shake(0.35)
	arrived.emit()
	await _sweep(at, look.grid_color, 1.0, ARRIVE_TIME)


## Runs the front of the jump from `at` outward. `side`: 1 = the world appears, -1 = it goes.
func _sweep(at: Vector3, glow: Color, side: float, duration: float) -> void:
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void: _set_front(at, glow, JUMP_REACH * pow(t, 1.5), side), 0.0, 1.0, duration)
	await tw.finished


func _set_front(at: Vector3, glow: Color, front: float, side: float) -> void:
	for mat: ShaderMaterial in [_sky, _ground]:
		mat.set_shader_parameter("jump", Vector4(at.x, at.z, front, side))
		mat.set_shader_parameter("jump_color", glow)


# --- Building it ------------------------------------------------------------------------

func _build_light() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_energy = 0.6
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.glow_enabled = true
	_env.glow_intensity = 0.8
	_env.glow_bloom = 0.1
	_env.glow_hdr_threshold = 1.0
	var holder := WorldEnvironment.new()
	holder.environment = _env
	add_child(holder)
	_sun = DirectionalLight3D.new()
	_sun.light_energy = 1.3
	_sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	_sun.shadow_enabled = false
	add_child(_sun)


func _build_plane(shader: Shader, size: Vector2, y: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var plane := MeshKit.floor_plane(size, mat)
	plane.position.y = y
	add_child(plane)
	return mat


## A glowing ring with buoys on it: beyond it ships fall into the sky.
func _build_rim() -> void:
	_rim_mat = MeshKit.light(Color.WHITE)
	var ring := MeshKit.ring(Game.ARENA_RADIUS + 0.12, 0.24, _rim_mat, 128, 0.3)
	ring.position.y = -0.6
	add_child(ring)
	_buoy_mat = MeshKit.glow(Color.WHITE, 1.0)
	for i in BUOYS:
		var a := TAU * float(i) / BUOYS
		var at := Vector3(cos(a) * Game.ARENA_RADIUS, -0.5, sin(a) * Game.ARENA_RADIUS)
		MeshKit.cylinder(self, 0.18, 0.3, 0.6, at, _buoy_mat, 6)
