shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Beams that distort the picture behind them. A graviton beam pulls it together along a line. A
// weave twists it like cloth.

#include "common.gdshaderinc"

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
global uniform float fc_now;

const int WEAVE = 9;                         // the value of FcStrokes.Shape

varying flat int shape;
varying flat vec4 tone;
varying flat vec3 extra;                     // how open it is, seconds since it began, number; for a weave, the number of its pattern (0 to 2) is added
varying flat float ends_on;                  // 1 if it hits something, 0 if it ends at its range
varying flat vec2 half_size;
varying flat vec2 aside;                     // from its middle line to its edge, on the screen
varying flat vec2 forward;                   // the same distance along the beam, on the screen
varying vec2 at;

void vertex() {
	vec3 ahead = MODEL_MATRIX[0].xyz;
	vec3 middle = MODEL_MATRIX[3].xyz;
	shape = int(MODEL_MATRIX[1].y + 0.5);
	extra = MODEL_MATRIX[2].xyz;
	ends_on = step(1.5, extra.x);                // see FcBeamLayer.ENDS_ON
	extra.x -= 2.0 * ends_on;
	at = VERTEX.xy;
	tone = COLOR;
	vec3 side = normalize(cross(ahead, normalize(CAMERA_POSITION_WORLD - middle))) * MODEL_MATRIX[1].x;
	half_size = vec2(length(ahead), length(side));
	mat4 to_screen = PROJECTION_MATRIX * VIEW_MATRIX;
	vec4 here = to_screen * vec4(middle, 1.0);
	vec4 there = to_screen * vec4(middle + side, 1.0);
	vec4 onward = to_screen * vec4(middle + ahead * (half_size.y / max(half_size.x, 0.001)), 1.0);
	aside = (there.xy / there.w - here.xy / here.w) * vec2(0.5, -0.5);
	forward = (onward.xy / onward.w - here.xy / here.w) * vec2(0.5, -0.5);
	VERTEX = (VIEW_MATRIX * vec4(middle + ahead * at.x + side * at.y, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

vec3 seen_from(vec2 where, float blur) {
	return textureLod(screen, clamp(where, vec2(0.001), vec2(0.999)), blur).rgb;
}

// Returns the tilt of the cloth at an angle around the beam, from -1 to 1. Whole numbers are
// creases.
float leaning(float turn) {
	float lean = 1.0 - 2.0 * fract(turn);                    // jumps at the crease
	return lean * (1.0 - pow(abs(lean), 6.0));
}

// Returns the light in the closest crease: the thread (x) and the glow around it (y), both from 0
// to about 3. The creases differ in width and speed. Pulses with a sharp front and a long tail run
// along each. `pace` is the speed of the pulses and of the gaps.
vec2 crease(float turn, float folds, float along, float unit, vec2 pace, float seed) {
	float line = floor(turn + 0.5);
	float own = hash12(vec2(mod(line, folds) * 3.7 + 0.5, floor(seed * 53.0) + 0.5));
	float other = hash12(vec2(mod(line, folds) * 5.3 + 9.5, floor(seed * 71.0) + 0.5));
	float thick = mix(0.16, 1.05, own * own * own);
	float quick = mix(2.1, 0.75, own) * pace.x;
	float surge = fract(along / mix(95.0, 210.0, other) - fc_now * quick + own * 7.0);
	surge = surge * surge * surge * smoothstep(1.0, 0.93, surge);
	float broken = texture(noise, vec2(along / 640.0 - fc_now * quick * 0.30, own * 0.83 + other * 0.41 + fc_now * 0.05)).r;
	float held = smoothstep(pace.y - 0.13, pace.y + 0.10, broken);
	float strength = (0.20 + 2.6 * surge) * held;
	float per_pixel = max(length(vec2(dFdx(turn), dFdy(turn))), 0.00001);
	float off = abs(turn - line) / per_pixel;                // distance in pixels
	float wide = max(thick * (0.7 + 0.9 * surge) / unit, 0.75);
	float thread = exp(-off * off / (wide * wide));
	float far_glow = max(wide * 3.4, 1.6 / unit);
	return vec2(thread, exp(-off * off / (far_glow * far_glow)) * 0.30) * strength * min(wide * 1.2, 1.0);
}

// Folds of different width, the same after a full turn.
float uneven(float turn) {
	return turn + 0.30 * sin(turn + 1.0) + 0.16 * sin(turn * 2.0 + 2.3);
}

void fragment() {
	float t = clamp(at.x * 0.5 + 0.5, 0.0, 1.0);
	float along = t * half_size.x * 2.0;
	vec3 light;
	float cover;
	if (shape == WEAVE) {
		// A weave: space is twisted into folds that wind around the beam, tighter toward the
		// target. Only the creases give light.
		float kind = floor(extra.z);
		bool is_first = kind < 0.5;
		bool is_second = kind > 0.5 && kind < 1.5;
		float seed = fract(extra.z);
		float w = half_size.y;
		float whole = half_size.x * 2.0;
		float far = whole - along;
		float unit = max(length(vec2(dFdx(along), dFdy(along))), 0.0001);        // units for each pixel
		// It is wide where it starts, gets narrower, and opens again at the target; the second
		// pattern most of all.
		float opens = 1.0 - exp(-along / (w * 1.1));
		float tight = mix(1.0, 0.30, smoothstep(0.05, 0.92, t));
		float lets_go = 1.0 + (is_second ? 2.2 * exp(-far / (w * 1.2)) : 1.5 * exp(-far / (w * 0.6)));
		float breath = 1.0 + 0.10 * sin(fc_now * (is_first ? 7.0 : is_second ? 3.0 : 4.6) - along / (w * 2.0) + seed * 6.3);
		float torn = kind > 1.5 ? 1.0 + 0.45 * (texture(noise, vec2(along / 260.0 - fc_now * 0.5, seed)).r - 0.5) : 1.0;
		float radius = min(opens * tight * lets_go * torn * breath * extra.x, 1.0) * 0.96;
		float y = at.y / max(radius, 0.001);
		float climbed = smoothstep(along - w * 1.5, along, extra.y * 1400.0);       // it advances from the weapon to the target
		if (abs(y) >= 0.999 || climbed <= 0.0) {
			discard;
		}
		float round_it = asin(y);
		float depth = cos(round_it);
		// The patterns at the start: whorls with five petals, three deep folds, or four that fray.
		float folds = is_first ? 5.0 : is_second ? 3.0 : 4.0;
		float pitch = w * (is_first ? 2.0 : is_second ? 1.6 : 1.9);
		float twist = along / pitch * (0.50 + 1.0 * t * t);
		float spin = fc_now * (is_first ? 4.2 : is_second ? 2.6 : 3.2);
		float curl = is_first ? 0.50 * sin(along / (w * 1.25) - fc_now * 6.0) : is_second ? 0.30 * sin(along / (w * 3.0) - fc_now * 2.2)
				: 1.5 * (texture(noise, vec2(along / 340.0 - fc_now * 0.45, seed)).r - 0.5);
		float front = uneven(round_it - twist + spin + curl) * folds / TAU;
		float back = uneven(PI - round_it - twist + spin + curl) * folds / TAU;
		float lean_front = leaning(front);
		float lean_back = leaning(back);
		float strength = depth * sqrt(depth) * climbed;
		vec2 bent = aside * radius * (lean_front * 0.70 + lean_back * 0.30 + y * 0.55) * strength
				+ forward * (lean_front * 0.95 - lean_back * 0.45) * strength;
		float between = smoothstep(w * 1.2, w * 4.0, along) * smoothstep(w * 1.2, w * 4.0, far);
		vec3 straight = seen_from(SCREEN_UV, 0.0);
		vec3 gas = seen_from(SCREEN_UV + bent, 3.5);
		gas *= smoothstep(0.15, 0.05, dot(gas, vec3(0.34))) * between;
		// A hull that it passes over does not change.
		float hull = smoothstep(0.05, 0.14, dot(seen_from(SCREEN_UV, 2.0), vec3(0.34)));
		// Fine arcs along the folds, closer together toward the target, like starlight that is
		// drawn in. They are computed, because the stars in the picture are too small to be
		// stretched.
		float arcs = 0.0;
		for (float side = 0.0; side < 2.0; side += 1.0) {
			vec2 place = vec2(mod(side < 0.5 ? front : back, folds) * 8.0, along / 41.0 - fc_now * (is_first ? 2.4 : is_second ? 1.3 : 1.8) - side * 0.5);
			float lane = floor(place.x);
			place.y += hash12(vec2(lane, side + 3.0)) * 9.0;
			float dice = hash12(vec2(lane + side * 57.0, floor(place.y)));
			float arc = smoothstep(0.0, 0.25, fract(place.y)) * smoothstep(1.0, 0.45, fract(place.y));
			float aside_of = 0.2 + 0.6 * hash12(vec2(lane * 1.7, floor(place.y) + side * 31.0));
			float fine = exp(-pow((fract(place.x) - aside_of) / max(length(vec2(dFdx(front), dFdy(front))) * 8.0 * 0.7, 0.05), 2.0));
			arcs += arc * fine * smoothstep(0.80 - 0.30 * t, 1.0, dice) * (side < 0.5 ? 1.0 : 0.4) * smoothstep(0.0, w * 1.5, along) * smoothstep(w * 0.3, w * 1.8, far);
		}
		vec3 starlight = mix(vec3(0.85, 0.92, 1.0), tone.rgb, 0.45) * arcs * (0.30 + 0.70 * strength);
		vec3 seen = gas * (1.0 + (lean_front * 1.0 + lean_back * 0.35) * strength) * (1.0 - 0.55 * exp(-y * y * 9.0) * climbed);
		seen = mix(seen, straight, hull);
		starlight *= 1.0 - hull;
		// It widens as it builds up, and flares when a pulse reaches the target.
		vec2 pace = is_first ? vec2(1.45, 0.44) : is_second ? vec2(0.62, 0.40) : vec2(1.0, 0.50);
		vec2 lit_front = crease(front, folds, along, unit, pace, seed);
		vec2 lit_back = crease(back, folds, along, unit, pace, seed);
		float swells = (0.70 + 1.1 * smoothstep(0.25, 0.95, t)) * (1.0 + 0.35 * sin(fc_now * pace.x * 5.0 - along / (w * 4.0)));
		float bites = 1.0 + 1.8 * exp(-far / (w * 1.4)) * pow(0.5 + 0.5 * sin(fc_now * pace.x * 13.0 + seed * 9.0), 3.0);
		float thread = (lit_front.x + lit_back.x * 0.35) * swells * bites;
		float halo = (lit_front.y + lit_back.y * 0.40) * swells * bites;
		float crossing = min(lit_front.x * lit_back.x, 1.5) * swells;
		vec3 fire = mix(tone.rgb, vec3(1.0), 0.88 * smoothstep(0.7, 2.6, thread)) * thread * 3.4 + tone.rgb * halo * 1.9 + vec3(1.0) * crossing * 2.0;
		cover = smoothstep(0.0, 0.30, depth) * climbed * smoothstep(0.0, w * 0.4, along) * smoothstep(0.0, w * 0.5, far) * extra.x;
		light = (max(seen - straight, vec3(0.0)) + starlight + fire * smoothstep(0.12, 0.70, depth)) * cover;
		cover *= clamp(1.0 - dot(seen, vec3(1.0)) / max(dot(straight, vec3(1.0)), 0.0001), 0.0, 1.0);
	} else {
		// It starts as a point at the muzzle and opens within a few widths. It narrows to a point
		// at the target, or fades toward the end of its range.
		float whole = half_size.x * 2.0;
		float far = whole - along;
		float w = min(half_size.y, whole * 0.2);
		float opens = (1.0 - exp(-along / (w * 1.6))) * (1.0 - exp(-far / (w * mix(3.4, 1.1, ends_on))));
		float r = min(abs(at.y) / max(opens, 0.02), 1.0);
		float ends = smoothstep(0.0, w * 0.35, along) * smoothstep(0.0, mix(whole * 0.35, w * 0.10, ends_on), far) * extra.x;
		float wave = 0.72 + 0.28 * sin(along * 0.16 - fc_now * 24.0 + extra.z * 6.3) + 0.14 * sin(along * 0.071 + fc_now * 9.0);
		float edge = 1.0 - r * r;
		float pull = edge * edge * wave * ends;
		// The closer to the line, the farther out the picture is read, so that it is drawn
		// together.
		// Red is bent slightly less than blue, as in a thick lens.
		vec2 from = SCREEN_UV + aside * at.y * pull * 1.9 + aside * sin(along * 0.23 - fc_now * 17.0) * 0.16 * edge * ends;
		vec2 split = aside * at.y * pull * 0.28;
		vec3 straight = seen_from(SCREEN_UV, 0.0);
		vec3 seen = vec3(seen_from(from - split, 0.0).r, seen_from(from, 0.0).g, seen_from(from + split, 0.0).b);
		// The light that is taken from the middle appears beside it.
		float line = exp(-r * r * 60.0 / max(wave, 0.3));
		float beside = (r - 0.34 - 0.05 * wave) / 0.085;
		float gathers = exp(-beside * beside) * wave * ends;
		seen *= 1.0 - 0.88 * line * ends + 0.9 * gathers;
		cover = smoothstep(1.0, 0.72, r) * ends;
		light = (max(seen - straight, vec3(0.0)) + tone.rgb * gathers * 0.10) * cover;
		// It is brighter where both sides meet at the target.
		float knot = length(vec2(far - w * 0.12, at.y * half_size.y)) / w;
		light += mix(tone.rgb, vec3(1.0), 0.35 * exp(-knot * knot * 60.0)) * (exp(-knot * knot * 26.0) * 0.9 + exp(-knot * knot * 5.0) * 0.12) * (0.7 + 0.6 * wave) * ends_on * extra.x;
		cover *= max(clamp(1.0 - dot(seen, vec3(1.0)) / max(dot(straight, vec3(1.0)), 0.0001), 0.0, 1.0), 0.85 * line);
	}
	// Only the difference is added, so that objects missing from the screen texture stay visible.
	ALBEDO = light;
	ALPHA = cover;
}
