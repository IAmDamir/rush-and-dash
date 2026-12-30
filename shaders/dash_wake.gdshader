shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The trace of a dash on the ground: a long triangle, sharp where the ship leapt off and as wide as
// the full-strength lane at the prow, where it ends in the wedge of the hull. Flat colors and hard
// edges, like the ships.
// UV.x is meters from the center line. UV2.x runs from 0 at the start to 1 at the prow, UV2.y is
// meters left to the prow. COLOR.r is how strong the dash was there.

uniform float core = 1.2;                 // half-width of the lane where a hit is perfect
uniform float age = 0.0;                  // 0 new, 1 gone
uniform vec3 deep : source_color = vec3(0.05, 0.25, 0.95);
uniform vec3 hot : source_color = vec3(0.3, 0.88, 1.0);

const float WEDGE = 0.45;                 // half-width of the hull per meter of its length

// 1 inside a triangle `half_width` wide at its base, with an edge one pixel soft.
float inside(float d, float half_width) {
	float soft = max(fwidth(d), 0.0001);
	return clamp((half_width - d) / soft + 0.5, 0.0, 1.0);
}

void fragment() {
	float d = abs(UV.x);
	// The point runs after the ship, so the triangle closes toward where the ship went.
	float point = smoothstep(0.3, 1.0, age) * 0.97;
	float t = clamp((UV2.x - point) / max(1.0 - point, 0.001), 0.0, 1.0);
	float base = core * 1.45 * (1.0 - 0.3 * age);
	float head = max(UV2.y, 0.0) * WEDGE;
	float full = smoothstep(0.55, 0.95, COLOR.r);
	float outer = inside(d, min(base * t, head));
	float mid = inside(d, min(base * t * 0.66, max(UV2.y - 0.7, 0.0) * WEDGE));
	float heart = inside(d, min(base * t * 0.28, max(UV2.y - 1.4, 0.0) * WEDGE)) * full;
	float left = 1.0 - age;
	vec3 color = mix(deep, hot, 0.3);
	color = mix(color, hot * 1.25, mid);
	color = mix(color, vec3(1.7), heart * left);
	ALBEDO = color;
	ALPHA = outer * mix(0.42, 0.85, max(mid * mix(0.55, 1.0, full), heart)) * min(left * 2.2, 1.0);
}
