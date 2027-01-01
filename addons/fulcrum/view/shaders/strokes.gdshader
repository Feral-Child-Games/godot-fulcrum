shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Bright shapes along a line in space: shots, their trails and beams. FcStrokes adds them. Each
// quad rotates around its long axis to face the camera, and shows the glow of a round object there.

#include "common.gdshaderinc"
#include "lamp.gdshaderinc"

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
global uniform float fc_now;

varying flat int shape;
varying flat float bright;
varying flat vec3 extra;
varying flat float ends_on;                      // for a beam: 1 if it hits something, 0 if it ends at its range
varying flat vec4 tone;
varying flat vec2 half_size;
varying vec2 at;

void vertex() {
	vec3 ahead = MODEL_MATRIX[0].xyz;
	vec3 info = MODEL_MATRIX[1].xyz;
	vec3 middle = MODEL_MATRIX[3].xyz;
	extra = MODEL_MATRIX[2].xyz;
	shape = int(info.y + 0.5);
	bright = info.z;
	ends_on = 0.0;
	if (shape == 1 || shape == 7 || shape == 8 || shape == 10 || shape == 11) {
		ends_on = step(1.5, extra.x);            // see FcBeamLayer.ENDS_ON
		extra.x -= 2.0 * ends_on;
	}
	tone = COLOR;
	at = VERTEX.xy;
	vec3 look = normalize(CAMERA_POSITION_WORLD - middle);
	vec3 a;
	vec3 b;
	if (dot(ahead, ahead) > 0.0001) {
		vec3 side = normalize(cross(ahead, look));
		b = side * info.x;
		a = ahead + (shape == 0 ? normalize(ahead) * info.x : vec3(0.0));
	} else {
		a = INV_VIEW_MATRIX[0].xyz * info.x;
		b = INV_VIEW_MATRIX[1].xyz * info.x;
	}
	half_size = vec2(length(a), length(b));
	VERTEX = (VIEW_MATRIX * vec4(middle + a * at.x + b * at.y, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

// Returns the offset of a crooked line, -1 to 1.
float stray(float along, float seed) {
	return (texture(noise, vec2(along, seed)).g - 0.5) * 1.4 + (texture(noise, vec2(along * 3.7, seed + 0.31)).g - 0.5) * 0.9;
}

// Returns the width of a thick beam at its start and end, which are round.
float rounded(float along, float whole, float wide) {
	float in_from = clamp(along / (wide * 2.5), 0.0, 1.0);
	float in_to = clamp((whole - along) / wide, 0.0, 1.0);
	return max(sqrt(1.0 - (1.0 - in_from) * (1.0 - in_from)) * sqrt(1.0 - (1.0 - in_to) * (1.0 - in_to)), 0.03);
}

// Returns the squared distance for the glow of a beam, which is round at the ends.
float round_off(float d, float along, float whole, float wide) {
	float past = max(wide - min(along, whole - along), 0.0);
	return d * d + past * past;
}

// A beam ends sharply at what it hits. At its range it fades over the last part.
float beam_ends(float t) {
	float left = 1.0 - t;
	return smoothstep(0.0, 0.008, t) * mix(smoothstep(0.0, 0.24, left) * smoothstep(0.0, 0.24, left), smoothstep(0.0, 0.008, left), ends_on);
}

void fragment() {
	vec3 c = vec3(0.0);
	float a = 0.0;
	vec2 p = at * half_size;
	float t = clamp(at.x * 0.5 + 0.5, 0.0, 1.0);     // 0 at the back, 1 at the front
	float pixel = max(fwidth(p.y), 0.0001);
	if (shape == 0) {
		// BOLT: a shot, with a dark edge so that it is visible in front of bright gas. A shell is a
		// thin, white-hot line with pointed ends. Energy is a drop with its weight in front: a
		// white thread in a layer of its own color. extra: number; 1 for energy.
		float d = abs(p.y);
		float swell = smoothstep(0.0, 0.72, t) * smoothstep(1.0, 0.93, t);
		if (extra.y > 0.5) {
			float ahead = (1.0 - t) * half_size.x * 2.0;
			swell = smoothstep(-0.05, 0.85, t) * sqrt(clamp(ahead / (half_size.y * 2.2), 0.0, 1.0));
		}
		float thick = half_size.y * mix(0.36, 0.42, extra.y) * swell;
		float core = smoothstep(thick + pixel * 0.7, thick * 0.35, d) * min(thick / (pixel * 0.5), 1.0);
		float sheath = exp(-d * d / (half_size.y * half_size.y * 0.16)) * swell * swell;
		if (extra.y > 0.5) {
			float x = d / max(thick, pixel);
			float grain = texture(noise, vec2(p.x / 46.0 + fc_now * 2.6 + extra.x, p.y / 30.0 + extra.x * 5.0)).g;
			float skin = (0.30 + 0.75 * smoothstep(0.25, 0.75, grain)) * sqrt(max(1.0 - x * x * 0.8, 0.0));
			float thread = smoothstep(0.52, 0.05, x) * smoothstep(0.18, 0.80, t);
			vec3 deep = tone.rgb * mix(vec3(1.0), tone.rgb, 0.75);
			c = (deep * skin * 0.62 + mix(tone.rgb, vec3(1.0), 0.70) * thread * 1.25) * bright * core + deep * sheath * bright * 0.40;
		} else {
			c = hot(tone.rgb, bright) * core + tone.rgb * sheath * bright * 0.16;
		}
		a = max(smoothstep(thick * 3.0 + pixel, thick, d) * 0.55 * swell, core);
	} else if (shape == 1) {
		// BEAM: a straight, steady laser, white with a narrow glow in its own color. Dust flashes
		// where it passes through. extra, here and for the other beams: how open, 0 to 1; seconds
		// since it began; number.
		float along = t * half_size.x * 2.0;
		float blaze = exp(-extra.y * 16.0);
		float d = abs(p.y);
		float hair = max(half_size.y * (0.060 + 0.10 * blaze), pixel * 0.6) * extra.x;
		float core = smoothstep(hair + pixel * 0.7, hair * 0.3, d);
		float tight = half_size.y * (0.15 + 0.14 * blaze);
		float rim = max(1.0 - at.y * at.y, 0.0);      // fades out before the edge of the quad
		float swell = 0.92 + 0.16 * smoothstep(0.45, 0.75, texture(noise, vec2(along / 1300.0 - fc_now * 1.6, extra.z)).g);
		float glow = exp(-d * d / (tight * tight)) * (0.55 + 0.9 * blaze) + exp(-d / (half_size.y * 0.24)) * 0.11 * rim * rim;
		vec2 cell = vec2(along, p.y) / 1.5;
		float dice = hash12(floor(cell) + floor(extra.z * 97.0));
		float speck = step(0.955, dice) * smoothstep(0.5, 0.1, length(fract(cell) - 0.5)) * smoothstep(0.6, 1.0, sin(fc_now * (3.0 + dice * 9.0) + dice * 400.0)) * rim * rim;
		c = (mix(tone.rgb, vec3(1.0), 0.78) * core * bright * (swell + blaze) + tone.rgb * (glow * 1.5 + speck * 2.6)) * beam_ends(t) * extra.x;
		a = max(core, exp(-d * d / (tight * tight * 2.0)) * 0.4) * beam_ends(t) * extra.x;
	} else if (shape == 3) {
		c = lamp_of(at, tone.rgb, bright);
	} else if (shape == 4) {
		// ARC: a straight piece of an electric discharge, a white thread with a narrow glow. It
		// fades at both ends, where the next piece begins. extra: share of its half that fades;
		// half the width of the thread, or 0 for the glow alone.
		float bend = (texture(noise, vec2(at.x * 0.045 * half_size.x / 2.5, tone.a * 7.0 + half_size.x * 1.7)).g - 0.5) * min(half_size.x * 0.35, 1.3) * max(1.0 - at.x * at.x, 0.0);
		float d = abs(p.y - (extra.y > 0.0 ? bend : 0.0));
		float joint = clamp((1.0 - abs(at.x)) / max(extra.x, 0.001), 0.0, 1.0);
		float rim = max(1.0 - at.y * at.y, 0.0);
		float thread = extra.y > 0.0 ? smoothstep(max(extra.y, pixel * 0.4) + pixel * 0.6, extra.y * 0.25, d) : 0.0;
		float glow = extra.y > 0.0 ? exp(-at.y * at.y * 9.0) * 0.40 : rim * rim * 0.5;
		c = (mix(tone.rgb, vec3(1.0), 0.85) * thread + tone.rgb * glow * rim) * bright * joint;
	} else if (shape == 5) {
		// WAKE: the trail of a shot. It stays where it was left and breaks up into fine threads
		// with age. The pattern is fixed in space while the shot flies on. extra: distance flown at
		// the front, number.
		float left_at = extra.x - (1.0 - t) * half_size.x * 2.0;
		float old = 1.0 - t;
		float hair = max(0.13, pixel * 0.55);
		float sum = 0.0;
		for (int i = 0; i < 4; i++) {
			float own = extra.y + float(i) * 0.217;
			float aside = (hash12(vec2(floor(own * 97.0), 3.0)) - 0.5) * 1.5 * old;
			float path = aside + stray(left_at / 700.0, own) * (0.05 + old * 0.55);
			float d = abs(at.y - path) * half_size.y;
			float feather = texture(noise, vec2(left_at * 0.0042, own * 3.0)).g * 0.65 + texture(noise, vec2(left_at * 0.015, own * 5.0)).g * 0.35;
			float kept = smoothstep(old * 0.62 + 0.12, old * 0.62 + 0.30, feather);
			sum += smoothstep(hair + pixel * 0.6, hair * 0.2, d) * kept * (i == 0 ? 1.0 : 0.62 * smoothstep(0.02, 0.2, old));
		}
		vec3 ember = mix(mix(tone.rgb, vec3(1.0), 0.25), tone.rgb * vec3(0.95, 0.55, 0.30), smoothstep(0.05, 0.75, old));
		c = ember * min(sum, 1.6) * bright * (0.10 + 0.90 * t * t) * smoothstep(0.0, 0.06, t);
	} else if (shape == 6) {
		// SCAR: the thin, crooked thread that a beam leaves. It breaks up into points and fades.
		// extra: age, 0 to 1; number.
		float along = p.x / 520.0;
		float path = (texture(noise, vec2(along * 0.4, extra.y)).r - 0.5) * 1.8 * extra.x;
		float d = abs(at.y - path) * half_size.y;
		float beads = texture(noise, vec2(along * 9.0, extra.y + 0.6)).g;
		float kept = smoothstep(extra.x * 0.85, extra.x * 0.85 + 0.12, beads + 0.12);
		float line = smoothstep(0.30 + pixel, 0.0, d);
		c = (hot(tone.rgb, bright) * line + tone.rgb * exp(-d * 1.2) * 0.35 * bright) * kept * (1.0 - extra.x) * smoothstep(1.0, 0.92, abs(at.x));
	} else if (shape == 7) {
		// PULSE: short pulses from the gun to the target, the first by far the strongest, with a
		// fading line behind them. extra: how open, seconds since it began, number.
		float whole = half_size.x * 2.0;
		float along = t * whole;
		float d = abs(p.y);
		float w = half_size.y;
		float strokes = 0.0;
		float left_behind = 0.0;
		float point = 1.0;
		for (float n = 0.0; n < 4.0; n += 1.0) {
			float since = extra.y - n * 0.13;
			if (since < 0.0) {
				break;
			}
			float share = n < 0.5 ? 1.0 : 0.52 / n;
			float ahead = since / 0.085 * whole - along;        // distance in units by which the front has passed this point
			float here = share * step(0.0, ahead) * exp(-ahead / (whole * 0.16 + 8.0));
			point = here > strokes ? smoothstep(0.0, w * 1.6, ahead) : point;
			strokes = max(strokes, here);
			left_behind = max(left_behind, share * step(0.0, ahead) * exp(-ahead / whole * 0.55));
		}
		float torn = 0.75 + 0.5 * texture(noise, vec2(along / 210.0 - fc_now * 3.0, extra.z)).g;
		float thread = max(w * 0.045, pixel * 0.55);
		float stroke = max(w * 0.15 * sqrt(strokes) * torn * point, thread);
		float core = smoothstep(stroke + pixel * 0.7, stroke * 0.35, d) * strokes;
		float line = smoothstep(thread + pixel * 0.7, thread * 0.3, d) * left_behind;
		float off = round_off(d, along, whole, w * 0.30);
		float close = (exp(-off / (stroke * stroke * 3.6)) * strokes + exp(-off / (w * w * 0.024)) * left_behind * 0.45) * max(1.0 - at.y * at.y, 0.0);
		c = (mix(tone.rgb, vec3(1.0), 0.90) * (core * bright * 1.25 + line * (0.7 + 0.25 * bright)) + tone.rgb * close * 0.42 * bright) * beam_ends(t) * extra.x;
		a = max(core, line * 0.6) * beam_ends(t) * extra.x;
	} else if (shape == 8) {
		// STREAM: charged particles. Ions are a bundle of fine threads that move, fray and spark.
		// Polarons are two threads that wind around each other. extra.z: number, plus 1 for
		// polarons.
		float along = t * half_size.x * 2.0;
		float w = half_size.y * rounded(along, half_size.x * 2.0, half_size.y * 2.0);
		float d = abs(p.y);
		float rate = 0.6 + 0.13 * bright;
		float seed = fract(extra.z);
		float sum = 0.0;
		float sparks = 0.0;
		float hair = max(half_size.y * 0.030, pixel * 0.42);
		if (extra.z < 1.0) {
			for (float n = 0.0; n < 6.0; n += 1.0) {
				float broad = texture(noise, vec2(along / 520.0 - fc_now * (0.50 + 0.07 * n) * rate, n * 0.173 + seed)).r - 0.5;
				float kinks = texture(noise, vec2(along / 210.0 - fc_now * (0.95 + 0.11 * n) * rate, n * 0.291 + seed)).g - 0.5;
				float path = (broad * 2.6 + kinks * 0.30) * w * (0.30 + 0.09 * n);
				float lives = smoothstep(0.36, 0.62, texture(noise, vec2(along / 330.0 - fc_now * 1.7 * rate, n * 0.37 + seed + 0.2)).g);
				float off = abs(p.y - path);
				sum += smoothstep(hair + pixel * 0.7, hair * 0.2, off) * lives * (0.95 - 0.09 * n);
				float place = along / (31.0 + 9.0 * n) - fc_now * (6.0 + n) * rate + n * 0.31;
				float spark = step(0.62, hash12(vec2(floor(place), n + 3.0))) * exp(-pow((fract(place) - 0.5) * (31.0 + 9.0 * n) / (half_size.y * 0.13 + 0.4), 2.0));
				sparks += 0.8 * spark * exp(-off * off / (half_size.y * half_size.y * 0.0018 + 0.02));
			}
		} else {
			for (float n = 0.0; n < 2.0; n += 1.0) {
				float way = n < 0.5 ? 1.0 : -1.0;
				float slip = texture(noise, vec2(along / 900.0 - fc_now * 0.4, seed + n * 0.4)).r * 5.0;
				float turn = along * 0.115 - fc_now * 30.0 * rate + slip;
				float path = way * sin(turn) * w * 0.26;
				float depth = 0.60 + 0.40 * way * cos(turn);
				float r = hair * (0.7 + 1.1 * depth);
				sum += smoothstep(r + pixel * 0.7, r * 0.2, abs(p.y - path)) * depth * 0.95;
				float nodes = pow(max(cos(turn), 0.0), 14.0);         // where the threads cross
				sparks += 0.5 * nodes * exp(-d * d / (w * w * 0.010 + 0.05));
			}
		}
		float core = smoothstep(hair * 1.7 + pixel * 0.7, hair * 0.4, d) * (0.75 + 0.5 * texture(noise, vec2(along / 180.0 - fc_now * 4.0 * rate, seed)).g);
		float around = round_off(d, along, half_size.x * 2.0, half_size.y * 0.36);
		float close = exp(-around / (half_size.y * half_size.y * 0.032)) * 0.30 + exp(-around / (half_size.y * half_size.y * 0.16)) * 0.03 * max(1.0 - at.y * at.y, 0.0);
		c = (mix(tone.rgb, vec3(1.0), 0.68) * (core * 0.80 + sparks) * bright + mix(tone.rgb, vec3(1.0), 0.10) * sum * bright * 0.62 + tone.rgb * close * bright * 0.45) * beam_ends(t) * extra.x;
		a = clamp(core + sum * 0.5, 0.0, 0.8) * beam_ends(t) * extra.x;
	} else if (shape == 10) {
		// LANCE: burning gas along a white-hot thread, uneven, hot near the thread and with flames
		// at its edge.
		float whole = half_size.x * 2.0;
		float along = t * whole;
		float d = abs(at.y) / rounded(along, whole, half_size.y * 0.7);
		float rate = 0.75 + 0.15 * bright;
		float flow = texture(noise, vec2(along / 420.0 - fc_now * 1.9 * rate, at.y * 0.10 + extra.z)).r;
		float fine = texture(noise, vec2(along / 150.0 - fc_now * 4.6 * rate, at.y * 0.42 + extra.z)).g;
		float streaks = texture(noise, vec2(along / 520.0 - fc_now * 3.1 * rate, at.y * 1.15 + extra.z + 0.3)).g;
		float skin = 0.44 * mix(1.0, 0.65, t) * (0.35 + 1.25 * flow);
		float inside = clamp(1.0 - d / skin, 0.0, 1.0);
		float flames = sqrt(inside) * smoothstep(0.58 - 0.30 * inside, 0.72 - 0.22 * inside, streaks * 0.55 + fine * 0.45);
		float thread = max(0.030 * half_size.y, pixel * 0.55);
		float core = smoothstep(thread * (0.8 + 0.6 * fine) + pixel * 0.7, thread * 0.3, abs(p.y));
		vec3 fire = mix(tone.rgb * tone.rgb * vec3(1.0, 0.75, 0.5), tone.rgb, smoothstep(0.2, 0.8, flames * inside));
		c = (fire * flames * (0.60 + 0.30 * bright) + mix(tone.rgb, vec3(1.0), 0.80) * core * bright * 1.5
				+ tone.rgb * exp(-pow(d / 0.10, 2.0)) * 0.22 * bright) * beam_ends(t) * extra.x;
		a = clamp(core + flames * 0.6, 0.0, 0.9) * beam_ends(t) * extra.x;
	} else if (shape == 12) {
		// FLAME: gold at its root and red at its tips, which break off. extra: number, plus 1 for
		// plasma, which burns in its own color.
		float back = 1.0 - t;
		float sway = (texture(noise, vec2(back * 0.22 - fc_now * 0.55, extra.x)).r - 0.5) * 1.1 * back;
		float wide = 0.62 * pow(back + 0.03, 0.40) * pow(max(1.0 - back, 0.0), 0.55) + 0.001;
		float d = abs(at.y - sway) / wide;
		float n = texture(noise, vec2(back * 0.24 - fc_now * 0.95, at.y * 0.17 + extra.x)).r * 0.6
				+ texture(noise, vec2(back * 0.52 - fc_now * 1.9, at.y * 0.36 + extra.x * 3.0)).r * 0.4;
		float heat = (1.0 - d) * 0.95 + (n - 0.5) * 2.4 * (0.35 + back) - back * 0.35;
		vec3 fire = mix(vec3(0.0), vec3(0.40, 0.035, 0.003), smoothstep(0.0, 0.25, heat));
		fire = mix(fire, vec3(0.90, 0.22, 0.008), smoothstep(0.20, 0.55, heat));
		fire = mix(fire, vec3(1.7, 0.78, 0.06), smoothstep(0.55, 1.0, heat));
		if (extra.y > 0.5) {
			fire = tone.rgb * tone.rgb * 0.5 * smoothstep(0.0, 0.25, heat);
			fire = mix(fire, tone.rgb * 1.1, smoothstep(0.20, 0.55, heat));
			fire = mix(fire, mix(tone.rgb, vec3(1.0), 0.72) * 1.9, smoothstep(0.55, 1.0, heat));
		}
		float edge = max(1.0 - at.y * at.y, 0.0) * smoothstep(0.0, 0.05, back);
		c = fire * bright * edge;
		a = smoothstep(0.05, 0.45, heat) * 0.45 * edge;
	} else if (shape == 13) {
		// PLUME: hot gas that escapes from a hole and spreads at once, in fine streaks. extra: how
		// open, 0 to 1; number.
		float wide = mix(0.05, 0.95, pow(t, 0.62));
		float d = abs(at.y) / wide;
		float turn = at.y / wide * 0.30 + extra.y;
		float streaks = texture(noise, vec2(turn, t * 0.10 - fc_now * 0.55)).r * 0.55 + texture(noise, vec2(turn * 2.9, t * 0.22 - fc_now * 1.3)).g * 0.45;
		float thin = 0.060 / (0.045 + t * t * 1.6 + t * 0.35);
		float body = exp(-d * d * 3.2) * max(1.0 - d, 0.0) * smoothstep(0.30, 0.68, streaks + 0.24 * exp(-t * 7.0)) * thin * (1.0 - t) * (1.0 - t);
		c = mix(tone.rgb, vec3(1.0), smoothstep(0.35, 1.1, body) * 0.85) * body * bright * extra.x * smoothstep(0.0, 0.015, t);
	} else if (shape == 14) {
		// SHAFT: a beam of light out of a crack, a steady fan of fine rays, with dust that flashes
		// as it flies out. extra: how open, 0 to 1; number.
		float wide = mix(0.045, 1.0, pow(t, 0.85));
		float u = at.y / wide;
		float d = abs(u);
		float rays = texture(noise, vec2(u * 0.23 + extra.y, fc_now * 0.045 + extra.y * 3.0)).r * 0.5 + texture(noise, vec2(u * 0.71 + extra.y * 7.0, fc_now * 0.11)).g * 0.5;
		float ray = smoothstep(0.40, 0.66, rays);
		float fall = 0.07 / (0.05 + t * 0.95) * (1.0 - t) * (1.0 - t);
		float body = (0.16 + 0.95 * ray) * exp(-d * d * 1.8) * (1.0 - smoothstep(0.80, 1.0, d)) * fall;
		vec2 grain = vec2(t * half_size.x * 0.55 - fc_now * 9.0, u * 9.0);
		float dice = hash12(floor(grain) + floor(extra.y * 61.0));
		body += step(0.965, dice) * smoothstep(0.26, 0.06, length(fract(grain) - 0.5)) * (0.25 + ray) * smoothstep(1.0, 0.7, d) * (1.0 - t) * 0.55;
		c = mix(tone.rgb, vec3(1.0), smoothstep(0.25, 1.0, body) * 0.80) * body * bright * extra.x * smoothstep(0.0, 0.02, t);
	} else {
		// TETHER: rings that move along a tube, seen slightly from the side. extra.z: number, plus
		// 1 if it pulls.
		float along = t * half_size.x * 2.0;
		float d = abs(at.y);
		float way = extra.z >= 1.0 ? 1.0 : -1.0;
		float bow = sqrt(max(1.0 - at.y * at.y / 0.64, 0.0));
		float s = (fract(along / 21.0 + fc_now * 2.4 * way - bow * 0.16) - 0.5) * 21.0;
		float r = 0.40;
		float ring = smoothstep(r + pixel, r * 0.2, abs(s)) * smoothstep(0.80, 0.74, d) * (0.45 + 0.55 * d / 0.8);
		float wall = smoothstep(pixel / half_size.y * 1.6 + 0.02, 0.0, abs(d - 0.80)) * 0.35;
		float fade = smoothstep(0.30, 0.70, texture(noise, vec2(along / 700.0 + fc_now * 0.8 * way, extra.z)).g) * 0.6 + 0.4;
		c = tone.rgb * (ring + wall + exp(-at.y * at.y * 5.0) * 0.08) * bright * fade * beam_ends(t) * extra.x;
	}
	ALBEDO = c * tone.a;
	ALPHA = a * tone.a;
}
