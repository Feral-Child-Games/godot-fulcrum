// The rings of a planet, for the rings themselves and for their shadow. Needs common.gdshaderinc.

uniform vec4 ring = vec4(0.0);               // inner and outer radius as a multiple of the planet's, strength, random number

// Bands of the same width with sharp edges and random strength. They fade to their average when
// they are narrower than a pixel.
float banded(float t, float many, float salt, float wide) {
	float at = t * many;
	float soft = max(wide * many, 0.0001);
	float here = hash12(vec2(floor(at), salt));
	float next = hash12(vec2(floor(at) + 1.0, salt));
	return mix(mix(here, next, smoothstep(1.0 - soft, 1.0, fract(at))), 0.5, smoothstep(0.4, 1.0, soft));
}

// Returns how solid the rings are at a distance from the center, in radii of the planet. `wide` is
// the size of a pixel.
float ring_at(float r, float wide) {
	float span = ring.y - ring.x;
	float t = (r - ring.x) / span;
	wide /= span;
	float inside = clamp(t / wide + 0.5, 0.0, 1.0) * clamp((1.0 - t) / wide + 0.5, 0.0, 1.0);
	if (inside <= 0.0) {
		return 0.0;
	}
	float broad = banded(t, 7.0, ring.w, wide);
	float middle = banded(t, 31.0, ring.w + 3.0, wide);
	float fine = banded(t, 127.0, ring.w + 5.0, wide);
	float finest = banded(t, 410.0, ring.w + 7.0, wide);
	float dense = 1.5 * (0.28 + 0.80 * broad) * (0.45 + 0.8 * middle) * (0.55 + 0.7 * fine) * (0.7 + 0.5 * finest);
	float gap = 0.055 * step(1.2, ring.y);
	dense *= 1.0 - clamp((gap * 0.5 - abs(t - 0.66)) / wide + 0.5, 0.0, 1.0) * 0.96;     // a clear gap
	return clamp(dense * inside * ring.z, 0.0, 0.96);
}
