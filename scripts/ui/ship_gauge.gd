class_name ShipGauge
extends Node3D
## Hull and energy drawn around the player's ship, so nobody has to look at a corner of the screen:
## hull on the left arc, one segment per pip on the right arc, in groups of three: one group, one dash.
## With Chain Nova, dots above the ship count the kills up to the next one.
## Stays level and does not turn with the ship.

const RADIUS := 3.0
const SIZE := 8.0          ## side of the quad the arcs are drawn on
const LOW_HULL := 0.3

const SHADER := "
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;

uniform float hull = 1.0;
uniform float hull_before = 1.0;    // where the hull was before the last hit
uniform float reclaim = 0.0;        // share of the hull a dash hit can still win back
uniform float pips = 6.0;
uniform float max_pips = 6.0;
uniform vec3 hull_color = vec3(0.35, 0.9, 1.0);
uniform vec3 charge_color = vec3(0.45, 0.95, 1.0);
uniform float filling = 1.0;        // 0 while the refill waits after a use
uniform float alarm = 0.0;          // dash pressed without the energy
uniform float radius = 0.75;        // in half quads
uniform float strength = 1.0;
uniform float kills = 0.0;          // toward the next Chain Nova
uniform float kills_need = 0.0;     // 0 without the card
uniform float kills_glow = 0.0;     // the next kill sets it off

const float SPAN = 0.95;            // half of each arc, in radians
const float WIDTH = 0.032;
const float NARROW = 0.007;         // half the gap between two pips, share of the arc
const float WIDE = 0.024;           // and between two groups of three
const float DOT = 0.05;
const float DOT_GAP = 0.19;         // radians

float band(float d, float width, float aa) {
	return 1.0 - smoothstep(width - aa, width + aa, abs(d));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float r = length(p);
	float aa = fwidth(r);
	float angle = atan(p.y, abs(p.x));             // -SPAN..SPAN, bottom to top, on both sides
	float t = (angle + SPAN) / (2.0 * SPAN);
	float at = aa / max(r, 0.01) / (2.0 * SPAN);
	float inside = smoothstep(-at, at, t) * (1.0 - smoothstep(1.0 - at, 1.0 + at, t));
	float line = band(r - radius, WIDTH, aa) * inside;
	float back = band(r - radius, WIDTH + 0.018, aa) * inside;
	vec3 color = vec3(0.02, 0.04, 0.08);
	float alpha = back * 0.6;
	if (p.x < 0.0) {
		float on = 1.0 - smoothstep(hull - at, hull + at, t);
		float lost = (1.0 - smoothstep(hull_before - at, hull_before + at, t)) * (1.0 - on);
		color = mix(color, vec3(1.0, 0.95, 0.9), line * lost);
		float back_part = (1.0 - smoothstep(hull + reclaim - at, hull + reclaim + at, t)) * (1.0 - on) * step(0.001, reclaim);
		color = mix(color, vec3(1.0, 0.68, 0.15), line * back_part);
		color = mix(color, hull_color, line * on);
		alpha = max(alpha, line * max(on, max(lost, back_part)) * 0.95);
	} else {
		float seg = t * max_pips;
		float i = clamp(floor(seg), 0.0, max_pips - 1.0);
		float f = seg - i;
		// A narrow gap between two pips, a wide one between two dashes.
		float below = mod(i, 3.0) < 0.5 ? WIDE : NARROW;
		float above = mod(i, 3.0) > 1.5 ? WIDE : NARROW;
		float cut = smoothstep(0.0, at * max_pips, min(f - below * max_pips, 1.0 - f - above * max_pips));
		float fill = clamp(pips - i, 0.0, 1.0);
		float full = step(0.999, fill);
		float on = max(full, 1.0 - smoothstep(fill - 0.01, fill + 0.01, f));
		color = mix(color, mix(mix(vec3(0.42, 0.45, 0.52), charge_color * 0.62, filling), charge_color, full), line * on * cut);
		color = mix(color, vec3(1.0, 0.2, 0.15), line * (1.0 - on) * alarm);
		alpha = max(alpha * cut, line * cut * alarm);
		alpha = max(alpha, line * on * cut * 0.95);
	}
	if (kills_need > 0.5) {
		float way = atan(p.x, p.y) / DOT_GAP + (kills_need - 1.0) * 0.5;   // 0 at the first dot
		float n = clamp(round(way), 0.0, kills_need - 1.0);
		float a = (n - (kills_need - 1.0) * 0.5) * DOT_GAP;
		float d = length(p - vec2(sin(a), cos(a)) * radius);
		float have = clamp(kills - n, 0.0, 1.0);
		float last = step(kills_need - 1.5, n) * kills_glow;
		float edge = 1.0 - smoothstep(DOT + 0.018 - aa, DOT + 0.018 + aa, d);
		float disc = 1.0 - smoothstep(DOT - aa, DOT + aa, d);
		float full = 1.0 - smoothstep(DOT * sqrt(have) - aa, DOT * sqrt(have) + aa, d);
		vec3 dot_color = mix(vec3(0.24, 0.17, 0.36), vec3(0.84, 0.62, 1.0), full * step(0.01, have));
		dot_color = mix(dot_color, vec3(1.0, 0.95, 0.75), last);
		color = mix(color, mix(vec3(0.02, 0.04, 0.08), dot_color, disc), edge);
		alpha = max(alpha, edge * 0.95);
	}
	ALBEDO = color;
	ALPHA = alpha * strength;
}
"

