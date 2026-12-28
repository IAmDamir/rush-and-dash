shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled;

// Ground strip in front of the prow that shows the dash path and its strength.
// Local space: the strip lies in XZ; z = +half_length at the prow tip, -half_length at the dash end.

uniform float half_length = 5.0;
uniform float half_width = 1.8;
uniform float ramp_end = 0.2;     // fraction of the path where full strength starts
uniform float fade_start = 0.7;   // fraction where it starts to fade
uniform float min_strength = 0.45;
uniform float core_half = 1.2;    // half-width of the full-damage core
uniform float side_strength = 0.55;
uniform float visibility = 1.0;
uniform vec3 weak_color : source_color = vec3(0.25, 0.45, 0.75);
uniform vec3 full_color : source_color = vec3(0.45, 0.95, 1.0);

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

float strength_along(float f) {
	if (f < ramp_end) return mix(min_strength, 1.0, f / ramp_end);
	if (f > fade_start) return mix(1.0, min_strength, (f - fade_start) / (1.0 - fade_start));
	return 1.0;
}

void fragment() {
	float f = clamp((half_length - lp.z) / (2.0 * half_length), 0.0, 1.0);   // 0 at tip, 1 at end
	float x = abs(lp.x);
	float along = strength_along(f);
	float across = x <= core_half ? 1.0 : mix(1.0, side_strength, clamp((x - core_half) / max(half_width - core_half, 0.01), 0.0, 1.0));
	float s = along * across;
	float full = step(0.985, s);

	// Soft fill: brightness follows strength; the full-strength zone gets the bright color.
	vec3 col = mix(weak_color, full_color, full) * mix(0.05, 0.22, (s - min_strength * side_strength) / (1.0 - min_strength * side_strength));
	// Chevrons drifting forward through the full-strength zone.
	float chevron = fract((f * 2.0 * half_length - x * 0.6) * 0.55 - TIME * 1.6);
	col += full_color * full * smoothstep(0.75, 0.95, chevron) * 0.35;
	// Outline of the whole path and ticks where full strength starts and ends.
	float edge_x = smoothstep(half_width - 0.12, half_width - 0.02, x);
	float tick = (1.0 - smoothstep(0.0, 0.08, abs(f * 2.0 * half_length - ramp_end * 2.0 * half_length)))
		+ (1.0 - smoothstep(0.0, 0.08, abs(f * 2.0 * half_length - fade_start * 2.0 * half_length)));
	col += mix(weak_color, full_color, 0.5) * edge_x * 0.25 + full_color * tick * step(x, core_half) * 0.6;
	// Fade out toward the far end so the strip doesn't end on a hard line.
	col *= 1.0 - smoothstep(0.85, 1.0, f) * 0.6;
	ALBEDO = col * visibility;
}
