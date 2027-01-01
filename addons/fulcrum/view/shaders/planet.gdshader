shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// A planet, computed for each pixel from its true position: the ground, clouds in a layer above it
// that cast shadows on it, and the air around both. The quad always has the size of the planet with
// its air, as seen from the camera.

#include "common.gdshaderinc"
#include "planet_map.gdshaderinc"
#include "planet_ring.gdshaderinc"

uniform samplerCube surface : filter_linear_mipmap_anisotropic;
uniform sampler2D painting : repeat_disable, filter_linear;     // the same at a low resolution, until the cube map is ready
uniform bool is_whole = false;               // the cube map is ready
uniform sampler3D fine : repeat_enable, filter_linear;          // fine noise
uniform sampler3D rough : repeat_enable, filter_linear;         // ridges
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 colours[5];                     // from low ground to high
uniform vec3 cloud_colour;
uniform bool has_clouds = true;
uniform vec3 air;                            // color and density of the air
uniform vec3 glow;                           // light from below the ground, in the lowest places
uniform vec3 lamps;                          // color of the towns at night
uniform float people = 1.0;                  // how much of the land is inhabited
uniform float sea = 0.0;                     // height of the sea; lower ground is water
uniform float relief = 1.0;
uniform float threads = 0.0;                 // for a gas giant seen from close by: fine streaks along its bands
uniform float radius = 400.0;
uniform float veiled = 0.0;                  // 1 in the sky of another planet by day, where the dark side is not visible through the air
uniform vec3 pole = vec3(0.0, 1.0, 0.0);     // direction of the north pole in the scene
uniform mat3 frame;                          // from the scene to the axes of the planet
uniform float near_by = 0.0;                 // 1 for a port in orbit, from which a texel covers about ten pixels; 0 in flight
uniform vec2 turning = vec2(0.0);            // radians per second, of the ground and of the clouds
global uniform vec3 fc_toward_sun;
global uniform vec3 fc_sun;
global uniform float fc_world_light;
global uniform vec3 fc_night_sky;               // light of the gas and stars, the only light on the night side
global uniform float fc_now;
uniform sampler2D shade : repeat_disable, filter_linear;        // outline of a model that surrounds the planet, seen from above the pole
uniform float shade_wide = 0.0;              // radius that the texture covers, as a multiple of the planet's; 0 for none
uniform mat3 round_it;                       // from the scene to the axes of that model
// The storms and lightning, see FcPhenomenon.
uniform int event_count = 0;
uniform vec4 event_at[6];                    // direction in the axes of the planet, and radius in radians
uniform vec4 event_facts[6];                 // kind, seconds, random number, direction in which it turns
uniform vec3 event_tones[6];
uniform bool north_is_z = true;              // the north pole is the one that is visible, else the south pole

const float STORM = 0.0;
const float LIGHTNING = 1.0;
const float LONG = 1.65;                     // length of a storm, as a multiple of its height

const float SHELL = 1.3;                     // radius at which the air ends
const float CLOUDS = 1.009;                  // radius of the layer of clouds

varying vec3 spot;
varying flat vec3 centre;

