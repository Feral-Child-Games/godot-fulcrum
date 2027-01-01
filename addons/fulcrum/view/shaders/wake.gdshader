shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// The trail of an engine of the kind WASH: waves that stay where they were left, spread like those
// behind a boat and distort what is behind them. tone.a: a tenth of the waves per second.

#include "motes.gdshaderinc"

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

void fragment() {
	float old = clamp(age, 0.0, 1.0);
	float beside = aside / half_wide.x;                  // -1 to 1 across it
	float left_at = fc_now - seconds;                       // time at which this place was left, the same on both sides of a joint
	float joint = clamp((1.0 - abs(at.x)) / 0.4615, 0.0, 1.0);
	float stir = texture(noise, world_at.xz / 420.0).r - 0.5;
	float gather = smoothstep(0.32, 0.66, texture(noise, world_at.xz / 170.0 + left_at * 0.05).r);
	// Arcs that point after the ship, with their ends farther back.
	float turn = (left_at * tone.a * 10.0 - beside * beside * 0.48 + stir * (0.5 + 2.2 * old)) * TAU;
	float fine = smoothstep(2.6, 0.7, fwidth(turn));     // waves narrower than a pixel become an even glow
	float fades = (1.0 - old) * (1.0 - old) * smoothstep(0.0, 0.06, old);
	float arm = (abs(beside) - 0.66) / 0.26;
	float arms = exp(-arm * arm);
	float middle = exp(-beside * beside * 5.0) * (1.0 - old);
	float edge = 1.0 - smoothstep(0.70, 1.0, abs(beside));
	float amount = (arms * 0.55 + 0.6 * middle) * edge * fades * min(kind.z, 1.4) * joint;
	float wave = sin(turn) * fine;
	// From units on the plane to shares of the screen.
	vec2 scale = vec2(PROJECTION_MATRIX[0][0], -PROJECTION_MATRIX[1][1]) * 0.5 / -VERTEX.z;
	vec2 from = SCREEN_UV + TANGENT.xy * wave * scale * amount * half_wide.x * 1.3;
	if (textureLod(depth_texture, from, 0.0).r > FRAGCOORD.z) { from = SCREEN_UV; }     // a hull in front of it is not distorted
	vec3 straight = texture(screen, SCREEN_UV).rgb;
	vec3 seen = texture(screen, clamp(from, vec2(0.001), vec2(0.999))).rgb;
	// A crest is thin at first, then wide and faint, and uneven.
	float crest = (pow(max(0.5 + 0.5 * cos(turn), 0.0), mix(9.0, 2.5, sqrt(old))) * fine + 0.15 * (1.0 - fine)) * (0.15 + 0.95 * gather);
	vec3 deep = mix(tone.rgb, tone.rgb * vec3(1.6, 0.5, 0.95), old);
	ALBEDO = max(seen - straight, vec3(0.0)) + deep * (crest * 0.62 + 0.05) * amount;
	float darker = max(1.0 - dot(seen, vec3(1.0)) / max(dot(straight, vec3(1.0)), 0.0001), 0.0);
	ALPHA = clamp(darker + (0.5 - 0.5 * wave) * amount * 0.16 + crest * amount * 0.25, 0.0, 1.0);
}
