shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, specular_disabled, ambient_light_disabled;

#include "flat.gdshaderinc"

#include "../shaders/blows.gdshaderinc"
#include "../shaders/ions.gdshaderinc"
#include "../shaders/shield_looks.gdshaderinc"

instance uniform vec2 heat = vec2(0.0, 4.0);
instance uniform float firing = 0.0;
instance uniform vec4 mouth = vec4(0.0);    // the opening of a gate that it passes, see hull_body.gdshaderinc
global uniform vec3 fc_mouth_light;

void fragment() {
	vec4 c = painted(UV);
	vec3 at = vec3(local.x, 0.0, local.y);
	float pixel = length(fwidth(local)) * 0.7;
	vec4 hurt = wounds(noise, fc_now, at, pixel, vec4(0.0));
	c.rgb = mix(c.rgb, vec3(0.012, 0.010, 0.012), hurt.a * 0.8);
	vec4 gun = layer(weapon, cell, UV, weapon_span);
	vec3 bright = lamps(UV) + gun.rgb * gun.a * firing * 1.8 + (hurt.rgb + glow_of(heat.x * (0.25 + 0.75 * smoothstep(0.62, 0.8, texture(noise, local / 70.0 + 0.2).b)))) * c.a;
	// The edge of the picture is the only shape known.
	float edge = c.a * (1.0 - layer(hull, cell, UV, hull_span * 1.12).a);
	if (row >= 0 && fc_now < told(0).x) {
		bright += (int(told(2).x + 0.5) < SMOOTH ? cold_light(noise, fc_now, at, 0.6 * edge, pixel)
				: running_light(noise, fc_now, at, vec3(0.0, 1.0, 0.0), 0.25 + 0.6 * edge, edge, pixel, false)) * c.a;
	}
	if (power.z > 0.0) {
		bright += ion_arcs(noise, fc_now, local, power.z) * c.a;
	}
	float grain = texture(noise, local / 40.0).g;
	float seen = 1.0 - smoothstep(grain - 0.1, grain + 0.1, power.w * 1.3 - 0.12);
	if (mouth.xyz != vec3(0.0)) {
		float left = dot(mouth.xyz, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz) - mouth.w;
		seen *= step(0.0, left);
		bright += fc_mouth_light * exp(-abs(left) / 1.5) * 2.0 * c.a;
	}
	// The color is already multiplied by the alpha, so glows can reach beyond the hull.
	float cover = c.a * opacity * seen;
	ALBEDO = c.rgb * cover;
	EMISSION = c.rgb * cover + bright * seen;
	ALPHA = cover;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * event_falloff(ATTENUATION) * 1.8;
	}
}
