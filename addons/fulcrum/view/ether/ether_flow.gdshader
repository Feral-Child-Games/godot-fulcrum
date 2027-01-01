shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// The gas of a ship of light: a cloud in layers around the core, tendrils that trail behind it,
// fine threads, and small moving lights. Each is a strip that faces the camera and bends with the
// line the ship trails along. The gas has depth: each pixel is sampled in steps along the line of
// sight. It gives light and also darkens what is behind it, so that it can be seen on a white
// background.

#include "ether.gdshaderinc"

uniform float bright = 1.0;
uniform float dark = 0.6;
uniform int layers = 2;
uniform float layer_width = 14.0;            // diameter; the lengths here are in units
uniform float tendril_width = 3.0;
uniform float spread = 16.0;
uniform float converge = 0.5;
uniform float widest_at = 0.45;
uniform float sway = 1.0;
uniform float breath = 5.0;                  // seconds
uniform vec3 core_half = vec3(1.0, 1.0, 5.0);

const int CLOUD = 0;                         // the values of FcEtherMesh.Sort
const int TENDRIL = 1;
const int THREAD = 2;
const int MOTE = 3;
const float SNAPS = 1.3;                     // seconds, as FcEtherBody.LETS_GO
const float PIECES = 3.0;                    // number of pieces that a tendril breaks into

varying flat int sort;
varying flat vec4 shape;                     // start and end on the trailing line, twist, phase
varying flat vec3 kind;                      // number, share of the colors, strength at which it comes loose
varying float along;                         // position on the trailing line; for a tendril, 0 at its root and 1 at its tip
varying float off;                           // distance from the middle of the strip, in units
varying float radius;
varying float lean;                          // units along the strip for each unit closer to the camera
varying float roll;
varying float gone_by;                       // units along its own path
varying float on_line;
varying flat float freed;                    // seconds since it broke
varying vec3 toward_eye;
varying vec3 at;

float drift(float a, float b) {
	return textureLod(noise, vec2(a, b), 2.0).r * 2.0 - 1.0;
}

// Pointed at the front, widest at two fifths, with a long tail.
float lens(float u) {
	return pow(max(sin(PI * pow(clamp(u, 0.0, 1.0), 0.72)), 0.0), 1.7);
}

// Returns the distance to the surface of the core, in half widths of the core. Below 0 inside it.
// `q` is the position from its middle: to the side, up and toward the stern. The shape is that of
// FcEtherMesh.core().
float off_core(vec3 q) {
	float t = q.z / core_half.z * 0.5 + 0.5;
	float full = pow(max(sin(PI * pow(clamp(t, 0.0, 1.0), 0.78)), 0.0), 0.82);
	float past = max(abs(t - 0.5) - 0.5, 0.0) * 2.0 * core_half.z / core_half.x;
	float beside = length(q.xy / core_half.xy) - full;
	return past > 0.0 ? length(vec2(max(beside, 0.0), past)) : beside;
}

// The middle line of a tendril: it leaves the side of the core, spreads and trails back.
vec3 way(float u, vec4 own, vec4 run, float number) {
	float stir = sway * mix(1.0, 0.35, state.y) + adrift() * 2.0;
	// The number makes the arms of each ship different. In a turn, each arm swings out or lags by
	// itself.
	vec3 chance = fract(sin(vec3(number * 91.7, number * 47.3 + 1.3, number * 71.9 + 2.1)) * 437.58);
	float s = mix(run.x, run.y * mix(0.82, 1.0, chance.z), u);
	Line l = line_at(s);
	l.at += (l.at - node0.xyz - normalize(node1.xyz - node0.xyz) * s * tail) * (chance.y - 0.6) * 0.5 * u;
	float round_it = own.x + run.z * u + (chance.x - 0.5) * 0.9;
	float widest = min(widest_at + own.w, 0.95);
	float leaf = pow(max(sin(PI * pow(u, log(0.5) / log(widest))), 0.0), 1.15);
	float swallow = sin(min(u / widest, 1.0) * PI * 0.5);
	float from_core = core_half.x * 0.85 * exp(-u * 5.0);
	float r = from_core + spread * 0.5 * own.y * mix(swallow, leaf, converge) * mix(1.0, 0.58, state.y) * mix(0.75, 1.1, chance.y);
	r *= 1.0 + 0.05 * sin(fc_now * TAU / breath - u * 2.6 + number * 9.0) + adrift() * (0.5 + 1.1 * u);
	float wave = smoothstep(0.1, 1.0, u) * stir * spread * (sort == THREAD ? 0.13 : 0.26);
	vec3 out_from = l.side * cos(round_it) + l.up * sin(round_it) * 0.7;
	vec3 round_way = l.up * cos(round_it) - l.side * sin(round_it);
	return l.at + out_from * (r + drift(u * 0.15 - flow() * 0.12, number + 0.7) * wave)
			+ round_way * drift(u * 0.13 - flow() * 0.10, number + 0.2) * wave;
}

