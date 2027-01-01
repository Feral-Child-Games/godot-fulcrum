#[compute]
#version 450
// Paints one world all the way round, once. Red: where on its row of colours a place
// is. Green: cloud. Blue and alpha: which way the ground slopes.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(constant_id = 0) const int kind = 1;     // PlanetLook.Kind. Fixed when the pipeline is made: with all kinds in one that took the driver four seconds
layout(rgba8, set = 0, binding = 0) uniform restrict writeonly image2D picture;
layout(push_constant) uniform Paint {
	mat3 seen_as;               // from the world's own frame to the one it is thought out in: z is the side first seen
	vec3 pole;
	float seed;
	float clouds;
	float relief;
	float top;                  // the first row of this strip
	float spare;
};

const float PI = 3.14159265358979;

#include "solid_noise.gdshaderinc"
#include "planet_map.gdshaderinc"

const int GAS = 0;
const int LIVING = 1;
const int DESERT = 2;
const int ICE = 3;
const int BARREN = 4;
const int MOLTEN = 5;

// Bowls with raised rims, one size at a time. x: height, y: fresh bright ground thrown out.
vec2 bowls(vec3 way, float many, float salt) {
	vec3 p = way * many;
	vec3 c = floor(p);
	vec2 sum = vec2(0.0);
	for (int i = 0; i < 27; i++) {
		vec3 cell = c + vec3(float(i % 3), float(i / 3 % 3), float(i / 9)) - 1.0;
		vec3 dice = lattice(cell + salt) * 0.5 + 0.5;
		vec3 middle = cell + dice;
		float off = length(middle) - many;   // only cells the surface runs through
		middle = normalize(middle) * many;
		float wide = mix(0.09, 0.36, dice.x * dice.x * dice.x);
		float d = distance(p, middle) / wide;
		if (d < 2.0 && abs(off) < 0.5 && dice.y > 0.3) {
			float bowl = d < 1.0 ? (d * d * 1.25 - 1.0) : 0.25 * exp(-(d - 1.0) * 5.0);
			float peak = 0.28 * smoothstep(0.28, 0.0, d) * step(0.24, wide);
			sum.x += (max(bowl, -0.72) + peak) * wide;
			sum.y = max(sum.y, smoothstep(2.0, 0.8, d) * step(0.86, dice.z) * (0.55 + 0.45 * solid(vec3((p - middle) * 9.0))));
		}
	}
	return sum / many * vec2(2.4, 0.0) + vec2(0.0, sum.y);
}

// Fractures: the straight edges where plates meet, some of them closed again.
float fractures(vec3 way, float many, float salt) {
	vec3 p = way * many + (pushed(way * many * 1.7 + salt, 3) * 0.10);
	vec3 c = floor(p);
	float first = 9.0;
	float second = 9.0;
	vec3 mine = vec3(0.0);
	vec3 next = vec3(0.0);
	for (int i = 0; i < 27; i++) {
		vec3 cell = c + vec3(float(i % 3), float(i / 3 % 3), float(i / 9)) - 1.0;
		vec3 middle = cell + 0.5 + lattice(cell + salt) * 0.46;
		float d = distance(p, middle);
		if (d < first) {
			second = first;
			next = mine;
			first = d;
			mine = middle;
		} else if (d < second) {
			second = d;
			next = middle;
		}
	}
	float gap = dot(0.5 * (mine + next) - p, normalize(next - mine));      // to the edge itself
	float open = lattice(floor((mine + next) * 37.0)).x * 0.5 + 0.5;       // the same all along one edge
	return smoothstep(0.003 + 0.011 * open * open, 0.0, gap) * smoothstep(0.30, 0.55, open);
}

