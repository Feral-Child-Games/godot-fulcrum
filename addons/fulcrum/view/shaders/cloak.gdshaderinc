// Returns the distance in units to the edge of a cloak that closes over the hull from the bow to
// the stern. Below 0 the point is cloaked. `spot` is the size of a hot spot, from which the length
// of the ship is computed; see FcShipView.
float not_yet_gone(vec3 at, float cloak, float spot) {
	float whole = (abs(spot) - 2.5) / 0.055;
	float torn = (texture(noise, at.xz / (whole * 0.5) + at.y * 0.02).r - 0.5) * 0.16 * whole
			+ (texture(noise, at.xz / 23.0).r - 0.5) * 3.0;
	return whole * (0.62 - 1.24 * cloak) - at.z + torn;
}

// For a destroyed station: returns a value below 0 where the hull is gone, and 0 at the edge of a
// hole. The holes are about a quarter of the station wide and go all the way through.
float left_standing(vec3 at, float spot) {
	vec3 p = at / ((abs(spot) - 2.5) / 0.055);
	return textureLod(noise, p.xz * 0.55 + p.y * 0.3 + 0.13, 0.0).r * 4.4 + textureLod(noise, p.zx * 2.1 + p.y * 1.3, 0.0).r * 1.1
			+ textureLod(noise, p.xz * 9.0 + p.y * 4.0, 0.0).g * 0.22 - 2.62;
}
