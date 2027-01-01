shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// Shows where a marked weapon can fire: lines of constant width on the screen, and a faint area
// between them. Parts behind the hull are fainter. The mesh holds:
//   UV.x     position along a line that fades out, 0 to 1
//   UV.y     -1 or 1 at the sides of a line, 0 in the area
//   UV2.x    angle from the middle of the arc, 0 to 1, by which it opens
//   NORMAL   direction of the line

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
instance uniform vec4 tone : source_color = vec4(1.0);
instance uniform float open = 1.0;

const float WIDE = 2.4;                     // half the width in pixels at a height of 1080, with the dark border

varying float is_line;
varying float deep;

void vertex() {
	vec4 here = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	is_line = abs(UV.y);
	if (is_line > 0.5) {
		vec4 there = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX + NORMAL * 0.05, 1.0));
		vec2 shape = vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
		vec2 way = normalize((there.xy / there.w - here.xy / here.w) * shape + vec2(1e-7, 0.0));
		here.xy += vec2(-way.y, way.x) / shape * UV.y * (WIDE + 1.0) / 540.0 * here.w;
	}
	POSITION = here;
	deep = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	if (UV2.x > open) {
		discard;
	}
	vec4 there = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_texture, SCREEN_UV).r, 1.0);
	float seen = mix(0.25, 1.0, step(deep, -there.z / there.w + 0.02));
	float off = abs(UV.y) * (WIDE + 1.0);
	float core = 1.0 - smoothstep(0.7, 1.3, off);
	float edge = (1.0 - smoothstep(1.2, WIDE + 1.0, off)) * 0.6;
	float line = max(core, edge) * (1.0 - UV.x * UV.x);
	ALBEDO = mix(tone.rgb, mix(vec3(0.004, 0.007, 0.010), tone.rgb, core / max(core, edge)), step(0.5, is_line));
	ALPHA = mix(0.26 * UV.x * UV.x * UV.x, line, step(0.5, is_line)) * seen;
}
