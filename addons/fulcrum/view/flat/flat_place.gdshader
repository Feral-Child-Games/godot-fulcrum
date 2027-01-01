shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Draws one frame of a sprite sheet.

uniform sampler2D sheet : source_color, filter_linear_mipmap;
uniform vec4 cell = vec4(0.0, 0.0, 1.0, 1.0);

void fragment() {
	vec4 c = texture(sheet, cell.xy + UV * cell.zw);
	ALBEDO = c.rgb * c.a;
	ALPHA = c.a;
}
