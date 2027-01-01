shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled;

#include "flat.gdshaderinc"
#include "shards.gdshaderinc"

void fragment() {
	vec4 c = painted(UV);
	float inside = shard_inside(local + (texture(noise, local / 210.0 + 0.3).rb - 0.5) * shard.w * 0.6);
	if (inside < 0.0 || c.a < 0.5 || texture(noise, local / 40.0).g < power.w * 1.15) {
		discard;
	}
	float cooling = exp(-(fc_now - shard.z) * 0.6);
	float torn = smoothstep(shard.w * 0.30 + 2.0, 0.0, inside);
	ALBEDO = mix(c.rgb, vec3(0.02), torn * 0.75);
	EMISSION = ALBEDO * 0.8 + glow_of(torn * cooling * 0.9);
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * event_falloff(ATTENUATION) * 1.8;
	}
}
