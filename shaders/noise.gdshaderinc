// Smooth noise, 0 to 1. The random numbers come from a texture (tools/bake_textures.py), and the
// texture filter mixes them: one read instead of four hashes for every call.

global uniform sampler2D noise_lattice : filter_linear, repeat_enable;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * (3.0 - 2.0 * f);
	return textureLod(noise_lattice, (i + u + 0.5) / 256.0, 0.0).r;
}
