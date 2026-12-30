shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, world_vertex_coords;

// Laid over a ship's own materials while it is in a special state (see StateLook).

uniform vec3 tint = vec3(1.0);
uniform float base = 0.2;     // even glow over the whole hull
uniform float rim = 0.8;      // extra glow on faces turned away from the camera
uniform float pulse = 0.0;    // speed of the pulse, 0 = steady
uniform float bands = 0.0;    // strength of light bands sweeping along the ship

varying vec3 world_pos;

const float LIFT = 0.03;      // meters

void vertex() {
	world_pos = VERTEX;
	// Drawn a little closer to the camera, on the same spot of the screen. At exactly the hull's
	// own depth the two flicker through each other.
	VERTEX += normalize(CAMERA_POSITION_WORLD - VERTEX) * LIFT;
}

void fragment() {
	float edge = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	float beat = pulse > 0.0 ? 0.65 + 0.35 * sin(TIME * pulse) : 1.0;
	float band = bands * smoothstep(0.55, 1.0, sin((world_pos.x + world_pos.z) * 3.0 - TIME * 9.0));
	// Painted over the hull instead of added to it, so a pale ship takes the color too.
	float amount = (base * 1.5 + rim * edge * edge + band * 0.6) * beat;
	ALBEDO = tint * (1.1 + 0.5 * band);
	ALPHA = clamp(amount, 0.0, 0.85);
}
