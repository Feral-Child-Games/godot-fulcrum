shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

// A beam with strands (FcWoundLance): a white core, and a strand of each color wound around it. It
// lies along Z, in units of its own (FcWoundLance.WIDE) in which it is about 0.17 wide.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;    // large, soft shapes
global uniform float fc_now;
uniform float age = -1.0;            // seconds since it began; below 0 it is not visible
uniform float dies = 0.0;            // 0 while it is fired, 1 when it has faded
uniform float reach = 14.0;          // length
uniform bool ends_on = false;        // if true, it hits something; else it fades at its end
uniform vec3 tones[6];
uniform int many = 3;
varying float s;
varying float side;
varying float kept;                  // share of its light, if it is drawn wider than it is
varying flat float which;
varying flat vec2 own;               // position of a thread in its strand
void vertex() {
	s = UV.x * reach;
	side = UV.y;
	which = round(COLOR.r * 8.0);        // number of the strand, or 6 for the core and 7 for its glow
	own = COLOR.gb;
	float t = max(age, 0.0);
	float turn = s * 5.5 - fc_now * 26.0 + which * TAU / float(many) + (own.x - 0.5) * 1.25 * (0.45 + 0.55 * sin(s * 1.1 + own.y * 40.0));
	float r = which < 5.5 ? (0.034 + 0.030 * smoothstep(0.0, 1.6, s)) * (0.62 + 0.75 * own.y + 0.12 * sin(s * 2.3 - fc_now * 17.0 + own.x * 30.0)) * mix(1.0, 2.6, dies) * smoothstep(0.0, 0.25, s) * (ends_on ? smoothstep(-0.05, 0.45, reach - s) : 1.0) : 0.0;
	vec3 p = vec3(cos(turn) * r, sin(turn) * r, s);
	vec3 q = vec3(cos(turn + 0.05) * r, sin(turn + 0.05) * r, s + 0.05 / 5.5);
	vec3 eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 aside = normalize(cross(q - p, normalize(eye - p)));
	float w = which < 5.5 ? (0.0035 + 0.0045 * own.x * own.y) * mix(1.0, 0.6, dies) : which < 6.5 ? 0.040 * (1.0 - dies * 0.95) * smoothstep(0.0, 0.05, t) * (0.55 + 0.45 * smoothstep(0.0, 0.6, s)) : 0.26 * (1.0 - 0.5 * dies);
	float pixel = length(eye - p) * 2.0 / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	float drawn = max(w, pixel * (which < 5.5 ? 0.9 : 1.6));
	kept = which < 5.5 ? pow(w / drawn, 0.7) : 1.0;
	p += aside * side * drawn;
	VERTEX = (MODELVIEW_MATRIX * vec4(p, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}
void fragment() {
	float t = max(age, 0.0);
	float there = step(0.0, age) * smoothstep(0.0, 0.02, t * 60.0 - s + 2.0);
	float glow;
	vec3 tone;
	if (which < 5.5) {
		tone = tones[int(which + 0.5)];
		float n = texture(noise, 2.0 * vec2(s * 0.22 - fc_now * 3.1 + own.x * 7.0, own.y * 3.0)).r;
		glow = exp(-side * side * 3.0) * (0.7 + 4.2 * smoothstep(0.42, 0.75, n)) * (1.0 - dies);
	} else if (which < 6.5) {
		tone = vec3(1.0, 0.96, 0.88);
		float n = texture(noise, 2.0 * vec2(s * 0.10 - fc_now * 2.4, side * 0.2)).r;
		glow = exp(-side * side * 3.2) * (1.5 + 2.2 * n) * (1.0 - dies);
	} else {
		tone = mix(tones[0], tones[many - 1], 0.5 + 0.5 * sin(s * 5.5 - fc_now * 26.0));
		float n = texture(noise, 2.0 * vec2(s * 0.16 - fc_now * 1.6, side * 0.35)).r;
		glow = exp(-side * side * 5.0) * 0.20 * smoothstep(0.3, 0.75, n) * (1.0 - dies);
	}
	glow *= kept * (ends_on ? 1.0 : smoothstep(0.0, reach * 0.28, reach - s));
	ALBEDO = tone * glow * there;
	ALPHA = clamp(glow * 0.2, 0.0, 0.6) * there;
}
