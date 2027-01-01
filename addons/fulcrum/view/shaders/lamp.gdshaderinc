// A lamp: a point of light with a small glow around it.

vec3 hot(vec3 c, float b) {
	return mix(c, vec3(1.0), smoothstep(1.5, 9.0, b) * 0.75) * b * 0.75;
}

// `at` runs from -1 to 1 across the quad.
vec3 lamp_of(vec2 at, vec3 tone, float bright) {
	float d = length(at);
	float soft = max(1.0 - d, 0.0);
	return hot(tone, bright) * smoothstep(0.30, 0.12, d) + tone * soft * soft * soft * bright * 0.35;
}
