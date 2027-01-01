shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// The rings of a planet: a flat disk that passes behind and in front of the sphere.

#include "common.gdshaderinc"
#include "planet_ring.gdshaderinc"

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 ring_colour;
uniform float radius = 400.0;
uniform vec3 pole = vec3(0.0, 1.0, 0.0);
global uniform vec3 fc_toward_sun;
global uniform vec3 fc_sun;
global uniform float fc_world_light;
global uniform float fc_now;
uniform float turning = 0.0;                 // radians per second
uniform vec2 breaks = vec2(0.0);             // distance from the camera up to which it is only rocks, and from which it is only the disk

varying vec3 spot;
varying flat vec3 centre;
varying vec2 lie;                            // position on the disk, in radii of the planet

void vertex() {
	centre = MODEL_MATRIX[3].xyz;
	lie = VERTEX.xz;
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX = (VIEW_MATRIX * vec4(spot, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	float r = length(lie);
	float pixel = max(fwidth(r), 0.00002);
	float dense = ring_at(r, pixel);

	// The sphere hides what is behind it, and its air dims what is just beyond its edge.
	vec3 eye = CAMERA_POSITION_WORLD - centre;
	vec3 way = normalize(spot - CAMERA_POSITION_WORLD);
	float nearest = -dot(eye, way);
	float miss = length(eye + way * nearest) / radius;
	float edge = max(fwidth(miss), 0.00001);
	float away = distance(spot, CAMERA_POSITION_WORLD);
	if (away > nearest) {
		dense *= 1.0 - clamp((1.0 - miss) / edge + 0.5, 0.0, 1.0);
	}

	// The shadow of the planet. Its edge gets softer with distance.
	vec3 at = (spot - centre) / radius;
	float back = dot(at, fc_toward_sun);
	float blur = 0.012 + 0.030 * max(-back, 0.0);
	float shade = back < 0.0 ? smoothstep(1.0 - blur, 1.0 + blur, length(at - fc_toward_sun * back)) : 1.0;
	// On the side away from the sun, only light that passes through is visible. Toward the sun, the
	// ice glitters.
	float through = 0.45 + 0.55 * step(0.0, dot(fc_toward_sun, pole) * -dot(way, pole));
	float ahead = 0.86 + 0.34 * dot(at / r, fc_toward_sun) + 0.5 * pow(max(dot(way, fc_toward_sun), 0.0), 5.0);

	float tint = banded((r - ring.x) / (ring.y - ring.x), 19.0, ring.w + 11.0, pixel / (ring.y - ring.x));
	float swing = (atan(lie.y, lie.x) - fc_now * turning) / TAU;
	float level = log2(pixel * 512.0);       // set by hand, because the angle jumps after a full turn
	float grain = textureLod(noise, vec2(swing * 6.0, r * 21.0), level + 4.4).g + textureLod(noise, vec2(swing * 31.0, r * 5.0), level + 2.3).g - 1.0;
	// Close to the camera it is dust between the rocks.
	float far_off = smoothstep(breaks.x, breaks.y, away);
	float dust = smoothstep(0.30, 0.75, texture(noise, lie * 2.3).r) * 0.34 + texture(noise, lie * 13.0).r * 0.10;
	dense *= mix(dust, 1.0, far_off);
	vec3 c = ring_colour * (0.55 + 0.9 * tint) * (1.0 + grain * 0.55) * ahead * fc_sun * shade * through * 0.75;
	ALBEDO = c * dense * fc_world_light;
	ALPHA = dense;
}
