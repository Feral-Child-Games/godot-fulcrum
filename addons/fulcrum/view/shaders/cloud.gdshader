shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;
// The explosion of a reactor without fire: a rolling white cloud that cools through blue, inside a
// thin, clear shell of light that expands faster. Both have volume, so wreckage is visible inside
// them.

uniform sampler3D cloud : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
global uniform float fc_now;
uniform int steps = 20;
global uniform vec3 fc_toward_sun;

varying flat vec4 info;                     // start time, life, number, unused
varying flat vec4 tone;                     // color as it cools; density of the cloud
varying flat vec3 eye;
varying flat float size;
varying flat mat3 back;
varying flat mat3 turned;                   // rotation of the noise
varying vec3 spot;

const float CLOUD = 0.66;                   // radius of the cloud, as a share of the whole

void vertex() {
	info = INSTANCE_CUSTOM;
	tone = COLOR;
	spot = VERTEX;
	size = max(length(MODEL_MATRIX[0].xyz), 0.0001);
	back = transpose(mat3(MODEL_MATRIX)) / (size * size);
	eye = back * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	// Seen along its grid, the noise would show squares. So it is tilted, and rotated by a random
	// angle for each explosion.
	float c = cos(info.z * 17.0);
	float s = sin(info.z * 17.0);
	turned = mat3(vec3(0.7071, -0.7071, 0.0), vec3(0.5774), vec3(0.4082, 0.4082, -0.8165)) * mat3(vec3(c, 0.0, s), vec3(0.0, 1.0, 0.0), vec3(-s, 0.0, c));
}

// Returns the depth under the surface of the cloud (x, below 0 outside) and how far a point stands
// out (y, 0 in a crease and 1 on a crest). `q` is a share of the size of the cloud, so its shape
// does not change as it grows.
vec2 cloud_at(vec3 q, float age) {
	float r = length(q);
	if (r > 1.12) {
		return vec2(1.04 - r, 1.0);
	}
	q = turned * q;
	vec3 w = q * 0.36 + info.z * 0.713;
	float broad = texture(cloud, w * 0.66 + 0.31).r;
	float large = abs(texture(cloud, w + vec3(0.0, age * 0.03, 0.0)).r * 2.0 - 1.0);
	// Small shapes curl around the large ones and are stretched slightly outward.
	vec3 curled = q * 0.62 + q / max(r, 0.05) * 0.16 + vec3(large, broad, -large) * 0.16 + info.z * 0.37;
	// Round bumps and pits, not only creases.
	float small = smoothstep(0.34, 0.68, texture(cloud, curled * 1.45 + vec3(age * 0.05, 0.0, 0.0)).r);
	float fine = abs(texture(cloud, curled * 3.7).r * 2.0 - 1.0);
	float crest = large * 0.40 + small * 0.30 + fine * 0.22;
	// Large parts of it are hollow, and deeper as it gets thinner.
	float cave = smoothstep(0.56, 0.30, broad) * smoothstep(0.02, 0.22, age);
	float skin = 0.72 + 0.62 * crest - 0.95 * cave;
	return vec2(skin - r, smoothstep(0.08, 0.50, crest) * (0.45 + 0.55 * small) * (1.0 - 0.75 * cave));
}

// Returns the color at a temperature: white when hot, then blue. The creases cool first.
vec3 cooling(float hot) {
	vec3 c = tone.rgb * mix(vec3(0.04, 0.05, 0.10), vec3(0.24, 0.32, 0.46), smoothstep(0.0, 0.42, hot));
	c = mix(c, vec3(0.40, 0.48, 0.86), smoothstep(0.34, 0.68, hot));
	c = mix(c, vec3(1.05, 1.08, 1.30), smoothstep(0.62, 0.98, hot));
	return mix(c, vec3(2.9, 2.9, 3.3), smoothstep(1.0, 1.45, hot));
}