void vertex() {
	centre = MODEL_MATRIX[3].xyz;
	vec3 look = CAMERA_POSITION_WORLD - centre;
	float share = SHELL * radius / length(look);
	look = normalize(look);
	vec3 across = normalize(cross(vec3(0.0, 0.0, -1.0), look));
	float wide = SHELL * radius / sqrt(max(1.0 - share * share, 0.02));
	spot = centre + (across * VERTEX.x + cross(look, across) * VERTEX.y) * wide;
	VERTEX = (VIEW_MATRIX * vec4(spot, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

vec4 map_at(vec3 way) {
	if (is_whole) {
		return texture(surface, way);
	}
	vec3 at = face_of(way);
	float rim = 1.5 / float(textureSize(painting, 0).x);
	return textureLod(painting, (vec2(mod(at.z, 3.0), floor(at.z / 3.0)) + clamp(at.xy, rim, 1.0 - rim)) / vec2(3.0, 2.0), 0.0);
}

vec3 on_row(float t) {
	t = clamp(t, 0.0, 1.0) * 4.0;
	int i = min(int(t), 3);
	return mix(colours[i], colours[i + 1], smoothstep(0.0, 1.0, t - float(i)));
}

const mat3 TURNED = mat3(vec3(0.0, -0.8, -0.6), vec3(0.8, 0.36, -0.48), vec3(0.6, -0.48, 0.64));

// Reads a 3D texture without visible squares when a texel covers many pixels.
float soft(sampler3D volume, vec3 at) {
	vec3 many = vec3(textureSize(volume, 0));
	at = at * many + 0.5;
	vec3 f = fract(at);
	return texture(volume, (floor(at) + f * f * (3.0 - 2.0 * f) - 0.5) / many).r;
}

// Shifts the position on the cube map irregularly, so that its texels are not visible as squares
// from close by.
vec3 bent(vec3 way) {
	vec3 at = TURNED * way * 9.0;
	return way + (vec3(soft(fine, at), soft(fine, at + 0.31), soft(fine, at + 0.67)) - 0.5) * 0.014 * near_by;
}

// Returns the height of hills that are too small for the cube map, around 0.5. Some regions are
// flat. `footprint` is the size of a pixel in radians.
float hills(vec3 way, float footprint) {
	float country = smoothstep(0.36, 0.62, texture(fine, way * 2.3 + 0.1).r);
	float h = soft(rough, way * 7.0) * 0.5 + mix(0.5, soft(rough, TURNED * way * 23.0 + 0.2), smoothstep(0.0024, 0.0010, footprint)) * 0.32
			+ mix(0.5, soft(fine, TURNED * TURNED * way * 71.0 + 0.3), smoothstep(0.0009, 0.0004, footprint)) * 0.18;
	return mix(0.5, h, 0.25 + 0.75 * country);
}

// Craters of a planet without air. Returns the height (x) and the slope toward the sun (y). `many`
// is the number of craters along the radius.
vec2 craters(vec3 way, float many, vec3 sunward) {
	vec3 p = way * many;
	vec3 home = floor(p - 0.5);
	vec2 sum = vec2(0.0);
	for (int i = 0; i < 8; i++) {
		vec3 cell = home + vec3(float(i & 1), float((i >> 1) & 1), float(i >> 2));
		vec2 dice = hash22(cell.xy + cell.z * 17.3);
		float wide = 0.10 + 0.34 * dice.x * dice.x;
		vec3 off = p - cell - 0.5 - (vec3(dice, hash12(cell.zx + cell.y * 9.7)) - 0.5) * 0.9;
		float d = length(off) / wide;
		if (d < 1.6) {
			float rim = exp(-(d - 1.0) * (d - 1.0) * 26.0);
			float falls = d < 1.0 ? d * smoothstep(0.25, 0.75, d) * 1.7 : 0.0;
			sum += vec2((rim - smoothstep(1.0, 0.6, d)) * wide, (falls - 52.0 * (d - 1.0) * rim * 0.16) * dot(off, sunward) / (d * wide));
		}
	}
	return sum;
}

// Adds ragged edges, lumps and gaps to the clouds, for a close camera.
float torn(float cloud, vec3 way, float footprint) {
	if (near_by <= 0.0) {
		return cloud;
	}
	vec3 turned = TURNED * way;
	float t = soft(rough, way * 5.3 + 0.7) * 0.38 + soft(fine, turned * 14.0) * 0.30 + mix(0.5, soft(fine, TURNED * turned * 47.0 + 0.6), smoothstep(0.0015, 0.0006, footprint)) * 0.20
			+ mix(0.5, soft(fine, turned * 151.0 + 0.2), smoothstep(0.00045, 0.0002, footprint)) * 0.12;
	return clamp(cloud + (t - 0.47) * 1.5 * smoothstep(0.0, 0.22, cloud) * near_by, 0.0, 1.0);
}

// Returns how densely a place is inhabited: most of all, low ground near water in the settled
// regions.
float settled(vec3 way, float dice) {
	float ground = is_whole ? textureLod(surface, way, 2.0).r : 0.0;
	float country = is_whole ? textureLod(surface, way, 6.0).r : 0.0;
	float shore = sea > 0.0 ? smoothstep(0.11, 0.01, abs(country - sea - 0.03)) : 0.35;
	float part = smoothstep(0.44, 0.60, texture(fine, way * 0.21 + 0.2).r);
	float dry = sea > 0.0 ? smoothstep(sea + 0.004, sea + 0.02, ground) : 1.0;
	return dry * smoothstep(0.82, 0.60, ground) * part * (0.12 + 0.88 * shore) * people * dice * dice;
}

// Towns on a loose grid, with roads between neighbors that are both large enough. Returns the light
// of the towns (x) and of the roads (y). `at` is a position on a face of the cube, in which all
// towns have the same size.
vec2 towns(vec2 at, int face, float many, float salt, float ragged) {
	vec2 p = at * many;
	vec2 home = floor(p);
	vec2 place[9];
	float size[9];
	vec2 sum = vec2(0.0);
	for (int i = 0; i < 9; i++) {
		vec2 cell = home + vec2(float(i % 3), float(i / 3)) - 1.0;
		vec2 own = cell + salt + float(face) * 50.0;
		place[i] = cell + 0.12 + 0.76 * hash22(own);
		size[i] = settled(normalize(on_face(face, tan((place[i] / many - 0.5) * PI * 0.5) * 0.5 + 0.5)), hash12(own * 1.7));
		float d = length(p - place[i]) * (0.55 + 0.9 * ragged);
		float wide = 0.05 + 0.13 * size[i];
		sum.x += size[i] * (exp(-d * d / (wide * wide)) * 1.6 + exp(-d / (wide * 1.6)) * 0.30);
	}
	for (int i = 0; i < 9; i++) {
		for (int j = 0; j < 3; j++) {
			int k = i + (j == 0 ? 1 : j == 1 ? 3 : 4);
			if (k > 8 || (j != 1 && i % 3 == 2)) {
				continue;
			}
			float worth = min(size[i], size[k]);
			vec2 way = place[k] - place[i];
			float along = clamp(dot(p - place[i], way) / dot(way, way), 0.0, 1.0);
			float bend = (ragged - 0.5) * 0.22 * along * (1.0 - along) * 4.0;
			float off = abs(length(p - place[i] - way * along) - abs(bend));
			sum.y += smoothstep(0.03, 0.22, worth) * exp(-off * off * 900.0);
		}
	}
	return sum;
}

// Returns the position relative to a storm or lightning: to the east (x) and north (y), as a
// multiple of its radius.
vec2 beside(vec3 own, vec4 at, out vec3 east, out vec3 north) {
	east = normalize(cross(vec3(0.0, 0.0, north_is_z ? 1.0 : -1.0), at.xyz));
	north = cross(at.xyz, east);
	return vec2(dot(own, east), dot(own, north)) / at.w;
}

// Bends the bands of a gas giant around its storms.
vec3 parted(vec3 own) {
	for (int i = 0; i < event_count; i++) {
		vec4 at = event_at[i];
		if (event_facts[i].x != STORM || dot(own, at.xyz) < cos(min(at.w * 5.0, 1.4))) {
			continue;
		}
		vec3 east;
		vec3 north;
		vec2 p = beside(own, at, east, north);
		p.x /= LONG;
		float d = length(p);
		float slip = p.y * smoothstep(2.6, 0.9, d) * (1.0 - sqrt(max(1.0 - 1.0 / max(d * d, 1.0), 0.0)));
		own = normalize(own - north * slip * at.w * 0.92);
	}
	return own;
}

// Draws the storms: slowly turning, wound up toward the middle. The position is wound before the
// noise is read, so the streaks follow the wind without a seam.
vec3 stormy(vec3 ground, vec3 own, float footprint) {
	for (int i = 0; i < event_count; i++) {
		vec4 at = event_at[i];
		vec4 facts = event_facts[i];
		if (facts.x != STORM || dot(own, at.xyz) < cos(min(at.w * 3.4, 1.4))) {
			continue;
		}
		vec3 east;
		vec3 north;
		vec2 p = beside(own, at, east, north);
		p.x /= LONG;
		float d = length(p);
		float level = max(log2(footprint / at.w * 512.0 * 0.5), 0.0);
		float turn = facts.w * fc_now * TAU / facts.y;
		vec2 rigid = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn))) * p;
		float wind = facts.w * 3.6 * log(d + 0.12);
		vec2 wound = mat2(vec2(cos(wind), -sin(wind)), vec2(sin(wind), cos(wind))) * rigid;
		float arms = textureLod(noise, wound * 0.33 + facts.z, level + 0.6).r;
		float fine_arms = textureLod(noise, wound * 1.1 + facts.z, level + 2.2).r;
		float shape = (textureLod(noise, rigid * 0.21 + facts.z * 1.3, level).r - 0.5) * 0.17;
		float tone = smoothstep(0.28, 0.72, arms) * 0.65 + smoothstep(0.3, 0.7, fine_arms) * 0.35;
		float body = smoothstep(1.02, 0.80, d + shape);
		// A large storm has a pale ring around it. A small one takes the colors of its band.
		float great = smoothstep(0.045, 0.09, at.w);
		float lane = smoothstep(1.55, 1.05, d + shape * 1.6) * (1.0 - body) * great;
		ground = mix(ground, colours[4] * (0.70 + 0.35 * tone), lane * 0.55);
		vec3 c = event_tones[i] * (0.50 + 0.85 * tone);
		c = mix(c, ground * mix(1.25, 0.8, great), mix(0.45, smoothstep(0.62, 1.0, d) * 0.5, great));
		c *= mix(0.80, 1.0, smoothstep(0.05, 0.45, d));
		ground = mix(ground, c, body * 0.92);
	}
	return ground;
}

