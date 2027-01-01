// A ship drawn from sprites. Their light is painted in, so the sun adds only a thin rim. Lights of
// events, heat and damage are added on top.

#include "../shaders/common.gdshaderinc"

uniform sampler2D hull : source_color, filter_linear_mipmap;
uniform sampler2D overlay : source_color, filter_linear_mipmap, hint_default_transparent;
uniform sampler2D glow : source_color, filter_linear_mipmap, hint_default_transparent;
uniform sampler2D lights : source_color, filter_linear_mipmap, hint_default_transparent;
uniform sampler2D weapon : source_color, filter_linear_mipmap, hint_default_transparent;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
global uniform float fc_now;
global uniform vec2 fc_sun_way;

// The quad has the size of the largest layer. These are its size as a multiple of each layer's.
uniform vec2 hull_span = vec2(1.0);
uniform vec2 glow_span = vec2(1.0);
uniform vec2 lights_span = vec2(1.0);
uniform vec2 weapon_span = vec2(1.0);
uniform float opacity = 1.0;

instance uniform vec4 cell = vec4(0.0, 0.0, 1.0, 1.0);
instance uniform vec4 overlay_cell = vec4(0.0, 0.0, 1.0, 1.0);
instance uniform float turn = 0.0;                          // from the picture to the ship, in radians
instance uniform vec3 tint : source_color = vec3(1.0);
instance uniform vec4 power = vec4(0.0, 1.0, 0.0, 0.0);     // engine, lamps, ion charge, cloak

varying vec2 local;                                         // position on the ship: x to port, y forward

void vertex() {
	local = vec2(VERTEX.x * cos(turn) + VERTEX.z * sin(turn), -VERTEX.x * sin(turn) + VERTEX.z * cos(turn));
}

float lod_of(sampler2D sheet, vec2 uv) {
	vec2 texels = uv * vec2(textureSize(sheet, 0));
	float across = max(dot(dFdx(texels), dFdx(texels)), dot(dFdy(texels), dFdy(texels)));
	return clamp(0.5 * log2(max(across, 0.0001)), 0.0, 3.0);
}

// Returns the color of a layer, transparent outside its frame.
vec4 layer(sampler2D sheet, vec4 place, vec2 uv, vec2 span) {
	vec2 at = (uv - 0.5) * span + 0.5;
	// Stay half a texel inside the edge, so that the next frame does not show.
	vec2 texel = 0.5 / vec2(textureSize(sheet, 0));
	vec4 c = textureLod(sheet, clamp(place.xy + at * place.zw, place.xy + texel, place.xy + place.zw - texel), lod_of(sheet, uv * span * place.zw));
	vec2 inside = step(vec2(0.0), at) * step(at, vec2(1.0));
	c.a *= inside.x * inside.y;
	return c;
}

vec4 painted(vec2 uv) {
	vec4 c = layer(hull, cell, uv, hull_span);
	vec4 o = layer(overlay, overlay_cell, uv, hull_span);
	c = mix(c, vec4(o.rgb, max(c.a, o.a)), o.a);
	c.rgb *= tint;
	float toward = layer(hull, cell, uv + fc_sun_way / vec2(textureSize(hull, 0)) / cell.zw / hull_span, hull_span).a;
	c.rgb += vec3(0.5, 0.45, 0.38) * clamp(c.a - toward, 0.0, 1.0) * 0.6;
	return c;
}

vec3 lamps(vec2 uv) {
	vec4 g = layer(glow, cell, uv, glow_span);
	vec4 l = layer(lights, cell, uv, lights_span);
	return g.rgb * g.a * power.x * 1.6 + l.rgb * l.a * power.y * 1.4;
}
