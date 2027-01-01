shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
stencil_mode read, write, compare_not_equal, 2;
// The part of a marked weapon that is behind something else, hatched.

instance uniform vec4 tone : source_color = vec4(1.0);
instance uniform float open = 1.0;

void fragment() {
	float unit = VIEWPORT_SIZE.y / 1080.0;
	float across = fract((FRAGCOORD.x + FRAGCOORD.y) / (7.0 * unit));
	float line = 1.0 - smoothstep(0.12, 0.26, abs(across - 0.5));
	ALBEDO = tone.rgb;
	ALPHA = (0.10 + 0.42 * line) * open;
}
