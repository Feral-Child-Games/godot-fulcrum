// How the finished picture around a wormhole, with its ships and rocks, is moved straight away from
// the middle of the hole. pull.glsl does that. black_hole.gdshader and backdrop.gdshader use the
// same functions to correct for it, because the light that they draw is bent already.
// Godot does not know that pull.glsl includes this file. After a change here, delete
// .godot/imported/pull.glsl-* and import again.

// Returns how far a point is moved. `s` is its distance from the middle, where 1 is the end of the
// hole's own arcs. Points inside that do not move. `hard` is the strength, 0 to 1.2.
float drawn_out(float s, float hard) {
	return 0.22 * hard * smoothstep(1.0, 1.6, s) * (1.0 - smoothstep(1.6, 3.0, s));
}

// Returns the distance at which a point at the distance `s` is seen afterwards.
float seen_at(float s, float hard) {
	float to = s;
	for (int i = 0; i < 10; i++) {
		to = s + drawn_out(to, hard);
	}
	return to;
}
