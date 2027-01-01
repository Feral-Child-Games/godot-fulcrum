// Noise that is computed without a texture, for pictures that are rendered once and kept.

// It uses integers, so that a corner has the same value from every side.
vec3 lattice(vec3 p) {
	uvec3 q = uvec3(ivec3(p) + 100000);
	q = q * 1664525u + 1013904223u;
	q.x += q.y * q.z;
	q.y += q.z * q.x;
	q.z += q.x * q.y;
	q ^= q >> 16u;
	q.x += q.y * q.z;
	q.y += q.z * q.x;
	q.z += q.x * q.y;
	return vec3(q >> 8u) / 8388607.5 - 1.0;
}

// Returns about -0.7 to 0.7. Its second derivative is continuous, so slopes from it show no grid.
float solid(vec3 p) {
	vec3 c = floor(p);
	vec3 f = p - c;
	vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(
			mix(mix(dot(lattice(c), f), dot(lattice(c + vec3(1.0, 0.0, 0.0)), f - vec3(1.0, 0.0, 0.0)), u.x),
					mix(dot(lattice(c + vec3(0.0, 1.0, 0.0)), f - vec3(0.0, 1.0, 0.0)), dot(lattice(c + vec3(1.0, 1.0, 0.0)), f - vec3(1.0, 1.0, 0.0)), u.x), u.y),
			mix(mix(dot(lattice(c + vec3(0.0, 0.0, 1.0)), f - vec3(0.0, 0.0, 1.0)), dot(lattice(c + vec3(1.0, 0.0, 1.0)), f - vec3(1.0, 0.0, 1.0)), u.x),
					mix(dot(lattice(c + vec3(0.0, 1.0, 1.0)), f - vec3(0.0, 1.0, 1.0)), dot(lattice(c + vec3(1.0)), f - vec3(1.0)), u.x), u.y), u.z);
}

// Rotated for each octave, or the grid would be visible.
const mat3 TURNED = mat3(vec3(0.00, 0.80, 0.60), vec3(-0.80, 0.36, -0.48), vec3(-0.60, -0.48, 0.64));

float layered(vec3 p, int octaves) {
	float sum = 0.0;
	float share = 0.5;
	for (int i = 0; i < octaves; i++) {
		sum += solid(p) * share;
		p = TURNED * p * 2.03 + 1.7;
		share *= 0.5;
	}
	return sum;
}

// Sharp ridges, 0 to 1. Each octave is strongest on the ridges of the one before.
float crests(vec3 p, int octaves) {
	float sum = 0.0;
	float share = 0.5;
	float before = 1.0;
	for (int i = 0; i < octaves; i++) {
		float n = 1.0 - min(abs(solid(p)) * 2.2, 1.0);
		n *= n;
		sum += n * share * before;
		before = clamp(n * 1.6, 0.0, 1.0);
		p = TURNED * p * 2.07 + 3.1;
		share *= 0.55;
	}
	return sum;
}

vec3 pushed(vec3 p, int octaves) {
	return vec3(layered(p, octaves), layered(p + vec3(17.3, 5.1, 9.7), octaves), layered(p + vec3(3.9, 31.7, 21.1), octaves));
}