void fragment() {
	float seconds = fc_now - info.x;
	float age = seconds / info.y;
	vec3 way = normalize(spot - eye);
	float middle = -dot(eye, way);
	float aside = dot(eye, eye) - middle * middle;       // distance from the line of sight to the middle, squared
	if (age <= 0.0 || age >= 1.0 || aside >= 1.0) {
		discard;
	}
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_texture, SCREEN_UV, 0.0).r, 1.0);
	vec3 solid = (INV_VIEW_MATRIX * vec4(behind.xyz / behind.w, 1.0)).xyz;
	float wall = length(solid - CAMERA_POSITION_WORLD) / size;       // distance to a solid object

	vec3 light = vec3(0.0);
	float open = 1.0;

	// The cloud.
	float reach = CLOUD * (1.0 - exp(-age * 6.5)) * (0.90 + 0.10 * age);
	float limit = reach * 1.12;
	if (aside < limit * limit) {
		float h = sqrt(limit * limit - aside);
		float t = max(middle - h, 0.0);
		float to = min(middle + h, wall);
		// Wreckage and ships in it stay visible as dark shapes.
		float thick = tone.a * (wall < middle + h ? 0.22 : 1.0);
		float stride = limit * 2.0 / float(steps);
		t += stride * 0.5 * fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		float last = max(middle - h, 0.0);
		bool inside = false;
		float worn = smoothstep(0.25, 1.0, age);
		float pace = stride;
		for (int i = 0; i < steps + 12 && t < to; i++) {
			vec3 q = (eye + way * t) / reach;
			vec2 here = cloud_at(q, age);
			here.x -= worn * 0.55 * (1.0 - 0.6 * here.y);
			if (!inside && here.x > 0.0) {
				for (int k = 0; k < 4; k++) {
					float half_way = (last + t) * 0.5;
					vec2 there = cloud_at((eye + way * half_way) / reach, age);
					if (there.x - worn * 0.55 * (1.0 - 0.6 * there.y) > 0.0) {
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
			if (here.x > 0.0) {
				float r = length(q);
				// The pits cool first and the bumps last. One side is brighter, and the thin edges
				// are blue.
				float firm = smoothstep(0.0, 0.34, here.x);
				float hot = 1.30 * exp(-age * 20.0) + here.y * (0.26 + 0.70 * exp(-age * 2.6)) + 0.26 * (r - 0.55)
						+ 0.26 * dot(q, back * (vec3(0.45, 0.60, -0.66) * size)) + 0.10 * firm - age * 0.30;
				float stop = 1.0 - exp(-(0.05 + 0.95 * firm) * pace / reach * mix(16.0, 0.5, sqrt(worn)) * thick);
				light += open * stop * cooling(hot);
				open *= 1.0 - stop;
				if (open < 0.02) {
					break;
				}
			}
			last = t;
			t += inside ? pace : clamp(-here.x * reach * 0.7, stride * 0.35, stride);
			pace = min(pace * 1.13, stride);
		}
	}

	// The first moments: a very bright point, with the rest of the ship as a black shape in front
	// of it.
	float sun = exp(-age * 16.0) * smoothstep(0.0, 0.012, age);
	if (sun > 0.004) {
		float wide = sqrt(aside + 0.0009);
		float seen = (atan((wall - middle) / wide) + atan(middle / wide)) / wide;
		light += vec3(0.75, 0.86, 1.25) * seen * 0.030 * sun * (1.0 - aside) * (1.0 - aside) * mix(1.0, open, smoothstep(0.02, 0.1, age));
	}

	// The shell of light: clear, brightest at its edge and warmer on one side. It is off center.
	float skin = 0.88 * (1.0 - exp(-age * 9.0));
	float past = 1.0 - smoothstep(0.12, 0.80, age);
	vec3 off = vec3(cos(info.z * 40.0), 0.25, sin(info.z * 40.0)) * skin * 0.12;
	middle = dot(off - eye, way);
	aside = dot(off - eye, off - eye) - middle * middle;
	if (aside < skin * skin) {
		float h = sqrt(skin * skin - aside);
		vec3 warm = back * vec3(size, 0.0, 0.0);
		float edge = 0.020 * skin;
		for (int side = -1; side <= 1; side += 2) {
			float t = middle + h * float(side);
			if (t < 0.0 || t > wall) {
				continue;
			}
			vec3 n = (eye - off + way * t) / skin;
			float mottled = texture(cloud, n * 0.40 + info.z).r;
			float slant = min(skin / max(h, 0.0001), 7.0);
			vec3 c = mix(tone.rgb * vec3(0.55, 0.80, 1.0), vec3(0.62, 0.50, 0.44), smoothstep(-0.2, 1.0, dot(n, warm)));
			light += (side < 0 ? 1.0 : open) * c * edge * slant * (0.15 + 2.6 * mottled * mottled) * smoothstep(age * 1.3 - 0.25, age * 1.3 + 0.20, mottled) * past;
		}
		light += open * tone.rgb * 0.011 * (min(middle + h, wall) - max(middle - h, 0.0)) / skin * past;
	}

	ALBEDO = light;
	ALPHA = (1.0 - open);
}
