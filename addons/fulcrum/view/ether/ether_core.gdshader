shader_type spatial;
render_mode cull_back;
// The solid core of a ship of light: a small dark body, with slowly moving light inside it at its
// true depth.

#include "ether.gdshaderinc"

uniform vec3 core_colour : source_color = vec3(0.05, 0.05, 0.09);
uniform vec3 core_half = vec3(1.0, 1.0, 5.0);
uniform float breath = 5.0;                  // seconds
global uniform float fc_sun_strength;

varying vec3 local;
varying vec3 eye;
varying vec3 outward;

void vertex() {
	local = VERTEX;
	outward = NORMAL;
	eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

void fragment() {
	// It appears from the nose to the stern before the gas does. When the gas comes loose, it
	// disappears the same way.
	float along = 0.5 - local.z / core_half.z * 0.5;
	float grain = texture(solid, local / core_half.z * 0.11 + state.w).r;
	float whole = min(smoothstep(0.0, 0.5, life.x), 1.0 - (snaps() ? smoothstep(0.0, 0.08, last.y) : smoothstep(0.05, 0.55, last.y))) * uncloaked(-local.z / tail);
	float left_here = whole * 1.5 - along * 0.75 - grain * 0.6;
	if (left_here < 0.0 || this_side((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz) < 0.5) {
		discard;
	}
	vec3 out_way = normalize(outward);
	vec3 look = normalize(local - eye);
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 into = refract(look, out_way, 0.66);
	vec3 inside = vec3(0.0);
	float left = 1.0;
	float scale = core_half.x;
	const int STEPS = 10;
	for (int i = 0; i < STEPS; i++) {
		vec3 p = local + into * scale * 1.7 * (float(i) + 0.5) / float(STEPS);
		vec3 q = p / core_half;
		float deep = 1.0 - dot(q, q);
		if (deep < 0.0) {
			break;
		}
		vec3 drifts = vec3(p.xy, p.z * 0.45) / scale * 0.17 + vec3(0.0, fc_now * 0.006, flow() * 0.05 + state.w * 0.1);
		float vein = texture(rough, drifts).r;
		float cloud = texture(solid, drifts * 0.6 + 0.3).r;
		vein = smoothstep(0.66, 0.96, vein) * smoothstep(0.35, 0.65, cloud);
		float heart = exp(-dot(q * vec3(2.6, 2.6, 1.7), q * vec3(2.6, 2.6, 1.7)));
		vec3 tone = mix(mix(colour, far_colour, smoothstep(0.35, 0.7, cloud)), near_colour, smoothstep(0.15, 0.75, heart + deep * 0.25));
		inside += tone * (vein * 2.6 * smoothstep(0.0, 0.35, deep) + heart * 0.16) * left;
		left *= 0.90;
	}
	float swells = 0.82 + 0.18 * sin(fc_now * TAU / breath);
	ALBEDO = core_colour * tint;
	ROUGHNESS = 0.3;
	EMISSION = inside * 0.42 * swells * (1.0 + 0.7 * min(state.x, 1.0)) * mix(0.25, 1.0, life.y) * steady()
			+ mix(colour, near_colour, 0.25) * pow(edge, 4.0) * 0.30 * life.y;
	// Its edge glows while it appears or disappears.
	EMISSION += near_colour * 0.9 * exp(-left_here * 14.0) * step(whole, 0.99);
	EMISSION *= tint;
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	float reach = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? fc_sun_strength : 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * smoothstep(-0.15, 1.0, facing) * reach * 0.55;
	vec3 halfway = normalize(LIGHT + VIEW);
	float shine = max(dot(NORMAL, halfway), 0.0);
	SPECULAR_LIGHT += mix(LIGHT_COLOR, colour * 2.0, 0.6) / PI * (pow(shine, 40.0) * 0.05 + pow(shine, 8.0) * 0.012) * reach * step(0.0, facing);
}
