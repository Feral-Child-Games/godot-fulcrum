// The latest hits on each ship, for the shaders of shields and hulls.
//
// `fc_blows` is a texture that FcBlowTable writes. It has a row for each ship. Its columns are:
//   0      time until which something is shown, shield left from 0 to 1, time it collapsed,
//          time it came back
//   1      color of the shield, size of its pattern
//   2      look of the shield (the constants below), position at which it collapsed
//   3      color when it is nearly gone, length of the ship
//   4-51   for each hit on the shield: position and time; direction of the shot, and 0 if it
//          came straight or 1 along the hull; color and kind of the weapon; how far the light
//          spreads, duration in seconds, strength, distance from the shield to the hull
//   52 on  the same for each mark on the hull, with its size, the seconds for which it glows and
//          its number. For the cut of a beam, the direction holds how far it went.
// shield_looks.gdshaderinc draws the looks of the shield.

global uniform sampler2D fc_blows;

global uniform bool fc_simple;          // the graphics level is low

#ifdef MOVES
instance uniform vec4 set_in = vec4(0.0, 0.0, 0.0, -1.0);     // position of a moving part on the hull, and the row. They share one parameter, because a shader can have only 16 instance uniforms.
#define row int(set_in.w)
#define mounted vec4(set_in.xyz, 1.0)
#else
instance uniform int row = -1;       // 1000 is added once there are marks on the hull
instance uniform vec4 mounted = vec4(0.0, 0.0, 0.0, 1.0);     // for a weapon on the hull: its position, and its scale
#endif

const int BLOWS = 12;
const int WOUNDS = 8;
const int FIRST_WOUND = 52;
const int BOLT = 0, SLUG = 1, ION = 2, PLASMA = 3, BEAM = 4, TRAIL = 5, MISSILE = 6, TORPEDO = 7, ROCKET = 8;
const int FLAK = 9, POINT = 10, HOLE = 11, TRACTOR = 12;

const int GLASS = 0, LATTICE = 1, SMOOTH = 2, THREADS = 3, HEXAGONS = 4;     // FcShieldLook.Type minus one

vec4 told(int column) {
	return texelFetch(fc_blows, ivec2(column, row % 1000), 0);
}

// Returns the position on the hull seen from the side that a surface faces, so that patterns lie
// flat on it.
vec2 on_face(vec3 at, vec3 face) {
	vec3 a = abs(face);
	return a.y > 0.55 ? at.xz : (a.x > a.z ? vec2(at.y, at.z) : vec2(at.x, at.y));
}

// Returns the distance to the edge of the hexagon that a point is in, and the number of the
// hexagon.
vec2 cell_of(vec2 p) {
	const vec2 S = vec2(1.0, 1.7320508);
	vec4 middle = floor(vec4(p, p - vec2(0.5, 1.0)) / S.xyxy) + 0.5;
	vec4 off = vec4(p - middle.xy * S, p - (middle.zw + 0.5) * S);
	bool first = dot(off.xy, off.xy) < dot(off.zw, off.zw);
	vec2 q = abs(first ? off.xy : off.zw);
	return vec2(0.5 - max(dot(q, S * 0.5), q.x), hash12(first ? middle.xy : middle.zw + 37.0));
}

// Fine, slightly crooked lines along the hull, with light that runs along each.
float threads(sampler2D noise_map, vec2 p, float apart, float time, float pixel, float seed) {
	float bent = textureLod(noise_map, p * vec2(0.010, 0.006), 2.0).r * 3.0;
	float across = p.x / apart + bent;
	float number = floor(across);
	float off = abs(fract(across) - 0.5);
	float line = smoothstep(0.10 + pixel / apart * 0.8, 0.02, off);
	float pulse = textureLod(noise_map, vec2(p.y * 0.012 - time * (0.35 + 0.3 * hash12(vec2(number, 3.0))), number * 0.137 + seed), 1.0).g;
	return line * smoothstep(0.35, 0.75, pulse);
}

float bell(float x) {
	return exp(-x * x);
}

// Returns the color of flat fire by its heat: yellow, orange, dark red. It is never white.
vec3 fire_of(float hot) {
	return vec3(1.0, 0.27, 0.05) * smoothstep(0.02, 0.45, hot) * (0.12 + 0.55 * hot) + vec3(0.55, 0.36, 0.14) * smoothstep(0.50, 1.0, hot);
}

// Crooked arcs that change their path many times a second.
float arcs_of(sampler2D noise_map, vec2 p, float time) {
	float n = textureLod(noise_map, p * 0.017 + floor(time * 15.0) * vec2(0.173, 0.091), 1.0).r - 0.5;
	float m = textureLod(noise_map, p * 0.013 - time * 0.11, 2.0).g;
	return smoothstep(0.030, 0.004, abs(n)) * smoothstep(0.42, 0.56, m);
}

