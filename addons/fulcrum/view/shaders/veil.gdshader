shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never, depth_test_disabled, skip_vertex_transform;
// Thin gas between the camera and the ships, in a nebula or storm. It covers at most a fifth of the
// light behind it, so that ships stay visible.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 colour;
uniform vec3 lit;
uniform float amount = 0.0;
uniform vec4 light_spots[16];
uniform vec3 light_colours[16];
uniform int light_count = 0;
global uniform float fc_now;

varying vec3 ray;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
	vec4 far = INV_PROJECTION_MATRIX * vec4(VERTEX.xy, 0.5, 1.0);
	ray = (INV_VIEW_MATRIX * vec4(far.xyz / far.w, 0.0)).xyz;
}

float wisps(vec3 eye, float height, float wide, vec2 shift) {
	vec2 p = eye.xz + ray.xz * ((eye.y - height) / -ray.y) + shift;
	float broad = texture(noise, p / wide).r;
	float torn = texture(noise, p / wide * 3.1 + broad * 0.3).r;
	return smoothstep(0.50, 0.86, broad * 0.6 + torn * 0.45);
}

void fragment() {
	float g = wisps(CAMERA_POSITION_WORLD, 90.0, 900.0, vec2(fc_now * 4.0, fc_now * 1.5)) * 0.6 + wisps(CAMERA_POSITION_WORLD, 190.0, 640.0, vec2(-fc_now * 3.0, fc_now * 5.0) + 400.0) * 0.5;
	float a = min(g * amount * 0.30, 0.20);
	vec3 way = normalize(ray);
	vec3 lit_up = vec3(0.0);
	for (int i = 0; i < light_count; i++) {
		vec3 to = light_spots[i].xyz - CAMERA_POSITION_WORLD;
		float off = length(to - way * dot(to, way)) / light_spots[i].w;
		lit_up += light_colours[i] * pow(max(1.0 - off, 0.0), 1.7);
	}
	ALBEDO = mix(colour, lit, g * 0.5) * a + lit_up * a * 1.4;
	ALPHA = a;
}
