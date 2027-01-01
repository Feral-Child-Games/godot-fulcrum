// Functions that the shaders of the view share.

float hash12(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec2 hash22(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// For effects that fly out and are drawn back in. Returns the share of the way that has been
// covered at this age (x), its rate of change (y) and the rotation around the middle (z). `out_for`
// is the share of the life in which it flies out.
vec3 out_and_back(float age, float out_for) {
	float w = age < out_for ? 1.0 - age / out_for : (age - out_for) / (1.0 - out_for);
	return age < out_for ? vec3(1.0 - w * w * w, 3.0 * w * w / out_for, 0.0)
			: vec3(1.0 - w * w * w, -3.0 * w * w / (1.0 - out_for), w * w * w * 1.7);
}

vec3 about(vec3 v, float a) {
	return vec3(v.x * cos(a) - v.z * sin(a), v.y, v.x * sin(a) + v.z * cos(a));
}

// Lights of events use an attenuation of 0, so that ATTENUATION holds only the fade of Godot at the
// edge of the range. This converts it back to a distance and returns the falloff.
float event_falloff(float window) {
	float r = pow(max(1.0 - sqrt(clamp(window, 0.0, 1.0)), 0.0), 0.25);
	return pow(1.0 - r, 1.4);
}

// Returns the color of a light with its strongest channel at 1. `shares` holds the shares of red
// and green; the rest is blue.
vec3 hue_of(vec2 shares) {
	vec3 all = vec3(shares, max(1.0 - shares.x - shares.y, 0.0));
	return all / max(max(all.r, all.g), max(all.b, 0.001));
}

// Returns the light of a reactor through the seams of a hull.
vec3 cold_glow_of(float t, vec3 hue) {
	return hue * smoothstep(0.0, 0.5, t) * t * 1.8
			+ mix(vec3(0.89, 1.0, 1.5), hue, 0.05) * smoothstep(0.5, 1.0, t) * 2.0;
}

// Returns the glow of hot metal: white, orange, dull red, then none.
vec3 glow_of(float t) {
	return vec3(0.95, 0.17, 0.006) * smoothstep(0.0, 0.5, t) * t * 1.6
			+ vec3(1.4, 1.0, 0.45) * smoothstep(0.6, 1.0, t) * 1.6;
}
