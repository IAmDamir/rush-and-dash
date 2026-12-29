// What the ground and the sky below it share. World and EnvLighting fill it in every frame.

// Light: explosions, glowing ships, the player. xyz + radius, rgb.
uniform vec4 flash_pos[13];
uniform vec4 flash_col[13];
uniform int light_count = 0;
// Bends: center xz, radius, strength. Above 0 is a wave crest at that radius, below 0 a pull
// toward the center.
uniform vec4 warp[5];
uniform int warp_count = 0;
// Traps (see GroundMark): x, z, radius, kind and direction x, z, amount, heat.
uniform vec4 mark_pos[8];
uniform vec4 mark_dir[8];
uniform int mark_count = 0;
const float VENT = 0.0;
const float JET = 1.0;
const float STORM = 2.0;
const float WEB = 3.0;
// The jump between two worlds: a circle that opens around xy. Radius of its front, and 1.0 if the
// world stands inside it, -1.0 if outside.
uniform vec4 jump = vec4(0.0, 0.0, 1000.0, 1.0);
// The glow along that front.
uniform vec3 jump_color : source_color = vec3(0.6, 0.8, 1.0);

vec2 bend(vec2 p, float reach) {
	for (int i = 0; i < warp_count; i++) {
		float s = warp[i].w;
		vec2 d = p - warp[i].xy;
		float l = length(d) + 0.001;
		float r = warp[i].z * reach;
		float x = (l - r) / (1.7 * reach);
		float amount = s > 0.0 ? s * exp(-x * x) : s * (1.0 - smoothstep(0.0, r, l)) * min(l, 1.0);
		p -= d / l * amount * reach;
	}
	return p;
}

// Light that falls on `p`, `spread` times as wide as on the ground.
vec3 lights(vec2 p, float spread) {
	vec3 glow = vec3(0.0);
	for (int i = 0; i < light_count; i++) {
		float fall = 1.0 - smoothstep(0.0, flash_pos[i].w * spread, distance(p, flash_pos[i].xz));
		glow += flash_col[i].rgb * fall * fall;
	}
	return glow;
}

// Meters by which the front of the jump has passed `p`. Below 0: nothing here (yet, or any more).
float jump_past(vec2 p) {
	return (jump.z - distance(p, jump.xy)) * jump.w;
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

vec2 turned(vec2 v, float a) {
	return vec2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a));
}
