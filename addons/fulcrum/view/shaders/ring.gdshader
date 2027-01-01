shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A flat ring of fire that runs outward.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
global uniform float fc_now;
instance uniform vec4 times = vec4(0.0, 1.0, 0.0, 100.0);      // start time, life, number, reach
instance uniform vec3 tone = vec3(1.0, 0.5, 0.2);

varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	float age = clamp((fc_now - times.x) / times.y, 0.0, 1.0);
	float r = length(at);
	float turn = atan(at.y, at.x) / TAU;
	// A thread of fire. In the direction in which the hull broke open it is thick, bright and
	// farther out, with flames behind it. Elsewhere it is thin and breaks up soon.
	float waver = textureLod(noise, vec2(turn * 2.0 + times.z, 0.3 + age * 0.12), 0.0).r;
	float drift = textureLod(noise, vec2(turn * 2.0 + times.z, 0.3 + age * 0.12), 3.0).r;     // the same without fine detail, for a smooth front
	float fine = textureLod(noise, vec2(turn * 7.0 + times.z, 0.6 - age * 0.3), 0.0).r;
	float tongues = textureLod(noise, vec2(turn * 13.0 + times.z, r * 1.6 - age * 1.1), 0.0).r;
	float blown = (turn - times.z * 3.0 + (drift - 0.5) * 0.35) * TAU;
	float push = 0.40 + 0.46 * cos(blown) + 0.24 * cos(blown * 2.0 + 1.7 + times.z * 9.0);
	float force = clamp(push, 0.0, 1.0);
	force *= smoothstep(0.20, 0.62, fine * 0.75 + force * 0.45);
	// The front depends only on the smooth value, or it would have notches where parts are missing.
	float run = mix(0.12, 0.90, sqrt(age)) * (0.94 + 0.09 * smoothstep(-0.30, 1.10, push)) + (drift - 0.5) * 0.10 + (fine - 0.5) * 0.014;
	float pixel = fwidth(r);
	float wide = mix(0.0050, 0.0030, age) * (0.25 + 2.9 * force * (0.4 + fine));
	float off = r - run;
	float front = exp(-off * off / ((wide + pixel) * (wide + pixel)));
	float behind = exp(-max(-off, 0.0) / (0.012 + 0.10 * tongues * force)) * step(off, 0.0) * smoothstep(0.30, 0.68, tongues);
	float torn = smoothstep(age * 1.25 - 0.30, age * 1.25 + 0.02, waver * 0.40 + fine * 0.45 + force * 0.42);
	float fade = (1.0 - age) * smoothstep(0.0, 0.06, age);
	vec3 fire = mix(vec3(0.70, 0.13, 0.008), vec3(1.9, 0.72, 0.04), front * (1.0 - age) * (0.25 + force));
	ALBEDO = (fire * front * (0.22 + 1.15 * force) + tone * vec3(1.0, 0.62, 0.22) * behind * force * 0.60) * torn * fade;
}
