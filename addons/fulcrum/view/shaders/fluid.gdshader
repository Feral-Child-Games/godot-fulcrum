shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;
// The fluid from a grown ship, in space. It keeps the shape of the ship for a moment, then turns
// into sheets, strands and drops, and freezes. It lies along Z, the keel of the ship. Its surface
// is found in steps along the line of sight.

uniform sampler3D cloud : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
global uniform float fc_now;
uniform int steps = 20;
global uniform vec3 fc_toward_sun;

uniform bool thrown = false;                // if true, it bursts instead of flowing out

const float ROOM = 0.86;                    // half its width, as a share of its box

varying flat vec4 info;                     // start time, life, number, width of the ship as a percentage of its length
varying flat vec4 tone;                     // color of its own light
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

// The depth inside a burst. Every part flies straight out, the outer parts fastest. It begins as a
// ball with sheets around it, which turn into strands and then drops, and leave the middle empty.
float thrown_at(vec3 p, float age) {
	float grown = mix(0.16, 1.0, 1.0 - exp(-age * 5.5));
	vec3 u = p / grown * vec3(1.0, 1.3, 1.0);
	float r = max(length(u), 0.02);
	vec3 way = u / r;
	vec3 q = way * 0.50 + info.z * vec3(0.7, 1.9, 5.3);
	q += (texture(cloud, u * 0.40 + info.z).r - 0.5) * vec3(0.10, 0.04, -0.09) * r;
	float a = texture(cloud, q).r - 0.5;
	float b = texture(cloud, q * 1.13 + vec3(0.37, 0.71, 0.13)).r - 0.5;
	float ropes = smoothstep(0.03, 0.22, age);
	float web = mix(abs(a) * 1.2, length(vec2(a, b)), ropes);
	float tip = 0.50 + 0.48 * smoothstep(0.34, 0.64, texture(cloud, way * 0.55 - info.z).r);
	float bead = smoothstep(0.38, 0.60, texture(cloud, vec3(q.xy * 2.3, r * 1.15 - age * 0.12)).r);
	float along = r / tip;
	float thick = mix(0.26, 0.100, ropes) * (1.15 - 0.95 * along * along * along) * mix(1.0, bead * 1.6, smoothstep(0.14, 0.44, age));
	thick *= 1.0 - smoothstep(0.32, 0.95, age);
	float inside = min((thick - web) * 0.75 * r, (tip - r) * 0.7);
	inside = min(inside, (r - 0.80 * smoothstep(0.10, 0.75, age)) * 0.7);
	float heart = 1.0 - smoothstep(0.0, 0.16, age);
	return max(inside, (heart * (0.62 + a * 0.3) - r) * 0.6) * grown;
}

// Returns the depth inside the fluid, below 0 outside. Its shape does not move as it grows.
float fluid_at(vec3 p, float age) {
	if (thrown) {
		return thrown_at(p, age);
	}
	float grown = 0.42 + 0.34 * (1.0 - exp(-age * 2.6));
	float wide = clamp(info.w * 0.01, 0.30, 0.80);
	vec3 e = p / vec3(wide, wide * 0.55, 1.0);
	vec3 q = p / grown * 0.33 + info.z * vec3(0.7, 1.9, 5.3);
	float a = texture(cloud, q).r - 0.5;
	float b = texture(cloud, q * 1.13 + vec3(0.37, 0.71, 0.13)).r - 0.5;
	float lump = texture(cloud, q * 2.9 + vec3(0.0, age * 0.10, 0.0)).r - 0.5;
	float body = (grown * (0.86 + a * 1.1 + lump * 0.10) - length(e)) * wide * 0.6;
	// Between two surfaces of the noise is a sheet, and where two sheets cross is a strand.
	float pulls = smoothstep(0.03, 0.34, age);
	float web = mix(abs(a) * 1.3, length(vec2(a, b)), smoothstep(0.10, 0.45, age));
	float thick = mix(0.42, 0.082, pulls) * (1.0 - smoothstep(0.35, 1.0, age)) + lump * 0.10 * pulls;
	return min(body, (thick - web) * 0.75 * grown);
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
	// It is nowhere higher than wide, so start at that height and not at the top of the box.
	float stride = 1.05 / float(steps);
	float t = from + stride * fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) * 0.5;
	float last = from;
	float deep = 0.0;
	float first = -1.0;
	for (int i = 0; i < steps * 2 && t < to; i++) {
		float here = fluid_at(eye + way * t, age);
		if (here > 0.0) {
			if (first < 0.0) {
				for (int k = 0; k < 4; k++) {
					float half_way = (last + t) * 0.5;
					if (fluid_at(eye + way * half_way, age) > 0.0) {
						t = half_way;
					} else {
						last = half_way;
					}
				}
				first = t;
			}
			deep += stride * 0.6;
			t += stride * 0.6;
			if (deep > 0.5) {
				break;
			}
		} else {
			last = t;
			t += clamp(-here * 0.8, stride * 0.30, stride * 2.0);
		}
	}
	if (first < 0.0) {
		discard;
	}
	vec3 p = eye + way * first;
	const float NEXT = 0.012;
	float at = fluid_at(p, age);
	vec3 n = -normalize(vec3(fluid_at(p + vec3(NEXT, 0.0, 0.0), age), fluid_at(p + vec3(0.0, NEXT, 0.0), age), fluid_at(p + vec3(0.0, 0.0, NEXT), age)) - at + vec3(1e-6));
	// Clear like water, so what is behind it is visible. The edges, the sunlight and a bright
	// crescent on the far side of each drop show its shape. At the end it is covered with frost.
	float facing = clamp(dot(n, -way), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0);
	float frost = smoothstep(0.18, 0.62, age) * (thrown ? 0.55 : 1.0);
	float shine = pow(max(dot(n, normalize(sunward - way)), 0.0), mix(160.0, 30.0, frost)) * mix(7.0, 1.6, frost);
	vec3 aslant = normalize(sunward - way * dot(sunward, way));
	float crescent = pow(max(dot(n, -aslant), 0.0), 3.0) * 0.30 + pow(max(dot(n, aslant), 0.0), 6.0) * 0.22;
	// Some places in it still glow, and go dark one by one.
	float place = texture(cloud, p * 0.62 + info.z * 3.0).r;
	float own = exp(-age * mix(9.0, 3.5, smoothstep(0.45, 0.70, place))) * smoothstep(0.40, 0.72, place) * (0.10 + 2.2 * deep);
	vec3 water = vec3(0.74, 0.82, 0.95);
	vec3 c = water * (rim * 0.62 + crescent * (1.0 - 0.4 * frost)) + vec3(1.0, 0.97, 0.94) * shine;
	c += tone.rgb * (own * 0.60 + (rim + crescent) * (thrown ? 0.55 * exp(-age * 1.8) : 0.35 * exp(-age * 3.5)));
	c += water * frost * (0.05 + 0.20 * max(dot(n, sunward), 0.0));
	float cover = clamp(0.10 + deep * 0.55 + rim * 0.35 + 0.22 * frost, 0.0, 0.62);
	float edge = smoothstep(ROOM, ROOM * 0.86, max(abs(p.x), abs(p.y))) * smoothstep(1.0, 0.90, abs(p.z));
	float going = (1.0 - smoothstep(0.62, 1.0, age)) * smoothstep(0.0, 0.05, age) * edge * tone.a;
	ALBEDO = c * going;
	ALPHA = cover * going;
}
