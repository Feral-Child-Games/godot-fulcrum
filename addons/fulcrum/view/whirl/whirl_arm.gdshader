shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

// An arm of light behind a pod of FcWhirlBody, and the light that falls from it into the middle.
// Both are strips that face the camera. The arm follows the circle of its pod for `wind` radians
// and moves outward toward its end. Lengths are in units of their own, in which the pods circle at
// about 0.6: x to starboard, y to the nose, z up. FcWhirlMesh describes the values in the vertices.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;    // large, soft shapes
global uniform float fc_now;
uniform float pod_at = 0.0;          // angle of the pod, in radians
uniform float pod_far = 0.6;         // distance of the pod from the middle
uniform float wind = 3.6;            // length of the arm, in radians
uniform float power = 1.0;
uniform float grown = 1.0;           // share of the arm that is lit, from the pod backward
uniform float heat = 0.0;            // how far the colors change to white, 0 to 1
uniform float drain = 0.0;           // how far the light is drawn in, 0 to 1, from the end of the arm
uniform float loose = 0.0;           // how far it has come loose
uniform float ran = 0.0;             // how far the light has moved along it
uniform float pinch = 1.0;           // factor on the width
uniform vec3 lag = vec3(0.0);        // offset of the end of the arm, which lags when the ship moves
uniform vec3 root : source_color = vec3(1.0, 0.86, 0.5);
uniform vec3 tail : source_color = vec3(1.0, 0.56, 0.14);
uniform vec4 blow = vec4(0.0, 0.0, 0.0, -100.0);
uniform float number = 0.0;
instance uniform vec3 tint : source_color = vec3(1.0);
varying flat vec4 own;
varying flat vec4 more;
varying float u;
varying float side;
varying float shaken;
varying float kept_of;               // share of its light, if it is drawn wider than it is

float drift(float a, float b) { return textureLod(noise, 2.0 * vec2(a, b), 1.0).r * 2.0 - 1.0; }

vec3 way(float q, vec4 o, vec4 m) {
	float th, r, z;
	if (o.x < 2.5) {                                     // 0 veil, 1 thread, 2 mote
		q *= m.x;
		float wide = (0.045 + 0.105 * smoothstep(0.0, 0.30, q)) * pinch;
		th = pod_at - wind * q;
		float out_ = (0.36 + 0.10 * smoothstep(3.0, 9.0, wind)) * pow(q, 0.85) * mix(1.0, 0.75, smoothstep(3.0, 9.0, wind));
		float fray = 1.0 + 1.4 * q * q;
		r = pod_far + out_ + o.y * wide * fray + 0.030 * drift(q * 0.35 - ran * 0.05 + o.w * 3.0, o.w + number) * (0.2 + q * 2.0);
		z = o.z * wide * 0.8 * fray + 0.05 * sin(q * 4.0 + number * 2.0) * q + 0.045 * drift(q * 0.30 + 0.5, o.w * 1.7 + number - fc_now * 0.03) * (0.2 + q * 1.6);
	} else {                                             // 3: light that falls into the middle
		float f = pow(q, 0.9);
		th = pod_at - m.x * (0.55 + 0.13 * wind) * f - o.y * (1.0 - q) * 0.12;
		r = mix(pod_far - 0.03 + o.y * 0.05, 0.030, 1.0 - pow(1.0 - q, 1.25)) + 0.020 * drift(q * 0.4 - ran * 0.08, o.w + number);
		z = 0.02 + (0.150 + o.z * 0.030) * sin(PI * pow(q, 1.5)) - 0.05 * q;
	}
	vec3 p = vec3(cos(th) * r, sin(th) * r, z);
	vec3 off = vec3(drift(q * 0.5 + o.w * 2.0, 0.13 + number), drift(q * 0.5 + o.w * 3.0, 0.43 + number), drift(q * 0.5 + o.w * 5.0, 0.73 + number));
	p += off * loose * (0.35 + 0.9 * q) * 0.55 + vec3(cos(th), sin(th), 0.0) * loose * loose * 0.55;
	return p + lag * q * q * (o.x < 2.5 ? 1.0 : 0.0);
}

