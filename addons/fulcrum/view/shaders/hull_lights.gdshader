shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// The lamps and lit windows of a hull (FcHullLights), as quads that face the camera. VERTEX is the
// position on the hull and UV the corner of the quad. CUSTOM0 is the color and the width, which is
// below 0 for a lamp.

#include "lamp.gdshaderinc"

global uniform float fc_now;
uniform float pixel = 1.0;                       // size of a pixel in units, see FcStage.pixel
instance uniform vec2 state = vec2(0.0);         // brightness, number of the ship
instance uniform vec4 mouth = vec4(0.0);         // the opening of a gate that it passes, see hull_body.gdshaderinc

varying flat vec3 tone;
varying flat float bright;
varying vec2 at;

void vertex() {
	vec3 middle = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wide = abs(CUSTOM0.w);
	bright = 2.4 * (0.6 + 0.4 * smoothstep(0.75, 0.8, fract(fc_now * 0.8 + state.y * 0.17))) * state.x;
	if (CUSTOM0.w > 0.0) {
		float small = 1.0 - smoothstep(1.2, 4.0, wide / max(pixel, 0.0001));
		bright = small > 0.02 ? 1.5 * small * state.x : 0.0;
		wide = max(pixel * 2.6, wide);
	}
	if (mouth.xyz != vec3(0.0) && dot(mouth.xyz, middle) <= mouth.w) {
		bright = 0.0;
	}
	tone = CUSTOM0.rgb;
	at = UV * 2.0 - 1.0;
	middle += (INV_VIEW_MATRIX[0].xyz * at.x + INV_VIEW_MATRIX[1].xyz * at.y) * (bright > 0.0 ? wide : 0.0);
	VERTEX = (VIEW_MATRIX * vec4(middle, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	ALBEDO = lamp_of(at, tone, bright);
	ALPHA = 0.0;
}
