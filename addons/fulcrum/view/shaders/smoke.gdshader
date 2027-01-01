shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, ambient_light_disabled, skip_vertex_transform;
// Smoke and vapor, lit by the sun and by lights of events.

#define DRIFTS
#include "motes.gdshaderinc"

global uniform vec3 fc_bounce;

varying float thin;

void fragment() {
	float r = length(at);
	int shape = int(kind.x + 0.5);
	vec3 n;
	vec3 glow = tone.rgb * vec3(1.0, 0.3, 0.06) * kind.z * exp(-seconds * 3.0);
	if (shape == 2) {
		// Trail: one piece of what an engine leaves. It burns gold and then red for a fifth of a
		// second, then turns to smoke that spreads and breaks up with age. The pattern depends on
		// the position in space, so the joints between pieces are not visible.
		float lump = texture(noise, world_at.xz / 88.0 + 0.4).r * 0.5 + texture(noise, world_at.xz / 29.0).r * 0.5;
		float beside = aside / half_wide.x;       // not at.y, which would kink where the two ends differ in width
		float across = clamp(1.0 - beside * beside, 0.0, 1.0);
		float eaten = (1.0 - lump) * (0.55 + 1.25 * age);
		// Each piece overlaps the next one and fades there.
		float joint = clamp((1.0 - abs(at.x)) / 0.4615, 0.0, 1.0);
		float heat = exp(-seconds * 9.0);
		// The fire is a thread in the middle, white inside, that gets thinner. It starts as wide as
		// the nozzle and spreads at once, so that it has no square end.
		float off = aside / (half_wide.y * mix(0.35, 0.95, heat) * mix(0.50, 1.0, smoothstep(0.0, 0.035, seconds)));
		float burns = max(1.0 - off * off, 0.0) * smoothstep(0.08, 0.50, heat) * step(0.01, kind.z);
		float dense = smoothstep(eaten - 0.12, eaten + 0.90, across) * tone.a * smoothstep(1.0, 0.25, age) * (1.0 - 0.8 * heat) * smoothstep(0.15, 0.6, lump);
		dense = max(dense, smoothstep(0.0, 0.5, burns) * 0.92);
		// An engine with blue smoke burns blue.
		vec3 fresh = mix(vec3(1.0, 0.36, 0.02), vec3(0.22, 0.55, 1.0), smoothstep(1.2, 1.7, tone.b / max(tone.r, 0.001)));
		glow = mix(vec3(0.55, 0.055, 0.02), fresh, smoothstep(0.25, 0.75, heat)) * heat * kind.z * (0.25 + 1.1 * burns * burns);
		ALPHA = 1.0 - pow(max(1.0 - dense, 0.0001), joint);
		n = normalize(vec3(0.0, beside, sqrt(across) + 0.2));
		thin = 0.45;
	} else {
		vec2 q = at * 0.17 + kind.y * 5.0;
		float lump = texture(noise, q).r * 0.55 + texture(noise, at * 0.42 + kind.yy * 9.0).r * 0.45;
		float slope_x = texture(noise, q + vec2(0.012, 0.0)).r - texture(noise, q - vec2(0.012, 0.0)).r;
		float slope_y = texture(noise, q + vec2(0.0, 0.012)).r - texture(noise, q - vec2(0.0, 0.012)).r;
		float body = 1.0 - r + (lump - 0.5) * mix(0.5, 1.1, age);
		float dense = smoothstep(0.0, mix(0.4, 0.9, age), body);
		ALPHA = dense * tone.a * smoothstep(0.0, 0.08, age) * (1.0 - age) * (shape == 1 ? 0.5 : 1.0);
		n = normalize(vec3(at - vec2(slope_x, slope_y) * 5.0, sqrt(max(1.0 - r * r, 0.05)) + 0.15));
		thin = shape == 1 ? 0.8 : 0.35;
	}
	NORMAL = normalize(TANGENT * n.x + BINORMAL * n.y + NORMAL * n.z);
	ALBEDO = tone.rgb;
	EMISSION = tone.rgb * fc_bounce * 0.7 + glow;
}

void light() {
	float facing = mix(max(dot(NORMAL, LIGHT), 0.0), 0.6, thin);
	if (LIGHT_IS_DIRECTIONAL) {
		// Thin smoke lets light through, so shadows on it have no hard edge.
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * facing * mix(ATTENUATION, 1.0, thin) * 1.1;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * event_falloff(ATTENUATION) * mix(facing, 1.0, 0.3) * 1.6;
	}
}
