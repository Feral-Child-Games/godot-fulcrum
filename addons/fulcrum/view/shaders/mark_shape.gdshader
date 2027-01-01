shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
stencil_mode write, compare_always, 2;
// Draws no color. It writes to the stencil where a marked weapon is visible, for mark_hidden and
// mark_line.

void vertex() {
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	POSITION.z *= 1.002;                    // in front of the weapon itself, which is at the same depth
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
