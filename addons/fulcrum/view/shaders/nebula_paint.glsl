#[compute]
#version 450
// Paints one system's far clouds, once, on entering it: light carried through a
// thick slab of gas. Alpha keeps how much of the stars behind shows through.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform restrict writeonly image2D picture;
layout(push_constant) uniform Paint {
	vec3 deep;
	float seed;
	vec3 cloud;
	float amount;
	vec3 other;                 // the second hue, in the thin gas
	float across;               // screen heights the picture covers
	vec3 bright;
	float spare;
	vec3 ember;
	float spare2;
	vec2 sun_way;               // on screen, toward the sun
	float top;                  // the first row of this strip
	float spare3;
};

#include "solid_noise.gdshaderinc"

const int STEPS = 26;

// The large shape decides where there is gas; the small ones eat into its edges.
float gas(vec3 p, float shape, int octaves) {
	float body = shape + layered(p * 0.9, 2) * 0.55 - abs(p.z) * 0.5;
	float torn = crests(p * 1.7 + 4.0, octaves);
	float fine = layered(p * 4.3, max(octaves - 1, 1));
	return body - (1.0 - clamp(body * 1.4, 0.0, 0.85)) * (0.62 - torn * 0.85) + fine * 0.22;
}

void main() {
	ivec2 dot_at = ivec2(gl_GlobalInvocationID.xy) + ivec2(0, int(top));
	ivec2 size = imageSize(picture);
	if (dot_at.y >= size.y) {
		return;
	}
	vec2 at = ((vec2(dot_at) + 0.5) / vec2(size) - 0.5) * across;
	vec3 place = vec3(at, 0.0) + vec3(seed, seed * 0.37, seed * 1.9);
	vec3 push = pushed(place * 0.8, 4);
	vec3 curl = pushed(place * 2.6 + push * 1.5, 3);
	vec3 moved = place + push * 0.42 + curl * 0.06;
	// Long banks lying across the picture, with open sky between them.
	vec2 along = vec2(-sun_way.y, sun_way.x);
	vec3 bank = vec3(dot(moved.xy, along) * 0.42, dot(moved.xy, normalize(sun_way)) * 0.95, seed);
	float shape = layered(bank + push * 0.3, 4) * 2.3 + (amount - 0.72);
	vec3 light = normalize(vec3(sun_way, 0.7));

	vec3 seen = vec3(0.0);
	float open = 1.0;
	float thick = 1.4 / float(STEPS);
	for (int i = 0; i < STEPS; i++) {
		vec3 p = vec3(moved.xy, 0.7 - (float(i) + 0.5) * thick);
		p.xy += curl.yz * p.z * 0.2;
		float d = smoothstep(0.0, 0.55, gas(p, shape, 5));
		if (d > 0.002) {
			float ahead = 0.0;
			for (int j = 1; j <= 4; j++) {
				ahead += smoothstep(0.0, 0.55, gas(p + light * float(j * j) * 0.028, shape, 3)) * float(j);
			}
			float lit = exp(-ahead * 0.55);
			float hue = clamp(0.5 + layered(p * 0.7 + 20.0, 2) * 1.8, 0.0, 1.0);
			vec3 c = cloud * mix(0.10, 0.55, lit) + mix(bright, ember, hue * hue) * pow(lit, 2.2) * 0.75;
			float stop = 1.0 - exp(-d * thick * 4.2);
			seen += open * stop * c;
			open *= 1.0 - stop;
		}
	}
	// Thin gas everywhere: a glow round the banks, and more of it toward the sun.
	float toward = clamp(dot(at, normalize(sun_way)) / across * 1.1 + 0.5, 0.0, 1.0);
	float veil = clamp(0.5 + layered(moved * 0.8 + 9.0, 5) * 1.5, 0.0, 1.5);
	float wisps = crests(moved * 1.0 + curl * 0.15 + 30.0, 4);
	float near = smoothstep(-1.0, 0.35, shape + layered(moved * 1.6, 4) * 0.7);
	float tone = clamp(0.4 + layered(moved * 0.6 + 50.0, 3) * 2.0, 0.0, 1.0);
	float heart = near * near * near;
	vec3 thin = mix(cloud, other, smoothstep(0.30, 0.70, clamp(0.5 + layered(place * 0.55 + 33.0, 3) * 1.9, 0.0, 1.0)));
	vec3 far = deep * (0.25 + 0.9 * veil * near)
			+ thin * heart * (0.10 + 0.55 * wisps) * mix(0.5, 1.3, toward)
			+ mix(bright, ember, tone) * heart * near * wisps * 0.18 * toward;
	imageStore(picture, dot_at, vec4(seen + far * open, open * (1.0 - 0.6 * near * near)));
}