// Returns the marks of hits on the hull: light in rgb, and how burnt it is in a. `own` is the color
// in which marks glow on a hull that is not metal. Its alpha is 0 for metal.
vec4 wounds(sampler2D noise_map, float time, vec3 at, float pixel, vec4 own) {
	vec4 sum = vec4(0.0);
	if (row < 1000) {
		return sum;
	}
	float ragged = textureLod(noise_map, at.xz / 40.0 + at.y * 0.02, 2.0).g - 0.5;
	for (int i = 0; i < WOUNDS; i++) {
		vec4 place = told(FIRST_WOUND + i * 4);
		if (place.w < -900.0) {
			continue;
		}
		vec4 how = told(FIRST_WOUND + 3 + i * 4);
		vec3 off = at - place.xyz;
		vec4 way = told(FIRST_WOUND + 1 + i * 4);
		if (dot(off, off) > how.x * how.x * 9.0 + dot(way.xyz, way.xyz) * 2.0 + 400.0) {
			continue;
		}
		// Leaves out parts of the hull that are much higher or lower than the hit.
		float deep = off.y * 0.55;
		vec4 shot = told(FIRST_WOUND + 2 + i * 4);
		int kind = int(shot.w + 0.5);
		float age = time - place.w;
		float cooling = exp(-age * 3.0 / how.y) * how.z;
		float size = max(how.x, pixel * (kind == BEAM ? 2.0 : 3.5));      // at least a few pixels
		float hot = 0.0;
		float burnt = 0.0;
		if (kind == BEAM) {
			// A cut: a thin line, hottest in its middle.
			float share = clamp(dot(off.xz, way.xz) / max(dot(way.xz, way.xz), 0.01), 0.0, 1.0);
			float d = length(vec3(off.xz - way.xz * share, (off.y - way.y * share) * 0.35)) / size + ragged * 0.5;
			hot = smoothstep(1.0, 0.1, d) * cooling * mix(0.25, 1.0, share);
			burnt = smoothstep(2.6, 0.6, d);
		} else if (kind == SLUG) {
			// A hole with a glowing edge.
			float d = length(vec3(off.xz, deep)) / size + ragged * 0.35;
			hot = bell((d - 0.62) / 0.26) * cooling;
			burnt = max(smoothstep(0.62, 0.42, d) * 1.15, smoothstep(1.9, 0.7, d) * 0.6);
		} else if (kind == ION) {
			float d = length(vec3(off.xz, deep)) / size;
			sum.rgb += mix(shot.rgb, vec3(0.85, 0.85, 1.0), 0.4) * arcs_of(noise_map, at.xz + at.y + how.w * 40.0, time) * smoothstep(1.0, 0.3, d) * cooling * 3.0;
			burnt = smoothstep(0.35, 0.1, d + ragged) * 0.5;
		} else if (kind == FLAK) {
			vec2 grid = at.xz / clamp(size * 0.16, 1.8, 4.0);
			vec2 dice = hash22(floor(grid) + how.w * 91.0);
			float d = length(fract(grid) - 0.25 - 0.5 * dice) / 0.20;
			float there = step(0.62, dice.y) * smoothstep(1.0, 0.5, length(vec3(off.xz, deep)) / size);
			hot = smoothstep(1.0, 0.2, d) * there * exp(-age * (2.0 + 5.0 * dice.x));
			burnt = smoothstep(1.4, 0.5, d) * there;
		} else {
			// Molten metal, thrown in the direction of the shot. It is ragged after an explosion.
			bool is_burst = kind == MISSILE || kind == TORPEDO || kind == ROCKET;
			float along = dot(off.xz, way.xz);
			float aside = length(off.xz - way.xz * along);
			float d = length(vec2(along / (along > 0.0 ? (kind == PLASMA ? 2.2 : 1.35) : 0.8), length(vec2(aside, deep)))) / size + ragged * (is_burst ? 1.3 : 0.7);
			float cracks = is_burst ? smoothstep(0.60, 0.85, textureLod(noise_map, at.xz / (size * 5.0 + 6.0) + how.w, 2.0).b) : 1.0;
			hot = smoothstep(1.0, 0.15, d) * cooling * mix(1.0, 0.25 + 1.1 * cracks, smoothstep(0.1, 0.8, age));
			burnt = smoothstep(is_burst ? 1.5 : 1.2, 0.35, d) * (is_burst ? 1.0 : 0.75);
			// For a moment it has the color of the shot.
			sum.rgb += shot.rgb * smoothstep(1.0, 0.0, d) * exp(-age * 16.0) * (is_burst ? 0.0 : 1.6);
		}
		sum.rgb += own.a > 0.5 ? cold_glow_of(clamp(hot, 0.0, 1.0), own.rgb) : glow_of(clamp(hot, 0.0, 1.0));
		sum.a = max(sum.a, burnt * smoothstep(0.0, 0.25, age));
	}
	return sum;
}
