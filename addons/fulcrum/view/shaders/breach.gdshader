shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;
// The explosion of a reactor. Spears of white fire and a sharp ring fly out. Then all of it is
// drawn back into the middle in a whirl, together with the picture behind it (FcPull), and it ends
// in a last flash. There is no smoke.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
global uniform bool fc_simple;                 // the graphics level is low: the picture is not drawn in
global uniform float fc_now;
uniform vec4 whirl = vec4(0.0);             // tint of what is drawn back in, and its strength

const float OUT = 0.29;                     // share of its life in which it flies out
const float STANDS = 0.22;                  // when the ring begins to fall back
const float SHUT = 0.84;                    // when all of it is in the middle; look.json and FcEffects.BODIES depend on it
const float RING = 0.62;                    // radius of the ring, as a share of its reach
const int NEEDLES[3] = {19, 37, 67};
const float LANES = 34.0;                   // number of threads that fall in

varying flat vec4 info;                     // start time, life, number, how strongly it draws in the picture
varying flat vec4 tone;                     // color of the ring; share of fire in the burst
varying flat vec3 eye;
varying flat float size;
varying flat mat3 facing;                   // its axes: right, up, toward the camera
varying vec3 spot;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Returns smooth noise from -1 to 1 that is the same after a full turn.
float around(float turn, float seed) {
	return (sin(turn * 2.0 + seed * 41.0) + 0.8 * sin(turn * 3.0 - seed * 67.0) + 0.55 * sin(turn * 7.0 + seed * 97.0)) / 2.35;
}

