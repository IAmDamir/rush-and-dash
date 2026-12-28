shader_type spatial;
render_mode unshaded, cull_disabled;

// Drifting sea of clouds far below the arena. Pure math noise, cheap enough for web.

uniform vec3 deep_color : source_color = vec3(0.10, 0.12, 0.25);
uniform vec3 mid_color : source_color = vec3(0.38, 0.36, 0.58);
uniform vec3 light_color : source_color = vec3(0.95, 0.78, 0.70);
uniform float scale = 0.035;
// Moved by the arena script, so the clouds can rush past between sectors.
uniform vec2 offset = vec2(0.0, 0.0);
// Glowing cracks below the clouds, and a web of straight wires. Black = none.
uniform vec3 vein_color : source_color = vec3(0.0);
uniform vec3 thread_color : source_color = vec3(0.0);
uniform float arena_radius = 28.0;
// Light flashes from explosions and the player (see EnvLighting): xyz + radius, rgb.
uniform vec4 flash_pos[13];
uniform vec4 flash_col[13];
uniform int light_count = 0;
// Bends in the floor and the clouds: center xz, radius, strength. Above 0 is a wave crest at
// that radius, below 0 a pull toward the center. See EnvLighting.
uniform vec4 warp[5];
uniform int warp_count = 0;

varying vec3 world_pos;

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// The clouds are far below and the camera looks down at an angle. Light and bends are
	// measured where this pixel crosses the ships' plane, so they sit right under the ship
	// that causes them.
	vec3 cam = CAMERA_POSITION_WORLD;
	vec2 under = mix(cam.xz, world_pos.xz, cam.y / max(cam.y - world_pos.y, 0.01));
	vec2 ground = world_pos.xz + (bend(under, 1.3) - under) * 1.6;
	vec2 p = ground * scale + offset;
	float n = fbm(p + fbm(p * 0.7 + TIME * 0.01));
	float clouds = smoothstep(0.35, 0.75, n);
	vec3 col = mix(deep_color, mid_color, smoothstep(0.2, 0.6, n));
	col = mix(col, light_color, clouds * 0.55);
	if (vein_color.r > 0.01) {
		// Lava shows only through the gaps in the smoke.
		float ridge = 1.0 - abs(noise(p * 3.1 + n * 1.6) * 2.0 - 1.0);
		float crack = smoothstep(0.9, 1.0, ridge) * (1.0 - clouds);
		col += vein_color * crack * (0.42 + 0.2 * sin(TIME * 0.7 + p.x * 3.0));
	}
	if (thread_color.g > 0.01) {
		vec2 q = ground + offset / scale;
		float web = 0.0;
		for (int i = 0; i < 3; i++) {
			float a = 0.4 + float(i) * 1.0472;
			float c = dot(q, vec2(cos(a), sin(a))) / 17.0;
			float w = abs(fract(c) - 0.5) * 17.0;
			web += (1.0 - smoothstep(0.08, 0.3, w)) * (0.55 + 0.45 * sin(TIME * 0.9 + floor(c) * 2.4));
		}
		col += thread_color * web * 0.3 * (1.0 - clouds * 0.7);
	}
	// Soft darker band under the arena edge so the boundary reads from above.
	float d = length(world_pos.xz);
	float rim = smoothstep(arena_radius + 6.0, arena_radius, d);
	col *= mix(0.65, 1.0, rim);
	// Flashes above light the cloud tops; the clouds are far below, so the light spreads wide.
	vec3 glow = vec3(0.0);
	for (int i = 0; i < light_count; i++) {
		float r = flash_pos[i].w;
		float fd = distance(under, flash_pos[i].xz);
		float fall = 1.0 - smoothstep(0.0, r * 1.4, fd);
		glow += flash_col[i].rgb * fall * fall;
	}
	col += glow * (0.5 + clouds * 1.2);
	ALBEDO = col;
}
