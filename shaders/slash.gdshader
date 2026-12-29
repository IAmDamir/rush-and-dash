shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// A cut of light: a long thin blade, widest in the middle, that snaps shut.

uniform vec3 tint : source_color = vec3(0.4, 0.9, 1.0);
uniform float age = 0.0;                  // 0..1

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float blade = (1.0 - p.x * p.x) * (1.0 - age) * (1.0 - age);
	float d = abs(p.y);
	float white = 1.0 - smoothstep(blade * 0.18, blade * 0.42 + 0.001, d);
	float glow = pow(clamp(1.0 - d / (blade + 0.001), 0.0, 1.0), 2.0);
	ALBEDO = (vec3(1.0) * white * 1.6 + tint * glow * 1.3) * (1.0 - age * 0.5);
	ALPHA = 1.0;
}
