shader_type spatial;
render_mode unshaded, cull_disabled;

// The sky far below the arena: a sea of clouds, lava under smoke, wires in the dark. It stays where
// it is and only churns. What moves in it is what the traps above it move.

#include "world.gdshaderinc"

uniform vec3 deep_color : source_color = vec3(0.10, 0.12, 0.25);
uniform vec3 mid_color : source_color = vec3(0.38, 0.36, 0.58);
uniform vec3 light_color : source_color = vec3(0.95, 0.78, 0.70);
uniform float scale = 0.035;
// Glowing cracks below the clouds, and a web of straight wires. Black = none.
uniform vec3 vein_color : source_color = vec3(0.0);
uniform vec3 thread_color : source_color = vec3(0.0);
uniform float arena_radius = 28.0;
varying vec3 world_pos;

// Clouds of every size at once, see tools/bake_textures.py. It repeats every 16.
uniform sampler2D clouds_map : filter_linear, repeat_enable;

float clouds_at(vec2 p) {
	return textureLod(clouds_map, p / 16.0, 0.0).r;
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
	float veins = 0.42;
	float shade = 0.0;
	vec3 glint = vec3(0.0);
	for (int i = 0; i < mark_count; i++) {
		vec2 rel = under - mark_pos[i].xy;
		float r = mark_pos[i].z;
		float kind = mark_pos[i].w;
		vec2 dir = mark_dir[i].xy;
		float amount = mark_dir[i].z;
		float hot = mark_dir[i].w;
		float l = length(rel) / r;
		if (kind == VENT) {
			float near = amount * (1.0 - smoothstep(0.0, 2.8, l));
			glint += vein_color * near * near * hot * 0.6;
			veins += near * hot * 1.4;
		} else if (kind == JET) {
			// The clouds under the lane are drawn out into streaks and run with it.
			float along = dot(rel, dir);
			float side = dot(rel, vec2(-dir.y, dir.x));
			float in_lane = amount * (1.0 - smoothstep(0.7, 1.7, abs(side) / r));
			float streak = noise(vec2(side * 0.75, along * 0.06 - TIME * 0.9));
			glint += light_color * smoothstep(0.45, 0.95, streak) * in_lane * 0.38 * hot;
			shade = max(shade, in_lane * 0.25);
		} else if (kind == STORM) {
			float inside = amount * (1.0 - smoothstep(0.2, 1.7, l));
			ground += turned(rel, inside * 2.6) - rel;
			shade = max(shade, inside * 0.7);
			glint += vec3(0.4, 0.38, 0.8) * inside * hot * 0.8;
		} else {
			float side = abs(dot(rel, vec2(-dir.y, dir.x)));
			float near = amount * (1.0 - smoothstep(0.0, 6.0, side)) * (1.0 - smoothstep(0.8, 1.5, abs(dot(rel, dir)) / r));
			glint += thread_color * near * hot * 0.5;
		}
	}
	vec2 p = ground * scale;
	float n = clouds_at(p + clouds_at(p * 0.7 + TIME * 0.012) + vec2(0.0, TIME * 0.004));
	float clouds = smoothstep(0.35, 0.75, n);
	vec3 col = mix(deep_color, mid_color, smoothstep(0.2, 0.6, n));
	col = mix(col, light_color, clouds * 0.55);
	if (vein_color.r > 0.01) {
		// Lava shows only through the gaps in the smoke.
		float ridge = 1.0 - abs(noise(p * 3.1 + n * 1.6) * 2.0 - 1.0);
		float crack = smoothstep(0.9, 1.0, ridge) * (1.0 - clouds);
		col += vein_color * crack * (veins + 0.2 * sin(TIME * 0.7 + p.x * 3.0));
	}
	if (thread_color.g > 0.01) {
		vec2 q = ground;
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
	col = col * (1.0 - shade) + glint;
	// Flashes above light the cloud tops; the clouds are far below, so the light spreads wide.
	col += lights(under, 1.4) * (0.5 + clouds * 1.2);
	// The jump: the same circle opens down here, with nothing but dark on the other side.
	float past = jump_past(under) + (n - 0.5) * 14.0;
	float here = smoothstep(0.0, 9.0, past);
	col = mix(deep_color * 0.12, col, here);
	col += jump_color * smoothstep(-2.0, 1.5, past) * (1.0 - smoothstep(1.5, 8.0, past)) * 0.55;
	ALBEDO = col;
}
