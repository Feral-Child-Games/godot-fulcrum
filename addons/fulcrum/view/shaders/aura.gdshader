shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A glow around the outline of a ship, as seen from above. Each pixel computes its distance to the
// outline, so the glow follows a hull of any shape. FcAura uses it.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
global uniform float fc_now;
uniform vec2 corners[64];                    // corners of the outline: x and z in units from the middle of the ship
uniform int many = 0;
uniform vec4 box;                            // middle and half size of the outline

instance uniform vec4 state = vec4(0.0);     // visibility, burner, cycles so far, number of the ship
instance uniform vec4 tone = vec4(0.05, 0.3, 1.0, 0.2);    // color, flicker
instance uniform vec4 core = vec4(1.0);      // core color, brightness
instance uniform vec3 form = vec3(40.0, 1.0, 1.0);         // length of the ship; share of it that glows, from the stern; factor on the distance that the glow reaches

varying vec2 at;                             // position in units from the middle of the ship

float standing_off() {
	return (2.0 + sqrt(form.x) * 0.75) * form.z;
}

void vertex() {
	vec2 half_size = box.zw + vec2(standing_off()) * 3.5;
	at = box.xy + VERTEX.xz * half_size;
	VERTEX = vec3(at.x, 0.0, at.y);
}

// Returns the distance to the outline in units, below 0 inside it.
float outside(vec2 p) {
	float nearest = 1e12;
	float side = 1.0;
	vec2 b = corners[many - 1];
	for (int i = 0; i < many; i++) {
		vec2 a = corners[i];
		vec2 along = b - a;
		vec2 from = p - a;
		vec2 off = from - along * clamp(dot(from, along) / max(dot(along, along), 0.0001), 0.0, 1.0);
		nearest = min(nearest, dot(off, off));
		bvec3 passes = bvec3(p.y >= a.y, p.y < b.y, along.x * from.y > along.y * from.x);
		if (all(passes) || !any(passes)) {
			side = -side;
		}
		b = a;
	}
	return side * sqrt(nearest);
}

void fragment() {
	float shown = state.x;
	float burner = state.y;
	float reach = standing_off();
	float along = clamp((at.y - box.y) / box.w, -1.6, 1.0) * 0.5 + 0.5;       // 0 at the stern, 1 at the bow
	float stern = 1.0 - clamp(along, 0.0, 1.0);
	// The pattern moves toward the stern, faster at higher thrust.
	vec2 flow = vec2(state.w * 7.0, state.z * 0.35 + fc_now * 0.05);
	float broad = texture(noise, at / (form.x * 2.6) + flow).r - 0.5;
	float veils = texture(noise, at * vec2(1.0, 0.45) / (form.x * 0.9) + flow * 2.3).r - 0.5;
	float breath = 0.5 + 0.5 * sin(state.z * TAU - stern * 1.6);
	float far = reach * (0.70 + 0.30 * breath + 0.35 * burner) * (1.0 + 0.9 * shown * stern * stern);
	float from = outside(at);
	float d = from + (broad * 0.8 + veils * (0.25 + tone.a)) * far * 0.7 * smoothstep(-reach, reach * 0.5, from);
	float edge = smoothstep(reach * 3.4, reach * 1.6, from);              // fades out before the edge of the mesh
	// Thin over the ship itself, so that the hull stays visible.
	float over = mix(0.16, 1.0, smoothstep(-reach * 0.9, 0.0, from));
	float soft = exp(-max(d, 0.0) / (far * 0.45));
	float line = d / (far * 0.13);
	float rim = exp(-line * line) * max(0.45 + 1.3 * veils + 0.30 * breath, 0.0);
	float threads = smoothstep(0.02, 0.22, veils) * exp(-abs(d - far * 0.5) / (far * 0.35));
	float place = mix(0.70, 1.30, stern * smoothstep(0.0, 0.5, shown)) * (1.0 - smoothstep(form.y - 0.12, form.y + 0.12, along - 0.12));
	float power = shown * (0.76 + 0.24 * breath) * (1.0 + 0.7 * burner) * core.a * place * edge * over;
	vec3 c = tone.rgb * (soft * 0.50 + threads * 0.38) + mix(tone.rgb, core.rgb, 0.45) * rim * 0.42;
	ALBEDO = c * power;
	ALPHA = clamp((soft * 0.30 + rim * 0.25) * power, 0.0, 0.5);
}
