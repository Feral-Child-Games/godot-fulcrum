shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
// A crack in a hull with stars behind it, or a clean cut with light inside. It is drawn on a strip
// slightly above the hull: u runs across it and v along it. In the vertex colors, red is the width
// of the crack as a share of half the strip, green how far a cut with light opens, and blue is 1 at
// the ends of the strip, where the light fades. The edges are lit, and light falls a short way down
// the walls.

#include "common.gdshaderinc"

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
global uniform float fc_now;
uniform vec3 haze : source_color = vec3(0.37, 0.85, 0.70);
uniform vec3 edge : source_color = vec3(0.72, 1.0, 0.90);
uniform vec3 life = vec3(0.6, 1.0, 1.0);     // brightness of the stars, depth, speed
uniform vec3 cut = vec3(1.0, 0.0, 0.0);      // how ragged its edges are, strength of a line of light at its bottom, how much of that light depends on the engines
uniform float grown = 1.0;                   // units for one unit of the model
uniform float half_wide = 1.0;               // half the width of the strip, in units of the model

// The instance uniforms of the hull, in the same order; see hull.gdshaderinc.
instance uniform vec3 paint : source_color = vec3(0.3, 0.1, 0.06);
instance uniform vec3 tint : source_color = vec3(1.0);
instance uniform vec4 power = vec4(1.0, 1.0, 0.0, 0.0);
instance uniform vec4 heat = vec4(0.0, 4.0, 0.04, 0.13);
instance uniform vec4 mouth : instance_index(6) = vec4(0.0);

#include "cloak.gdshaderinc"

varying vec3 local;

void vertex() {
	local = VERTEX;
}

// Returns the sky behind the crack, which is nearly black. `at` is measured from the camera in
// units, so that the sky stays still on the screen while the hull moves over it.
vec3 other_sky(vec2 at, float t, float pixel) {
	float far = texture(noise, at / 74.0 + vec2(t * 0.0035, -t * 0.0021)).r;
	float thread = texture(noise, at / 41.0 + vec2(far * 0.25, t * 0.0030)).b;
	vec3 seen = haze * haze * vec3(0.010, 0.018, 0.040) + haze * (smoothstep(0.45, 0.95, far) * 0.02 + pow(thread, 4.0) * 0.06);
	for (float sheet = 0.0; sheet < 2.0; sheet++) {
		float size = 1.5 + 1.4 * sheet;
		vec2 p = at / size + vec2(t * 0.010 * (1.0 + sheet), sheet * 7.0);
		vec2 cell = floor(p);
		float pick = hash12(cell + sheet * 31.0);
		if (pick < 0.9 * life.x) {
			float big = pick / (0.9 * life.x);
			float d = length(p - cell - hash22(cell + 3.0) * 0.7 - 0.15) * size;
			float wide = max(0.10 + 0.10 * pow(big, 6.0), pixel * 0.7);
			seen += mix(edge, vec3(1.0), 0.5) * smoothstep(wide, wide * 0.25, d) * (0.10 + 1.5 * pow(big, 5.0)) * (0.75 + 0.25 * sin(t * (0.7 + big) + pick * 40.0));
		}
	}
	return seen;
}

