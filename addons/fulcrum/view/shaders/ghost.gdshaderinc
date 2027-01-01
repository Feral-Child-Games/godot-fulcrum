// The cloaked part of a hull: it distorts what is behind it, like clear glass, and its edges catch
// some light. It is drawn over the hull. Its instance uniforms are those of hull.gdshaderinc, in
// the same order.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
global uniform float fc_now;
uniform float stays = 0.0;                   // how much of it stays visible when the cloak is complete

instance uniform vec3 paint : source_color = vec3(0.3, 0.1, 0.06);
instance uniform vec3 tint : source_color = vec3(1.0);
instance uniform vec4 power = vec4(1.0, 1.0, 0.0, 0.0);
instance uniform vec4 heat = vec4(0.0, 4.0, 0.04, 0.13);

#include "cloak.gdshaderinc"
#ifdef MOVES
#include "moves.gdshaderinc"
#endif

varying vec3 local;

void vertex() {
	local = VERTEX;
#ifdef MOVES
	mat3 facing = mat3(TANGENT, BINORMAL, NORMAL);
	move_part(VERTEX, facing);
	NORMAL = facing[2];
#endif
}

void fragment() {
	float left = not_yet_gone(local, power.w, heat.y);
	float strength = min(mix(1.0, stays, smoothstep(0.75, 1.0, power.w)), 1.0);
	if (left > 0.0 || strength <= 0.0) {
		discard;
	}
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float ripple = texture(noise, local.xz / 46.0 + fc_now * 0.05).r - 0.5;
	vec2 from = SCREEN_UV + NORMAL.xy * vec2(-1.0, 1.0) * (0.004 + 0.012 * edge) + ripple * 0.004;
	vec3 seen = texture(screen, clamp(from, vec2(0.001), vec2(0.999))).rgb;
	float glint = pow(edge, 3.0);
	ALBEDO = seen + vec3(0.10, 0.32, 0.48) * glint * (0.7 + ripple);
	ALPHA = strength * clamp(0.55 + 0.45 * edge, 0.0, 1.0);
}