static var _shader: Shader

var player: Player
var _mat: ShaderMaterial
var _number: Label3D
var _before: float = 1.0       ## hull share shown by the pale part after a hit
var _hold: float = 0.0
var _pulse: float = 0.0
var _denied: bool = false
var _pulse_color: Color = Color.WHITE


func _ready() -> void:
	top_level = true
	# Follows the ship's drawn position every frame itself.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.render_priority = 20
	_mat.set_shader_parameter("radius", RADIUS / (SIZE * 0.5))
	var quad := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(SIZE, SIZE)
	quad.mesh = plane
	quad.material_override = _mat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(quad)
	_number = Label3D.new()
	_number.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_number.no_depth_test = true
	_number.render_priority = 22
	_number.outline_render_priority = 21
	_number.font_size = 64
	_number.outline_size = 18
	_number.pixel_size = 0.0125
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_number.position = Vector3(-RADIUS - 0.35, 0.0, 0.0)
	add_child(_number)
	player.hull.changed.connect(func() -> void: _hold = 0.45)
	player.energy.denied.connect(_flash.bind(Color(1.0, 0.3, 0.25), true))
	player.energy.refunded.connect(_flash.bind(Color(1.0, 1.0, 1.0), false))
	_before = player.hull.health / player.hull.max_health


## Tints the pips for a moment: red when there are too few, white on a refund.
func _flash(color: Color, denied: bool) -> void:
	_denied = denied
	_pulse = 1.0
	_pulse_color = color


func _process(delta: float) -> void:
	visible = not player.is_dead
	if not visible:
		return
	global_position = player.get_global_transform_interpolated().origin + Vector3(0.0, 0.1, 0.0)
	var share := clampf(player.hull.health / player.hull.max_health, 0.0, 1.0)
	_hold -= delta
	if _hold <= 0.0 or _before < share:
		_before = maxf(move_toward(_before, share, delta * 0.8), share)
	_pulse = maxf(_pulse - delta * 4.0, 0.0)
	var low := share <= LOW_HULL
	var hull_color := Color(1.0, 0.3, 0.25) if low else Color(0.4, 1.0, 0.6)
	if low:
		hull_color = hull_color.lightened(0.25 + 0.25 * sin(Game.time * 9.0))
	var charge_color := Color(0.45, 0.95, 1.0).lerp(_pulse_color, _pulse)
	_mat.set_shader_parameter("alarm", _pulse if _denied else 0.0)
	_mat.set_shader_parameter("hull", share)
	_mat.set_shader_parameter("hull_before", _before)
	_mat.set_shader_parameter("reclaim", player.reclaim.amount / player.hull.max_health)
	_mat.set_shader_parameter("hull_color", Vector3(hull_color.r, hull_color.g, hull_color.b))
	_mat.set_shader_parameter("pips", player.energy.pips)
	_mat.set_shader_parameter("filling", 1.0 if player.energy.is_refilling() else 0.0)
	_mat.set_shader_parameter("max_pips", float(player.energy.max_pips))
	_mat.set_shader_parameter("charge_color", Vector3(charge_color.r, charge_color.g, charge_color.b))
	if player.has_upgrade(&"nova") > 0:
		var kills := player.reflexes.nova_points
		var need := player.reflexes.nova_chain()
		_mat.set_shader_parameter("kills", kills)
		_mat.set_shader_parameter("kills_need", need)
		_mat.set_shader_parameter("kills_glow", 0.6 + 0.4 * sin(Game.time * 10.0) if kills >= need - 1.0 else 0.0)
	_number.text = str(ceili(player.hull.health))
	_number.modulate = Color(1.0, 0.5, 0.45) if low else Color.WHITE
