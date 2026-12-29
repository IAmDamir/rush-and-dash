shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The shock front ahead of a dashing ship: a bright curve wrapped around the nose that streams back
// along the sides. UV in meters: x to the side, y back from the nose.
#include "noise.gdshaderinc"

uniform float amount = 0.0;               // 0 none, 1 full strength
uniform vec3 hot : source_color = vec3(0.35, 0.88, 1.0);

void fragment() {
	float x = abs(UV.x);
	float bend_out = mix(1.5, 0.78, amount);
	float behind = UV.y - bend_out * x * x / (1.0 + 0.25 * x);
	float front = behind < 0.0 ? exp(behind * 9.0) : exp(-behind * mix(4.5, 1.9, amount));
	float streak = 0.45 + 0.75 * noise(vec2(UV.x * 4.5 + 20.0, UV.y * 0.7 - TIME * 26.0));
	float wing = 1.0 - smoothstep(0.5, 2.7, x);
	float a = front * wing * streak * amount;
	float line = exp(-behind * behind * 60.0) * wing * amount;
	ALBEDO = hot * a * 1.25 + vec3(1.0) * line * 1.3;
	ALPHA = 1.0;
}
