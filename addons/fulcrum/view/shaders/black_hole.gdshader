shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// A wormhole that bends light. Each pixel follows a ray backward through curved space, with the
// equation for light around a mass that does not rotate. The far side of the glowing disk is
// therefore visible above and below the hole, and a thin ring of light surrounds the dark middle.
// The backdrop bends the sky behind it, and FcPull the picture beside it; this shader corrects for
// the second. Lengths are in radii of the hole.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
global uniform float fc_now;
uniform float hole = 9.0;                    // radius in units
uniform vec3 axis = vec3(0.0, 1.0, 0.15);    // axis of the disk, as seen by the camera: right, up, toward the camera
uniform vec3 hot : source_color = vec3(1.0);
uniform vec3 cool : source_color = vec3(0.3, 0.6, 1.0);
uniform float bright = 3.0;
uniform float beams = 0.5;                   // how much brighter the approaching side of the disk is; 1 is physically correct
uniform bool fine = true;                    // uses four rays for each pixel of the ring of light

uniform float bends = 1.0;                   // how strongly FcPull moves the picture now

#include "beside_hole.gdshaderinc"

const float HALO = 5.5;                      // as in FcBlackHole
const float WIDE = 11.0;                     // half the width of the quad, as in FcBlackHole
const float FAR = 14.0;                      // distance from which a ray is followed
const float INNER = 2.7;
const float OUTER = 9.6;
const int STEPS = 150;

varying flat vec3 middle;
varying vec3 there;

void vertex() {
	middle = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	there = middle + vec3(VERTEX.xy * WIDE * hole, 0.0);
	VERTEX = there;
	POSITION = PROJECTION_MATRIX * vec4(there, 1.0);
	// The quad leans toward the camera, so without this its near side would hide ships above it.
	vec4 deep = PROJECTION_MATRIX * vec4(there + normalize(there) * WIDE * hole * 0.6, 1.0);
	POSITION.z = deep.z / deep.w * POSITION.w;
}

// Returns the density of the gas in the disk. Its streaks move faster on the inside. Two copies
// take turns, so that the streaks are never wound up too far.
float gas(float turn, float r) {
	float quick = 2.4 * pow(r, -1.5);
	float a = fract(fc_now / 16.0);
	float b = fract(a + 0.5);
	// Each copy starts at a new place in the noise.
	vec2 anew = fract(vec2(floor(fc_now / 16.0), floor(fc_now / 16.0 + 0.5) + 0.31) * vec2(0.6180, 0.7549));
	vec2 one = vec2((turn - quick * (a - 0.5) * 16.0) / TAU, r + anew.x * 40.0);
	vec2 two = vec2((turn - quick * (b - 0.5) * 16.0) / TAU + 0.37, r + anew.y * 40.0);
	float first = texture(noise, one * vec2(2.0, 0.21)).r * 0.6 + texture(noise, one * vec2(4.0, 0.83)).r * 0.4;
	float second = texture(noise, two * vec2(2.0, 0.21)).r * 0.6 + texture(noise, two * vec2(4.0, 0.83)).r * 0.4;
	float thick = smoothstep(0.28, 0.72, mix(first, second, abs(a - 0.5) * 2.0));
	// Streaks slowly get thinner and brighter.
	float slow = texture(noise, vec2(turn / TAU + fc_now * 0.0031, r * 0.045 - fc_now * 0.0067)).r * 0.6 + texture(noise, vec2(turn / TAU * 2.0 - fc_now * 0.0053, fc_now * 0.0113)).r * 0.4;
	return thick * mix(0.55, 1.45, smoothstep(0.25, 0.75, slow));
}

// Returns the light along a ray through a point of the quad, and how much it hides what is behind
// it.
vec4 follow(vec3 at_view, vec3 n, vec3 right, vec3 ahead) {
	vec3 look = normalize(at_view);
	vec3 plain = (at_view - middle) / hole;
	vec3 p = plain - look * FAR;
	vec3 v = look;
	vec3 swing = cross(p, v);
	float turning = dot(swing, swing);
	float side = dot(p, n);
	vec3 light = vec3(0.0);
	float open = 1.0;
	for (int i = 0; i < STEPS; i++) {
		float r2 = dot(p, p);
		float r = sqrt(r2);
		if (r < 1.01 || open < 0.01) {
			return vec4(light, 1.0);
		}
		if (r > FAR * 1.05 && dot(p, v) > 0.0) {
			break;
		}
		float step_by = max(r * mix(0.10, 0.17, smoothstep(3.0, 8.0, r)), 0.05);
		v += -1.5 * turning * p / (r2 * r2 * r) * step_by;
		vec3 q = p + v * step_by;
		float other = dot(q, n);
		if (side * other < 0.0) {
			vec3 hit = mix(p, q, side / (side - other));
			float at = length(hit);
			if (at > INNER && at < OUTER) {
				float thick = gas(atan(dot(hit, ahead), dot(hit, right)), at);
				float edge = smoothstep(INNER, INNER + 0.35, at) * smoothstep(OUTER, OUTER * 0.55, at);
				float heat = pow(INNER / at, 1.7);
				float speed = 0.62 * sqrt(1.0 / (at - 1.0));
				float nearer = dot(cross(n, hit / at), -normalize(v));
				float beam = sqrt(1.0 - speed * speed) / (1.0 - speed * nearer);
				vec3 glow = mix(cool, hot, smoothstep(0.12, 0.85, heat * (0.6 + 0.6 * thick)));
				float cover = edge * (0.45 + 0.55 * thick);
				light += open * cover * glow * bright * heat * (0.30 + 1.25 * thick) * mix(1.0, beam * beam * beam, beams);
				open *= 1.0 - 0.92 * cover;
			}
		}
		side = other;
		p = q;
	}
	return vec4(light, 1.0 - open);
}

void fragment() {
	vec2 off = there.xy - middle.xy;
	float before = max(length(off) / (hole * HALO), 0.001);
	vec3 at = middle + vec3(off * seen_at(before, bends) / before, 0.0);      // the position at which FcPull shows this pixel
	float aside = length(at.xy - middle.xy) / hole;
	float seen = smoothstep(WIDE, WIDE * 0.86, aside);
	if (seen <= 0.0) {
		discard;
	}
	vec3 n = normalize(axis);
	vec3 right = normalize(cross(n, vec3(0.0, 0.0, 1.0)));
	vec3 ahead = cross(n, right);
	// The ring of light is thinner than a pixel, so it needs four rays for each.
	vec4 seen_there;
	if (fine && aside > 2.1 && aside < 3.3) {
		vec3 across = dFdx(at) * 0.25;
		vec3 down = dFdy(at) * 0.25;
		seen_there = (follow(at + across * 0.5 + down * 1.5, n, right, ahead) + follow(at - across * 1.5 + down * 0.5, n, right, ahead)
				+ follow(at + across * 1.5 - down * 0.5, n, right, ahead) + follow(at - across * 0.5 - down * 1.5, n, right, ahead)) * 0.25;
	} else {
		seen_there = follow(at, n, right, ahead);
	}
	ALBEDO = seen_there.rgb * seen;
	ALPHA = seen_there.a * seen;
}