// Returns how much of it is visible in front of solid objects.
float clear_of(float room) {
	return smoothstep(-0.12, 0.03, room);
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

	float left = 1.0 - min(age / OUT, 1.0);
	float out_to = 1.0 - left * left * left * left;                      // 0 to 1, fast at first
	float fall = clamp((age - STANDS) / (SHUT - STANDS), 0.0, 1.0);      // 0 to 1 while it is drawn in
	float still = 1.0 - pow(fall, 1.9);                                  // share of its width that is left
	float shut = max(age - SHUT, 0.0) / (1.0 - SHUT);                    // 0 to 1 after that
	float open = age < SHUT ? 1.0 : 0.0;

	float ring_at = RING * out_to * still * (1.0 + 0.012 * sin(age * 90.0) * (1.0 - fall));

	// The burst: needles of fire of different length, with sharp edges. They come loose from the
	// middle as they fly, and bend into the whirl when they are drawn back.
	vec2 flat_at = (transpose(facing) * nearest).xy;
	float turn_seen = atan(flat_at.y, flat_at.x) / TAU;
	float winds = log(max(b, 0.02));
	float whole = 0.96 * out_to * still;                                 // length of the longest ones
	float heat = exp(-max(age - 0.03, 0.0) * 4.6);
	float shown = open * clear_of(wall - middle);
	float tinted = whirl.a * smoothstep(0.0, 0.35, fall);
	vec3 light = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float many = float(NEEDLES[i]);
		float lane_at = (turn_seen + info.z * float(i + 1) + (0.14 - 0.025 * float(i)) * fall * winds) * many;       // rings with more needles turn more slowly, so that they do not seem to jump
		float lane = mod(floor(lane_at), many);
		float luck = hash(vec2(lane + float(i) * 71.0, info.z * 53.0));
		float other = hash(vec2(lane * 1.7 + 11.0, info.z * 31.0 + float(i)));
		float tip = whole * mix(0.30, 1.0, luck * luck);
		float root = tip * (0.25 + 0.60 * other) * smoothstep(0.02, 0.30, age) * (1.0 - smoothstep(0.0, 0.5, fall));
		float s = (b - root) / max(tip - root, 0.001);
		if (s <= 0.0 || s >= 1.0) {
			continue;
		}
		float beside = abs(fract(lane_at) - 0.5 - 0.30 * (other - 0.5)) * TAU * b / many;
		float wide = (0.006 + 0.020 * luck * other) * (1.0 - s) * mix(1.0, min(s * 3.0, 1.0), min(root * 12.0, 1.0)) * (1.0 - smoothstep(0.02, 0.30, age) * 0.55);
		float needle = smoothstep(wide + pixel, max(wide - pixel, 0.0), beside) * min(wide / (pixel * 0.7), 1.0);
		float glow = exp(-beside / (wide * 1.8 + 0.003)) * 0.16 * (1.0 - s);
		float hot = clamp(heat * (1.25 - 0.85 * s), 0.0, 1.0);
		vec3 fire = mix(vec3(1.0, 0.20, 0.03), vec3(1.0, 0.55, 0.16), smoothstep(0.05, 0.35, hot));
		fire = mix(fire, vec3(1.0, 0.92, 0.78), smoothstep(0.35, 0.85, hot));
		fire = mix(mix(tone.rgb, vec3(0.92, 0.95, 1.0), hot), fire, tone.a);
		// It gets hotter as it falls in: orange far out, white and blue in the middle.
		float deep = smoothstep(0.34, 0.07, b) * smoothstep(0.0, 0.3, fall);
		fire = mix(fire, vec3(0.72, 0.87, 1.0), deep);
		fire = mix(fire, whirl.rgb, tinted);
		hot = mix(hot, 0.34 + 0.22 * deep, smoothstep(0.0, 0.3, fall)) * mix(1.0, 0.15 + 0.95 * other, fall) * mix(1.0, smoothstep(0.02, 0.20, b), fall);
		light += fire * (needle * (0.25 + 5.5 * hot * hot) + glow * hot * 2.0) * smoothstep(0.0, 0.03, whole) * shown;
	}

	// The ring lies flat around the ship. It has a sharp edge in front and a short glow behind.
	float flat_t = -eye.y / (abs(way.y) < 0.05 ? 0.05 * sign(way.y + 0.00001) : way.y);
	vec3 on = eye + way * flat_t;
	float r = length(on.xz);
	float turn = atan(on.z, on.x);
	float ripples = around(turn - age * 5.0, info.z * 3.0);
	float line = max(0.0055 + 0.0035 * ripples + 0.008 * fall, pixel * 0.8);
	float at = r - ring_at * (1.0 + (0.006 + 0.02 * fall) * around(turn + age * 9.0, info.z));
	float edge = exp(-at * at / (line * line));
	// Fine hairs behind it, in either direction.
	float comb_at = (turn / TAU + 0.05 * fall * log(max(r, 0.02))) * 210.0;
	float comb = hash(vec2(mod(floor(comb_at), 210.0), info.z * 17.0));
	float hair_at = 1.0 - abs(fract(comb_at) * 2.0 - 1.0);
	float trail = fall > 0.0 ? max(at, 0.0) : max(-at, 0.0);
	float hairs = exp(-trail / (0.012 + 0.11 * comb * comb * (0.35 + fall))) * hair_at * hair_at * step(0.0, fall > 0.0 ? at : -at) * (0.15 + comb);
	float bright = 0.80 + 0.45 * ripples;
	float ring = smoothstep(0.02, 0.07, age) * open * step(flat_t, wall) * smoothstep(0.0, 0.05, ring_at);
	light += mix(tone.rgb, vec3(0.80, 0.91, 1.0), 0.55 * edge) * (edge * 3.6 + hairs * 0.95) * bright * ring * (1.0 + 0.7 * fall);

	// Threads of light that fall in with it.
	float lane_at = (turn_seen + 0.20 * winds + 0.11 * fall * fall) * LANES;
	float lane = mod(floor(lane_at), LANES);
	float dice = hash(vec2(lane, info.z * 53.0));
	float beside = abs(fract(lane_at) - 0.5) * TAU * b / LANES;
	float hair = max(0.0036, pixel * 0.6);
	float before = b / max(still, 0.05);                                 // its distance before it fell
	float run = textureLod(noise, vec2(before * 0.30 + dice * 3.1, dice * 5.7 + info.z), 1.0).r;
	float thread = exp(-beside * beside / (hair * hair)) * min(0.0036 / hair, 1.0) * smoothstep(0.44, 0.64, run) * (0.25 + dice);
	thread *= smoothstep(0.0, 0.25, fall) * open * (1.0 - smoothstep(0.75, 0.98, before)) * smoothstep(0.03, 0.09, b);
	light += mix(mix(tone.rgb, vec3(0.9, 0.95, 1.0), 0.5), whirl.rgb, tinted) * thread * (1.2 + 2.0 * fall * fall) * smoothstep(0.03, 0.22, b);

	// The dark middle with light at its edge, then the last flash. FcPull moves the picture
	// afterwards, so both are drawn where they will be seen.
	float hard = fc_simple ? 0.0 : min(info.w, 0.999);
	b = pow((sqrt(hard * hard + 4.0 * (1.0 - hard) * b) - hard) / (2.0 * (1.0 - hard)), 2.0);
	pixel *= 1.0 + hard * 2.0;
	float hole = 0.052 * smoothstep(0.15, 0.7, fall) * (1.0 - smoothstep(0.93, 1.0, fall));
	float dark = hole > 0.0 ? smoothstep(hole + pixel, hole - pixel, b) * smoothstep(0.004, 0.012, hole) : 0.0;
	float lip = hole > 0.004 ? exp(-pow((b - hole * 1.12) / max(0.006, pixel), 2.0)) : 0.0;
	light = light * (1.0 - dark) + mix(tone.rgb, vec3(1.0), 0.7) * lip * 3.0 * smoothstep(0.2, 0.7, fall);
	float white = exp(-age * 46.0);                                      // the first flash
	float pinch = age < SHUT ? smoothstep(0.90, 1.0, fall) : (1.0 - shut) * (1.0 - shut) * exp(-shut * 5.0);
	float point = clear_of(wall - middle);
	light += vec3(1.0, 0.98, 0.95) * (exp(-b * b / 0.012) * 14.0 + exp(-b * 9.0) * 1.8) * white * point;
	light += (mix(tone.rgb, vec3(0.95, 0.97, 1.0), smoothstep(0.05, 0.5, pinch)) * exp(-b * b / 0.0009) * 11.0 + mix(mix(tone.rgb, whirl.rgb, tinted), vec3(1.0), 0.3) * exp(-b * 24.0) * 0.8) * pinch * point;

	ALBEDO = light * (1.0 - smoothstep(0.94, 1.0, length(nearest)));
	ALPHA = dark * 0.97;
}
