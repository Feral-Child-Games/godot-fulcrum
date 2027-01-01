shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;
// An explosion that sends charge along a magnetic field: threads of light run from both ends along
// the field lines, meet and fade one by one. The lines are r = L sin^2, on planes through the Z
// axis. Each plane needs only one sample, where the line of sight crosses it.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
global uniform float fc_now;

const int SHEETS = 6;
const float DENSE = 2.0;
const float THIN = 0.0030;                  // half the width of a thread, as a share of the whole

varying flat vec4 info;                     // start time, life, number, unused
varying flat vec4 tone;
varying flat vec3 eye;
varying flat float size;
varying vec3 spot;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	info = INSTANCE_CUSTOM;
	tone = COLOR;
	spot = VERTEX;
	size = max(length(MODEL_MATRIX[2].xyz), 0.0001);
	eye = transpose(mat3(MODEL_MATRIX)) / (size * size) * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
}

void fragment() {
	float seconds = fc_now - info.x;
	float age = seconds / info.y;
	vec3 way = normalize(spot - eye);
	float middle = -dot(eye, way);
	float aside = dot(eye, eye) - middle * middle;
	float pixel = length(fwidth(way)) * middle * 0.6;
	if (age <= 0.0 || age >= 1.0 || aside >= 1.0) {
		discard;
	}
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_texture, SCREEN_UV, 0.0).r, 1.0);
	vec3 solid = (INV_VIEW_MATRIX * vec4(behind.xyz / behind.w, 1.0)).xyz;
	float wall = length(solid - CAMERA_POSITION_WORLD) / size;
	float spread = 0.62 + 0.38 * (1.0 - exp(-age * 5.0));        // the field grows as it fades
	vec3 violet = mix(tone.rgb, vec3(0.24, 0.10, 1.0), 0.80);
	vec3 light = vec3(0.0);
	for (int k = 0; k < SHEETS; k++) {
		float turn = (float(k) + 0.6 * hash(vec2(float(k), info.z))) * PI / float(SHEETS);
		vec3 n = vec3(cos(turn), sin(turn), 0.0);
		float across = dot(way, n);
		float t = -dot(eye, n) / (abs(across) < 0.0001 ? 0.0001 : across);
		if (t <= 0.0 || t >= wall) {
			continue;
		}
		vec3 p = eye + way * t;
		float u = dot(p, vec3(-n.y, n.x, 0.0));
		float r = length(vec2(u, p.z));
		if (r >= 1.0) {
			continue;
		}
		r = max(r, 0.004);
		float sheet = float(k) * 2.0 + step(0.0, u);
		float stray = (textureLod(noise, vec2(r * 0.055 + sheet * 0.17, u * 0.04 + info.z), 2.0).r - 0.5) * 1.6;
		// Lines of equal strength are at 1, 1/2, 1/3 and so on of the radius, with as many again
		// between them.
		float strong = spread * DENSE * u * u / (r * r * r);
		float line = strong + 0.5 + stray * smoothstep(0.0, 0.3, r);
		float number = floor(line);
		float off = abs(fract(line) - 0.5);
		float steep = spread * DENSE * length(vec2(2.0 * u / (r * r * r) - 3.0 * u * u * u / (r * r * r * r * r), 3.0 * u * u * p.z / (r * r * r * r * r))) + 0.0001;
		float dot_wide = pixel / max(abs(across), 0.25);
		float away = off / steep;                           // distance from the middle of the thread, as a share of the whole
		float hair = max(THIN, dot_wide * 0.55);
		float thread = smoothstep(hair + dot_wide, hair * 0.3, away) * min(THIN / hair, 1.0);
		float haze = exp(-away * 60.0) * 0.07;
		// Along the line from both ends, until they meet at the farthest point.
		float dice = hash(vec2(sheet + info.z * 31.0, number));
		float gone = asin(min(abs(u) / r, 1.0)) / (PI * 0.5);
		float head = 1.12 * (1.0 - exp(-age * (7.0 + 5.0 * dice)));
		float lit = smoothstep(head + 0.02, head - 0.10, gone) * (0.30 + 0.70 * exp(-(head - gone) * 1.8));
		float spark = exp(-pow((gone - head) * 16.0, 2.0)) * (1.0 - smoothstep(0.25, 0.5, age));
		float feather = 0.30 + 1.25 * smoothstep(0.30, 0.72, textureLod(noise, vec2(gone * 0.34 - age * 0.30, number * 0.371 + sheet * 0.133), 0.0).g);
		float left = 1.0 - smoothstep(0.25 + 0.45 * dice, 0.45 + 0.55 * dice, age);
		float far = 1.0 - smoothstep(0.82, 1.0, r);
		vec3 c = mix(tone.rgb, violet, smoothstep(0.35, 1.0, r + age * 0.5));
		vec3 pale = mix(c, vec3(1.0, 0.92, 0.86), clamp(0.75 - r * 0.9 - age * 0.8 + spark, 0.0, 0.95));
		float whole = smoothstep(DENSE * 0.75, DENSE * 1.05, strong) * smoothstep(17.0, 8.0, strong);      // none beyond the farthest line, and none in the dense middle
		light += (pale * thread * (1.9 * lit * feather + 4.5 * spark) + c * haze * lit * 1.6) * left * far * whole * (0.25 + 1.05 * dice * dice);
	}
	// A flash in the middle, for a few hundredths of a second.
	if (middle < wall) {
		light += vec3(1.0, 0.86, 0.90) * exp(-aside * 260.0) * exp(-age * 16.0) * 5.0;
	}
	ALBEDO = light;
}
