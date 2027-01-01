// The map of a planet on the six faces of a cube, in a texture with three columns and two rows.
// Directions are in the axes of the planet, with Z toward the pole that is visible. along_ball()
// has no result at the poles, and in this way the other pole is always on the far side.

vec3 on_face(int face, vec2 at) {            // `at` is 0 to 1 from the upper left, as in a cube map
	vec2 p = at * 2.0 - 1.0;
	if (face == 0) {
		return vec3(1.0, -p.y, -p.x);
	} else if (face == 1) {
		return vec3(-1.0, -p.y, p.x);
	} else if (face == 2) {
		return vec3(p.x, 1.0, p.y);
	} else if (face == 3) {
		return vec3(p.x, -1.0, -p.y);
	}
	return face == 4 ? vec3(p.x, -p.y, 1.0) : vec3(-p.x, -p.y, -1.0);
}

// The inverse. z is the face.
vec3 face_of(vec3 way) {
	vec3 a = abs(way);
	vec3 found;
	if (a.x >= a.y && a.x >= a.z) {
		found = way.x > 0.0 ? vec3(-way.z, -way.y, 0.0) : vec3(way.z, -way.y, 1.0);
		found.xy /= a.x;
	} else if (a.y >= a.z) {
		found = way.y > 0.0 ? vec3(way.x, way.z, 2.0) : vec3(way.x, -way.z, 3.0);
		found.xy /= a.y;
	} else {
		found = way.z > 0.0 ? vec3(way.x, -way.y, 4.0) : vec3(-way.x, -way.y, 5.0);
		found.xy /= a.z;
	}
	return vec3(found.xy * 0.5 + 0.5, found.z);
}

// Returns two directions along the ground at a point.
void along_ball(vec3 way, out vec3 a, out vec3 b) {
	vec3 mid = vec3(way.xy, way.z + 1.0) / max(1.0 + way.z, 0.02);
	a = vec3(1.0, 0.0, 0.0) - way.x * mid;
	b = vec3(0.0, 1.0, 0.0) - way.y * mid;
}

// Rotates around the poles.
vec3 spun(vec3 way, float turn) {
	float c = cos(turn);
	float s = sin(turn);
	return vec3(c * way.x - s * way.y, s * way.x + c * way.y, way.z);
}