// Seconds since this arm or thread broke. They break within a sixth of a second.
float snapped(float number) {
	return snaps() ? max(last.y - fract(sin(number * 63.1) * 437.58) * 0.13, 0.0) * SNAPS : 0.0;
}

// Moves one of the pieces that a tendril breaks into. It flies away from the middle of the ship,
// fast at first, and turns into its direction. `centre` is the original middle of the piece and
// `back` its original direction.
vec3 flung(vec3 p, vec3 centre, vec3 back, float number, float piece) {
	vec3 chance = fract(sin(vec3(number * 27.1 + piece * 3.7, number * 83.9 + piece * 7.9, number * 59.3 + piece * 5.3)) * 437.58);
	float go = 1.0 - exp(-freed * 4.6);
	vec3 out_from = normalize((centre - line_at(0.22).at) / whole_length * 3.0 + (chance.zxy - 0.5) * vec3(1.9, 0.8, 1.9));
	float turn = atan(out_from.x, out_from.z) - atan(back.x, back.z);
	turn = (turn - round(turn / PI) * PI) * 0.8 * go;        // the end that is closer to the new direction leads
	vec3 from = p - centre;
	from = vec3(from.x * cos(turn) + from.z * sin(turn), from.y, from.z * cos(turn) - from.x * sin(turn));
	return centre + from * mix(1.0, 0.8, go) + out_from * whole_length * mix(0.5, 1.7, chance.y) * (go + freed * 0.25);
}

