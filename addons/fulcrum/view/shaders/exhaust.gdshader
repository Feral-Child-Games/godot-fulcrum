shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// The exhaust of an engine, by its nature. Each quad rotates around its long axis to face the
// camera. It hides a little of what is behind it, so that it can be seen in front of a white cloud.

#include "common.gdshaderinc"

const int FLAME = 0;                         // the values of FcExhaustRecord.Nature
const int TORCH = 1;
const int ION = 2;
const int WASH = 3;

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
global uniform float fc_now;

instance uniform vec4 state = vec4(0.0);     // visibility, burner, cycles so far, number of the ship
instance uniform float ship = 40.0;          // length of the ship

varying flat int nature;
varying flat float bright;
varying flat vec3 extra;                     // number, burner, cycles so far
varying flat vec4 tone;                      // color, flicker
varying flat vec4 core;                      // core color, factor on the width
varying flat vec2 half_size;
varying vec2 at;

void vertex() {
	// The transform of an engine: its origin is the nozzle, and its axes have the length of the
	// radius of the nozzle, the brightness and the factor on the length. FcJets sets it.
	vec3 mouth = MODEL_MATRIX[3].xyz;
	vec3 ahead = normalize(MODEL_MATRIX[2].xyz);
	float radius = length(MODEL_MATRIX[0].xyz);
	float shown = state.x;
	float burner = state.y;
	nature = int(COLOR.a);
	tone = vec4(COLOR.rgb, fract(COLOR.a));
	core = INSTANCE_CUSTOM;
	extra = vec3(fract(state.w + float(INSTANCE_ID) * 0.37), burner, state.z);
	bright = (1.6 + 0.8 * burner) * shown * length(MODEL_MATRIX[1].xyz);
	float far = 0.0;
	float wide = 0.0;
	if (nature == FLAME) {
		far = ship * (0.10 + 0.30 * shown) * (1.0 + 0.6 * burner) + 5.0;
		wide = max(radius * 1.45, 0.9);
	} else if (nature == TORCH) {
		far = ship * (0.14 + 0.66 * shown) * (1.0 + 0.5 * burner) + 8.0;
		wide = max(radius * 2.0, 1.4);
	} else if (nature == ION) {
		far = ship * (0.16 + 0.42 * shown) * (1.0 + 0.45 * burner) + 7.0;
		wide = max(radius * 1.6, 1.3);
	} else if (nature == WASH) {
		far = ship * (0.22 + 0.26 * shown) * (1.0 + 0.3 * burner) + 9.0;
		wide = max(radius * 2.2, 2.0) + ship * 0.045;
	}
	far *= length(MODEL_MATRIX[2].xyz) * 0.5;
	wide *= core.a;
	at = VERTEX.xy;
	half_size = vec2(far, wide);
	// A small part of it is inside the nozzle; of a wash, enough for its round front.
	vec3 middle = mouth - ahead * (nature == WASH ? far - wide * 0.55 : far * 0.94);
	vec3 side = normalize(cross(ahead, normalize(CAMERA_POSITION_WORLD - middle))) * wide;
	VERTEX = (VIEW_MATRIX * vec4(middle + ahead * far * at.x + side * at.y, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec3 c = vec3(0.0);
	float a = 0.0;
	float t = clamp(at.x * 0.5 + 0.5, 0.0, 1.0);     // 0 at the far end, 1 at the nozzle
	float back = 1.0 - t;
	float along = back * half_size.x * 2.0;          // distance from the nozzle in units
	float across = at.y * half_size.y;
	float pixel = max(fwidth(across), 0.0001);
	float burner = extra.y;
	float flicker = tone.a;
	float beat = 1.0 + 0.14 * sin(extra.z * TAU);
	if (nature == FLAME) {
		// FLAME: a short white core, then thin gas that waves and frays. The burner makes the core
		// longer and adds shock diamonds.
		float sway = (texture(noise, vec2(back * 0.35 - fc_now * 0.7, extra.x)).r - 0.5) * 1.8 * flicker * back;
		float wide = mix(0.34, 0.60, smoothstep(0.0, 0.45, back)) * (1.0 - 0.45 * back);
		float d = (at.y - sway) / wide;
		float thick = max(1.0 - d * d, 0.0);
		float puffs = texture(noise, vec2(back * 0.30 - fc_now * 1.3 + extra.x, at.y * 0.16 + extra.x * 3.0)).r;
		float strands = texture(noise, vec2(back * 0.10 - fc_now * 0.6, at.y * 0.55 + extra.x * 5.0)).g;
		float torn = smoothstep(back * 0.55 - 0.10, back * 0.55 + 0.42, puffs * 0.45 + strands * 0.55);
		float mouth = smoothstep(1.0, 0.97, t);
		float gas = thick * torn * t * sqrt(t) * mouth;
		float throat = pow(max(1.0 - abs(at.y) / 0.32, 0.0), 1.4) * exp(-back * mix(11.0, 6.5, burner)) * mouth * smoothstep(0.15, 0.55, t);
		float diamond = max(1.0 - abs(fract(back * 5.5 + 0.2) - 0.5) * 3.0 - abs(at.y) / 0.20, 0.0) * exp(-back * 3.2) * smoothstep(0.30, 0.60, t) * burner;
		c = tone.rgb * tone.rgb * gas * bright * 0.95 + core.rgb * (throat * 2.2 + diamond * 1.5) * bright;
		a = clamp((gas * 0.55 + throat) * bright * 0.5, 0.0, 0.8);
	} else if (nature == TORCH) {
		// TORCH: gas under pressure, with a sharp edge. It widens and narrows again and again, with
		// a bright spot at each narrow point, and frays only at the end. All of it shakes.
		float roar = texture(noise, vec2(fc_now * 3.1, extra.x)).g - 0.5;
		float s = back / (0.90 + 0.25 * roar * flicker);
		float cells = 5.0 - burner;
		float swell = 0.5 - 0.5 * cos(s * cells * TAU);
		float wide = (0.40 + 0.16 * swell * exp(-s * 1.6)) * pow(max(1.0 - s, 0.0), 0.62) * smoothstep(-0.05, 0.06, s);
		float lick = (texture(noise, vec2(back * 0.55 - fc_now * 3.4 + extra.x, at.y * 0.22 + extra.x * 3.0)).r - 0.5) * (0.12 + 0.75 * s) * wide;
		float d = abs(at.y + lick) / max(wide, 0.001);
		float edge = smoothstep(1.0 + pixel / half_size.y / max(wide, 0.01), 0.80, d);
		float streaks = texture(noise, vec2(back * 0.16 - fc_now * 2.2, at.y * 0.9 + extra.x * 7.0)).g;
		float frays = smoothstep(s * 0.9 - 0.35, s * 0.9 + 0.10, streaks + 0.12);
		float heat = (1.0 - d * d * 0.8) * mix(1.25, 0.25, sqrt(clamp(s, 0.0, 1.0)));
		float waist = fract(s * cells + 0.02) - 0.5;
		float knot = exp(-waist * waist * 60.0) * smoothstep(0.62, 0.0, d) * exp(-s * 2.2) * step(0.06, s);
		float fire = edge * frays * smoothstep(1.0, 0.985, t);
		vec3 hot = mix(tone.rgb * tone.rgb, tone.rgb, smoothstep(0.05, 0.45, heat));
		hot = mix(hot, core.rgb, smoothstep(0.42, 0.90, heat));
		c = (hot * (0.35 + heat) * 0.85 + core.rgb * knot * (2.4 + burner)) * fire * bright;
		c += tone.rgb * exp(-abs(at.y) * 3.6) * (1.0 - at.y * at.y) * exp(-s * 3.0) * 0.16 * bright * smoothstep(1.0, 0.97, t);
		a = clamp(fire * (0.35 + 0.6 * heat) * min(bright, 1.2), 0.0, 0.92);
	} else if (nature == ION) {
		// ION: charged gas in a straight line: a white nozzle and one pale needle, or several side
		// by side for a wide nozzle. They do not move. The burner adds a brighter needle inside
		// each.
		float many = max(floor(core.a + 0.5), 1.0);
		float lane = (at.y * 0.5 + 0.5) * many;
		float which = clamp(floor(lane), 0.0, many - 1.0);
		float y = (lane - which - 0.5) * 2.0;                        // -1 to 1 across a needle
		float w = half_size.y / many;                                // units
		float dice = hash12(vec2(which, floor(extra.x * 91.0)));
		float reach = 1.0 - 0.16 * dice * step(1.5, many);
		float s = back / reach;
		float shake = 1.0 - flicker * texture(noise, vec2(fc_now * 2.7, extra.x + dice)).g;
		float hair = max(w * 0.17 * (1.0 - s * 0.65), pixel * 0.65);
		float d = abs(y) * w;
		float line = smoothstep(hair + pixel * 0.6, hair * 0.25, d) * smoothstep(1.0, 0.72, s) * step(s, 1.0);
		float sheath = exp(-y * y * 9.0) * (1.0 - y * y) * pow(max(1.0 - s, 0.0), 1.3);
		float inner = smoothstep(hair * 0.55 + pixel, 0.0, d) * smoothstep(0.85, 0.35, s) * burner;
		vec2 off = vec2(along, across) / (half_size.y * mix(1.0, 1.5, burner));
		float bell = exp(-dot(off, off) * 5.5) * (1.0 - at.y * at.y);
		float mouth = smoothstep(1.0, 0.985, t);
		c = (mix(tone.rgb, core.rgb, 0.45 * (1.0 - s)) * line * mix(1.5, 0.75, s) + core.rgb * inner * 1.6 + tone.rgb * sheath * 0.42) * bright * shake * mouth;
		c += core.rgb * bell * bright * 1.15 * smoothstep(1.0, 0.95, t);
		a = clamp((line * 0.75 + bell * 0.8 + sheath * 0.18) * min(bright, 1.0), 0.0, 0.9) * mouth;
	} else if (nature == WASH) {
		// WASH: not gas, but waves of light in space that run out from the stern, around a soft
		// glow that is brightest where they begin.
		float w = half_size.y;
		float whole = half_size.x * 2.0;
		vec2 p = vec2(along - w * 0.72, across);               // from the middle of the glow, slightly behind the nozzle
		float warp = texture(noise, vec2(p.x / 520.0 - fc_now * 0.05, p.y / 330.0 + extra.x)).r - 0.5;
		float gather = texture(noise, vec2(p.x / 300.0 - fc_now * 0.16, p.y / 130.0 + extra.x * 3.0)).r;
		float left = max(1.0 - back, 0.0);
		// Round at the ship, stretched behind it.
		vec2 q = p / vec2(p.x < 0.0 ? w * 0.36 : whole * 0.42, w * mix(0.40, 0.52, smoothstep(0.0, 0.6, back)));
		q.y += warp * 1.3 * back;
		float drop = exp(-dot(q, q) * 1.5);
		float r = length(vec2(p.x, p.y * 1.15)) + warp * w * (0.6 + 2.2 * flicker) * back;
		float pitch = max(w * 0.70, whole * 0.14);
		float turn = r / pitch - extra.z;
		float crest = pow(max(0.5 + 0.5 * cos(turn * TAU), 0.0), mix(2.0, 5.0, back));
		// The light in a wave is uneven, as on water.
		float lit = crest * exp(-q.y * q.y * 0.9) * pow(left, 1.2) * smoothstep(w * 0.1, w * 1.1, p.x) * (0.40 + 1.2 * smoothstep(0.28, 0.70, gather));
		float foam = burner * lit * smoothstep(0.45, 0.70, gather) * exp(-q.y * q.y * 1.5);
		float rim = (1.0 - smoothstep(0.78, 1.0, abs(at.y))) * smoothstep(0.0, 0.02, back) * (1.0 - smoothstep(0.65, 1.0, back));
		float heart = exp(-dot(p, p) / (w * w * 0.10));
		c = (tone.rgb * (drop * 0.80 + lit * 0.60) + core.rgb * (lit * lit * 0.35 + heart * 0.60 + foam * 0.6)) * bright * rim * beat;
		a = clamp((drop * 0.45 + lit * 0.35 + heart * 0.4) * bright, 0.0, 0.75) * rim;
	}
	if (nature != WASH) {
		c *= beat;
	}
	ALBEDO = c;
	ALPHA = a;
}
