shader_type spatial;
// What is left of a ship after its shell is gone: bone around a steel frame. The vertices hold how
// much of each color is visible (red, green, blue), how open to the sky the point is (alpha), how
// much light is left in it (UV.x) and how far it bends (UV.y). UV2 holds half the thickness of the
// bone here and at the thickest place of its limb, and TANGENT the direction to its middle.

#define WRECK
#include "hull.gdshaderinc"

instance uniform float broke = 0.0;         // time at which the shell came off
varying vec3 facing;
varying float sunlit;
varying float left;                         // share of its thickness that is left, 1 to 0

void vertex() {
	local = VERTEX;
	facing = NORMAL;
	// It springs open once, slightly too far, and settles.
	float since = max(fc_now - broke, 0.0);
	float opened = 1.0 - exp(-since * 2.4) * cos(since * 6.0);
	float size = (abs(heat.y) - 2.5) / 0.055;
	VERTEX += vec3(VERTEX.x < 0.0 ? -0.055 : 0.055, 0.022, 0.0) * size * opened * UV.y;
	// At the end of its life it gets thinner until it is gone, thin ends first.
	float wasted = min(UV2.y * pow(clamp(power.w, 0.0, 1.0), 1.5), UV2.x);
	VERTEX -= TANGENT * wasted;
	left = UV2.x > 0.0 ? 1.0 - wasted / UV2.x : 1.0;
}

void fragment() {
	// At an edge, the graphics card can read beyond the triangle. A value slightly below 0 would
	// flash.
	vec3 share = clamp(COLOR.rgb, 0.0, 1.0);
	float open = clamp(COLOR.a, 0.0, 1.0);
	vec3 outward = dot(facing, facing) > 0.0001 ? facing : vec3(0.0, 1.0, 0.0);
	float pixel = length(fwidth(local)) * 0.7;      // size of a pixel in units
	vec4 grain = laid_on(noise, local, outward, 15.0);
	vec4 drift = laid_on(noise, local, outward, 46.0);
	ALBEDO = base * share * (0.72 + 0.56 * drift.r) * mix(1.0, 0.78 + 0.44 * grain.g, smoothstep(0.5, 0.1, pixel) * (1.0 - finish.y)) * mix(0.35, 1.0, open);
	// Fine grooves, while a pixel is small enough to show them.
	vec3 across = dFdx(VERTEX);
	vec3 along = dFdy(VERTEX);
	vec3 r1 = cross(along, NORMAL);
	vec3 r2 = cross(NORMAL, across);
	float area = dot(across, r1);
	float deep = 0.045 * (1.0 - 0.8 * finish.y) * smoothstep(0.35, 0.08, pixel);       // metal is smoother
	if (deep > 0.0 && abs(area) > 0.0) {
		NORMAL = normalize(NORMAL - (r1 * dFdx(grain.g) + r2 * dFdy(grain.g)) / area * deep);
	}
	across = dFdx(NORMAL);
	along = dFdy(NORMAL);
	float rough = finish.x * mix(0.60 + 0.9 * smoothstep(0.35, 0.65, drift.g), 0.9 + 0.2 * drift.r, finish.y);    // bone is partly wet; steel is even
	ROUGHNESS = clamp(sqrt(rough * rough + min(0.5 * (dot(across, across) + dot(along, along)), 0.25)), 0.12, 1.0);
	METALLIC = finish.y;
	AO = open;
	// Its own light lasts longest inside the joints.
	float embers = smoothstep(0.40, 0.75, texture(noise, local.xz / 13.0 + local.y * 0.07).g);
	EMISSION = cooling_of(UV.x * UV.x * (0.25 + 1.5 * embers) * 2.6, max(fc_now - broke, 0.0) * 0.40);
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 out_way = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	if (fc_world_count > 0 && shaded_by <= 0.0) {
		EMISSION += ALBEDO * (1.0 - METALLIC * 0.6) * open * planet_shine(at, out_way, normalize(CAMERA_POSITION_WORLD - at));
	}
	sunlit = past_planet((MODEL_MATRIX * vec4(local, 0.0)).xyz);
	if (sheen.a > 0.0) {
		float turned = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), sheen.a);
		EMISSION += sheen.rgb * turned * open * (0.3 + 0.7 * smoothstep(-0.5, 0.7, dot(out_way, fc_toward_sun)) * sunlit);
	}
	// A bone without a thickness crumbles instead.
	if (left <= 0.02 || UV2.y <= 0.0 && power.w > 0.0 && texture(noise, local.xz / 40.0).g < power.w * 1.15) {
		discard;
	}
}

void light() {
	float reach = LIGHT_IS_DIRECTIONAL ? ATTENUATION * sunlit : ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 comes = LIGHT_COLOR * reach * fc_sun_strength;
		DIFFUSE_LIGHT += comes / PI * max(dot(NORMAL, LIGHT), 0.0);
		vec3 gleam = comes * mix(0.4, 1.0, METALLIC) * shine(NORMAL, LIGHT, VIEW, mix(vec3(0.04), ALBEDO, METALLIC), ROUGHNESS);
		SPECULAR_LIGHT += gleam / (1.0 + max(gleam.r, max(gleam.g, gleam.b)) / 0.7);     // wet, but without white edges
	} else {
		shade(NORMAL, LIGHT, VIEW, LIGHT_COLOR, reach, false, ALBEDO, DIFFUSE_LIGHT, SPECULAR_LIGHT);
	}
}
