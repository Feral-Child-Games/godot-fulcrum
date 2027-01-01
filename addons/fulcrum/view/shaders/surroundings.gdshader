shader_type sky;
// The sky in flight, which Godot draws behind everything. In reflections and ambient light it is
// replaced by a simple version: the sun and its glow on one side, colored gas low on the other, and
// dark above.

#include "backdrop.gdshaderinc"

uniform vec3 toward_sun = vec3(-0.6, 0.5, -0.6);
uniform vec3 sun : source_color = vec3(1.0);
uniform vec3 cloud : source_color = vec3(0.1, 0.2, 0.3);
uniform vec3 bright : source_color = vec3(0.4, 0.7, 0.8);
uniform vec3 deep : source_color = vec3(0.01);

vec3 mirrored(vec3 way) {
	vec3 to_sun = normalize(toward_sun);
	float near = max(dot(way, to_sun), 0.0);
	vec3 beyond = normalize(vec3(-to_sun.x, 0.12, -to_sun.z));
	float behind = max(dot(way, beyond), 0.0);
	float low = 1.0 - abs(way.y);
	// Only a little of the color of the gas, so that a hull in shadow is dark first and tinted
	// second.
	vec3 pale = mix(cloud, vec3(dot(cloud, vec3(0.2126, 0.7152, 0.0722))), 0.55);
	vec3 c = deep + pale * mix(0.55, 0.16, smoothstep(-0.6, 0.6, way.y));
	c += sun * (pow(near, 6.0) * 0.35 + pow(near, 60.0) * 3.0);
	// A narrow, bright band low on the far side gives dark edges a thin rim.
	c += mix(pale * 4.0, bright, 0.4) * pow(behind, 4.0) * pow(low, 6.0) * 1.6;
	return c;
}

void sky() {
	if (AT_CUBEMAP_PASS) {
		COLOR = mirrored(EYEDIR);
	} else {
		COLOR = backdrop(SCREEN_UV, EYEDIR, round(1.0 / abs(dFdy(SCREEN_UV.y))));
	}
}
