shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The shield of a ship, on a surface close around the hull (FcHullBoundary). It is invisible until
// it is hit. The shader of the hull draws its light on the plating.

#include "common.gdshaderinc"
#include "blows.gdshaderinc"
#include "shield_looks.gdshaderinc"

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
global uniform float fc_now;

const float CLOSES = 0.3;            // seconds in which a shield like glass collapses or comes back

varying vec3 local;
varying vec3 facing;

// While the whole shield is visible for a moment: the share of that time that has passed, or 1 at
// all other times. When it collapses it closes onto the hull, and when it comes back it opens from
// there.
float closing() {
	vec4 state = told(0);
	float out_since = (fc_now - state.z) / CLOSES;
	float back_since = (fc_now - state.w) / CLOSES;
	return out_since >= 0.0 && out_since < 1.0 ? out_since : (back_since >= 0.0 && back_since < 1.0 ? 1.0 - back_since : 1.0);
}

void vertex() {
	local = VERTEX;
	facing = NORMAL;
	if (row >= 0 && int(told(2).x + 0.5) < SMOOTH) {
		float t = closing();
		VERTEX += NORMAL * told(3).w * 0.02 * (1.0 - t);
	} else if (row >= 0) {
		// It bursts slightly away from the hull when it collapses.
		float since = fc_now - told(0).z;
		VERTEX += NORMAL * told(3).w * (since >= 0.0 && since < 0.9 ? 0.05 * (1.0 - exp(-since * 5.0)) : 0.0);
	}
}

// The small ring and the point from which it opens. `edge` is 1 where the shield is seen edge on.
vec3 ring_light(float edge, float pixel) {
	vec4 state = told(0);
	vec4 own = told(1);
	bool has_lattice = int(told(2).x + 0.5) == LATTICE;
	float long = told(3).w;
	float grain = own.w * exp2(ceil(log2(max(pixel * 5.0 / own.w, 1.0))));        // at least a few pixels
	vec2 cell = cell_of(local.xz / grain + local.y * 0.3);
	float t = closing();
	float glass = 0.0;
	float point = 0.0;
	vec3 marks = vec3(0.0);
	for (int i = 0; i < BLOWS; i++) {
		vec4 place = told(4 + i * 4);
		vec4 how = told(7 + i * 4);
		float done = (fc_now - place.w) / how.y;
		vec4 shot = told(6 + i * 4);
		int kind = int(shot.w + 0.5);
		if (done < 0.0 || done > 1.0 || kind == TRAIL) {
			continue;
		}
		float far = max(how.x * 0.125 + 1.2, pixel * 6.0);
		float d = length(local - place.xyz);
		float age = done * 0.6;
		if (kind == BEAM) {
			// A spot that burns while the beam hits it.
			marks += mix(shot.rgb, vec3(1.0), 0.5) * bell(d / (far * 0.16 + pixel)) * 3.0 * how.z;
			glass += bell((d / far - fract(fc_now * 6.0)) / 0.12) * (1.0 - fract(fc_now * 6.0)) * 0.6 * how.z;
			continue;
		}
		float run = far * (1.0 - exp(-age * (kind == SLUG ? 20.0 : 11.0)));
		float fade = exp(-age * 9.0) * min(how.z, 1.0);
		float ring = bell((d - run) / (far * (kind == SLUG ? 0.06 : 0.10) + 0.5 + pixel * 0.6)) * step(d, far * 1.1);
		float made = has_lattice ? smoothstep(0.10, 0.02, cell.x) + 0.35 * step(0.55, fract(cell.y * 7.0 + age * 9.0)) : 0.45;
		glass += ring * 0.75 * fade + smoothstep(run, run * 0.25, d) * made * 0.55 * fade;
		point += bell(d / sqrt(far * far * 0.018 + 0.6 + pixel * pixel * 2.0)) * exp(-age * 26.0);
		if (kind >= MISSILE && kind <= ROCKET && !fc_simple) {
			// The fire of an explosion lies flat on the shield and fades before the shield does.
			float boil = textureLod(noise, local.xz * 0.42 / (far + 6.0) + place.w, 1.5).g;
			marks += fire_of(smoothstep(age * 3.0, age * 3.0 + 0.8, 1.0 - d / (far * 0.8) + (boil - 0.45) * 2.0) * (1.0 - done)) * exp(-age * 14.0) * 0.6;
		}
	}
	glass *= still_holds(noise, fc_now, local, state.y, long);
	float p = glass * (0.55 + edge * 1.6) + point * 4.0;
	if (t < 1.0) {
		// A wave runs over the shield from the last hit. On a large ship it fades before it is
		// around.
		vec4 last = told(2);
		float off = length(local - last.yzw);
		float runs = max(long * 0.45, 40.0);
		float wave = bell((off / runs - t * 1.3) / 0.35) * exp(-off / runs * 1.2);
		float holds = has_lattice ? step(t, cell.y * 1.1) : 1.0;
		p += (0.10 + edge * 0.9) * wave * (1.0 - t * t) * 1.3 * holds;
	}
	p = min(p, 1.0) + max(p - 1.0, 0.0) * 0.4;       // keeps the ship visible
	return mix(own.rgb * 0.88, mix(own.rgb, vec3(1.0), 0.8), clamp(p * 0.75, 0.0, 1.0)) * p * 1.7 + marks;
}

void fragment() {
	if (row < 0 || fc_now > told(0).x) {
		discard;
	}
	float seen = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float pixel = dot_at(VERTEX, PROJECTION_MATRIX, VIEWPORT_SIZE.y);
	if (int(told(2).x + 0.5) < SMOOTH) {
		ALBEDO = ring_light(pow(seen, 2.5), pixel);
	} else {
		// UV holds how sharp an edge is here, and the distance down to the hull.
		ALBEDO = running_light(noise, fc_now, local, normalize(facing), seen, clamp(UV.x * 1.2, 0.0, 1.0), pixel, false);
	}
}
