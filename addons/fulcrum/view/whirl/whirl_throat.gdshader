shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// The middle of an FcWhirlBody, where the light of the arms winds inward and mixes to white.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;    // large, soft shapes
uniform float ran = 0.0;
uniform float power = 1.0;
uniform float heat = 0.0;
uniform float wide = 1.0;
uniform vec3 tones[6];
uniform int many = 3;
uniform float turned = 0.0;
uniform float there = 1.0;           // below 1 under a cloak
instance uniform vec3 tint : source_color = vec3(1.0);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float th = atan(p.y, p.x);
	float deep = -log(max(r, 0.02));
	float w = (th - turned) / TAU + deep * (0.32 + 0.25 * heat);
	float n = texture(noise, 2.0 * vec2(w * 1.0, deep * 0.30 + ran * 0.22)).r;
	float f = texture(noise, 2.0 * vec2(w * 2.0 + 0.3, deep * 0.9 + ran * 0.45)).r;
	float which = fract(w) * float(many);
	int at = int(which);
	vec3 tone = mix(tones[at], tones[(at + 1) % many], smoothstep(0.7, 1.0, fract(which)));
	float core = exp(-r * r / (0.030 + 0.10 * heat) * wide);
	float swirl = smoothstep(0.38, 0.75, n * 0.55 + f * 0.45) * smoothstep(1.0, 0.55, r) * (0.35 + 1.0 * exp(-r * 2.0));
	vec3 light = tone * swirl * 1.5 + mix(vec3(1.0, 0.93, 0.80), vec3(1.0), heat) * core * 3.2;
	ALBEDO = light * power * (1.0 + 2.5 * heat) * there * tint;
	ALPHA = clamp(smoothstep(1.0, 0.8, r) * (0.85 - 0.4 * power), 0.0, 1.0) * there;
}
