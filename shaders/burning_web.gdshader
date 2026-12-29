shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// The burning web around the Weaver's triangle. UV.x counts the threads that run outward,
// UV.y is the distance from the triangle in meters.

uniform vec3 tint : source_color = vec3(1.0, 0.3, 0.42);
uniform float grown = 0.0;   // 0..1: how far it has been spun, harmless until it is all there
uniform float live = 0.0;    // 1 = burning
uniform float hit = 0.0;     // flares up when it burns the player

// A line as wide on the screen near the triangle as at the rim.
float thread(float x, float pixels) {
	float d = abs(fract(x - 0.5) - 0.5) / max(fwidth(x), 0.0001);
	return 1.0 - smoothstep(pixels * 0.5, pixels * 0.5 + 1.0, d);
}

void fragment() {
	float reach = grown * 56.0;
	float there = 1.0 - smoothstep(reach - 1.5, reach, UV.y);
	float sag = 0.28 * sin(fract(UV.x) * PI);
	float along = thread(UV.x, 2.0);
	float across = thread(UV.y / 3.2 + sag, 1.2);
	float lines = max(along, across * 0.6);
	float front = smoothstep(reach - 3.0, reach - 0.5, UV.y) * there * (1.0 - live);
	float edge = 1.0 - smoothstep(0.12, 0.4, UV.y);
	float hum = 0.85 + 0.15 * sin(TIME * 9.0 + UV.y * 1.3);
	float fill = mix(0.05, 0.24 + 0.2 * hit, live) * hum;
	float a = clamp(fill + lines * mix(0.3, 0.5, live) + front * 0.6 + edge * 0.9 * live, 0.0, 1.0) * there;
	ALBEDO = tint * mix(0.7, 1.0 + hit, live) + vec3(0.35) * edge * live;
	ALPHA = a;
}
