shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A strip on the floor that warns of an attack. Arrows run along it the way the attack will go.

uniform vec4 tint = vec4(1.6, 0.3, 0.14, 0.2);
uniform vec2 size = vec2(3.0, 20.0);      // meters: width, length
uniform float arrows = 1.0;               // 0 none
uniform float run = 0.0;                  // meters the arrows have moved

const float GAP = 5.0;                    // meters between two arrows

void fragment() {
	float x = abs(UV.x - 0.5) * size.x;
	float along = (1.0 - UV.y) * size.y;
	// An arrow points forward: its middle is ahead of its sides.
	float f = fract((along + x * 0.9 - run) / GAP);
	float soft = max(fwidth(along / GAP), 0.0001) * 1.5;
	float on = smoothstep(0.0, soft, f) * (1.0 - smoothstep(0.26, 0.26 + soft, f));
	on *= 1.0 - smoothstep(size.x * 0.36, size.x * 0.38, x);
	on *= arrows;
	ALBEDO = tint.rgb * (1.0 + 0.5 * on);
	ALPHA = clamp(tint.a * (1.0 + 1.5 * on), 0.0, 0.92);
}
