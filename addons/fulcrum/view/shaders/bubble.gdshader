shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;
// A field that collapses like a bubble under water: a dark, glassy ball that draws in threads of
// light, faster and faster. A point of light appears where it is smallest, then a thin wave runs
// out and the ball springs back once. Its size follows Rayleigh's formula R = (1 - t^2)^0.4.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
global uniform float fc_now;

const float SWELLS = 0.12;                  // share of its life until it is largest
const float FALLEN = 0.46;                  // until it is smallest; effects in look.json depend on it
const float WIDEST = 0.50;                  // largest radius, as a share of its reach
const float LANES = 26.0;

varying flat vec4 info;                     // start time, life, number, unused
varying flat vec4 tone;
varying flat vec3 eye;
varying flat float size;
varying flat mat3 facing;                   // its axes: right, up, toward the camera
varying vec3 spot;

// Returns smooth noise from -1 to 1 that is the same after a full turn.
float around(float turn, float seed) {
	return (sin(turn * 2.0 + seed * 41.0) + 0.8 * sin(turn * 3.0 - seed * 67.0) + 0.55 * sin(turn * 5.0 + seed * 97.0)) / 2.35;
}

void vertex() {
	info = INSTANCE_CUSTOM;
	tone = COLOR;
	spot = VERTEX;
	size = max(length(MODEL_MATRIX[2].xyz), 0.0001);
	eye = transpose(mat3(MODEL_MATRIX)) / (size * size) * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	vec3 back = normalize(eye);
	vec3 right = normalize(cross(abs(back.y) > 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0), back));
	facing = mat3(right, cross(back, right), back);
}

