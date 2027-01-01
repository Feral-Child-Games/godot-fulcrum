// The whole sky: stars at several depths, painted clouds in front of them, and thin gas in front of
// those. All of it moves when the camera does, the closest layers fastest. Used by
// surroundings.gdshader, the sky in flight, and by backdrop.gdshader.

#include "common.gdshaderinc"

uniform sampler2D painted : repeat_disable, filter_linear;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float across = 3.0;                  // width of the painted picture, in screen heights
uniform float stars = 0.7;
uniform float strength = 1.0;
uniform float depth_of = 0.0;                // how strongly the bright clouds stand out from the rest
uniform vec3 glare;                          // light from the sun, which is just outside the screen
uniform vec2 sun_way = vec2(-0.7, -0.7);     // direction to the sun on the screen
uniform float paces[5];                      // speed of each layer of stars, compared to the ships; the last one is that of the clouds
uniform float dust = 0.0;                    // amount of dust between the stars and the ships; 0 in a system without dust
uniform float dust_paces[4];

// Values that change in every frame. They are in a texture, because Godot renders the reflections
// again when a parameter of a sky material changes. See FcDeepSpace.
uniform sampler2D facts : repeat_disable, filter_nearest;

vec4 fact(int column) {
	return texelFetch(facts, ivec2(column, 0), 0);
}

#include "haze.gdshaderinc"
#include "beside_hole.gdshaderinc"

// Returns the star or speck of dust that is closest at this depth: its offset in pixels (xy), its
// brightness from 0 to 1 (z, -1 for none) and its tone (w). All of that depends only on its place
// in the sky, so nothing appears or disappears during a flight. `cell` is the size of a place in
// pixels on a screen 1080 pixels high, and `drifts` how strongly they gather in groups.
vec4 lone(vec2 at, float lines, float pace, float cell, float rare, float drifts, float salt) {
	vec4 passed = fact(1);
	vec2 p = (at + passed.xy * mix(1.0, pace, passed.w)) * 1080.0 / cell;
	vec2 c = floor(p);
	float pick = hash12(c + salt);
	if (pick >= rare) {
		return vec4(0.0, 0.0, -1.0, 0.0);
	}
	if (drifts > 0.0) {
		vec2 home = (c + 0.5) * cell / 1080.0 / across + salt * 0.37;
		float crowd = 0.12 + 1.76 * smoothstep(0.25, 0.8, textureLod(noise, home * 0.9, 0.0).r) * textureLod(noise, home * 3.1, 0.0).r;
		rare *= mix(1.0, min(crowd, 1.0), drifts);
		if (pick >= rare) {
			return vec4(0.0, 0.0, -1.0, 0.0);
		}
	}
	return vec4((p - c - hash22(c + salt * 1.7) * 0.8 - 0.1) * cell * lines / 1080.0, pick / rare, hash12(c * 1.3 + salt + 4.0));
}

// One layer of stars. Most are faint; only the few bright ones have a glow. They are never smaller
// than a pixel, so they do not flicker.
vec3 stars_at(vec2 at, float lines, float pace, float cell, float rare, float drifts, float salt) {
	vec4 star = lone(at, lines, pace, cell, rare, drifts, salt);
	if (star.z < 0.0) {
		return vec3(0.0);
	}
	float shine = 0.05 + 0.25 * star.z * star.z + 1.9 * pow(star.z, 12.0);
	float due = 0.95 * lines / 1080.0;
	float wide = max(due, 1.0);
	shine *= due * due / (wide * wide);          // the total light is the same at every resolution
	wide *= 1.0 + 0.35 * pow(star.z, 12.0);
	float d = length(star.xy) / wide;
	vec3 tone = mix(vec3(1.0, 0.74, 0.52), vec3(0.62, 0.78, 1.0), smoothstep(0.15, 0.7, star.w));
	return mix(tone, vec3(1.0), 0.2) * shine * (exp(-d * d) + 0.018 / (d * d * 0.35 + 1.0) * smoothstep(0.86, 1.0, star.z) * smoothstep(14.0, 5.0, d));
}

// One layer of dust. It is closer than the stars, so it moves faster and is drawn as short streaks.
float motes_at(vec2 at, float lines, float pace, float cell, float wide, float rare, float salt) {
	vec4 mote = lone(at, lines, pace, cell, rare, 1.0, salt);
	if (mote.z < 0.0) {
		return 0.0;
	}
	float unit = lines / 1080.0;
	vec2 off = mote.xy;
	vec2 drawn_out = fact(2).zw * pace * lines;
	float long = length(drawn_out);
	float most = min(long, cell * unit * 0.16);
	off -= long > 0.001 ? drawn_out / long * clamp(dot(off, drawn_out) / long, -0.5 * most, 0.5 * most) : vec2(0.0);
	float round_it = max(wide * unit, 1.15);
	float d = length(off) / round_it;
	return (0.10 + 0.55 * mote.z * mote.z) * exp(-d * d * 1.4) * (wide * unit / round_it) / (1.0 + most / round_it * 0.6);
}

// One copy of the painted picture; `u` runs from 0 to 1 across it. All but the first are mirrored
// or turned, so that the repetition is less visible.
vec4 laid(vec2 which, vec2 u) {
	int way = which == vec2(0.0) ? 0 : int(hash12(which + 5.3) * 8.0);
	u = mix(u, 1.0 - u, vec2(float(way & 1), float((way >> 1) & 1)));
	return textureLod(painted, way > 3 ? u.yx : u, 0.0);
}

