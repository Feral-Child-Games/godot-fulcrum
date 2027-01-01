shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Small steady lamps on the ground that face the camera. Each has a dark area around it, so that it
// is visible by day above a bright cloud.

uniform vec3 tone = vec3(1.0, 0.74, 0.42);
uniform float burning = 1.0;
varying flat float bright;

void vertex() {
	bright = COLOR.r;
	float wide = length(MODEL_MATRIX[0].xyz);
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(VERTEX.xy * wide * 2.6, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float far = length(UV * 2.0 - 1.0) * 2.6;
	float lamp = smoothstep(1.0, 0.55, far);
	float round_it = exp(-far * far * 0.9);
	float shade = smoothstep(2.6, 0.8, far) * 0.4;
	ALBEDO = ((tone * 1.5 + vec3(0.6)) * lamp + tone * round_it * 0.55) * bright * burning;
	ALPHA = clamp(max(lamp, shade), 0.0, 1.0) * burning;
}
