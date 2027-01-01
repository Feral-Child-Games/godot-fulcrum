shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;
// The explosion of a ship as light only. A flash fills the area in the first frame and fades within
// a tenth of a second. A burst opens from it: a white middle, rays of color and fine streaks. It
// opens fast at first, then slower, and burns away from the middle outward.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
global uniform float fc_now;
uniform vec4 one_side : source_color = vec4(0.6, 0.36, 1.0, 1.0);    // color at one edge of a streak
uniform vec4 other_side : source_color = vec4(0.28, 1.0, 0.64, 1.0); // color at the other edge
uniform float soft = 1.0;                   // below 1 if the player wants weaker flashes: it is dimmer and fades more slowly

const float SHIP = 1.0 / 1.5;               // length of the ship as a share of the reach, by `size_l` in look.json
const int STREAKS[2] = {89, 173};

varying flat vec4 info;                     // start time, life, number
varying flat vec4 tone;                     // color of the rays; alpha is `soft` for this one
varying flat vec3 eye;
varying flat mat3 facing;                   // its axes: right, up, toward the camera
varying vec3 spot;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	info = INSTANCE_CUSTOM;
	tone = COLOR;
	spot = VERTEX;
	float size = max(length(MODEL_MATRIX[2].xyz), 0.0001);
	eye = transpose(mat3(MODEL_MATRIX)) / (size * size) * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	vec3 back = normalize(eye);
	vec3 right = normalize(cross(abs(back.y) > 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0), back));
	facing = mat3(right, cross(back, right), back);
}

void fragment() {
	float mild = min(soft, tone.a);
	float age = (fc_now - info.x) / info.y;
	vec3 way = normalize(spot - eye);
	float middle = -dot(eye, way);
	vec3 nearest = eye + way * middle;
	float b = length(nearest);              // distance from the line of sight to the middle
	if (age < 0.0 || age >= 1.0 || b >= 1.0) {
		discard;
	}
	float pixel = length(fwidth(way)) * middle * 0.7;
	vec2 at = (transpose(facing) * nearest).xy;
	float turn = atan(at.y, at.x) / TAU;

	float seconds = fc_now - info.x;
	float full = smoothstep(0.3, 1.0, mild);

	// How far the rays reach: a sixth of the ship at once, most of the way soon after.
	float reach = SHIP * (0.16 + 0.68 * (1.0 - exp(-age / 0.22)));
	float dies = 1.0 - smoothstep(0.26, 0.80, age);

	// The rays: fibers of light of different length, with gaps. Their pattern moves outward as they
	// grow. They get thinner and fade one by one, from the middle outward.
	float q = b / reach;
	float pick = textureLod(noise, vec2(turn * 29.0 + info.z * 5.0, info.z), 0.0).r;       // varies the length of the rays
	float broad = textureLod(noise, vec2(turn * 5.0 + info.z, q * 0.12 + info.z * 7.0), 0.0).r;
	float fine = textureLod(noise, vec2(turn * 17.0 - info.z, q * 0.3), 0.0).r;
	float hair = textureLod(noise, vec2(turn * 47.0 + info.z * 3.0, q * 0.75), 0.0).r;
	float worn = 0.42 * smoothstep(0.24, 0.80, age);
	float ray = smoothstep(0.35 + worn, 0.68 + worn * 0.5, broad * 0.33 + fine * 0.38 + hair * 0.35);
	float side = textureLod(noise, vec2(turn * 3.0 + info.z * 11.0, 0.37), 0.0).r;           // varies how far it opens in each direction
	float s = b / (reach * mix(0.86, 1.12, smoothstep(0.3, 0.7, side)) * mix(0.55, 1.22, smoothstep(0.25, 0.75, pick * 0.45 + broad * 0.12 + fine * 0.43)));
	float loose = SHIP * smoothstep(0.24, 0.90, age) * mix(0.1, 1.5, smoothstep(0.25, 0.75, fine));
	float body = pow(max(1.0 - s, 0.0), 0.9) * mix(0.12 * (1.0 - smoothstep(0.2, 0.45, age)), 1.0, ray) * smoothstep(loose * 0.4, loose * 1.3 + 0.001, b + 0.001);
	float hot = clamp((1.15 - 1.9 * s) * (0.55 + 0.75 * ray) - age * 1.1, 0.0, 1.0);
	// Some rays are white to the end, others are colored from the middle on.
	float pale = smoothstep(0.48, 0.64, hair * 0.7 + pick * 0.3) * smoothstep(0.40, 0.60, broad) * (1.0 - smoothstep(0.15, 0.60, age));
	vec3 light = mix(tone.rgb * (0.45 + 0.95 * ray), vec3(1.7, 1.40, 1.62), max(hot * hot * 0.4, pale * 0.6)) * body * dies * mix(0.7, 1.1, smoothstep(0.1, 0.6, s));

	// Fine streaks between and beyond the rays.
	for (int i = 0; i < 2; i++) {
		float many = float(STREAKS[i]);
		float lane_at = (turn + info.z * float(i + 1)) * many;
		float lane = mod(floor(lane_at), many);
		float luck = hash(vec2(lane + float(i) * 71.0, info.z * 53.0));
		float other = hash(vec2(lane * 1.7 + 11.0, info.z * 31.0 + float(i)));
		float tip = reach * mix(0.55, 1.35, luck * other);
		float root = tip * 0.6 * smoothstep(0.0, 0.5, age);
		float along = (b - root) / max(tip - root, 0.001);
		if (along <= 0.0 || along >= 1.0) {
			continue;
		}
		float beside = (fract(lane_at) - 0.5) * TAU * b / many;
		float wide = (0.0012 + 0.0034 * luck) * along * (1.0 - along * along) * 2.4;
		float streak = smoothstep(wide + pixel, max(wide - pixel, 0.0), abs(beside)) * min(wide / (pixel * 0.7), 1.0);
		vec3 broken = mix(one_side.rgb, other_side.rgb, step(0.0, beside)) * 1.4;
		vec3 colour = mix(mix(tone.rgb, vec3(1.0), 0.55) * 1.6, broken, smoothstep(0.5, 0.95, abs(beside) / wide));
		light += colour * streak * mix(0.5, 2.0, other * other) * (1.0 - smoothstep(0.12, 0.55, age));
	}

	// The middle, and the flash.
	float heart = SHIP * 0.12 * (1.0 - smoothstep(0.08, 0.50, age));
	light += vec3(1.0, 0.95, 0.99) * 3.5 * exp(-b * b / max(heart * heart, 0.00001)) * step(0.001, heart);
	light *= mix(0.45, 1.0, full);
	float struck = exp(-seconds / 0.030) * (1.0 - smoothstep(0.06, 0.11, seconds)) * exp(-pow(b / (SHIP * mix(0.15, 0.19, smoothstep(0.25, 0.75, fine * 0.5 + hair * 0.5))), 1.7)) * mix(1.0, 18.0, full);
	light += mix(tone.rgb, vec3(1.0, 0.96, 1.0), smoothstep(0.2, 4.0, struck)) * struck;

	ALBEDO = light * (1.0 - smoothstep(0.90, 1.0, b));
	ALPHA = 0.0;
}