// Height of the ground, roughly -1 to 1.
float ground(vec3 way) {
	vec3 p = way + seed;
	if (kind == LIVING) {
		vec3 bend = pushed(p * 2.1, 5);
		float land = layered(p * 1.45 + bend * 0.34, 10) * 2.7 + layered(p * 5.0 + 60.0, 6) * 0.30;
		float inland = smoothstep(0.0, 0.5, land);
		float highland = smoothstep(-0.05, 0.35, layered(p * 2.3 + 31.0, 5));
		float ranges = crests(p * 6.5 + bend * 0.25, 7) * 0.5 + crests(p * 17.0 + 8.0, 5) * 0.22;
		return land * 0.62 + layered(p * 24.0, 6) * 0.10 + ranges * inland * highland;
	}
	if (kind == DESERT) {
		vec3 bend = pushed(p * 1.8, 5);
		float broad = layered(p * 1.5 + bend * 0.4, 9) * 1.8;
		float high = smoothstep(-0.1, 0.4, layered(p * 1.9 + 21.0, 5));
		float canyon = smoothstep(0.60, 0.95, crests(p * 2.2 + bend * 0.35, 5)) * high;
		float dunes = crests(p * vec3(30.0, 11.0, 30.0) + bend * 3.0, 3) * (1.0 - high);
		return broad * 0.55 + layered(p * 19.0, 6) * 0.11 * (0.2 + high) - canyon * 0.35 + dunes * 0.035
				+ bowls(way, 4.0, seed).x * 1.1 + bowls(way, 11.0, seed + 2.0).x * 1.2;
	}
	if (kind == ICE) {
		vec3 bend = pushed(p * 1.3, 4);
		float broken = smoothstep(0.0, 0.35, layered(p * 1.6 + 13.0, 5));
		return layered(p * 1.5, 5) * 0.35 + layered(p * 22.0 + bend, 6) * 0.13 * broken + bowls(way, 6.0, seed).x * 0.8;
	}
	if (kind == BARREN) {
		float broad = layered(p * 1.3 + pushed(p, 3) * 0.5, 7) * 1.0;
		float hit = bowls(way, 2.6, seed).x * 1.2 + bowls(way, 5.5, seed + 9.0).x * 1.8 + bowls(way, 12.0, seed + 3.0).x * 2.3
				+ bowls(way, 26.0, seed + 5.0).x * 2.6 + bowls(way, 55.0, seed + 7.0).x * 2.8;
		return broad * 0.8 + hit * 1.7;
	}
	if (kind == MOLTEN) {
		vec3 bend = pushed(p * 1.7, 4);
		float crust = layered(p * 2.0 + bend * 0.7, 7) * 1.3;
		float split = crests(p * 2.1 + bend * 1.1, 5);
		return crust - pow(split, 1.5) * 1.1 + crests(p * 9.0, 4) * 0.12;
	}
	return 0.0;
}