void vertex() {
	freed = 0.0;
	sort = int(round(COLOR.r * 4.0));
	kind = vec3(COLOR.g * 64.0, COLOR.b, COLOR.a);
	shape = CUSTOM1;
	float u = UV.x;
	float number = state.w * 0.137 + kind.x * 0.271;
	vec3 eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 middle;
	vec3 back;
	along = u;
	on_line = mix(shape.x, shape.y, u);
	roll = shape.w * TAU;
	gone_by = u * (shape.y - shape.x) * tail;
	if (sort == CLOUD) {
		Line l = line_at(on_line);
		middle = l.at;
		back = l.back;
		along = on_line;
		gone_by = on_line * tail;
		radius = layer_width * 0.5 * (1.0 + (snaps() ? min(last.y * 5.0, 1.0) * 0.9 : last.y * 0.6));
		roll = asin(clamp(l.side.y, -1.0, 1.0));
	} else if (sort == MOTE) {
		// They circle behind the core, each on a path of its own.
		float turn = fc_now * 0.35 + shape.w * TAU;
		on_line = shape.x + 0.10 * sin(turn * 0.7 + shape.w * 9.0);
		Line l = line_at(on_line);
		middle = l.at + (l.side * cos(turn) + l.up * sin(turn) * 0.8) * spread * 0.5 * CUSTOM0.y * (1.0 + last.y * 2.0);
		back = normalize(l.back - (l.up * cos(turn) - l.side * sin(turn)) * 0.45);
		middle += back * (u - 0.14) * tendril_width * 1.8;
		radius = tendril_width * 0.26;
	} else {
		middle = way(u, CUSTOM0, shape, number);
		vec3 ahead = way(u - 0.01, CUSTOM0, shape, number);
		vec3 behind = way(u + 0.01, CUSTOM0, shape, number);
		freed = snapped(number);
		if (freed > 0.0) {
			float piece = min(floor(u * PIECES + 0.001), PIECES - 1.0);
			float u0 = (piece + 0.45) / PIECES;
			vec3 centre = way(u0, CUSTOM0, shape, number);
			vec3 lay = line_at(mix(shape.x, shape.y, u0)).back;
			middle = flung(middle, centre, lay, number, piece);
			ahead = flung(ahead, centre, lay, number, piece);
			behind = flung(behind, centre, lay, number, piece);
		}
		back = normalize(behind - ahead);
		radius = sort == THREAD ? 0.0
				: tendril_width * 0.5 * CUSTOM0.z * pow(max(sin(PI * pow(u, 0.50)), 0.0), 1.1) * mix(1.0, 0.8, state.y)
				* (freed > 0.0 ? mix(1.0, 0.45 * sin(PI * clamp(fract(u * PIECES + 0.001) / 0.93, 0.0, 1.0)), 1.0 - exp(-freed * 14.0)) : 1.0)    // thin, and pointed at both ends
				* (life.x < 1.0 ? smoothstep(0.0, 0.45, life.x * 1.6 - 0.30 - u) : 1.0);      // pointed while it grows
	}
	vec3 look = normalize(eye - middle);
	vec3 aside = normalize(cross(back, look));
	vec3 straight = cross(aside, back);                      // at right angles to the strip, toward the camera
	lean = dot(look, back) / max(dot(look, straight), 0.35);
	float pixel = length(eye - middle) * 2.0 / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	float wide = sort == CLOUD ? radius * 1.35 : sort == THREAD ? pixel * 0.7 : max(radius, pixel) * 1.3;
	off = UV.y * wide;
	at = middle + aside * off;
	toward_eye = eye - at;
	vec4 blow = blows(at);
	at += blow.xyz;
	VERTEX = (MODELVIEW_MATRIX * vec4(at + look * (sort == CLOUD ? core_half.x * 1.4 : 0.0), 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

vec2 turned(vec2 p, float by) {
	float c = cos(by);
	float s = sin(by);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

// Returns how much of a tendril is left at a point. It grows from its root and frays as the ship
// gets weaker. When the ship is lost slowly, it comes loose at the root first and fades.
float kept(float u, float number) {
	if (freed > 0.0) {                       // the pieces it broke into; each burns away from its ends
		float f = fract(u * PIECES);
		float out_by = (0.60 + 0.70 * fract(sin((number * 7.3 + floor(u * PIECES)) * 91.7) * 437.58)) / SNAPS;
		float burnt = clamp(last.y / out_by, 0.0, 1.0);
		burnt *= burnt * 0.45;
		return smoothstep(0.05, 0.18, f - burnt) * smoothstep(0.0, 0.14, 0.93 - burnt - f);
	}
	float torn = texture(noise, vec2(u * 0.40 - flow() * 0.05, number * 1.7)).r;
	float grown = smoothstep(0.0, 0.10, life.x * 1.6 - 0.30 - u);
	float weak = 1.0 - life.y;
	float frays = smoothstep(weak * 0.62 - 0.12, weak * 0.62 + 0.16, torn + 0.08 - u * weak * 0.15);
	float holds = smoothstep(kind.z - 0.12, kind.z + 0.06, max(life.y, adrift() * 2.0));
	float comes_off = smoothstep(adrift() * 1.45 - 0.45, adrift() * 1.45, u + (torn - 0.5) * 0.7 + 0.12);
	return grown * mix(frays, 1.0, min(last.y * 3.0, 1.0)) * holds * comes_off;
}

void fragment() {
	vec3 light = vec3(0.0);
	float left = 1.0;                        // share of the light from behind that passes
	float number = state.w * 0.171 + kind.x * 0.319;
	float jolt = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
	float fired = last.x;
	float push = state.x;
	float weak = (1.0 - life.y) * (1.0 - min(last.y * 4.0, 1.0));
	// In front of the core, only a thin veil of light is left.
	vec3 q = at - node0.xyz;
	q = (q - toward_eye * (q.y / max(toward_eye.y, 0.001))) * vec3(1.0, 1.0, -1.0);
	float clear_of_core = mix(0.12, 1.0, max(smoothstep(0.0, 0.7, off_core(q)), step(0.0001, freed)));
	if (sort == CLOUD) {
		const int STEPS = 30;
		float half_deep = radius * 0.95;
		float each = 2.0 * half_deep / float(STEPS);
		float grain = layer_width * 0.95;
		float dense = each / (layer_width * 0.5);
		float nearest = 100.0;               // shortest distance from the line of sight to the core
		float streams = 0.0;
		for (int i = 0; i < STEPS; i++) {
			float h = half_deep - (float(i) + 0.5 + jolt * 0.3) * each;       // from the camera inward
			float s = along + h * lean / tail;
			float u = (s - shape.x) / (shape.y - shape.x);
			float r = radius * lens(u) * mix(1.0, 0.80, state.y) * (1.0 + 0.05 * sin(fc_now * TAU / breath - s * 3.0)) * smoothstep(0.0, 0.8, life.x + 0.15);
			float from_core = snaps() ? 4.0 : off_core(vec3(off, h, s * tail));      // if it breaks, the core is gone at once
			if (from_core < -0.03) {
				nearest = 100.0;
				light *= 0.22;
				left = mix(1.0, left, 0.22);
				break;
			}
			vec2 p = turned(vec2(off, h * 1.25), roll + s * 1.1);
			float rho = length(p) / max(r, 0.01);
			if (rho > 1.35) {
				continue;
			}
			vec3 place = vec3(p, s * tail) / grain;
			vec3 flows = vec3(0.0, 0.0, flow() * 0.9);
			float broad = texture(solid, place * vec3(0.55, 0.55, 0.30) - flows * 0.30 + number).r;
			float strand = texture(rough, place * vec3(0.62, 0.62, 0.17) - flows * 0.34 + number * 1.7 + (broad - 0.5) * 0.10).r;
			rho += (broad - 0.5) * 0.75 * smoothstep(0.0, 0.5, u);
			strand = smoothstep(0.50, 0.92, strand);
			strand *= strand;
			float thinned = smoothstep(0.0, 0.25, broad + 0.62 - max(weak * 0.62, max(last.y * (snaps() ? 6.0 : 1.6), 1.0 - life.x)));
			if (from_core < nearest) {
				nearest = from_core;
				streams = strand;
			}
			float aft = smoothstep(0.02, 0.24, u) * smoothstep(1.0, 0.45, u) * thinned;
			// There is a dark gap around the core, with only a thin veil in it.
			float clear = mix(0.03, 1.0, smoothstep(0.35, 1.8, from_core));
			vec3 tone = vec3(0.0);
			float glow = 0.0;
			for (int n = 0; n < layers; n++) {
				float share = float(n + 1) / float(layers);
				float stands = layers > 1 ? mix(0.48, 0.94, float(n) / float(layers - 1)) : 0.80;
				float thick = mix(0.080, 0.105, share);
				float d = (rho - stands) / thick;
				float here = exp(-d * d) + 0.18 * exp(-abs(d) * 0.5) * step(d, 0.0);
				here *= 0.06 + 2.0 * strand;
				glow += here;
				tone += here * mix(mix(near_colour, colour, 0.25 + 0.75 * share), far_colour, clamp(smoothstep(0.35, 1.0, u) + 0.25 * share - 0.1, 0.0, 1.0));
			}
			tone = mix(tone, near_colour * glow, 0.55 * fired);
			// The gas closest to the core is lit by it, outside the dark gap.
			float close = exp(-pow((from_core - 1.3) / 1.0, 2.0)) * smoothstep(1.1, 0.4, rho);
			tone = (tone + near_colour * close * (0.02 + 0.45 * strand)) * aft * clear;
			light += tone * dense * left * 2.1;
			left *= exp(-(smoothstep(1.05, 0.55, rho) * 3.6 * smoothstep(0.10, 0.35, u) + glow * 0.8) * aft * dense * dark);
		}
		// A thin line of light around the core, like the corona of an eclipse. It is uneven and
		// moves.
		float beyond = max(nearest, 0.0);
		float burns = texture(noise, vec2(along * 0.55 - flow() * 0.5, sign(off) * 0.21 + number)).r;
		burns = smoothstep(0.30, 0.72, burns);
		float corona = exp(-beyond * 11.0) * (0.10 + 1.25 * burns) + exp(-beyond * 4.2) * (0.02 + 1.0 * streams * (0.3 + burns));
		light += mix(near_colour, colour, smoothstep(0.05, 0.9, beyond)) * corona * (0.85 + 0.6 * push + 1.8 * fired) * smoothstep(0.3, 0.8, life.x) * (1.0 - smoothstep(0.05, 0.45, last.y));
		left *= exp(-exp(-beyond * 2.0) * 1.3 * dark);
		float here = uncloaked(on_line) * (snaps() ? 1.0 - smoothstep(0.04, 0.20, last.y) : 1.0);
		light *= (1.0 + 0.45 * push) * here;
		left = mix(1.0, left, here);
	} else if (sort == TENDRIL) {
		const int STEPS = 9;
		float pixel = max(fwidth(off), 0.0001);
		float seen = clamp(radius / (pixel * 0.9), 0.0, 1.0);
		float r = max(radius, pixel * 0.9);
		float u = along;
		float grain = max(tendril_width * 1.9, 0.01);
		float glow = 0.0;
		float solid_part = 0.0;
		for (int i = 0; i < STEPS; i++) {
			float h = (1.0 - 2.0 * (float(i) + 0.5) / float(STEPS)) * r;
			vec2 p = turned(vec2(off, h), roll + gone_by / tail * shape.z * 5.0 + fc_now * 0.10);
			float rho = length(p) / r;
			if (rho > 1.3) {
				continue;
			}
			vec3 place = vec3(p * mix(1.0, 1.5, u), gone_by) / grain;
			float strand = texture(rough, place * vec3(0.60, 0.60, 0.07) - vec3(0.0, 0.0, flow() * 0.75) + number).r;
			strand = smoothstep(0.48, 0.92, strand);
			strand *= strand;
			float body = max(1.0 - rho * rho, 0.0);
			body *= body;
			float skin = exp(-pow((rho - 0.64) / 0.18, 2.0));
			glow += (skin * 0.75 + body * 0.35) * (0.10 + 2.6 * strand);
			solid_part += exp(-rho * rho * 2.0);         // reaches farther than the light, for a dark edge
		}
		float ends = smoothstep(0.0, 0.16, u) * smoothstep(1.0, 0.70, u) * kept(u, number) * uncloaked(on_line);
		float broad = texture(noise, vec2(u * 0.25 - flow() * 0.30, number)).r;
		glow *= ends * seen * mix(0.7, 1.4, smoothstep(0.3, 0.7, broad)) / float(STEPS);
		// Light runs down every tendril, more of it at higher thrust. When the ship fires, light
		// runs up to the core instead.
		float run = fract(u * 1.3 - flow() * 1.3 + kind.x * 0.37);
		float draws = fract(u * 1.1 + fc_now * 2.6 + kind.x * 0.37);
		glow *= 1.0 + push * (0.35 + 2.6 * pow(run, 5.0) * smoothstep(1.0, 0.93, run)) + fired * 3.0 * pow(draws, 5.0) * smoothstep(1.0, 0.93, draws);
		vec3 tone = mix(mix(near_colour, colour, smoothstep(0.0, 0.24, u)), far_colour, smoothstep(0.35, 0.95, u + (kind.y - 0.5) * 0.4));
		light = mix(tone, near_colour, fired * 0.4) * glow * 2.2 * clear_of_core;
		// The tip glows while it grows.
		light *= 1.0 + 2.5 * exp(-pow((life.x * 1.6 - 0.36 - u) / 0.10, 2.0)) * step(life.x, 0.99);
		left = exp(-solid_part / float(STEPS) * dark * 4.0 * ends * clear_of_core * mix(0.45, 1.0, seen));
	} else if (sort == THREAD) {
		float broad = texture(noise, vec2(along * 0.22 - flow() * 0.35, number)).r;
		float ends = smoothstep(0.05, 0.25, along) * smoothstep(1.0, 0.75, along) * kept(along, number) * uncloaked(on_line) * clear_of_core;
		light = mix(mix(near_colour, colour, smoothstep(0.10, 0.45, along)), far_colour, smoothstep(0.5, 1.0, along)) * 0.62 * ends * smoothstep(0.34, 0.62, broad) * (1.0 + push);
		left = 1.0 - 0.25 * ends * dark;
	} else {
		// A mote: a point of light with a tail.
		float there = step(kind.x + 0.5, last.z) * uncloaked(on_line) * life.x * (1.0 - last.y);
		vec2 p = vec2((along - 0.14) * 6.9, off / max(radius, 0.001));
		float point = exp(-dot(p, p) * 7.0);
		float train = exp(-p.y * p.y * 5.0 * (1.0 + 5.0 * along)) * smoothstep(0.08, 0.16, along) * smoothstep(1.0, 0.14, along);
		light = (mix(near_colour, vec3(1.0), 0.35) * point * 1.7 + mix(near_colour, colour, along * 1.6) * train * 0.40) * there * (0.85 + 0.15 * sin(fc_now * 3.0 + kind.x * 2.0));
		left = 1.0 - (point * 0.8 + train * 0.3) * there * dark;
	}
	vec4 blow = blows(at);
	light *= 1.0 + min(blow.w, 1.5) * 1.6;
	light += near_colour * min(blow.w, 1.5) * (1.0 - left) * 0.9;
	light = mix(light, near_colour * max(light.r, max(light.g, light.b)), 0.7 * exp(-freed * 5.0) * step(0.0001, freed)) * (1.0 + step(0.0001, freed) * 5.0 * exp(-freed * 4.0));
	light *= mix(0.45, 1.0, max(life.y, min(last.y * 4.0, 1.0))) * steady() * (1.0 - smoothstep(0.45, 1.0, last.y));
	light += light * weak * (texture(noise, vec2(fc_now * 0.9, number * 3.1)).g - 0.5) * 1.6;
	left = mix(left, 1.0, smoothstep(0.45, 1.0, last.y));
	float peak = max(light.r, max(light.g, light.b));
	light = mix(light, vec3(peak), smoothstep(2.0, 8.0, peak) * 0.5);
	float side = this_side((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	ALBEDO = max(light, vec3(0.0)) * bright * side * tint;
	ALPHA = clamp(1.0 - left, 0.0, 0.97) * side;
}