void vertex() {
	own = COLOR * vec4(4.0, 2.0, 2.0, 1.0) - vec4(0.0, 1.0, 1.0, 0.0);
	own.x = round(own.x);
	more = CUSTOM0;                                      // length, half width, brightness, place of a mote
	u = UV.x;
	side = UV.y;
	float q = clamp(u, 0.0, 1.0);
	if (own.x == 2.0) {
		q = clamp(fract(more.w - ran * 0.22 * (0.6 + 0.8 * own.w)) + (u - 0.5) * 0.030, 0.0, 1.0);
	}
	vec3 eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 c = way(q, own, more);
	vec3 b = way(min(q + 0.004, 1.0), own, more) - way(max(q - 0.004, 0.0), own, more);
	vec3 look = normalize(eye - c);
	vec3 aside = normalize(cross(b, look));
	float pixel = length(eye - c) * 2.0 / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	float half_ = more.y * (own.x < 0.5 ? pinch * mix(0.55, 1.35, u) * sqrt(max(1.0 - u, 0.0)) : own.x < 2.5 ? 1.0 - 0.8 * u : (0.7 + 0.9 * u) * smoothstep(1.0, 0.86, u));
	float drawn = max(half_, pixel * 1.1);
	kept_of = own.x < 0.5 ? 1.0 : pow(clamp(half_ / drawn, 0.0, 1.0), 0.7);
	c += aside * side * drawn;
	float age = fc_now - blow.w;
	shaken = 0.0;
	if (age > 0.0 && age < 2.5) {
		float d = length(c - blow.xyz);
		float front = age * 1.5;
		shaken = exp(-pow((d - front) / 0.16, 2.0)) * exp(-age * 1.6) + exp(-d * d * 14.0) * exp(-age * 3.5);
		c += normalize(c - blow.xyz + vec3(0.001)) * (0.16 * exp(-d * d * 9.0) * exp(-age * 2.2) * smoothstep(0.0, 0.06, age) + 0.03 * shaken);
	}
	u = own.x == 2.0 ? q : u;
	VERTEX = (MODELVIEW_MATRIX * vec4(c, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	float q = clamp(u, 0.0, 1.0);
	float across = side;
	float body;
	float runs;
	float alive = smoothstep(grown + 0.02, grown - 0.22, q);
	float drained = smoothstep(0.0, 0.25, (1.0 - q) - (drain * 1.35 - 0.15));
	vec3 tone = mix(root, tail, smoothstep(0.02, 0.75, q));
	float bright = more.z;
	if (own.x < 0.5) {
		// A veil: long streaks along the arm, in three layers.
		float s = q * 0.55 + ran * 0.030;
		float a = texture(noise, 2.0 * vec2(s, across * 0.33 + own.w * 4.0)).r;
		float b = texture(noise, 2.0 * vec2(s * 1.7 + ran * 0.05, across * 0.71 + own.w * 7.0 + (a - 0.5) * 0.10)).r;
		float c = texture(noise, 2.0 * vec2(s * 0.5 - 0.3, across * 0.12 + own.w * 9.0)).r;
		float streak = smoothstep(0.42, 0.78, b * 0.62 + a * 0.38);
		body = pow(max(1.0 - across * across, 0.0), 1.6) * (0.22 + 2.4 * streak * streak) * smoothstep(0.25, 0.60, c + 0.12);
		body *= smoothstep(0.0, 0.05, q) * pow(1.0 - q, 1.1);
		// Light that runs up the arm to the pod.
		float w = fract(q * 1.15 + ran * 0.42 + own.w * 0.15);
		runs = pow(w, 6.0) * smoothstep(1.0, 0.94, w);
		body *= 1.0 + 2.6 * runs;
	} else if (own.x < 1.5) {
		float a = texture(noise, 2.0 * vec2(q * 0.8 + ran * 0.05, own.w * 11.0)).r;
		body = exp(-across * across * 3.0) * pow(1.0 - q, 0.75) * (0.25 + 1.1 * smoothstep(0.35, 0.7, a));
		float w = fract(q * 0.9 + ran * (0.45 + 0.3 * own.w) + own.w * 3.0);
		runs = pow(w, 14.0) * smoothstep(1.0, 0.97, w);
		body *= 1.0 + 6.0 * runs;
	} else if (own.x < 2.5) {
		vec2 p = vec2((UV.x - 0.5) * 2.0, across);
		body = exp(-dot(p, p) * 4.0) * pow(1.0 - q, 0.5) * smoothstep(0.0, 0.04, q) * 1.6;
		runs = 0.4;
	} else {
		float a = texture(noise, 2.0 * vec2(q * 0.45 - ran * 0.10, own.w * 5.0 + across * 0.05)).r;
		body = exp(-across * across * 2.6) * (0.30 + 0.70 * q) * smoothstep(0.0, 0.06, q) * smoothstep(1.0, 0.88, q) * (0.25 + 1.1 * smoothstep(0.35, 0.68, a));
		float w = fract(ran * (0.50 + 0.2 * own.w) - q * 0.9 + own.w * 5.0);
		runs = pow(w, 9.0) * smoothstep(1.0, 0.95, w);
		body *= 1.0 + 5.0 * runs;
		tone = root;
		alive = smoothstep(0.0, 0.25, grown * 1.4 - 0.10 - (1.0 - q) * 0.2);
		drained = 1.0 - smoothstep(0.75, 1.0, drain) * (1.0 - q);
	}
	tone = mix(tone, vec3(1.0, 0.97, 0.90), clamp(heat * 0.65 + min(runs, 1.0) * 0.55 + shaken * 0.8, 0.0, 1.0));
	float kept = 1.0;
	if (loose > 0.0) {
		float torn = texture(noise, 2.0 * vec2(q * 1.4, own.w * 6.0 + number)).r;
		kept = smoothstep(loose * 1.15 - 0.10, loose * 1.15 + 0.12, torn + 0.25) * (1.0 - loose * loose) * (1.0 + 0.8 * loose);
	}
	float glow = body * bright * alive * drained * power * kept * (1.0 + 1.6 * heat) + body * shaken * 1.4;
	ALBEDO = tone * glow * kept_of * tint;
	ALPHA = clamp(body * alive * drained * kept * min(power * 2.0, 1.0) * (own.x < 0.5 ? 1.7 : 1.1), 0.0, 0.88) * kept_of;       // it darkens what is behind it, so that it can be seen in front of a bright planet
}
