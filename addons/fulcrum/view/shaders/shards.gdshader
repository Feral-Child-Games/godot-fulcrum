shader_type spatial;
render_mode cull_disabled, skip_vertex_transform;
// Scraps of a hull and pieces of asteroids: small, bent, tumbling and lit like the hull. `kind` is
// how hot they are at first and how much their sides flash. The position follows from the age, as
// in motes.gdshaderinc, and the instances hold the same values.

#include "common.gdshaderinc"

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
global uniform float fc_now;
#include "holes.gdshaderinc"
global uniform float fc_sun_strength;
const float RISE = 34.0;      // largest distance above or below the start, in units; closer to the camera a scrap would look as large as a ship

varying flat vec4 tone;
varying flat float seed;
varying flat vec2 kind;       // heat, flashing
varying float heat;
varying vec3 local;

mat3 turned(vec3 axis, float a) {
	float c = cos(a);
	vec3 s = axis * sin(a);
	vec3 t = axis * (1.0 - c);
	return mat3(t.x * axis + vec3(c, s.z, -s.y), t.y * axis + vec3(-s.z, c, s.x), t.z * axis + vec3(s.y, -s.x, c));
}

void vertex() {
	vec3 velocity = MODEL_MATRIX[0].xyz;
	vec3 times = MODEL_MATRIX[1].xyz;      // start time, life, drag
	vec3 sizes = MODEL_MATRIX[2].xyz;      // size at the start, size at the end, spin
	seed = INSTANCE_CUSTOM.y;
	kind = INSTANCE_CUSTOM.zw;
	tone = COLOR;
	local = VERTEX;
	float seconds = fc_now - times.x;
	float age = seconds / times.y;
	if (age < 0.0 || age >= 1.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec3 way = velocity * (times.z > 0.001 ? (1.0 - exp(-times.z * seconds)) / times.z : seconds);
		if (times.z < 0.0) {         // drawn back in: the velocity is how far out it flies
			vec3 to = out_and_back(age, -times.z);
			way = about(velocity, to.z) * to.x;
		}
		way.y = RISE * tanh(way.y / RISE);
		vec3 middle = MODEL_MATRIX[3].xyz + way;
		float left = times.z < 0.0 ? 1.0 : drawn_in(middle, MODEL_MATRIX[3].xyz, velocity, times.x, times.z);
		vec2 dice = hash22(vec2(seed * 91.7, seed * 37.3));
		vec3 bent = VERTEX * vec3(mix(0.45, 1.5, dice.x), 1.0, mix(0.6, 1.3, dice.y));
		bent.y += bent.x * bent.x * mix(-0.5, 0.5, fract(seed * 7.7));
		mat3 turning = turned(normalize(vec3(dice - 0.5, fract(seed * 5.3) - 0.5) + 0.001), seed * TAU + seconds * (1.2 + 6.0 * dice.x));
		// It is solid and does not fade. It is small at the end and disappears between two frames.
		vec3 place = middle + turning * bent * sizes.x * smoothstep(1.0, 0.8, age) * left;
		VERTEX = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
		NORMAL = (VIEW_MATRIX * vec4(turning * NORMAL, 0.0)).xyz;
		POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
		heat = kind.x * exp(-seconds * mix(0.8, 2.4, dice.y));
	}
}

void fragment() {
	float grime = texture(noise, local.xz * 0.21 + seed * 9.0).r;
	float rim = smoothstep(0.35, 0.95, max(abs(local.x), abs(local.z)));       // torn edges stay hot longest
	ALBEDO = tone.rgb * (0.35 + 0.9 * grime);
	ROUGHNESS = 0.55;
	METALLIC = 0.35;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	EMISSION = glow_of(clamp(heat * (0.35 + 0.75 * rim) * (0.6 + 0.8 * grime), 0.0, 1.0)) * 1.4;
}

void light() {
	float facing = max(dot(NORMAL, LIGHT), 0.0);
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * facing * ATTENUATION * fc_sun_strength;
		SPECULAR_LIGHT += LIGHT_COLOR / PI * pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), 24.0) * ATTENUATION * kind.y;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * event_falloff(ATTENUATION) * mix(facing, 1.0, 0.25) * 1.9;
	}
}
