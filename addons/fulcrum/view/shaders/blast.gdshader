shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;
// A ball of fire with volume, sampled in steps along the line of sight. It surrounds the hull
// inside it, and turns to black smoke from its thin parts inward. Long arms of burning gas reach
// out of it.

uniform sampler3D cloud : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
global uniform float fc_now;
uniform int steps = 20;
global uniform vec3 fc_toward_sun;
global uniform vec3 fc_bounce;

varying flat vec4 info;                     // start time, life, number, arms
varying flat vec4 tone;                     // tint of the fire, amount of smoke
varying flat vec3 eye;
varying flat vec3 sunward;
varying flat float size;
varying flat vec3 arms[6];
varying vec3 spot;

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

void vertex() {
	info = INSTANCE_CUSTOM;
	tone = COLOR;
	spot = VERTEX;
	size = max(length(MODEL_MATRIX[0].xyz), 0.0001);
	mat3 back = transpose(mat3(MODEL_MATRIX)) / (size * size);
	eye = back * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	sunward = normalize(back * fc_toward_sun);
	for (int i = 0; i < 6; i++) {
		float n = info.z * 17.0 + float(i);
		float turn = (float(i) + hash(n) * 0.8) * TAU / 6.0;
		arms[i] = normalize(vec3(cos(turn), (hash(n + 3.1) - 0.4) * 1.1, sin(turn))) * mix(0.55, 1.0, hash(n + 7.7));
	}
}

// Returns the color of fire at a temperature. Only the middle of a young fire is bright, because
// the tone mapping turns bright colors pale.
vec3 burn(float t) {
	vec3 c = mix(vec3(0.0), vec3(0.17, 0.018, 0.002), smoothstep(0.02, 0.25, t));
	c = mix(c, vec3(0.60, 0.095, 0.004), smoothstep(0.22, 0.48, t));
	c = mix(c, vec3(0.86, 0.27, 0.008), smoothstep(0.46, 0.70, t));
	c = mix(c, vec3(1.55, 0.62, 0.030), smoothstep(0.70, 0.90, t));
	return mix(c, vec3(3.4, 2.0, 0.55), smoothstep(0.90, 1.0, t));
}

// Returns the density (x), the temperature (y) and the depth inside the fire (z), below 0 outside.
vec3 fire_at(vec3 p, float age, float grown) {
	vec3 q = p / grown * 0.62 + info.z * 0.713;
	float coarse = texture(cloud, q * 0.55).r;
	float fine = texture(cloud, q * 1.5 + vec3(0.0, age * 0.25, 0.0)).r;
	float torn = coarse * 0.62 + fine * 0.38;
	float r = length(p);
	float ball = 0.56 * grown - r;
	float hot_way = 0.0;
	for (int i = 0; i < 6; i++) {
		if (float(i) >= info.w) {
			break;
		}
		float reach = length(arms[i]) * grown * 0.95;
		vec3 way = normalize(arms[i]);
		float along = clamp(dot(p, way), 0.0, reach);
		float share = along / reach;
		float arm = mix(0.17, 0.045, share) - length(p - way * along);
		hot_way = max(hot_way, smoothstep(-0.1, 0.1, arm - ball) * (0.25 + 0.5 * share));
		ball = max(ball, arm);
	}
	float wisps = age * age * 0.55;
	float thick = ball + (torn - 0.52) * mix(0.35, 0.95, smoothstep(0.0, 0.35, age)) - wisps * 0.5;
	thick *= smoothstep(1.0, 0.86, r);
	float heat = clamp(thick * 2.1 + 0.62 - age * 1.55 - hot_way * age * 1.4 + (fine - 0.5) * 0.7, 0.0, 1.0);
	float there = mix(1.0, smoothstep(0.06, 0.34, heat), max(-tone.a, 0.0));
	return vec3(clamp(thick * 5.0, 0.0, 1.0) * there, heat, thick);
}

void fragment() {
	float seconds = fc_now - info.x;
	float age = seconds / info.y;
	vec3 way = normalize(spot - eye);
	float b = dot(eye, way);
	float h = b * b - dot(eye, eye) + 1.0;
	if (age <= 0.0 || age >= 1.0 || h <= 0.0) {
		discard;
	}
	h = sqrt(h);
	float from = max(-b - h, 0.0);
	float to = -b + h;
	// Stop at a solid object.
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_texture, SCREEN_UV, 0.0).r, 1.0);
	vec3 solid = (INV_VIEW_MATRIX * vec4(behind.xyz / behind.w, 1.0)).xyz;
	to = min(to, length(solid - CAMERA_POSITION_WORLD) / size);
	if (to <= from) {
		discard;
	}
	float grown = 0.35 + 0.65 * (1.0 - exp(-age * 7.0));
	float stride = 2.0 / float(steps);
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float t = from + 0.02 * dither;
	float last = from;
	float pace = stride;
	bool inside = false;
	vec3 light = vec3(0.0);
	float open = 1.0;
	for (int i = 0; i < steps + 14 && t < to; i++) {
		vec3 p = eye + way * t;
		vec3 here = fire_at(p, age, grown);
		if (!inside && here.x > 0.003) {
			// Find the surface of the fire first, then go on in short steps.
			for (int k = 0; k < 4; k++) {
				float half_way = (last + t) * 0.5;
				if (fire_at(eye + way * half_way, age, grown).x > 0.003) {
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
			float smoky = smoothstep(0.42, 0.10, here.y) * max(tone.a, 0.0);
			float stop = 1.0 - exp(-here.x * pace * mix(9.0, 13.0 * (1.0 - age * age), smoky));
			vec3 c = burn(here.y) * tone.rgb;
			if (smoky > 0.05) {
				float lit = exp(-fire_at(p + sunward * 0.16, age, grown).x * 2.2);
				c += (vec3(0.055, 0.048, 0.044) * lit + fc_bounce * 0.05) * smoky;
			}
			light += open * stop * c;
			open *= 1.0 - stop;
			if (open < 0.02) {
				break;
			}
		}
		last = t;
		t += inside ? pace : clamp(here.z * -0.6, 0.025, stride);
		pace = min(pace * 1.13, stride);
	}
	float going = 1.0 - smoothstep(0.7, 1.0, age);
	ALBEDO = light * going;
	ALPHA = (1.0 - open) * going;
}