void fragment() {
	float t = fc_now * life.z;
	float ribbon = half_wide * grown;
	float x = (UV.x * 2.0 - 1.0) * ribbon;
	float v = UV.y * grown;
	float pixel = max(fwidth(x), 0.0001);
	// It winds slightly, has ragged edges and slowly changes its width.
	float slow = texture(noise, vec2(v / 60.0, 0.21)).r - 0.5;
	float torn = texture(noise, vec2(v / 21.0, 0.63 + 0.03 * sign(x))).g - 0.5;
	float swell = texture(noise, vec2(v / 90.0 - t * 0.012, 0.87)).r - 0.5;
	x -= slow * ribbon * 0.45 * cut.x;
	float wide = COLOR.r * ribbon * mix(1.0, max(0.80 + 0.9 * torn + 0.9 * swell + 0.05 * sin(t * 0.6 + v * 0.05), 0.12), cut.x);
	float out_by = abs(x) - wide;
	float inside = smoothstep(pixel * 0.8, -pixel * 0.8, out_by);

	// Follow the line of sight down to a wall or the bottom.
	float into = max(dot(VIEW, NORMAL), 0.25);
	float slant = -dot(VIEW, TANGENT) / into;
	float met = (wide - sign(slant) * x) / max(abs(slant), 0.001);
	float bottom = wide * 2.4 * life.y;
	float is_wall = smoothstep(bottom, bottom * 0.85, met);
	float down = clamp(met / max(bottom, 0.001), 0.0, 1.0);
	float layers = texture(noise, vec2(v / 13.0, met * 0.35 / max(grown * 0.02, 0.01))).g;
	vec3 wall = edge * (0.004 + 0.16 * exp(-down * 9.0)) * (0.35 + 1.3 * layers);        // light reaches a short way in

	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 at = here.xz - CAMERA_POSITION_WORLD.xz * 1.02;
	vec3 behind = other_sky(at, t, length(fwidth(at)) * 0.7);
	float wave = texture(noise, vec2(v / 75.0 - t * 0.035, 0.4 + 0.07 * sign(x) * cut.x)).r;
	float pulse = mix(1.0, 0.35 + 1.1 * smoothstep(0.35, 0.80, wave), cut.x);
	vec3 lip = edge * exp(-abs(out_by) / max(ribbon * 0.03, pixel * 0.5)) * pulse;

	vec3 seen = mix(behind, wall, is_wall) + lip * 0.95;       // dim enough not to glow
	// If it is narrower than a pixel, it is a line of light of the same brightness.
	float thin = smoothstep(0.7, 2.2, pixel / max(wide, 0.001));
	seen = mix(seen, edge * 1.3 * pulse, thin * 0.7);
	float halo = exp(-max(out_by, 0.0) / (ribbon * 0.12)) * 0.12 * pulse;
	if (cut.y > 0.0) {
		// A straight cut with light at its bottom, which moves to the side with the angle of the
		// camera. It is steady, brighter with the engines, and ends in a point where the model
		// makes it narrow. Where the model opens it (green), the dark inside is visible. From far
		// away all of it is light.
		float burns = power.y * (1.0 - cut.z * (1.0 - min(power.x, 1.0)));
		vec3 light = edge * burns * mix(0.25, 1.0, smoothstep(0.04, 0.22, COLOR.r));
		float beside = abs(x + clamp(slant, -1.0, 1.0) * wide * 0.6 * life.y);
		float half_line = max(wide * 0.38, pixel * 0.55);
		float core = smoothstep(half_line + pixel * 0.6, half_line - pixel * 0.6, beside);
		vec3 sides = light * (0.02 + 0.16 * exp(-max(beside - half_line, 0.0) / (wide * 0.35)));
		vec3 filled = mix(sides, light * 3.0, core);
		float far = smoothstep(6.0, 4.0, wide / pixel);
		vec3 shut = light * 3.0 * (1.0 - 0.75 * min(x * x / (wide * wide), 1.0));
		seen = mix(seen, mix(filled, mix(seen, shut, far), COLOR.g), cut.y);
		halo = mix(halo, 0.12 * burns * exp(-max(out_by, 0.0) / (ribbon * 0.13)), cut.y);
	}
	halo *= smoothstep(1.0, 0.75, abs(UV.x * 2.0 - 1.0)) * (1.0 - COLOR.b);
	ALBEDO = mix(edge * 0.9, seen, inside);
	ALPHA = max(inside, halo) * smoothstep(0.0, 0.06, COLOR.r);
	if (power.w > 0.0 && not_yet_gone(local, power.w, heat.y) < 0.0) {
		discard;
	}
	if (mouth.xyz != vec3(0.0) && dot(mouth.xyz, here) < mouth.w) {
		discard;
	}
}
