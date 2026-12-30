class_name WeaverWeb
extends MeshInstance3D
## The web the Weaver spins around its triangle, all the way to the rim. While it burns there is
## only one place to be: inside. It is spun from the triangle outward, and harmless until it is
## complete. Then it waits a moment for a player who is still outside.

const SHADER: Shader = preload("res://shaders/burning_web.gdshader")
const SPIN_TIME := 1.1          ## seconds to spin it
const PATIENCE := 1.5           ## seconds it waits for a player outside
const GRACE := 0.45             ## seconds outside before it burns
const AGAIN := 0.7              ## and between two burns
const STEPS := 40               ## points along one side of the triangle
const THREADS := 5.0            ## outward threads per side
const DEPTH := -0.4             ## under the ships

@export var damage: float = 12.0

var is_live: bool = false

var _grown: float = 0.0
var _waited: float = 0.0
var _out: float = 0.0
var _hit: float = 0.0
var _mat: ShaderMaterial
var _im := ImmediateMesh.new()
var _corners := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _im
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("tint", Weaver.THREAD)
	visible = false


## Called every frame. `spun`: the Weaver holds its web right now.
func tick(delta: float, at: Array[Vector3], spun: bool, player: Player) -> void:
	for i in 3:
		_corners[i] = Vector2(at[i].x, at[i].z)
	_hit = move_toward(_hit, 0.0, delta * 3.0)
	if spun:
		_grown = minf(_grown + delta / SPIN_TIME, 1.0)
		if _grown >= 1.0 and not is_live:
			_waited += delta
		if _waited > 0.0 and not is_live and (holds(player.global_position) or _waited > PATIENCE):
			is_live = true
			_out = 0.0
			Sound.play(&"warn")
			Fx.warp(Geo.flat(player.global_position), 14.0, 1.2, 0.5)
	else:
		drop()
	if is_live:
		_burn(delta, player)
	_draw_web()


func drop() -> void:
	_grown = 0.0
	_waited = 0.0
	_out = 0.0
	is_live = false


## True inside the triangle.
func holds(at: Vector3) -> bool:
	return Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), _corners)


func _burn(delta: float, player: Player) -> void:
	if player.is_dead or holds(player.global_position):
		_out = 0.0
		return
	if player.is_invulnerable():
		return   # a dash or a thrust is safe, landing out there is not
	_out += delta
	if _out < GRACE:
		return
	_out = GRACE - AGAIN
	_hit = 1.0
	player.count("web_burns")
	player.take_damage(damage, player.global_position)
	Fx.flash(self, player.global_position, Weaver.THREAD, 4.0, 8.0, 0.25)
	var middle := (_corners[0] + _corners[1] + _corners[2]) / 3.0
	player.apply_push(Geo.to(player.global_position, Vector3(middle.x, 0.0, middle.y)).normalized() * 9.0)


func _draw_web() -> void:
	visible = _grown > 0.0
	if not visible:
		return
	_mat.set_shader_parameter("grown", _grown)
	_mat.set_shader_parameter("live", 1.0 if is_live else 0.0)
	_mat.set_shader_parameter("hit", _hit)
	var middle := (_corners[0] + _corners[1] + _corners[2]) / 3.0
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _mat)
	for k in STEPS * 3 + 1:
		var side := (k / STEPS) % 3
		var share := float(k % STEPS) / STEPS
		var p := _corners[side].lerp(_corners[(side + 1) % 3], share)
		var way := (p - middle).normalized()
		var from := Vector3(p.x, 0.0, p.y)
		var far := Geo.to_edge(from, Vector3(way.x, 0.0, way.y)) if p.length() < Game.ARENA_RADIUS else 0.0
		var u := float(k) / STEPS * THREADS
		_im.surface_set_uv(Vector2(u, 0.0))
		_im.surface_add_vertex(Vector3(p.x, DEPTH, p.y))
		_im.surface_set_uv(Vector2(u, far))
		_im.surface_add_vertex(Vector3(p.x + way.x * far, DEPTH, p.y + way.y * far))
	_im.surface_end()
