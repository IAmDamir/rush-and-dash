shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The wake of a dash: a white-hot cut that burns out into streaks of light.
// UV.x is meters from the center line, UV.y meters along the path. COLOR.r is how strong the dash
// was there, COLOR.g its age (0 new, 1 gone).
#include "noise.gdshaderinc"

uniform float core = 1.2;                 // half-width of the lane where a hit is perfect
uniform vec3 deep : source_color = vec3(0.05, 0.25, 0.95);
uniform vec3 hot : source_color = vec3(0.3, 0.88, 1.0);
uniform float power = 1.0;

void fragment() {
	float d = abs(UV.x);
	float open = COLOR.r;
	float age = clamp(COLOR.g, 0.0, 1.0);
	float life = 1.0 - age;
	// Streaks drawn out along the path, rushing back.
	float s = noise(vec2(UV.x * 5.5 + 40.0, UV.y * 0.32 + TIME * 7.0)) * 0.65
			+ noise(vec2(UV.x * 13.0 + 9.0, UV.y * 0.6 + TIME * 12.0)) * 0.35;
	// The cut: thin and white, closing as it cools.
	float width = mix(0.12, 0.5, open) * life * life + 0.03;
	float cut = exp(-d * d / (width * width));
	// The body: streaks inside the lane, eaten away from the thin places.
	float lane = mix(0.45, core, open);
	float body = 1.0 - smoothstep(lane * 0.25, lane, d);
	body *= smoothstep(age * 1.05, age * 1.05 + 0.35, s + 0.12) * (0.35 + 0.65 * open);
	// Hard edges where the lane is at full strength.
	float edge = exp(-pow((d - lane) / 0.08, 2.0)) * smoothstep(0.6, 1.0, open) * life * life;
	// Pressure waves peeling off to the sides.
	float out_at = lane + 0.3 + age * 1.5;
	float peel = exp(-pow((d - out_at) / 0.22, 2.0)) * open * life * life * s * 0.7;
	vec3 color = mix(deep, hot, clamp(body * 0.8 + life * 0.4, 0.0, 1.0)) * body * (0.8 + 1.1 * life);
	color += vec3(1.0) * cut * (0.4 + 1.5 * open) * life;
	color += mix(hot, vec3(1.0), 0.5) * edge * 1.1 + hot * peel;
	ALBEDO = color * power;
	ALPHA = 1.0;
}
