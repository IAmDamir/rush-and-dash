shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A pressure wave: a thin ragged front with streaks of light torn out of the middle behind it.
#include "noise.gdshaderinc"

uniform vec3 tint = vec3(1.0);
uniform float age = 0.0;                  // 0..1

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec2 dir = p / max(r, 0.001);
	float life = 1.0 - age;
	float rag = noise(dir * 4.0 + 11.0 + tint.xy * 7.0);
	float ray = noise(dir * 17.0 + 31.0);
	float inside = 1.0 - 0.03 * rag - r;
	float edge = fwidth(r) * 1.5;
	float in_disc = smoothstep(-edge, 0.0, inside);
	float front = exp(-inside * mix(22.0, 55.0, age)) * (0.25 + 0.95 * rag);
	float rays = smoothstep(0.52, 0.85, ray) * exp(-inside * mix(5.0, 9.0, age)) * 0.75;
	ALBEDO = (tint * (front + rays) + vec3(0.6) * front * front * life) * in_disc * life;
	ALPHA = 1.0;
}
