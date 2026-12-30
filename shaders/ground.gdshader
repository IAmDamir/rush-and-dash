shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// The ground of the arena. Every sector mixes it from the same few things: haze, columns of
// stone with gaps between them, threads. Traps change it around them, and in a jump it falls apart into
// tiles and comes together again.

#include "world.gdshaderinc"

uniform float radius = 28.0;
uniform vec3 ground_color : source_color = vec3(0.2, 0.2, 0.35);
uniform vec3 grid_color : source_color = vec3(0.5, 0.5, 0.78);
uniform vec3 crack_color : source_color = vec3(1.0, 0.35, 0.1);
uniform float cover = 0.5;      // how much of the sky below the ground hides
uniform float haze = 0.0;
uniform float columns = 0.0;
uniform vec3 dust_color : source_color = vec3(0.4, 0.4, 0.2);   // lies on the columns in drifts
uniform float weave = 0.0;

const float TILE = 2.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Six-sided columns of basalt. x: distance to the nearest gap, yz: the column, w: how much its edge
// here faces the sun.
vec4 column(vec2 p) {
	const vec2 S = vec2(1.0, 1.7320508);
	vec4 c = floor(vec4(p, p - vec2(0.5, 1.0)) / S.xyxy) + 0.5;
	vec4 h = vec4(p - c.xy * S, p - (c.zw + 0.5) * S);
	bool is_first = dot(h.xy, h.xy) < dot(h.zw, h.zw);
	vec2 d = is_first ? h.xy : h.zw;
	vec2 id = is_first ? c.xy : c.zw + 0.5;
	vec2 a = abs(d);
	float slope = dot(a, S * 0.5);
	vec2 side = slope > a.x ? S * 0.5 : vec2(1.0, 0.0);
	return vec4(0.5 - max(slope, a.x), id, dot(side * sign(d), vec2(-0.57, -0.82)));
}

float thread(float x, float width) {
	float w = fwidth(x);
	float d = abs(fract(x) - 0.5);
	return 1.0 - smoothstep(width, width + max(w, 0.02), d);
}