void fragment() {
	float age = (fc_now - info.x) / info.y;
	vec3 way = normalize(spot - eye);
	float middle = -dot(eye, way);
	vec3 nearest = eye + way * middle;
	float b = length(nearest);              // distance from the line of sight to the middle
	if (age <= 0.0 || age >= 1.0 || b >= 1.0) {
		discard;
	}
	float pixel = length(fwidth(way)) * middle * 0.7;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_texture, SCREEN_UV, 0.0).r, 1.0);
	float wall = length((INV_VIEW_MATRIX * vec4(behind.xyz / behind.w, 1.0)).xyz - CAMERA_POSITION_WORLD) / size;

	float t = clamp((age - SWELLS) / (FALLEN - SWELLS), 0.0, 1.0);
	float swell = min(age / SWELLS, 1.0);
	float ball = WIDEST * (age < SWELLS ? 1.0 - 0.75 * (1.0 - swell) * (1.0 - swell) : pow(max(1.0 - t * t, 0.0), 0.4));
	float there = smoothstep(0.0, 0.7, swell);
	float since = max(age - FALLEN, 0.0) / (1.0 - FALLEN);      // 0 to 1 after it is smallest
	bool is_back = age >= FALLEN;
	if (is_back) {
		float q = min(since / 0.62, 1.0);
		ball = 0.17 * pow(max(4.0 * q * (1.0 - q), 0.0), 0.4);
		there = 1.0 - q * q;
	}
	// It is less round the smaller it gets.
	vec2 flat_at = (transpose(facing) * nearest).xy;
	float turn = atan(flat_at.y, flat_at.x);
	float uneven = around(turn, info.z + age * 0.02);
	ball *= 1.0 + uneven * (is_back ? 0.10 : 0.045 + 0.15 * t * t);
	float seen = smoothstep(-0.05, 0.15, wall - middle + ball);  // hidden behind solid objects
	float tight = 1.0 - ball / WIDEST;                           // 0 at its widest, 1 at its smallest
	float quick = is_back ? exp(-since * 9.0) : t * t;

	// The wave that runs out.
	float wave_at = 0.99 * (1.0 - pow(1.0 - since, 1.6));
	float wave_wide = max(0.016 + 0.022 * since, pixel);
	float off = (b - wave_at) / wave_wide;
	float wave = is_back ? (1.0 - since) * (1.0 - since) * smoothstep(0.0, 0.05, since) : 0.0;
	float held = is_back ? exp(-since * 11.0) : 1.0;            // what was drawn in comes free

	// The ball: clear glass that gets darker as it shrinks, with reflections of lamps in its edge
	// and veins that move over it.
	float x = b / max(ball, 0.001);
	float soft = pixel / max(ball, 0.001);
	float inside = smoothstep(1.0 + soft, 1.0 - soft, x);
	float deep = sqrt(max(1.0 - x * x, 0.0));
	vec2 on = flat_at / max(ball, 0.001);
	vec2 over = on * (0.55 + 0.45 * x * x);                      // flatter toward its edge, as on a globe
	over = mat2(vec2(cos(age * 5.0), sin(age * 5.0)), vec2(-sin(age * 5.0), cos(age * 5.0))) * over;
	float slide = textureLod(noise, over * 0.16 + info.z, 2.0).r - 0.5;
	float vein = textureLod(noise, over * 0.23 + slide * 0.35 + info.z * 3.0 + age * 0.12, 1.0).r;
	vein = pow(max(1.0 - abs(vein - 0.5) * 7.0, 0.0), 2.0) * inside * smoothstep(0.15, 0.75, x);
	float gleam = 0.5 + 0.5 * around(turn + age * 0.8, info.z * 3.0 + 0.3 - age * 0.03);
	gleam *= gleam * 1.6;
	float lamps = pow(max(dot(on / max(x, 0.001), vec2(0.35, 0.937)), 0.0), 6.0) + 0.8 * pow(max(dot(on / max(x, 0.001), vec2(-0.45, -0.893)), 0.0), 9.0)
			+ 0.35 * pow(max(dot(on / max(x, 0.001), vec2(-0.96, 0.28)), 0.0), 14.0);
	float lip = exp(-pow((x - 0.95) / max(0.026, soft), 2.0));   // the thin bright edge
	float bow = exp(-pow((x - 0.82) / 0.085, 2.0)) * lamps;      // reflections of lamps, stretched along the edge
	float rim = lip * (0.28 + 0.75 * gleam + 0.7 * lamps) + bow * 1.15 + pow(x, 7.0) * inside * 0.22;
	float dark = inside * there * mix(0.42, 0.92, tight) * (1.0 - 0.45 * smoothstep(0.6, 1.0, x)) * (0.65 + 0.35 * deep);

	// Threads that are drawn in. They get faster and longer as they come closer.
	float before = pow(b * b * b + WIDEST * WIDEST * WIDEST - (is_back ? 0.0 : min(ball * ball * ball, WIDEST * WIDEST * WIDEST)), 1.0 / 3.0);
	float lane_at = (turn / TAU + 0.16 * log(max(b, 0.02)) + 0.20 * t * t) * LANES;
	float lane = mod(floor(lane_at), LANES);
	float dice = fract(sin(lane * 91.7 + info.z * 53.0) * 4375.85);
	float beside = (abs(fract(lane_at) - 0.5)) * TAU * b / LANES;
	float hair = max(0.0045, pixel * 0.6);
	float run = textureLod(noise, vec2(before * 0.55 + dice * 3.1, dice * 5.7 + info.z), 1.0).r;
	float thread = exp(-beside * beside / (hair * hair)) * min(0.0045 / hair, 1.0) * smoothstep(0.42, 0.66, run);
	thread *= smoothstep(0.98, 1.10, x) * (1.0 - smoothstep(0.55, 0.92, b)) * smoothstep(0.02, 0.35, t) * held * (0.3 + dice);
	float drawn = exp(-max(x - 1.0, 0.0) * 2.6) * (1.0 - inside) * 0.10 * smoothstep(0.0, 0.5, t) * held * (1.0 - smoothstep(0.35, 0.85, b));

	// The point of light and its wave, sharp in front and soft behind.
	float flash = is_back ? exp(-since * 15.0) : smoothstep(0.90, 1.0, t) * 0.6;
	float point = exp(-b * b / 0.0016) * flash * 9.0;
	float glow = exp(-b * 9.0) * flash * 1.5 * (1.0 - smoothstep(0.4, 0.9, b));
	float edge = wave_at - b;
	float skin = (edge > 0.0 ? exp(-edge / (wave_wide * 3.0)) * 0.30 : 0.0) + exp(-off * off * 2.4);
	float shell = skin * wave * (0.18 + 1.0 * gleam) / (0.40 + wave_at);

	vec3 pale = mix(tone.rgb, vec3(0.94, 0.92, 1.0), 0.72);
	vec3 light = (mix(tone.rgb, pale, clamp(rim * 0.55, 0.0, 1.0)) * rim * (1.0 + 1.6 * quick) + mix(tone.rgb, pale, 0.25) * vein * (0.20 + 0.9 * quick)) * there;
	light += mix(tone.rgb, pale, 0.35) * thread * (1.2 + 3.2 * quick) + tone.rgb * drawn * (1.0 + 2.0 * quick);
	light *= seen;
	light += (mix(tone.rgb, vec3(1.0), smoothstep(0.05, 0.6, flash)) * point + mix(tone.rgb, pale, 0.25) * glow) * smoothstep(-0.12, 0.05, wall - middle);
	light += mix(tone.rgb, pale, 0.65 * (1.0 - since)) * shell * 1.35 * smoothstep(-0.02, 0.05, wall - middle + 0.4 * wave_at);

	ALBEDO = light;
	ALPHA = dark * seen;
}
