// The hull of a ship that is a 3D model. The shaders for hulls and wreckage include it.

#include "common.gdshaderinc"
#include "ions.gdshaderinc"
#include "near.gdshaderinc"

// Marks of hits are drawn on the hull and its moving parts, not on wreckage.
#ifndef WRECK
#define HAS_SPOTS
#endif

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D picture : source_color, repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform bool has_picture = false;            // the model has a color texture
uniform vec3 base : source_color = vec3(1.0);
uniform bool has_surface = false;            // the model has textures for its material
uniform sampler2D normals : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
uniform sampler2D surface : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;    // green: roughness, blue: metal
uniform sampler2D hollows : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;    // red: ambient occlusion
uniform sampler2D lights : source_color, repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec4 finish = vec4(0.8, 0.0, 1.0, 1.0);  // roughness, metal, strength of the normal map, strength of the occlusion
uniform vec4 sheen = vec4(0.0);              // color of the light at edges that face away, as on wet hide, and how narrow they are; 0 for none
uniform vec3 lit = vec3(0.0);                // strength and color of its lamps
uniform bool is_stone = false;               // the rock of a station: it does not glow, and has no holes when the station is destroyed
uniform bool lit_by_engine = false;          // its lights follow the engine, not the lamps
uniform vec2 calm_from = vec2(0.14, 0.42);   // size of a pixel in units at which detail begins to fade, and at which it is gone
global uniform float fc_now;
global uniform float fc_sun_strength;
uniform float shaded_by = 0.0;               // radius of the planet that it circles, which can hide the sun
global uniform vec3 fc_toward_sun;
global uniform mat4 fc_worlds;                  // planets below, one in each column: center and radius
global uniform mat4 fc_world_tones;             // color of the light that each reflects from its day side
global uniform int fc_world_count;

instance uniform vec3 paint : source_color = vec3(0.3, 0.1, 0.06);
instance uniform vec3 tint : source_color = vec3(1.0);
instance uniform vec4 power = vec4(1.0, 1.0, 0.0, 0.0);   // engine, lamps, ion charge, cloak; the last is below 0 for a destroyed station
instance uniform vec4 heat = vec4(0.0, 4.0, 0.04, 0.13);   // glow of the hull before it explodes, below 0 for light that is not fire; a measure of its length for the cloak, below 0 if its marks glow in that light too; shares of red and green in that light, the rest is blue
#ifdef MOVES
#include "moves.gdshaderinc"
#endif
#ifdef HAS_SPOTS
#include "blows.gdshaderinc"
#include "shield_looks.gdshaderinc"
#endif

varying vec3 local;

// Returns where the light of a reactor shows: a soft glow along a few long seams.
float leaking() {
	float off = abs(texture(noise, local.xz / 74.0 + local.y * 0.03).r - 0.5);
	float soft = smoothstep(0.13, 0.0, off);
	return 0.10 + 0.55 * soft * soft + 0.95 * smoothstep(0.022, 0.0, off);
}

#ifdef WRECK
// Returns the glow of a break after some time: red after two seconds, black after ten. A grown hull
// is not hot; its own light goes out instead, in each piece at its own rate.
vec3 cooling_of(float hot, float since) {
	if (heat.x < 0.0) {
		if (heat.x < -1.7) {
			return hue_of(heat.zw) * hot * 1.7 * exp(since * heat.x * 1.6);       // light that only fell on it ends soon
		}
		return hue_of(heat.zw) * hot * smoothstep(0.0, 0.35, since) * (0.55 * exp(since * heat.x * 1.6) + 0.22 * exp(since * heat.x * 0.4));
	}
	return vec3(3.0, 1.9, 0.75) * hot * exp(-since * 2.2) + vec3(0.95, 0.18, 0.008) * hot * exp(-since * 0.75)
			+ vec3(0.35, 0.028, 0.0) * hot * exp(-since * 0.22);
}
#endif