void fragment() {
	vec2 q = bend(wp.xz, 1.0);
	float heat = 0.0;     // how hot the cracks are here
	float dark = 0.0;     // charred, or under a storm
	float open = 0.0;     // blown thin, so the sky shows
	vec3 extra = vec3(0.0);
	for (int i = 0; i < mark_count; i++) {
		vec2 rel = wp.xz - mark_pos[i].xy;
		float r = mark_pos[i].z;
		float kind = mark_pos[i].w;
		vec2 dir = mark_dir[i].xy;
		float amount = mark_dir[i].z;
		float hot = mark_dir[i].w;
		float l = length(rel) / r;
		if (kind == VENT) {
			// The cracks around it fill with fire, the ground above them is burnt.
			float near = amount * (1.0 - smoothstep(0.35, 2.5, l));
			heat += near * near * hot * 1.7;
			dark = max(dark, near * 0.75);
		} else if (kind == JET) {
			// Loose ground streams along with the wind.
			float along = dot(rel, dir);
			float side = dot(rel, vec2(-dir.y, dir.x));
			float in_lane = amount * (1.0 - smoothstep(0.72, 1.2, abs(side) / r));
			float dust = noise(vec2(side * 1.7, along * 0.13 - TIME * 2.6)) * noise(vec2(side * 3.9 + 7.0, along * 0.2 - TIME * 4.1));
			extra += grid_color * smoothstep(0.22, 0.75, dust) * in_lane * 0.5 * hot;
			open = max(open, in_lane * 0.6);
			// Ripples across the lane next to it, bent downwind.
			float beside = amount * smoothstep(0.9, 1.3, abs(side) / r) * (1.0 - smoothstep(1.3, 2.6, abs(side) / r));
			q += dir * beside * 1.6;
		} else if (kind == STORM) {
			// It drags the ground around with it.
			float inside = amount * (1.0 - smoothstep(0.45, 1.1, l));
			q = mix(q, mark_pos[i].xy + turned(rel, inside * 1.5), step(0.001, inside));
			float arm = 0.5 + 0.5 * sin(atan(rel.y, rel.x) * 3.0 + l * 7.0 - TIME * 2.4);
			dark = max(dark, inside * (0.55 + 0.35 * arm));
			extra += vec3(0.45, 0.42, 0.85) * inside * (arm * arm * 0.3 + hot * 0.9);
		} else {
			// Threads in the ground run to the web and shake when it is struck.
			float along = dot(rel, dir) / r;
			float side = dot(rel, vec2(-dir.y, dir.x));
			float near = amount * (1.0 - smoothstep(1.0, 5.5, abs(side))) * (1.0 - smoothstep(0.85, 1.15, abs(along)));
			float shake = sin(abs(side) * 2.6 - TIME * 15.0) * max(hot - 1.0, 0.0) * 0.5;
			float lines = thread(sqrt(abs(side) + 0.2) * 2.4 + shake, 0.035);
			extra += grid_color * lines * near * 0.75 * hot;
			q += vec2(-dir.y, dir.x) * -sign(side) * near * 0.9;
		}
	}

	vec3 col = ground_color;
	float alpha = cover;
	if (haze > 0.0) {
		float h = noise(q * 0.16 + TIME * 0.02) * 0.65 + noise(q * 0.43 - TIME * 0.015) * 0.35;
		col *= 0.75 + 0.6 * h;
		alpha *= mix(1.0, 0.45 + 0.9 * h, haze);
	}
	float gap = 0.0;
	if (columns > 0.0) {
		vec4 c = column(q * 0.36);
		float tall = hash(c.yz);
		float soft = fwidth(c.x);
		gap = 1.0 - smoothstep(0.015, 0.03 + soft, c.x);
		// Dust gathers in drifts, more of it on the tall ones.
		float drift = smoothstep(0.42, 0.7, noise(q * 0.075 + 3.0) * 0.75 + tall * 0.25);
		float grain = noise(q * 1.7) * 0.6 + noise(q * 4.6) * 0.4;
		vec3 top = ground_color * (0.5 + 0.95 * tall) * (0.86 + 0.28 * grain);
		top = mix(top, dust_color * (0.7 + 0.5 * tall), drift * smoothstep(0.05, 0.85, grain + tall * 0.3) * 0.8);
		// The edges catch the light on one side and drop into shadow on the other.
		float bevel = 1.0 - smoothstep(0.045, 0.075 + soft, c.x);
		top *= 1.0 + bevel * (0.15 + 0.6 * c.w) * (0.4 + 0.6 * tall);
		// Some have sunk: the sky shows through where they stood.
		float sunk = 1.0 - smoothstep(0.1, 0.14, tall);
		top *= 1.0 - 0.6 * sunk;
		alpha *= 1.0 - 0.75 * sunk * (1.0 - gap);
		col = mix(top, ground_color * 0.12, gap * columns);
		extra += crack_color * gap * heat * 1.5;   // only a trap lights the cracks
	} else {
		extra += crack_color * heat * 0.12;
	}
	if (weave > 0.0) {
		float cloth = max(thread(q.x * 1.3, 0.12) * (0.6 + 0.4 * sin(q.y * 8.2)), thread(q.y * 1.3, 0.12) * (0.6 - 0.4 * sin(q.x * 8.2)));
		col *= 0.7 + 0.75 * cloth * weave;
	}
	col *= 1.0 - 0.8 * dark;
	alpha = mix(alpha, min(alpha + 0.3, 0.95), dark);
	alpha *= 1.0 - open;

	// A faint grid, so movement reads clearly.
	vec2 cell = q / 4.0;
	vec2 g = abs(fract(cell - 0.5) - 0.5) / fwidth(cell);
	float line = 1.0 - min(min(g.x, g.y), 1.0);
	line = mix(line, gap, columns);   // the gaps between columns do the same job
	extra += grid_color * line * mix(0.3, 0.1, columns) * (1.0 - 0.7 * dark);

	float edge = smoothstep(radius, radius - 5.0, length(wp.xz));
	vec3 glow = lights(wp.xz, 1.0);
	extra = extra * edge + glow * (line * mix(3.0, 1.6, columns) + 0.22) * edge;

	// The jump: every tile goes at its own moment, shrinking and glowing.
	vec2 tile = floor(wp.xz / TILE);
	float past = jump_past((tile + 0.5) * TILE) - hash(tile) * 5.0;
	float left = clamp(past / 4.0, 0.0, 1.0);
	vec2 in_tile = abs(fract(wp.xz / TILE) - 0.5) * 2.0;
	float across = max(in_tile.x, in_tile.y);
	float solid = left >= 1.0 ? 1.0 : step(across, left);
	float burning = left < 1.0 ? smoothstep(left - 0.35, left, across) : 0.0;
	extra += jump_color * burning * 1.6 * edge;

	// Light adds to what lies below, ground hides it: both in one pass.
	alpha = clamp(alpha, 0.0, 1.0) * mix(0.15, 1.0, edge) * step(length(wp.xz), radius);
	float shine = max(max(extra.r, extra.g), extra.b);
	float total = max(alpha, min(shine, 1.0));
	ALBEDO = (col * alpha + extra) / max(total, 0.001);
	ALPHA = total * solid;
	if (solid < 0.5) {
		// Nothing left but the grid: the place itself does not move.
		ALBEDO = jump_color + glow * 2.0;
		ALPHA = line * 0.4 * edge;
	}
}
