// An asteroid with its own textures, in the light of the sun, the sky and the planets near it.
// Light enters ice and crystal; `lights` holds the color of their inside.

#define WRECK
#include "hull.gdshaderinc"

uniform float clear = 0.0;                      // 1 for ice, 2 for opal
global uniform vec3 fc_haze;                       // color of the gas between the plane and what is far below it
const float GLINT = 0.14;
uniform float haze_depth = 1500.0;              // distance after which most of it is gas, in units

varying float below;                            // distance below the plane
varying vec3 within;                            // light that enters and comes out again, by the direction of the surface
#ifdef FIELD
varying flat vec3 tone;
#else
instance uniform vec3 tone = vec3(1.0);
#endif

void fragment() {
	vec3 bump = texture(normals, UV).xyz * 2.0 - 1.0;
	float blurred = max(1.0 - length(bump), 0.0);    // relief that is too small to see becomes roughness
	bump.z = sqrt(max(1.0 - dot(bump.xy, bump.xy), 0.0));
	NORMAL = normalize(TANGENT * bump.x + BINORMAL * bump.y + NORMAL * bump.z);
	vec3 made_of = texture(surface, UV).rgb;
	float open = texture(hollows, UV).r;
	vec3 across = dFdx(NORMAL);
	vec3 along = dFdy(NORMAL);
	float rough = made_of.g * finish.x;
	ROUGHNESS = clamp(sqrt(rough * rough + blurred + min(0.5 * (dot(across, across) + dot(along, along)), 0.25)), 0.05, 1.0);
	METALLIC = made_of.b * finish.y;
	// Far below, an asteroid is darker and has less contrast.
	float deep = 1.0 - exp(-max(below, 0.0) / haze_depth);
	ALBEDO = texture(picture, UV).rgb * base * tone * (1.0 - 0.72 * deep);
	vec3 gas = mix(vec3(dot(fc_haze, vec3(0.3, 0.5, 0.2))), fc_haze, 0.4);
	EMISSION = gas * deep * 0.22 * (0.35 + 0.65 * open);
	within = vec3(0.0);
	if (clear > 0.0) {
		vec3 inner = texture(lights, UV).rgb * tone * (1.0 - 0.72 * deep);
		if (clear > 1.5) {
			// The flakes in opal flash one by one as the asteroid turns.
			float turn = textureLod(noise, local.xz * 0.45 + local.y * vec2(0.27, 0.19), 3.0).r;
			inner *= 0.35 + 2.2 * pow(0.5 + 0.5 * sin(turn * 16.0 + dot(NORMAL, VIEW) * 8.0), 2.0);
		}
#ifndef FIELD
		// Layers of air under the surface, which move against it as the asteroid turns.
		vec3 inward = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX * vec4(refract(-VIEW, NORMAL, 0.76), 0.0)).xyz;
		vec3 at = local + normalize(inward) * 0.14;
		inner *= 0.45 + 1.3 * smoothstep(0.25, 0.75, texture(noise, at.xz * 0.55 + at.y * vec2(0.31, 0.47)).r);
#endif
		within = min(inner / max(ALBEDO, vec3(0.03)), vec3(12.0));
	}
	if (fc_world_count > 0 && shaded_by <= 0.0) {
		vec3 out_way = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
		vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		EMISSION += ALBEDO * (1.0 - METALLIC * 0.6) * open * planet_shine(at, out_way, normalize(CAMERA_POSITION_WORLD - at));
	}
	AO = open;
	// At the end of its life a piece crumbles.
	if (power.w > 0.0 && texture(noise, local.xz * 0.7 + local.y * 0.3).g < mix(0.12, 0.88, power.w)) {
		discard;
	}
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float facing = dot(NORMAL, LIGHT);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * max(facing, 0.0) * ATTENUATION * fc_sun_strength;
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * within * pow(clamp(facing * 0.55 + 0.45, 0.0, 1.0), 1.6) * mix(ATTENUATION, 1.0, 0.4) * fc_sun_strength;
		// Limits the brightness, so that a flat side does not glow in the sun.
		SPECULAR_LIGHT += LIGHT_COLOR * min(shine(NORMAL, LIGHT, VIEW, mix(vec3(0.04), ALBEDO, METALLIC), ROUGHNESS), vec3(GLINT)) * ATTENUATION * fc_sun_strength;
	} else {
		shade(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION, false, ALBEDO, DIFFUSE_LIGHT, SPECULAR_LIGHT);
	}
}