// Returns the light of lightning in the clouds of the night side. Most flashes strike twice.
vec3 struck(vec3 own, float cloud) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < event_count; i++) {
		vec4 at = event_at[i];
		vec4 facts = event_facts[i];
		if (facts.x != LIGHTNING || dot(own, at.xyz) < cos(min(at.w * 1.9, 1.4))) {
			continue;
		}
		vec3 east;
		vec3 north;
		vec2 p = beside(own, at, east, north);
		for (int k = 0; k < 3; k++) {
			float clock = fc_now / facts.y + facts.z + float(k) * 0.37;
			vec2 dice = hash22(vec2(floor(clock), facts.z + float(k) * 7.0));
			float since = fract(clock) * facts.y;
			float again = 0.09 + 0.12 * dice.x;
			float bright = exp(-since * 15.0) + 0.75 * exp(-max(since - again, 0.0) * 12.0) * step(again, since);
			float d = length(p - (dice * 2.0 - 1.0) * 0.8) * at.w;
			float torn = 0.35 + 1.1 * texture(fine, own * 4.0 + dice.x).r;
			sum += event_tones[i] * bright * (exp(-d * d * 5200.0) * 1.6 + exp(-d * d * 520.0) * 0.55 * torn + exp(-d * 34.0) * 0.12);
		}
	}
	return sum * (0.2 + 0.8 * smoothstep(0.02, 0.5, cloud));
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD - centre;
	vec3 way = normalize(spot - CAMERA_POSITION_WORLD);
	float nearest = -dot(eye, way);
	vec3 pass = eye + way * nearest;         // point on the line of sight that is closest to the center
	float miss = length(pass) / radius;
	float pixel = fwidth(miss);
	float cover = clamp((1.0 - miss) / max(pixel, 0.00001) + 0.5, 0.0, 1.0);

	vec3 col = vec3(0.0);
	float solid = 0.0;
	float depth = 1e9;
	float thick = length(air);
	float by_day = 1.0;
	if (cover > 0.0) {
		depth = nearest - sqrt(max(1.0 - miss * miss, 0.0)) * radius;
		vec3 n = normalize(eye + way * depth);
		vec3 own = spun(frame * n, -fc_now * turning.x);
		if (near_by > 0.0) {
			own = mix(own, bent(own), 0.35);        // a stronger shift would make craters look molten
		}
		vec4 map = map_at(event_count > 0 ? parted(own) : own);
		vec2 slope = map.ba * 2.0 - 1.0;
		slope *= abs(slope) * 6.0 * relief * (1.0 - 0.45 * near_by);        // weaker from close by
		vec3 a;
		vec3 b;
		along_ball(own, a, b);
		vec3 bumped = normalize(n - spun(a * slope.x + b * slope.y, fc_now * turning.x) * frame);

		float face = dot(n, fc_toward_sun);
		by_day = mix(1.0, smoothstep(-0.05, 0.40, face), veiled);
		float detail = texture(fine, own * 5.5).r - 0.5;
		float grain = texture(rough, own * 1.6).r * 0.6 + texture(rough, own * 6.1 + 0.4).r * 0.4 - 0.5;
		float footprint = pixel / max(dot(n, -way), 0.15);
		float height = map.r;
		float slant_of_hills = 0.0;
		if (near_by > 0.0) {
			float here = hills(own, footprint);
			vec3 sunward = spun(frame * normalize(fc_toward_sun - n * dot(n, fc_toward_sun)), -fc_now * turning.x);
			slant_of_hills = (here - hills(own + sunward * 0.0016, footprint)) * 5.0;
			height += (here - 0.5) * 0.06;
			float bare = smoothstep(0.35, 0.08, thick) * smoothstep(0.0, 0.3, relief) * float(sea <= 0.0);
			if (bare > 0.0) {
				vec2 struck_here = craters(own, 26.0, sunward) + craters(own + 0.37, 83.0, sunward) * vec2(0.4, 0.8);
				height += struck_here.x * 0.12 * bare;
				slant_of_hills -= struck_here.y * 0.6 * bare;
			}
			slant_of_hills = clamp(slant_of_hills, -0.85, 0.85) * min(relief, 1.0);
		}
		float wet = sea > 0.0 ? smoothstep(sea + 0.006, sea - 0.006, height) : 0.0;
		float shear = threads > 0.0 ? (texture(rough, vec3(own.xy * 1.1, own.z * 7.0)).r + texture(fine, vec3(own.xy * 1.9, own.z * 21.0)).r * 0.8 - 0.9) * threads : 0.0;
		vec3 ground = on_row(height + (detail * 0.05 + grain * 0.05) * (1.0 - wet) * relief + shear * 0.16);
		ground *= 1.0 + detail * 0.16 * (1.0 - wet) * min(relief, 1.0);
		if (event_count > 0) {
			ground = stormy(ground, own, footprint);
		}

		// Air makes the light of a low sun red, and carries some of it beyond the edge of the
		// night.
		float day = smoothstep(-0.10, 0.45, face) * max(face + 0.12, 0.0);
		vec3 low_sun = mix(vec3(1.0, 0.42, 0.18), vec3(1.0), smoothstep(-0.05, 0.42, face));
		vec3 light = fc_sun * mix(vec3(1.0), low_sun, min(thick * 1.4, 1.0));
		float lit = max(dot(bumped, fc_toward_sun), 0.0) * smoothstep(-0.05, 0.12, face) * (1.0 + slant_of_hills * (1.0 - wet) * smoothstep(1.0, 0.3, face));

		// The shadow of the rings.
		if (ring.z > 0.0) {
			float rise = -dot(n, pole) / dot(fc_toward_sun, pole);
			if (rise > 0.0) {
				float dark = 1.0 - 0.8 * ring_at(length(n + fc_toward_sun * rise), 0.004);
				lit *= dark;
				day *= dark;
			}
		}

		// The shadow of a model around the planet. Its edge gets softer with distance.
		if (shade_wide > 0.0) {
			float rise = -dot(n, pole) / dot(fc_toward_sun, pole);
			if (rise > 0.0) {
				vec2 at = (round_it * (n + fc_toward_sun * rise)).xz / shade_wide * 0.5 + 0.5;
				float soft = 0.004 * rise;
				float dark = 0.0;
				for (int i = 0; i < 4; i++) {
					dark += texture(shade, at + vec2(float(i % 2) - 0.5, float(i / 2) - 0.5) * soft).a * 0.25;
				}
				dark = 1.0 - 0.94 * dark;
				lit *= dark;
				day *= dark;
			}
		}

		// The clouds are in front of the ground, and cast a shadow on it in the direction away from
		// the sun.
		float cloud = 0.0;
		float shadow = 0.0;
		float cloud_slope = 1.0;
		if (has_clouds) {
			float drift = -fc_now * turning.y;
			vec3 up = normalize(eye + way * (nearest - sqrt(max(CLOUDS * CLOUDS - miss * miss, 0.0)) * radius));
			vec3 over = spun(frame * up, drift);
			vec3 aside = near_by > 0.0 ? bent(over) - over : vec3(0.0);
			over += aside;
			cloud = torn(map_at(over).g, over, footprint);
			vec3 before_sun = spun(frame * normalize(n + fc_toward_sun * (CLOUDS - 1.0) / max(face, 0.2)), drift) + aside;
			shadow = torn(map_at(before_sun).g, before_sun, footprint);
			// Clouds are brighter where they get thinner toward the sun.
			vec3 beyond = spun(frame * normalize(up + fc_toward_sun * mix(0.012, 0.004, near_by)), drift) + aside;
			float sunward = torn(map_at(beyond).g, beyond, footprint);
			cloud_slope = clamp(0.5 + (cloud - sunward) * 1.6, 0.25, 1.4);
		}
		col = ground * light * lit * (1.0 - 0.6 * shadow * (1.0 - cloud));

		if (wet > 0.0) {
			// Dark water with a soft reflection of the sun, broken up by wind.
			vec3 halfway = normalize(fc_toward_sun - way);
			float wind = 0.6 + 0.8 * texture(fine, own * 0.3).r;
			float glint = 0.42 * exp(-(1.0 - dot(n, halfway)) * 170.0) + 0.07 * exp(-(1.0 - dot(n, halfway)) * 30.0);
			col += light * glint * wind * wet * (1.0 - shadow) * smoothstep(0.0, 0.25, face);
		}
		col = mix(col, cloud_colour * light * day * (0.38 + 0.86 * cloud_slope), smoothstep(0.02, 0.8, cloud) * 0.9);

		float night = smoothstep(0.06, -0.14, face);
		// The night side is not black: the light of the sky shows clouds, coasts and ridges, most
		// of all near the edge, where there is more air.
		float soft = 0.55 + 0.75 * clamp(dot(bumped, normalize(vec3(-fc_toward_sun.x, 1.4, -fc_toward_sun.z))), 0.0, 1.0)
				+ dot(bumped - n, vec3(0.6, 0.0, 0.8)) * 1.6;
		vec3 dim = ground * mix(0.55, 0.9, 1.0 - wet) + cloud_colour * smoothstep(0.05, 0.8, cloud) * 0.55 + vec3(0.03);
		float limb = 1.0 - max(dot(n, -way), 0.0);
		vec3 airglow = air / max(thick, 0.0001) * (0.10 + 0.9 * limb * limb * limb) * min(thick, 1.0);
		col += (dim * max(soft, 0.15) + airglow) * fc_night_sky / max(fc_world_light, 0.05);
		// The towns are the slowest part of this shader, so they are skipped in uninhabited
		// regions.
		if (lamps != vec3(0.0) && night > 0.0 && texture(fine, own * 0.21 + 0.2).r > 0.40
				&& (!is_whole || textureLod(surface, own, 6.0).r > sea - 0.10)) {
			float ragged = texture(fine, own * 3.6).r;
			vec3 at = face_of(own);
			at.xy = atan(at.xy * 2.0 - 1.0) * 2.0 / PI + 0.5;
			vec2 large = towns(at.xy, int(at.z), 11.0, 1.0, ragged);
			vec2 small = towns(at.xy, int(at.z), 30.0, 6.0, ragged);
			float streets = 0.45 + 1.1 * smoothstep(0.35, 0.65, texture(fine, own * 5.2 + 0.4).r);
			float beads = 0.35 + 0.65 * smoothstep(0.45, 0.6, texture(fine, own * 6.2).r);
			float hidden = cloud * 0.85;
			if (near_by > 0.0) {                 // smaller towns, and the districts of each; clouds above them glow
				small += towns(at.xy, int(at.z), 74.0, 11.0, ragged) * 1.6 + towns(at.xy, int(at.z), 190.0, 23.0, ragged) * 1.4;
				streets *= 0.3 + 2.4 * smoothstep(0.42, 0.62, texture(fine, own * 61.0).r);
				hidden = cloud * 0.6;
			}
			float town_light = (large.x * 1.3 + small.x * 0.55) * streets + (large.y * 0.20 + small.y * 0.07) * beads;
			col += lamps * town_light * night * (1.0 - hidden);
		}
		if (event_count > 0 && night > 0.0) {
			col += struck(own, has_clouds ? cloud : 1.0) * night;
		}
		col += glow * pow(smoothstep(0.30, 0.02, map.r), 2.0) * (1.0 - cloud) * (0.7 + 0.6 * grain);

		// The air in front of the ground: thin in the middle, thick toward the edge.
		float slant = 1.0 / max(dot(n, -way), 0.06);
		float haze = 1.0 - exp(-thick * 0.15 * slant);
		vec3 sky_light = air / max(thick, 0.0001) * light * smoothstep(-0.22, 0.55, face);
		float brim = pow(1.0 - max(dot(n, -way), 0.0), 3.0) * smoothstep(0.0, 0.7, face);
		col = mix(col, sky_light * (0.95 + 1.3 * brim * min(thick, 1.0)), haze);
		col *= cover;
		solid = cover;
	}

	// The lit air beyond the edge.
	if (thick > 0.0) {
		vec3 n = pass / max(length(pass), 0.001);
		float above = max(miss - 1.0, 0.0);
		// Thin air stays close to the ground. It is dark where the sun is far below the horizon.
		float shell = exp(-above * 62.0) + exp(-above * 17.0) * 0.26 * smoothstep(0.15, 0.8, thick);
		float face = dot(n, fc_toward_sun);
		float day = smoothstep(-0.18, 0.5, face);
		vec3 tone = mix(air / max(thick, 0.0001) * vec3(1.0, 0.55, 0.4), air / max(thick, 0.0001), smoothstep(-0.2, 0.3, face));
		vec3 shines = tone * fc_sun * shell * day * min(thick, 1.2) * (1.0 - cover) * smoothstep(1.28, 1.12, miss);
		col += shines;
		solid += (1.0 - solid) * (1.0 - exp(-max(shines.r, max(shines.g, shines.b)) * 6.0));      // stars do not show through lit air
	}
	// Uses the true depth of the sphere, so that a model around it passes behind and in front.
	vec4 at_hit = PROJECTION_MATRIX * VIEW_MATRIX * vec4(CAMERA_POSITION_WORLD + way * min(depth, 1e6), 1.0);
	DEPTH = cover > 0.5 ? at_hit.z / at_hit.w : 0.00001;
	ALBEDO = col * fc_world_light * by_day;
	ALPHA = solid * by_day;
}
