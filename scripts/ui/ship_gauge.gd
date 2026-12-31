class_name ShipGauge
extends Node3D
## Hull and energy drawn around the player's ship, so nobody has to look at a corner of the screen:
## hull on the left arc, energy on the right one: every dash is a unit of three pips. A complete unit is
## bright, the pips of an incomplete one are darker, empty ones are dim.
## Some cards put a mark on the hull: what speeds up the refill (Red Line), what can't be spent (Blood
## Price), where the next plate comes off (Torn Plating).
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
uniform float pulse = 0.0;          // energy was just won: every pip flashes
uniform float alarm = 0.0;          // dash pressed without the energy
uniform float radius = 0.75;        // in half quads
uniform float strength = 1.0;
uniform float red_line = 0.0;       // share of missing hull that speeds up the refill
uniform float last_hull = 0.0;      // share that Blood Price can't spend
uniform float plate_at = -1.0;      // hull at which the next plate comes off, -1 = no mark
uniform float kills = 0.0;          // toward the next Chain Nova
uniform float kills_need = 0.0;     // 0 without the card
uniform float kills_glow = 0.0;     // the next kill sets it off

const float SPAN = 0.95;            // half of each arc, in radians
const float WIDTH = 0.032;
const float NARROW = 0.012;         // the gap between two pips, share of the arc
const float WIDE = 0.07;            // and between two dashes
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
		float thin = band(r - radius, WIDTH * 0.45, aa) * inside;
		float missing = (1.0 - smoothstep(hull + red_line - at, hull + red_line + at, t)) * (1.0 - on) * step(0.001, red_line);
		color = mix(color, vec3(1.0, 0.4, 0.06), thin * missing);
		color = mix(color, vec3(1.0, 0.95, 0.9), line * lost);
		float back_part = (1.0 - smoothstep(hull + reclaim - at, hull + reclaim + at, t)) * (1.0 - on) * step(0.001, reclaim);
		color = mix(color, vec3(1.0, 0.68, 0.15), line * back_part);
		color = mix(color, hull_color, line * on);
		// The hull that is never spent: red, with a dark line between it and the rest.
		float kept = 1.0 - smoothstep(last_hull - at, last_hull + at, t);
		color = mix(color, vec3(0.88, 0.05, 0.1), line * on * kept * step(0.001, last_hull));
		color = mix(color, vec3(0.02, 0.04, 0.08), line * band(t - last_hull, 0.008, at) * step(0.001, last_hull));
		alpha = max(alpha, line * max(on, max(lost, back_part)) * 0.95);
		alpha = max(alpha, thin * missing * 0.95);
		float plate = band(t - plate_at, 0.007, at) * band(r - radius, WIDTH * 2.1, aa) * step(0.0, plate_at);
		float plate_edge = band(t - plate_at, 0.014, at) * band(r - radius, WIDTH * 2.1 + 0.012, aa) * step(0.0, plate_at);
		color = mix(color, vec3(0.02, 0.04, 0.08), plate_edge);
		color = mix(color, vec3(0.96, 0.82, 0.55), plate);
		alpha = max(alpha, plate_edge * 0.9);
	} else {
		// Units of three pips, all pips of the same length.
		float units = max_pips / 3.0;
		float size = (1.0 - units * 2.0 * NARROW - (units - 1.0) * WIDE) / max_pips;
		float unit = 3.0 * size + 2.0 * NARROW;
		float u = clamp(floor(t / (unit + WIDE)), 0.0, units - 1.0);
		float x = t - u * (unit + WIDE);
		float k = clamp(floor(x / (size + NARROW)), 0.0, 2.0);
		float f = (x - k * (size + NARROW)) / size;
		float i = u * 3.0 + k;
		float soft = at / size;
		float cut = smoothstep(-soft, soft, min(f, 1.0 - f));
		float have = clamp(pips - i, 0.0, 1.0);
		float full = step(0.999, have);
		float whole = step(u * 3.0 + 2.999, pips);     // enough here for a dash
		float on = max(full, 1.0 - smoothstep(have - 0.01, have + 0.01, f));
		vec3 part = mix(vec3(0.3, 0.37, 0.5), vec3(0.1, 0.36, 0.72), max(full, filling));
		vec3 pip = mix(vec3(0.15, 0.19, 0.27), mix(part, charge_color, max(whole, pulse)), on);
		pip = mix(pip, vec3(1.0, 0.2, 0.15), (1.0 - on) * alarm);
		color = mix(color, pip, line * cut);
		alpha = max(alpha, line * cut * 0.95);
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
	_mat.set_shader_parameter("pulse", 0.0 if _denied else _pulse)
	_mat.set_shader_parameter("hull", share)
	_mat.set_shader_parameter("hull_before", _before)
	_mat.set_shader_parameter("reclaim", player.reclaim.amount / player.hull.max_health)
	var most := player.hull.max_health
	_mat.set_shader_parameter("red_line", minf(player.energy.red_line() / Upgrades.RED_LINE / most, 1.0 - share))
	_mat.set_shader_parameter("last_hull", BloodPrice.COST / most if player.has_upgrade(&"blood_price") > 0 else 0.0)
	_mat.set_shader_parameter("plate_at", player.plating.next_at() / most)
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