// The painted clouds repeat without end. The copies overlap at their edges, and a slight distortion
// hides the seam.
vec4 clouds_at(vec2 at) {
	vec4 passed = fact(1);
	vec2 p = (at + passed.xy * mix(1.0, paces[4], passed.w)) / across + 0.5;
	p += 0.045 * vec2(sin(p.y * 2.3 + 1.7 * sin(p.x * 1.1 + 0.4)), sin(p.x * 1.9 + 1.7 * sin(p.y * 0.9 + 2.1)));
	const float LAP = 0.2;
	vec2 which = floor(p / (1.0 - LAP));
	vec2 q = p - which * (1.0 - LAP);
	vec2 w = smoothstep(0.0, 1.0, q / LAP);
	vec2 r = q + 1.0 - LAP;
	vec4 c = laid(which, q) * w.x * w.y;
	if (w.x < 1.0) {
		c += laid(which - vec2(1.0, 0.0), vec2(r.x, q.y)) * (1.0 - w.x) * w.y;
	}
	if (w.y < 1.0) {
		c += laid(which - vec2(0.0, 1.0), vec2(q.x, r.y)) * w.x * (1.0 - w.y);
	}
	if (w.x < 1.0 && w.y < 1.0) {
		c += laid(which - vec2(1.0), r) * (1.0 - w.x) * (1.0 - w.y);
	}
	return c;
}

// Returns the position from which the light at a point beside a wormhole comes. The hole bends
// light toward itself, so stars and gas near it are stretched into arcs around it. The effect gets
// weaker with distance, without an edge, and is almost gone at 3 times the radius of the hole's own
// arcs.
vec2 bent(vec2 at, vec2 wide) {
	vec2 moved = vec2(0.0);
	int many = int(fact(2).x);
	for (int i = 0; i < many; i++) {
		vec4 hole = fact(3 + i);
		vec2 off = at - (hole.xy - 0.5) * wide;
		float before = max(length(off) / hole.z, 0.001);
		float s = seen_at(before, hole.w);         // FcPull moves it there afterwards
		moved += off * (s / before * (1.0 - hole.w * exp(-1.1 * max(s - 1.0, 0.0)) / max(s * s, 0.2)) - 1.0);
	}
	return at + moved;
}

// Returns the color of the sky. `uv` is the position on the screen, `ray` the direction of the line
// of sight, and `lines` the height of the screen in pixels.
vec3 backdrop(vec2 uv, vec3 ray, float lines) {
	vec2 wide = vec2(fact(1).z, 1.0);
	vec2 at = (uv - 0.5) * wide;
	vec3 through = ray;
	if (fact(2).x > 0.0) {
		vec2 from = bent(at, wide);
		vec2 moved = (from - at) * lines;          // pixels
		through += dFdx(ray) * moved.x + dFdy(ray) * moved.y;
		at = from;
	}
	vec4 clouds = clouds_at(at);
	// Raise the contrast between bright clouds and the space between them.
	clouds.rgb *= pow(max(dot(clouds.rgb, vec3(0.2126, 0.7152, 0.0722)), 0.0001) / 0.055, depth_of);
	bool is_flight = fact(1).w > 0.5;
	vec4 near_by = is_flight ? haze(fact(0).xyz, through, at / wide + 0.5, clouds.a) : vec4(0.0);
	// Thick clouds hide the stars. Thin gas does not, or they would flicker as it moves past.
	float clear = smoothstep(0.02, 0.5, clouds.a) * exp(-near_by.a * 1.5) * stars;
	vec3 lights = vec3(0.0);
	if (clear > 0.004) {
		lights = stars_at(at, lines, paces[0], 27.0, 0.60, 1.0, 21.3) * 0.40
				+ stars_at(at, lines, paces[1], 47.0, 0.50, 0.8, 3.1) * 0.62
				+ stars_at(at, lines, paces[2], 97.0, 0.50, 0.4, 7.7) * 0.85
				+ stars_at(at, lines, paces[3], 230.0, 0.50, 0.0, 13.9) * 1.15;
		lights *= clear;
	}
	if (dust > 0.0) {
		float motes = motes_at(at, lines, dust_paces[0], 11.0, 0.70, 0.60, 5.1) * 0.35
				+ motes_at(at, lines, dust_paces[1], 19.0, 0.80, 0.50, 17.9) * 0.5
				+ motes_at(at, lines, dust_paces[2], 43.0, 0.95, 0.45, 31.1) * 0.75
				+ motes_at(at, lines, dust_paces[3], 120.0, 1.2, 0.45, 11.7);
		lights += mix(lit, vec3(dot(lit, vec3(0.2126, 0.7152, 0.0722))), 0.6) * motes * dust / max(strength, 0.05);
	}
	float gone = length(at - sun_way * vec2(1.05, 0.72));
	vec3 spill = glare * (exp(-gone * 2.9) + exp(-gone * 1.3) * 0.08) * (0.22 + min(dot(clouds.rgb, vec3(2.4)), 1.4));
	return ((clouds.rgb + lights) * strength + spill) * (1.0 - near_by.a) + near_by.rgb;
}
