class_name JetStream
extends Node3D
## Sector 1 hazard: a lane of wind right across the arena. It carries everything along, and
## thrown ships most of all, so a ship knocked into it usually leaves the arena. A dash along the
## lane turns the wind that way and sends a gust ahead of the ship.

const WIDTH := 6.5
const PLAYER_PUSH := 15.0
const SHIP_PUSH := 5.0
const THROWN_PUSH := 34.0
const GUST_WAIT := 5.0
const GUST_REACH := 15.0
const GUST_PUSH := 13.0

var dir: Vector3 = Vector3.RIGHT
var _mat: ShaderMaterial
var _on: float = 0.0
var _removing: bool = false
var _gust_wait: float = 0.0

static var _shader: Shader = null


func _ready() -> void:
	add_to_group("sector_hazards")
	add_to_group("dashables")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float amount = 0.0;
uniform float radius = 28.0;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// UV.x across the lane, UV.y along the wind.
	float row = floor(UV.x * 14.0);
	float h = hash(vec2(row, 3.0));
	float t = fract(UV.y * 3.0 - TIME * (0.5 + 0.5 * h) + h * 7.0);
	float across = abs(fract(UV.x * 14.0) - 0.5) * 2.0;
	float streak = smoothstep(0.35, 1.0, t) * (1.0 - smoothstep(0.96, 1.0, t)) * (1.0 - smoothstep(0.15, 0.5, across));
	float side = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	float rim = smoothstep(0.04, 0.0, min(UV.x, 1.0 - UV.x));
	float inside = smoothstep(radius + 1.0, radius - 3.0, length(wp.xz));
	ALBEDO = vec3(0.6, 0.85, 1.0) * (streak * side * 0.55 + 0.05 + rim * 0.22) * inside * amount;
}
"""
	var lane := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(WIDTH, Game.ARENA_RADIUS * 2.2)
	lane.mesh = plane
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.set_shader_parameter("radius", Game.ARENA_RADIUS)
	lane.material_override = _mat
	lane.position.y = -0.55
	add_child(lane)
	rotation.y = atan2(dir.x, dir.z)   # +Z of the plane (UV.y grows that way) along the wind


## 0 outside the lane, 1 in its middle.
func strength_at(p: Vector3) -> float:
	var rel := p - global_position
	rel.y = 0.0
	var off := absf((rel - dir * rel.dot(dir)).length())
	return smoothstep(WIDTH * 0.5, WIDTH * 0.5 - 1.2, off) * _on


func on_dash(player: Player, dash: Vector3) -> void:
	if _removing or _gust_wait > 0.0 or absf(dash.dot(dir)) < 0.75 or strength_at(player.global_position) < 0.4:
		return
	_gust_wait = GUST_WAIT
	if dash.dot(dir) < 0.0:
		dir = -dir
		rotation.y = atan2(dir.x, dir.z)
	player.stats["gusts"] = int(player.stats.get("gusts", 0)) + 1
	Sound.play(&"wind")
	_on = 2.2   # the lane flares, then settles
	Game.shake(0.2)
	for k in 3:
		var at := player.global_position + dir * (3.0 + 4.0 * k)
		Fx.ring(self, at, Color(0.7, 0.92, 1.0), 3.4 - 0.5 * k, 0.3 + 0.1 * k)
		Fx.flash(self, at, Color(0.6, 0.85, 1.0), 3.0, 8.0, 0.4)
	Fx.warp(player.global_position + dir * 4.0, 9.0, 1.8, 0.5)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or not e.can_fall() or strength_at(e.global_position) < 0.3:
			continue
		var ahead := (e.global_position - player.global_position).dot(dir)
		if ahead > 0.0 and ahead < GUST_REACH:
			e.take_ram(4.0, dir * GUST_PUSH, &"gust")


func _physics_process(delta: float) -> void:
	_gust_wait = maxf(_gust_wait - delta, 0.0)
	_on = move_toward(_on, 0.0 if _removing else 1.0, delta * 1.4)
	_mat.set_shader_parameter("amount", _on)
	if _removing:
		if _on <= 0.0:
			queue_free()
		return
	var player := Game.player as Player
	if is_instance_valid(player) and not player.is_dead and not player.is_dashing:
		player.velocity += dir * PLAYER_PUSH * strength_at(player.global_position) * delta
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or not e.can_fall():
			continue
		var push := THROWN_PUSH if e.is_launched() else SHIP_PUSH
		e.apply_central_force(dir * push * strength_at(e.global_position) * e.mass)


func remove() -> void:
	_removing = true
