shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;
// Powder that burns in a closed room and shoots out of an opening: a jet, white near the hatch,
// gold where it frays, with brown smoke at its end. It is sampled in steps along the line of sight,
// as in blast.gdshader. It lies along Z, from the hatch at -1 to its end at 1.

uniform sampler3D cloud : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
global uniform float fc_now;
uniform int steps = 20;
global uniform vec3 fc_toward_sun;

const float ROOM = 0.62;                    // half its width, as a share of its box
const float RUSH = 2.1;                     // speed of the gas, in half lengths per second

varying flat vec4 info;                     // start time, life, number, unused
varying flat vec4 tone;                     // tint, amount of smoke; below 0 nothing is left where it is cold
varying flat vec3 eye;
varying flat vec3 sunward;
varying flat float size;
varying vec3 spot;

void vertex() {
	info = INSTANCE_CUSTOM;
	tone = COLOR;
	spot = VERTEX;
	size = max(length(MODEL_MATRIX[2].xyz), 0.0001);
	mat3 back = transpose(mat3(MODEL_MATRIX)) / (size * size);
	eye = back * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	sunward = normalize(back * fc_toward_sun);
}

vec3 burn(float t) {
	vec3 c = mix(vec3(0.0), vec3(0.20, 0.022, 0.002), smoothstep(0.04, 0.24, t));
	c = mix(c, vec3(0.78, 0.15, 0.005), smoothstep(0.22, 0.46, t));
	c = mix(c, vec3(1.35, 0.50, 0.020), smoothstep(0.42, 0.66, t));
	c = mix(c, vec3(2.6, 1.55, 0.34), smoothstep(0.62, 0.84, t));
	return mix(c, vec3(6.0, 5.2, 3.6), smoothstep(0.80, 1.0, t));
}

// Returns the density (x), the temperature (y) and the depth inside (z), below 0 outside.
vec3 gas_at(vec3 p, float seconds, float age) {
	float s = (p.z + 1.0) * 0.5;
	float r = length(p.xy);
	vec3 q = vec3(p.xy * 0.62, p.z * 0.40 - seconds * RUSH * 0.40) + info.z * vec3(0.7, 1.9, 5.3);
	float coarse = texture(cloud, q * 0.95).r;
	float fine = texture(cloud, q * 2.7 + vec3(0.0, 0.0, -seconds * 0.6)).r;
	float torn = coarse * 0.62 + fine * 0.38 - 0.5;
	float wide = 0.030 + 0.21 * pow(max(s, 0.0), 0.72) + 0.13 * s * s;
	float inside = wide - r + torn * (0.05 + 0.62 * s);
	// Its front runs out. When the powder is gone, the end at the hatch disappears first and the
	// rest flies on.
	float front = 1.04 * (1.0 - exp(-age * 12.0));
	float spent = 1.15 * smoothstep(0.26, 0.80, age);
	inside = min(inside, (front - s) * 0.8 + torn * 0.30);
	inside = min(inside, (s - spent) * 0.7 + 0.03 + torn * 0.45 * min(spent * 3.0, 1.0)) - 0.22 * spent * spent;
	inside *= smoothstep(ROOM, ROOM * 0.80, max(abs(p.x), abs(p.y)));
	float heat = 1.46 - s * 0.62 - s * s * s * 0.62 - 0.50 * r / wide * (0.4 + s) + torn * 1.5 * (0.25 + s) - spent * 0.85;
	float there = mix(1.0, smoothstep(0.10, 0.40, heat), max(-tone.a, 0.0));
	return vec3(clamp(inside * 9.0, 0.0, 1.0) * there, clamp(heat, 0.0, 1.0), inside);
}

void fragment() {
	float seconds = fc_now - info.x;
	float age = seconds / info.y;
	vec3 way = normalize(spot - eye);
	vec3 half_box = vec3(ROOM, ROOM, 1.0);
	vec3 one = 1.0 / (way + vec3(1e-6));
	vec3 near = -eye * one - abs(one) * half_box;
	vec3 far = -eye * one + abs(one) * half_box;
	float from = max(max(near.x, max(near.y, near.z)), 0.0);
	float to = min(far.x, min(far.y, far.z));
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_texture, SCREEN_UV, 0.0).r, 1.0);
	vec3 solid = (INV_VIEW_MATRIX * vec4(behind.xyz / behind.w, 1.0)).xyz;
	to = min(to, length(solid - CAMERA_POSITION_WORLD) / size);
	if (age <= 0.0 || age >= 1.0 || to <= from) {
		discard;
	}
	float stride = 1.6 / float(steps);
	float t = from + 0.02 * fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float last = from;
	float pace = stride;
	bool inside = false;
	vec3 light = vec3(0.0);
	float open = 1.0;
	for (int i = 0; i < steps + 10 && t < to; i++) {
		vec3 p = eye + way * t;
		vec3 here = gas_at(p, seconds, age);
		if (!inside && here.x > 0.003) {
			for (int k = 0; k < 3; k++) {
				float half_way = (last + t) * 0.5;
				if (gas_at(eye + way * half_way, seconds, age).x > 0.003) {
					t = half_way;
				} else {
					last = half_way;
				}
			}
			inside = true;
			pace = stride * 0.3;
			t += pace * 0.5;
			continue;
		}
		if (here.x > 0.003) {
			float smoky = smoothstep(0.44, 0.12, here.y) * max(tone.a, 0.0);
			float stop = 1.0 - exp(-here.x * pace * mix(16.0, 13.0 * (1.0 - age) * (1.0 - age * 0.5), smoky));
			vec3 c = burn(here.y) * tone.rgb;
			if (smoky > 0.05) {
				float lit = exp(-gas_at(p + sunward * 0.10, seconds, age).x * 1.8);
				c += (vec3(0.190, 0.145, 0.112) * lit + vec3(0.060, 0.026, 0.009) * (1.0 - age)) * smoky;
			}
			light += open * stop * c;
			open *= 1.0 - stop;
			if (open < 0.02) {
				break;
			}
		}
		last = t;
		t += inside ? pace : clamp(here.z * -0.6, 0.02, stride);
		pace = min(pace * 1.15, stride);
	}
	float going = 1.0 - smoothstep(0.55, 1.0, age);
	ALBEDO = light * going;
	ALPHA = (1.0 - open) * going;
}
