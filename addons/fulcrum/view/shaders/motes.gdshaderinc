// The vertex shader of fire and smoke. It computes the position of each particle from its age.
// FcMotes describes the values in the instances.

#include "common.gdshaderinc"

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
global uniform float fc_now;
#include "holes.gdshaderinc"

#ifndef LEVEL
#define LEVEL false
#endif

varying flat vec4 kind;       // shape, seed, brightness, stretch
varying flat vec4 tone;
varying float age;            // 0 to 1
varying vec2 at;              // -1 to 1
varying float seconds;
varying float aside;          // distance from its middle line, in units
varying vec2 half_wide;            // half its width here, and half its width at the start
varying vec3 world_at;

void vertex() {
	vec3 velocity = MODEL_MATRIX[0].xyz;
	vec3 times = MODEL_MATRIX[1].xyz;      // start time, life, drag
	vec3 sizes = MODEL_MATRIX[2].xyz;      // size at the start, size at the end, spin
	vec3 origin = MODEL_MATRIX[3].xyz;
	kind = INSTANCE_CUSTOM;
	tone = COLOR;
	seconds = fc_now - times.x;
	age = seconds / times.y;
	at = VERTEX.xy;
	if (kind.w < 0.0 && seconds >= -sizes.z) {
		// A piece of a trail is older at its back, by the time in which it was laid, so that it
		// continues in the next one.
		seconds = max(seconds - at.x * sizes.z, 0.0);
		age = min(seconds / times.y, age < 1.0 ? 0.9999 : 1.0);
	}
	if (age < 0.0 || age >= 1.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		float slowing = exp(-times.z * seconds);
		vec3 place = origin + velocity * (times.z > 0.001 ? (1.0 - slowing) / times.z : seconds);
		vec3 speed = velocity * slowing;
		float size = mix(sizes.x, sizes.y, 1.0 - (1.0 - age) * (1.0 - age));
		if (times.z < 0.0) {         // drawn back in: the velocity is how far out it flies
			vec3 to = out_and_back(age, -times.z);
			place = origin + about(velocity, to.z) * to.x;
			speed = about(velocity, to.z) * to.y / times.y;
			age *= 0.45;             // keeps burning until the end
		} else {
			float left = drawn_in(place, origin, velocity, times.x, times.z);
			size *= left;
			speed *= left;
			velocity *= left;
		}
		aside = at.y * size;
		half_wide = vec2(max(size, 0.0001), sizes.x);
		vec3 look = normalize(CAMERA_POSITION_WORLD - place);
		vec3 right = INV_VIEW_MATRIX[0].xyz;
		vec3 up = INV_VIEW_MATRIX[1].xyz;
		vec3 a;
		vec3 b;
		if (kind.w != 0.0 && dot(speed, speed) > 0.01) {
			vec3 side = normalize(cross(speed, look));
			vec3 ahead = normalize(cross(look, side));
			// Below 0: exactly that many seconds of its first speed, without round ends.
			a = ahead * (kind.w > 0.0 ? size + length(speed) * kind.w * 0.5 : -length(velocity) * kind.w * 0.5);
			b = side * size;
		} else {
			float turn = LEVEL ? 0.0 : kind.y * TAU + sizes.z * seconds;
			a = (right * cos(turn) + up * sin(turn)) * size;
			b = (up * cos(turn) - right * sin(turn)) * size;
		}
		vec3 world = place + a * at.x;
#ifdef DRIFTS
		// Slow currents move the smoke. Each end of a piece of a trail moves by itself, in the same
		// way as the end of the next one, so that the trail bends without gaps.
		vec3 felt = kind.w < 0.0 ? world : origin;
		vec3 stir = textureLod(noise, felt.xz / 260.0 + 0.13, 0.0).rgb - vec3(0.5, 0.5, 0.35);
		world += stir * vec3(22.0, 12.0, 22.0) * seconds * seconds / (0.6 + seconds);
#endif
		world += b * at.y;
		world_at = world;
		VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
		NORMAL = (VIEW_MATRIX * vec4(look, 0.0)).xyz;
		TANGENT = (VIEW_MATRIX * vec4(normalize(a), 0.0)).xyz;
		BINORMAL = (VIEW_MATRIX * vec4(normalize(b), 0.0)).xyz;
		POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	}
}
