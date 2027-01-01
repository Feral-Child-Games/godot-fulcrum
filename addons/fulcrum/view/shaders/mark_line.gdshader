shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
stencil_mode read, write, compare_not_equal, 2;
// The outline of a marked weapon, with a constant width on the screen. The weapon is drawn several
// times, each moved to another side. The stencil keeps the weapon itself free, and lets each pixel
// be drawn only once.

instance uniform vec4 tone : source_color = vec4(1.0);
instance uniform float open = 1.0;
uniform float wide = 2.0;                   // in pixels, for a screen 1080 pixels high
uniform float dark = 0.0;                   // 1 for the dark border, which makes the outline visible on a white hull

void vertex() {
	float turn = TAU * float(INSTANCE_ID) / 8.0;
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	POSITION.xy += vec2(cos(turn) * VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, sin(turn)) * wide / 540.0 * POSITION.w;
}

void fragment() {
	ALBEDO = mix(tone.rgb, vec3(0.004, 0.007, 0.010), dark);
	ALPHA = mix(1.0, 0.5, dark) * open;
}
