shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Bright particles. A color turns white only when it is very bright.

#define LEVEL (int(kind.x + 0.5) == 2)
#include "motes.gdshaderinc"

vec3 hot(vec3 c, float bright) {
	return mix(c, vec3(1.0), smoothstep(2.0, 14.0, bright) * 0.7) * bright * 0.62;
}

void fragment() {
	float r = length(at);
	int shape = int(kind.x + 0.5);
	float bright = kind.z;
	vec3 c = vec3(0.0);
	float a = 0.0;
	if (shape == 0) {
		// Spark: a streak with a bright front.
		float across = smoothstep(mix(0.15, 1.0, smoothstep(-1.0, 0.75, at.x)), 0.0, abs(at.y));
		float along = smoothstep(-1.0, 0.7, at.x) * smoothstep(1.0, 0.8, at.x);
		c = hot(tone.rgb, bright * pow(max(1.0 - age, 0.0), 1.5)) * across * along;
	} else if (shape == 1) {
		// Flash: a hard white middle with a ragged, star-shaped edge.
		float angle = atan(at.y, at.x);
		float rays = texture(noise, vec2(angle / TAU * 0.5 + kind.y, kind.y)).g;
		float edge = 0.45 + rays * 0.55;
		float body = smoothstep(edge, edge * 0.25, r);
		c = hot(tone.rgb, bright * (1.0 - age * age)) * body * body;
	} else if (shape == 2) {
		// Flare: a thin horizontal line, like that of a lens at a very bright point.
		float swell = smoothstep(0.0, 0.35, age) * smoothstep(1.0, 0.45, age);
		float fall = max(1.0 - abs(at.x), 0.0);
		c = hot(tone.rgb, bright) * exp(-abs(at.y) * 150.0) * fall * fall * swell;
	} else if (shape == 3) {
		// Ember: a small dot that flickers.
		float flicker = 0.75 + 0.25 * sin(seconds * 40.0 + kind.y * 50.0);
		c = hot(tone.rgb, bright * (1.0 - age) * flicker) * smoothstep(1.0, 0.2, r);
	} else if (shape == 5) {
		// Jet: burning gas from a gun, for a few hundredths of a second.
		float t = clamp(at.x * 0.5 + 0.5, 0.0, 1.0);
		float wide = mix(0.12, 0.85, sqrt(t)) * mix(0.7, 1.1, age);
		float n = texture(noise, vec2(t * 0.35 - seconds * 5.0 + kind.y, at.y * 0.16 + kind.y * 3.0)).g;
		float body = smoothstep(wide, wide * 0.15, abs(at.y)) * smoothstep(1.0, 0.3, t + (n - 0.5) * 0.9 + age * 0.4);
		c = hot(tone.rgb, bright * (1.0 - age) * mix(1.0, 0.3, t)) * body;
	} else if (shape == 6) {
		// Streak: light that stays along the path of something very fast.
		c = hot(tone.rgb, bright * (1.0 - age) * (1.0 - age)) * exp(-at.y * at.y * 6.0) * max(1.0 - at.y * at.y, 0.0);
	} else if (shape == 7) {
		// Glint: a piece of ice that rotates in the sunlight and flashes when a side of it reflects
		// the sun.
		float turn = seconds * (1.3 + 4.2 * fract(kind.y * 17.0)) * (1.0 - 0.45 * age) + kind.y * 60.0;
		float flash = pow(abs(sin(turn)), 22.0);
		float star = exp(-r * r * 26.0) + 0.55 * flash * exp(-abs(at.x * at.y) * 160.0) * max(1.0 - r, 0.0);
		c = mix(tone.rgb, vec3(1.0), 0.8 * flash) * bright * (0.13 + flash) * star * smoothstep(0.0, 0.05, age) * smoothstep(1.0, 0.6, age);
	} else {
		// Halo: a soft, round glow.
		float soft = max(1.0 - r, 0.0);
		c = tone.rgb * bright * soft * soft * (1.0 - age);
	}
	ALBEDO = c;
	ALPHA = a;
}