// Returns the color of the hull. `many` is the number of pixels for each texel, and `near` is above
// 0 if the texture is too coarse for the camera.
vec4 hull_colour(vec4 zone, vec2 uv, float calm, float many, float near, out vec3 glow) {
	glow = vec3(0.0);
	vec3 c = zone.rgb;
	if (has_picture) {
		c = texture(picture, uv, calm * 1.4).rgb;
		if (near > 0.0) {
			c = mix(c, crisply(picture, uv, many), near);
		}
		c *= base;
	} else {
		c = pow(c, vec3(2.2));
		if (zone.a > 0.7 && zone.a < 0.9) {
			c = paint * mix(0.75, 1.0, smoothstep(0.05, 0.6, c.r));
		}
		// Plates: seams, and slight differences in brightness.
		vec2 plate = uv / vec2(5.0, 8.0);
		plate.y += floor(plate.x) * 0.37;
		vec2 width = fwidth(plate);
		vec2 edge = min(fract(plate), 1.0 - fract(plate));
		float seam = 1.0 - min(smoothstep(0.0, 0.04 + width.x, edge.x), smoothstep(0.0, 0.03 + width.y, edge.y));
		float fine = clamp(1.0 - max(width.x, width.y) * 1.6, 0.0, 1.0);
		c *= 1.0 - 0.38 * seam * fine;
		c *= 0.93 + 0.14 * hash12(floor(plate)) * fine;
	}
	float wear = texture(noise, local.xz / 60.0 + local.y * 0.02).r;
	c *= 0.86 + 0.28 * wear;
	c *= tint;

#ifdef HAS_SPOTS
	vec4 hurt = wounds(noise, fc_now, local * mounted.w + mounted.xyz, length(fwidth(local)) * 0.7 * mounted.w, vec4(hue_of(heat.zw), heat.y < 0.0 ? 1.0 : 0.0));
	c = mix(c, vec3(0.012, 0.010, 0.012), hurt.a * 0.85);
	glow += hurt.rgb;
#endif
	// Fire inside the hull shows through its cracks.
	float cracks = smoothstep(0.045, 0.0, abs(texture(noise, local.xz / 58.0 + local.y * 0.03).r - 0.5))
			+ 0.8 * smoothstep(0.035, 0.0, abs(texture(noise, local.xz / 27.0 + 0.4).r - 0.5)) * smoothstep(0.45, 0.7, wear);
	glow += is_stone ? vec3(0.0) : heat.x < 0.0 ? cold_glow_of(-heat.x * leaking(), hue_of(heat.zw)) : glow_of(heat.x * (0.12 + 1.3 * min(cracks, 1.0)));

	if (!has_picture) {
		if (zone.a > 0.5 && zone.a < 0.7) {
			glow += vec3(1.0, 0.78, 0.45) * 1.3 * power.y;
		} else if (zone.a < 0.5) {
			glow += vec3(0.8, 0.85, 1.0) * 5.0 * power.x;
		}
	}
	if (power.z > 0.0) {
		glow += ion_arcs(noise, fc_now, local.xz + local.y * 0.7, power.z);
	}
	return vec4(c, 1.0);
}

// Returns the highlight of the sun on paint or metal.
vec3 shine(vec3 normal, vec3 light, vec3 view, vec3 straight, float rough) {
	vec3 halfway = normalize(light + view);
	float nl = max(dot(normal, light), 0.0);
	float nv = max(dot(normal, view), 0.001);
	float nh = max(dot(normal, halfway), 0.0);
	float a2 = pow(max(rough, 0.05), 4.0);
	float bump = nh * nh * (a2 - 1.0) + 1.0;
	float seen = 0.5 / max(nl * sqrt(nv * nv * (1.0 - a2) + a2) + nv * sqrt(nl * nl * (1.0 - a2) + a2), 0.0001);
	vec3 share = straight + (1.0 - straight) * pow(1.0 - max(dot(light, halfway), 0.0), 5.0);
	return share * a2 / (PI * bump * bump) * seen * nl;
}

// Returns the light of the planets below, which also reaches the sides and the underside and is
// reflected at edges. `normal` and `eye` are in the world.
vec3 planet_shine(vec3 at, vec3 normal, vec3 eye) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < fc_world_count; i++) {
		vec3 to = fc_worlds[i].xyz - at;
		float far = length(to);
		to /= far;
		float share = fc_worlds[i].w / far;
		share *= share;
		// Share of the visible half that is in sunlight.
		float day = smoothstep(-0.35, 0.75, dot(fc_toward_sun, -to));
		float facing = clamp(dot(normal, to) * 0.62 + 0.38, 0.0, 1.0);
		float glance = pow(clamp(1.0 - dot(normal, eye), 0.0, 1.0), 3.0);
		sum += fc_world_tones[i].rgb * share * day * (facing * facing + glance * 0.55 * smoothstep(-0.6, 0.4, dot(normal, to)));
	}
	return sum;
}

// Returns how much sunlight reaches a point. `out_from` is its position relative to the center of
// the planet that it circles.
float past_planet(vec3 out_from) {
	if (shaded_by <= 0.0) {
		return 1.0;
	}
	float back = dot(out_from, fc_toward_sun);
	return back > 0.0 ? 1.0 : smoothstep(0.985, 1.005, length(out_from - fc_toward_sun * back) / shaded_by);
}

void shade(vec3 normal, vec3 light, vec3 view, vec3 colour, float reach, bool sun, vec3 albedo, inout vec3 diffuse, inout vec3 specular) {
	float facing = dot(normal, light);
	if (sun) {
		diffuse += colour / PI * max(facing, 0.0) * reach * fc_sun_strength;
		vec3 halfway = normalize(light + view);
		specular += colour / PI * pow(max(dot(normal, halfway), 0.0), 24.0) * reach * 0.18 * step(0.0, facing);
	} else {
		diffuse += colour / PI * event_falloff(reach) * mix(max(facing, 0.0), 1.0, 0.25) * 1.9;
	}
}
