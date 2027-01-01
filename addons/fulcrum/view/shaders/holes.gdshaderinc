// Moves smoke, sparks and scraps into the middle of an explosion that collapses. Needs
// common.gdshaderinc, and the global `fc_now`, before it.

// The last row of FcBlowTable holds these explosions: first the position and reach of each, with a
// reach of 0 after the last one, then the start and end of the pull.
global uniform sampler2D fc_blows;
const int HOLES = 96;
const int MOST_HOLES = 8;

// Moves a particle toward them and returns how much of it is left. The other parameters describe
// its own motion. They give its position when the pull began, to test whether it was in reach.
float drawn_in(inout vec3 place, vec3 origin, vec3 velocity, float born, float drag) {
	float left = 1.0;
	for (int i = 0; i < MOST_HOLES; i++) {
		vec4 hole = texelFetch(fc_blows, ivec2(i, HOLES), 0);
		if (hole.w <= 0.0) {
			break;
		}
		vec2 when = texelFetch(fc_blows, ivec2(MOST_HOLES + i, HOLES), 0).xy;
		float from = max(when.x, born);
		if (fc_now <= from || born >= when.y) {
			continue;
		}
		float t = from - born;
		vec3 there = origin + velocity * (drag > 0.001 ? (1.0 - exp(-drag * t)) / drag : t);
		if (distance(there, hole.xyz) < hole.w) {
			float fall = pow(min((fc_now - from) / (when.y - from), 1.0), 3.0);
			place = hole.xyz + about(place - hole.xyz, fall * 1.7) * (1.0 - fall);
			left *= 1.0 - fall;
		}
	}
	return left;
}
