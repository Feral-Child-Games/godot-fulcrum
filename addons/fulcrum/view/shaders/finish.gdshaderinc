// The finish of a hull: brushed metal, clear lacquer, a dead black surface, or a color that shifts
// with the angle. Only hulls whose model, ship or faction names a finish use it. See
// FcFinishRecord.
//
// A model can set it for each part in its vertex colors (_FINISH in the file): red is the direction
// of the brushing, 0 to 1 for 0 to 180 degrees from the nose, or 0 for none; green the amount of
// lacquer; blue how dead black it is; alpha the amount of color shift.

uniform bool by_part = false;
uniform vec4 brushed = vec4(0.0, 1.0, 0.0, 0.0);        // amount, distance between streaks in units, direction in radians, ripple of the lacquer
uniform vec4 coated = vec4(0.0, 0.2, 0.0, 0.0);         // lacquer: amount, roughness, color shift, softness
uniform vec3 shift_color : source_color = vec3(1.0);
uniform vec3 deadened = vec3(0.0);                       // how dead black it is, how clearly it reflects planets, how much smoother it is
global uniform vec3 fc_sky_tone;                            // color of the brightest gas in the system
global uniform bool fc_in_port;                             // the ship is in a port, with lamps and walls to reflect
uniform float bend = 0.0;                                // how far flat parts seem to curve, in radians

const float MOST = 0.5;                      // brightness at which highlights level off
const float MOST_FAR = 0.07;                 // the same from far away, where a plate covers only a few pixels
const float LAMPS = 6.0;                     // brightness of the lamps of a port in reflections
const float BOW = 23.0;                      // number of streaks for one wave of that curve

varying vec3 grain_way;                      // direction of the brushing, as seen by the camera; its length is the strength
varying vec4 film;                           // lacquer: amount, roughness, color shift, softness
varying float most;
varying float mute;                          // share of the light that a dead black surface still reflects
varying vec3 film_way;                       // normal of the lacquer, which is smoother than the surface under it

// Returns the tilt of a plate at a point. A perfectly flat plate would be lit all at once or not at
// all. With this, a band of light moves over it as the ship turns. `way` and `aside` are at right
// angles, as seen by the camera.
vec3 lean_of(vec3 at, vec3 along_it, vec3 way, vec3 aside, float seed) {
	float size = BOW * brushed.y;
	float along = dot(at, along_it) / size + seed * 3.7;
	float beside = dot(at, vec3(along_it.z, 0.0, -along_it.x)) / size * 0.8 + seed * 5.3;
	return bend * (way * sin(TAU * along) + aside * 0.4 * sin(TAU * beside));
}

// Returns the highlight on a brushed surface: narrow along the scratches, long across them.
vec3 brushed_shine(vec3 normal, vec3 light, vec3 view, vec3 straight, float rough, vec3 way) {
	float strong = length(way);
	if (strong < 0.01) {
		return shine(normal, light, view, straight, rough);
	}
	vec3 t = way / strong;
	vec3 b = cross(normal, t);
	vec3 halfway = normalize(light + view);
	float nl = max(dot(normal, light), 0.0);
	float nv = max(dot(normal, view), 0.001);
	float nh = max(dot(normal, halfway), 0.0);
	float a = max(rough * rough, 0.004);
	vec2 wide = vec2(mix(a, max(a * 0.7, 0.018), strong), mix(a, 0.38, strong));
	vec3 e = vec3(dot(t, halfway) / wide.x, dot(b, halfway) / wide.y, nh);
	float d = dot(e, e);
	float a2 = a * a;
	float seen = 0.5 / max(nl * sqrt(nv * nv * (1.0 - a2) + a2) + nv * sqrt(nl * nl * (1.0 - a2) + a2), 0.0001);
	vec3 share = straight + (1.0 - straight) * pow(1.0 - max(dot(light, halfway), 0.0), 5.0);
	return share * seen * nl / (PI * wide.x * wide.y * d * d) * mix(1.0, 0.3, strong);
}

// Returns the reflection of the lit side of planets below. It is as sharp as the surface is smooth.
// All positions are in the world.
vec3 mirrored_worlds(vec3 at, vec3 normal, vec3 eye, float rough) {
	vec3 sum = vec3(0.0);
	vec3 back = reflect(-eye, normal);
	for (int i = 0; i < fc_world_count; i++) {
		vec3 to = fc_worlds[i].xyz - at;
		float far = length(to);
		to /= far;
		float share = min(fc_worlds[i].w / far, 0.98);
		float edge = sqrt(1.0 - share * share);
		float day = smoothstep(-0.25, 0.75, dot(fc_toward_sun, -to));
		sum += fc_world_tones[i].rgb * day * smoothstep(edge - 0.06 - rough * 0.9, edge + 0.04 + rough * 0.5, dot(back, to));
	}
	return sum;
}

// Returns the reflection of the lights of a port: rows of lamps above, and lit decks and windows
// all around, low. `back` is the reflected direction.
vec3 mirrored_lamps(vec3 back, float rough) {
	float soft = 0.03 + rough * 0.6;
	float apart = smoothstep(-0.55, 0.05, sin(atan(back.x, back.z) * 9.0));
	float high = smoothstep(0.05 + soft, 0.05, abs(back.y - 0.55)) * (0.35 + 0.65 * apart);
	float low = smoothstep(0.02 + soft * 2.0, 0.02, abs(back.y + 0.04));
	return vec3(0.82, 0.91, 1.0) * high * LAMPS + vec3(1.0, 0.86, 0.68) * low * LAMPS * 0.22;
}