// Bands that rub along each other: fine shear and many small flat eddies where they meet. The
// few great storms are no part of the picture, since they turn: see planet.gdshader.
float bands(vec3 way) {
	vec3 side = normalize(cross(pole, abs(pole.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 other = cross(pole, side);
	for (int i = 0; i < 34; i++) {
		vec3 dice = lattice(vec3(float(i), floor(seed * 10.0), 4.0));
		float north = dice.x * 0.86;
		vec3 heart = pole * north + (side * cos(dice.y * PI) + other * sin(dice.y * PI)) * sqrt(1.0 - north * north);
		vec3 gap = way - heart;
		float rise = dot(gap, pole);
		float size = dice.z * 0.5 + 0.5;
		float wide = mix(0.014, 0.075, size * size * size * size);
		float d = length(vec2(rise * 2.6, length(gap - pole * rise))) / wide;
		float turn = exp(-d * d * 0.9) * mix(1.0, 3.4, fract(size * 17.0)) * sign(north);
		way = way * cos(turn) + cross(heart, way) * sin(turn) + heart * dot(heart, way) * (1.0 - cos(turn));
	}
	float up = dot(way, pole);
	vec3 p = way + seed;
	// Everything is drawn out along the bands, the finer the more.
	vec3 stretched = p * 1.7 + pole * up * 11.0;
	vec3 curl = pushed(stretched * 1.3, 4);
	float rub = solid(vec3(up * 9.0, seed, 5.0)) * 0.5 + 0.6;            // some borders are calm, some torn
	float bent = up + (curl.x * 0.030 + layered(stretched * 2.9 + curl * 1.6, 5) * 0.024
			+ layered(p * 9.0 + pole * up * 42.0 + curl * 2.2, 5) * 0.011) * rub;
	float broad = solid(vec3(bent * 4.6, seed, 3.0)) * 0.95 + solid(vec3(bent * 11.0, seed, 7.0)) * 0.62
			+ solid(vec3(bent * 29.0, seed, 1.0)) * 0.36 + solid(vec3(bent * 71.0, seed, 9.0)) * 0.17;
	float threads = layered(vec3(bent * 74.0, 0.0, seed) + p * 4.0 + curl * 2.0, 6) * 0.34;
	threads += (crests(p * 4.2 + pole * bent * 46.0 + curl * 1.8, 6) * 0.22 - 0.09) * rub;
	return clamp(0.5 + broad * 0.95 + threads, 0.0, 1.0);
}

float cloud_cover(vec3 way) {
	if (clouds <= 0.0 || kind == GAS) {
		return 0.0;
	}
	float up = dot(way, pole);
	// Great wheels first: each turns the sky about its own middle.
	for (int i = 0; i < 9; i++) {
		vec3 heart = normalize(lattice(vec3(float(i) + 20.0, floor(seed * 10.0), 2.0)));
		float d = distance(way, heart);
		float turn = 3.0 * exp(-d * d * 60.0) * (dot(heart, pole) > 0.0 ? 1.0 : -1.0);
		way = way * cos(turn) + cross(heart, way) * sin(turn) + heart * dot(heart, way) * (1.0 - cos(turn));
	}
	vec3 p = way + seed + 40.0;
	vec3 drawn = p + pole * up * 0.9;
	vec3 bend = pushed(drawn * 2.2, 5);
	float broad = layered(drawn * 2.2 + bend * 1.1, 8) * 2.0;
	float torn = crests(drawn * 5.0 + bend * 1.8, 8);
	float fine = layered(p * 26.0 + bend * 4.0, 6);
	float belt = 0.16 * cos(up * 9.0) - 0.1;
	float d = broad + belt + torn * 0.75 + fine * 0.35 - mix(0.95, -0.75, clouds);
	return smoothstep(0.0, 0.75, d);
}

void main() {
	ivec2 dot_at = ivec2(gl_GlobalInvocationID.xy) + ivec2(0, int(top));
	ivec2 size = imageSize(picture);
	if (dot_at.y >= size.y) {
		return;
	}
	vec2 at = (vec2(dot_at) + 0.5) / vec2(size) * vec2(3.0, 2.0);
	vec3 own = normalize(on_face(int(at.y) * 3 + int(at.x), fract(at)));
	vec3 way = seen_as * own;
	float tone = 0.0;
	vec2 slope = vec2(0.0);
	if (kind == GAS) {
		tone = bands(way);
	} else {
		vec3 a;
		vec3 b;
		along_ball(own, a, b);
		a = seen_as * a;
		b = seen_as * b;
		const float STEP = 0.0016;
		float high = ground(way);
		slope = vec2(ground(normalize(way + a * STEP)) - high, ground(normalize(way + b * STEP)) - high) / STEP;
		vec3 p = way + seed;
		float cold = abs(dot(way, pole)) + layered(p * 3.0, 5) * 0.16;
		if (kind == LIVING) {
			float dry = layered(p * 1.7 + 70.0, 7) * 1.1 + layered(p * 7.0 + 12.0, 6) * 0.45 + layered(p * 38.0, 4) * 0.22;
			float land = 0.47 + clamp(high * 0.20 + dry * 0.26 + 0.08, 0.02, 0.42);
			tone = high < 0.0 ? 0.42 + max(high * 0.75, -0.42) : land;
			slope *= smoothstep(-0.02, 0.05, high);
			tone = mix(tone, 1.0, smoothstep(0.94, 1.0, cold + max(high, 0.0) * 0.18));
		} else if (kind == DESERT) {
			float dark = smoothstep(0.02, 0.35, layered(p * 1.3 + 44.0, 8));
			tone = 0.62 + high * 0.30 + layered(p * 5.0, 7) * 0.32 - dark * 0.34;
			tone = mix(tone, 1.0, smoothstep(0.98, 1.02, cold));
		} else if (kind == ICE) {
			float stained = smoothstep(-0.05, 0.4, layered(p * 1.4 + 11.0, 8));
			float split = fractures(way, 2.6, seed) + fractures(way, 5.5, seed + 4.0) * 0.8 + fractures(way, 15.0, seed + 8.0) * 0.45
					+ fractures(way, 34.0, seed + 6.0) * 0.28;
			tone = 0.82 + high * 0.8 + layered(p * 4.0 + 11.0, 7) * 0.22 - stained * 0.20 - split * 0.34;
		} else if (kind == BARREN) {
			float seas = smoothstep(-0.05, 0.25, layered(p * 1.1 + 5.0, 6));
			tone = 0.62 - seas * 0.32 + high * 0.28 + layered(p * 8.0, 5) * 0.14
					+ bowls(way, 5.5, seed + 9.0).y * 0.25 + bowls(way, 12.0, seed + 3.0).y * 0.2;
		} else {
			tone = 0.5 + high * 0.5;
		}
	}
	slope = clamp(slope * 0.055 * relief, vec2(-1.0), vec2(1.0));
	slope = sign(slope) * sqrt(abs(slope));  // fine steps near level ground
	imageStore(picture, dot_at, vec4(clamp(tone, 0.0, 1.0), cloud_cover(way), slope * 0.5 + 0.5));
}
