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
