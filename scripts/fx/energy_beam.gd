class_name EnergyBeam
extends Node3D
## A straight burning beam between two points: off, warning (thin flicker, harmless) or on.
## Whoever owns it moves its ends and decides whom it hurts; `touches` does the test.

enum Mode { OFF, WARN, ON }

const REACH := 0.35   ## half-width of the part that burns

var mode: Mode = Mode.OFF
var a: Vector3 = Vector3.ZERO
var b: Vector3 = Vector3.ZERO
var color: Color = Color(1.0, 0.3, 0.42)
var power: float = 1.0        ## brightness and width, e.g. before the triangle tightens

var _shown_a: Vector3 = Vector3.INF
var _shown_b: Vector3 = Vector3.INF
var _core: MeshInstance3D
var _halo: MeshInstance3D
var _core_mat: StandardMaterial3D
var _halo_mat: StandardMaterial3D
var _age: float = randf() * 10.0

static var _box: BoxMesh = null


func _ready() -> void:
	add_to_group("energy_beams")
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _box == null:
		_box = BoxMesh.new()
		_box.size = Vector3.ONE
	_halo_mat = _material()
	_halo = _part(_halo_mat)
	_core_mat = _material()
	_core = _part(_core_mat)


func _material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _part(mat: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _box
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


func set_ends(from: Vector3, to: Vector3) -> void:
	a = Vector3(from.x, 0.0, from.z)
	b = Vector3(to.x, 0.0, to.z)


## Ends to draw at, when they are smoother than the physics positions (moving ships).
func show_at(from: Vector3, to: Vector3) -> void:
	_shown_a = from
	_shown_b = to


func closest(p: Vector3) -> Vector3:
	return Geometry3D.get_closest_point_to_segment(Vector3(p.x, 0.0, p.z), a, b)


func touches(p: Vector3, reach: float) -> bool:
	return mode == Mode.ON and closest(p).distance_to(Vector3(p.x, 0.0, p.z)) < REACH + reach


## True if a move from `p` to `q` goes through the beam.
func crossed_by(p: Vector3, q: Vector3) -> bool:
	return Geometry2D.segment_intersects_segment(Vector2(p.x, p.z), Vector2(q.x, q.z), Vector2(a.x, a.z), Vector2(b.x, b.z)) != null


## Hurts the player if they touch the beam. Dashes and thrusters pass through unharmed.
func burn_player(damage: float) -> bool:
	var player := Game.player as Player
	if not is_instance_valid(player) or player.is_dead or player.is_invulnerable() or not touches(player.global_position, 0.75):
		return false
	var at := closest(player.global_position)
	player.take_damage(damage, at)
	var away := player.global_position - at
	away.y = 0.0
	player.apply_push(away.normalized() * 11.0)
	return true


func _process(delta: float) -> void:
	_age += delta
	_core.visible = mode != Mode.OFF
	_halo.visible = mode == Mode.ON
	if mode == Mode.OFF:
		return
	var from := a if _shown_a == Vector3.INF else _shown_a
	var to := b if _shown_b == Vector3.INF else _shown_b
	from.y = 0.15
	to.y = 0.15
	var length := from.distance_to(to)
	if length < 0.05:
		_core.visible = false
		_halo.visible = false
		return
	var dir := (to - from) / length
	global_transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), (from + to) * 0.5)
	if mode == Mode.WARN:
		var blink := 0.35 + 0.65 * absf(sin(_age * 22.0))
		_core.scale = Vector3(0.09, 0.05, length)
		_core_mat.albedo_color = Color(color.r * 1.6, color.g * 1.6, color.b * 1.6, 0.75 * blink)
		return
	var hum := 1.0 + 0.16 * sin(_age * 31.0) + 0.1 * sin(_age * 47.0)
	_core.scale = Vector3(0.17 * hum * power, 0.1, length)
	_core_mat.albedo_color = Color(2.4, 2.1, 2.2, 1.0)
	_halo.scale = Vector3(REACH * 2.0 * hum * power, 0.06, length)
	_halo_mat.albedo_color = Color(color.r * 2.0 * power, color.g * 2.0 * power, color.b * 2.0 * power, 0.5)
