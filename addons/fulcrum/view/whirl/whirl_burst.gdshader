shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

// The burst when an FcWhirlBody dies: threads of light that wind outward, slow down and fade.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;    // large, soft shapes
uniform float age = -1.0;
uniform vec3 tones[6];
uniform int many = 3;
instance uniform vec3 tint : source_color = vec3(1.0);
varying float u;
varying float side;
varying flat vec4 own;
void vertex() {
	own = COLOR;                                         // arm, angle, speed, height
	u = UV.x;
	side = UV.y;
	float t = max(age, 0.0);
	float head = (1.0 - exp(-t * 1.1)) * (0.9 + 1.7 * own.z);
	float long_ = 0.10 + (0.35 + 0.6 * own.y) * exp(-t * 0.8) * smoothstep(0.0, 0.35, t);
	vec3 p[2];
	for (int i = 0; i < 2; i++) {
		float r = max(head - long_ * (u + float(i) * 0.02), 0.02);
		float th = own.y * TAU + 1.5 * log(r + 0.12) + 0.10 * (textureLod(noise, 2.0 * vec2(r * 0.10, own.y * 3.0), 3.0).r - 0.5);
		p[i] = vec3(cos(th) * r, sin(th) * r, (own.w - 0.5) * r * (0.5 + 0.8 * own.z));
	}
	vec3 eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 aside = normalize(cross(p[1] - p[0], normalize(eye - p[0])));
	float pixel = length(eye - p[0]) * 2.0 / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	vec3 at = p[0] + aside * side * max(0.0030 * (0.4 + own.w) * (1.2 - u), pixel * 0.9);
	VERTEX = (MODELVIEW_MATRIX * vec4(at, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}
void fragment() {
	float t = max(age, 0.0);
	vec3 tone = tones[int(own.x * float(many))];
	float fades = exp(-t * (0.9 + 1.3 * own.z)) * step(0.0, age) * smoothstep(3.6, 2.4, t);
	float glow = exp(-side * side * 3.0) * pow(1.0 - clamp(u, 0.0, 1.0), 1.5) * smoothstep(0.0, 0.03, u) * fades * (1.5 + 5.0 * own.w * own.w);
	ALBEDO = mix(tone, vec3(1.0, 0.96, 0.9), exp(-t * 4.0) * 0.7) * glow * tint;
	ALPHA = 0.0;
}
