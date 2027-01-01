// Keeps a hull sharp when the camera is so close that a texel covers several pixels, as in a port
// or menu.

uniform float texel = 0.0;                   // size of a texel on the hull in units, or 0 if it is not known

// Reads a texture with bicubic filtering.
vec4 smoothly(sampler2D from, vec2 uv) {
	vec2 size = vec2(textureSize(from, 0));
	vec2 at = uv * size - 0.5;
	vec2 f = fract(at);
	at -= f;
	vec2 f2 = f * f;
	vec2 f3 = f2 * f;
	vec2 w0 = (1.0 - 3.0 * f + 3.0 * f2 - f3) / 6.0;
	vec2 w1 = (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0;
	vec2 w3 = f3 / 6.0;
	vec2 left = w0 + w1;
	vec2 right = 1.0 - left;
	vec2 a = (at - 0.5 + w1 / left) / size;
	vec2 b = (at + 1.5 + w3 / right) / size;
	return (textureLod(from, a, 0.0) * left.x + textureLod(from, vec2(b.x, a.y), 0.0) * right.x) * left.y
			+ (textureLod(from, vec2(a.x, b.y), 0.0) * left.x + textureLod(from, b, 0.0) * right.x) * right.y;
}

// The same with sharp edges: where two colors meet, the transition is as narrow as the screen
// allows. `many` is the number of pixels for each texel.
vec3 crisply(sampler2D from, vec2 uv, float many) {
	const vec3 LIGHTNESS = vec3(0.30, 0.59, 0.11);
	vec2 one = 1.0 / vec2(textureSize(from, 0));
	vec3 c = smoothly(from, uv).rgb;
	vec2 way = vec2(dot(textureLod(from, uv + vec2(one.x, 0.0), 0.0).rgb - textureLod(from, uv - vec2(one.x, 0.0), 0.0).rgb, LIGHTNESS),
			dot(textureLod(from, uv + vec2(0.0, one.y), 0.0).rgb - textureLod(from, uv - vec2(0.0, one.y), 0.0).rgb, LIGHTNESS));
	float steep = length(way);
	if (steep < 0.004) {
		return c;
	}
	way *= one / steep;
	vec3 a = smoothly(from, uv - way * 1.1).rgb;
	vec3 b = smoothly(from, uv + way * 1.1).rgb;
	vec3 span = b - a;
	float share = clamp(dot(c - a, span) / max(dot(span, span), 0.00001), 0.0, 1.0);
	float soft = clamp(0.8 / many, 0.08, 0.5);
	return mix(c, mix(a, b, smoothstep(0.5 - soft, 0.5 + soft, share)), smoothstep(0.004, 0.04, steep));
}

// Triplanar noise that repeats after `repeat` units. It does not use the UV of the hull, whose
// directions differ from part to part.
vec4 laid_on(sampler2D noise_, vec3 at, vec3 out_way, float repeat) {
	vec3 share = pow(abs(out_way), vec3(6.0));
	share /= share.x + share.y + share.z;
	at /= repeat;
	return texture(noise_, at.zy) * share.x + texture(noise_, at.xz + 0.37) * share.y + texture(noise_, at.xy + 0.71) * share.z;
}
