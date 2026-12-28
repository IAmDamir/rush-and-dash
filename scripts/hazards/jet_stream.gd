class_name JetStream
extends Node3D
## Sector 1 hazard: a lane of wind right across the arena. It carries everything along, and
## thrown ships most of all, so a ship knocked into it usually leaves the arena.

const WIDTH := 6.5
const PLAYER_PUSH := 15.0
const SHIP_PUSH := 5.0
const THROWN_PUSH := 34.0

var dir: Vector3 = Vector3.RIGHT
var _mat: ShaderMaterial
var _on: float = 0.0
var _removing: bool = false

static var _shader: Shader = null


func _ready() -> void:
	add_to_group("sector_hazards")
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


func _physics_process(delta: float) -> void:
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
