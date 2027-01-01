shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// The sky for a scene that has its own environment for air and reflections, such as a hall with
// windows.

#include "backdrop.gdshaderinc"

varying vec3 ray;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.000001, 1.0);    // behind everything
	vec4 far = INV_PROJECTION_MATRIX * vec4(VERTEX.xy, 0.5, 1.0);
	ray = (INV_VIEW_MATRIX * vec4(far.xyz / far.w, 0.0)).xyz;
}

void fragment() {
	ALBEDO = backdrop(SCREEN_UV, ray, VIEWPORT_SIZE.y);
}
