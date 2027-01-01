// Moves a part of a hull. FcMovingParts sets the parameters when a movement changes, and computes
// the same positions in _now_at().

instance uniform vec4 move_way = vec4(0.0);     // axis; w is the movement: 1 turns, 2 slides, 3 grows,
                                                // plus 10 without end, 20 back and forth, 30 to a place, 40 random
instance uniform vec4 move_by = vec4(0.0);      // without end: start, rate, start time, seconds to reach that rate (below 0 to run down) | back and forth, random: from, to, phase, seconds | to a place: from, to, start time, seconds
instance uniform vec4 light_by = vec4(0.0);     // x is the mode. 1 blinks, 2 pulses: seconds, phase, share | 3 follows the movement: closed, open, full way
                                                // 4 waves along the part: seconds, phase, waves for each unit of its length
                                                // 5 plus the share of cycles with a signal: seconds, phase, 1 divided by its length

// The part that it rides on, relative to its own origin: the same two values and the origin of that
// part. Then the same for the part that carries that one.
instance uniform vec4 ride_way = vec4(0.0);
instance uniform vec4 ride_by = vec4(0.0);
instance uniform vec3 ride_at = vec3(0.0);
instance uniform vec4 ride2_way = vec4(0.0);
instance uniform vec4 ride2_by = vec4(0.0);
instance uniform vec3 ride2_at = vec3(0.0);

// Moves between 0 and 1 and does not repeat: three cycles whose lengths have no common multiple.
float wandered(float t) {
	return 0.5 + 0.27 * sin(TAU * t) + 0.14 * sin(TAU * t * 0.618034 + 1.9) + 0.09 * sin(TAU * t * 1.754878 + 4.1);
}

float moved(float how, vec4 by) {
	if (how > 40.0) {
		return mix(by.x, by.y, wandered(fc_now / by.w + by.z));
	}
	if (how < 20.0) {
		float since = fc_now - by.z;
		float changes = min(since, abs(by.w));
		float gained = changes * changes / max(2.0 * abs(by.w), 0.0001);
		return by.x + by.y * (by.w < 0.0 ? changes - gained : since - changes + gained);
	}
	if (how < 30.0) {
		return mix(by.x, by.y, 0.5 - 0.5 * cos(TAU * fract(fc_now / by.w + by.z)));
	}
	return mix(by.x, by.y, smoothstep(0.0, 1.0, (fc_now - by.z) / by.w));
}

vec3 round_axis(vec3 v, vec3 axis, float angle) {
	return v * cos(angle) + cross(axis, v) * sin(angle) + axis * dot(axis, v) * (1.0 - cos(angle));
}

void move_once(vec4 way, vec4 how, inout vec3 at, inout mat3 facing) {
	if (way.w < 1.0) {
		return;
	}
	float what = mod(way.w, 10.0);
	float by = moved(way.w, how);
	vec3 axis = way.xyz;
	if (what < 1.5) {
		at = round_axis(at, axis, by);
		facing = mat3(round_axis(facing[0], axis, by), round_axis(facing[1], axis, by), round_axis(facing[2], axis, by));
	} else if (what < 2.5) {
		at += axis * by;
	} else {
		at += dot(axis, axis) > 0.5 ? axis * dot(at, axis) * by : at * by;
	}
}

void move_part(inout vec3 at, inout mat3 facing) {
	move_once(move_way, move_by, at, facing);
	at -= ride_at;
	move_once(ride_way, ride_by, at, facing);
	at += ride_at - ride2_at;
	move_once(ride2_way, ride2_by, at, facing);
	at += ride2_at;
}

// Returns the brightness of the lamps now. `along` is the position on the part, from its origin
// toward the nose.
float lamp_share(float along) {
	if (light_by.x < 0.5) {
		return 1.0;
	}
	if (light_by.x > 4.5) {
		// Now and then a light with a tail runs in from the far end. In between, the part is almost
		// dark.
		float t = fc_now / light_by.y + light_by.z;
		float dice = fract(sin(floor(t) * 12.9898 + light_by.z * 78.233) * 43758.5453);
		float behind = along * light_by.w - (1.1 - 1.5 * fract(t));
		return 0.006 + step(dice, light_by.x - 5.0) * smoothstep(-0.02, 0.01, behind) * exp(-max(behind, 0.0) / 0.09);
	}
	if (light_by.x > 3.5) {
		// Each wave rises fast and fades slowly. They differ slightly in brightness.
		float t = fc_now / light_by.y + light_by.z + along * light_by.w;
		float round_ = 1.0 - fract(t);
		return 0.42 + (1.0 + 0.5 * sin(floor(t) * 2.4)) * smoothstep(0.0, 0.7, round_) * (1.0 - smoothstep(0.82, 1.0, round_));
	}
	if (light_by.x > 2.5) {
		return mix(light_by.y, light_by.z, clamp(moved(move_way.w, move_by) / light_by.w, 0.0, 1.0));
	}
	float t = fract(fc_now / light_by.y + light_by.z);
	if (light_by.x > 1.5) {
		return 1.0 - light_by.w * (0.5 - 0.5 * cos(TAU * t));
	}
	// A lamp lights up in a fifth of a second and fades in twice that, or faster if it has less
	// time. The result is cubed, because the eye sees even a little of a bright light as nearly all
	// of it.
	float swells = max(min(0.2 / light_by.y, 0.5 * min(light_by.w, 1.0 - light_by.w)), 0.0001);
	float glows = smoothstep(0.0, swells, t) * (1.0 - smoothstep(light_by.w, light_by.w + 2.0 * swells, t));
	return glows * glows * glows;
}
