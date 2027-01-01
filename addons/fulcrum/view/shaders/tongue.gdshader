shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A tongue of plasma that shoots out of a crack within an eighth of a second. It is long and thin
// and splits into strands with sharp edges, then breaks off and burns away outward. Its box lies
// flat and faces the camera around its long axis, with +Z in the direction of the flame.

global uniform float fc_now;

const float WIDE = 0.34;                    // half the width of the box, compared to half its length; as in FcEffects.BODIES
const int STRANDS = 3;

varying flat vec4 info;                     // start time, life, number
varying flat vec4 tone;
varying vec2 at;                            // position across it, -1 to 1, and from its root to its end, 0 to 1

void vertex() {
	info = INSTANCE_CUSTOM;
	tone = COLOR;
	at = vec2(VERTEX.x / WIDE, VERTEX.z * 0.5 + 0.5);
	vec3 along = MODEL_MATRIX[2].xyz;
	vec3 middle = MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(along, CAMERA_POSITION_WORLD - middle)) * length(along) * WIDE;
	mat3 back = inverse(mat3(MODEL_MATRIX));
	VERTEX = NORMAL.y > 0.5 ? back * (side * at.x + along * VERTEX.z) : vec3(0.0);      // only one side of the box is needed
}

float hash(vec2 p) {
	uint h = uint(int(p.x) + 4096) * 1597334677u ^ uint(int(p.y) + 4096) * 3812015801u;
	h = (h ^ (h >> 15u)) * 2246822519u;
	return float((h ^ (h >> 13u)) >> 8u) / 16777215.0;
}

// Returns noise from 0 to 1.
float drifts(vec2 p) {
	vec2 cell = floor(p);
	vec2 in_it = p - cell;
	in_it = in_it * in_it * (3.0 - 2.0 * in_it);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), in_it.x), mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), in_it.x), in_it.y);
}

void fragment() {
	float age = (fc_now - info.x) / info.y;
	float out_to = 1.0 - pow(1.0 - clamp(age / 0.34, 0.0, 1.0), 2.6);
	float torn = pow(smoothstep(0.14, 1.0, age), 1.25) * 0.96;           // when it breaks off the hull and burns away
	float u = (at.y - torn) / max(out_to - torn, 0.02);
	if (age < 0.0 || age >= 1.0 || u <= 0.0 || u >= 1.0) {
		discard;
	}
	float id = info.z * 91.0;
	float s = at.y;
	float pixel = length(fwidth(at)) * 0.7;
	// It sways, more toward its end.
	float sway = (drifts(vec2(s * 2.1 - age * 0.8 + id, id)) - 0.5) * 1.3 * s + (drifts(vec2(s * 5.3 - age * 1.5 + id, id + 7.0)) - 0.5) * 0.28 * s;
	float lean = at.x - sway;
	float shape = pow(u, 0.32) * pow(1.0 - u, 0.62) * 1.45;              // thin at the root, pointed at the end
	float broad = max((0.45 + 0.85 * fract(info.z * 7.31)) * mix(0.16, 0.40, smoothstep(0.0, 0.6, s)) * shape, 0.004);
	float burn = smoothstep(0.12, 1.0, age);

	// Flames along it with sharp edges, which burn away from the root and the sides.
	vec2 along = vec2(s * 5.0 - age * 3.2 + id, lean / 0.11 + id * 0.7);
	float licks = drifts(along) * 0.50 + drifts(along * vec2(2.1, 2.3) + 3.7) * 0.31 + drifts(along * vec2(4.4, 4.9) + 9.1) * 0.19;
	float thick = 1.0 - abs(lean) / broad + (licks - 0.56) * mix(2.4, 4.0, burn) - burn * 0.75;
	float clear = max(pixel / broad * 1.2, 0.05);
	float body = smoothstep(0.0, clear, thick);
	float hot = clamp(thick * mix(1.05, 0.70, burn), 0.0, 1.0);

	// Bright threads that split and join.
	float threads = 0.0;
	for (int i = 0; i < 2; i++) {
		float n = float(i) * 5.0 + id;
		float own = (drifts(vec2(s * (2.6 + float(i)) - age * 1.4, n)) - 0.5) * 1.7 * broad;
		float thin = mix(0.016, 0.008, burn) * shape * (0.4 + 1.2 * drifts(vec2(s * 6.0 - age * 2.0, n + 2.0)));
		threads = max(threads, smoothstep(thin + pixel, max(thin - pixel, 0.0), abs(lean - own)) * min(thin / (pixel * 0.7), 1.0) * smoothstep(0.32, 0.55, drifts(vec2(s * 4.0 - age * 2.4, n + 4.0)) + 0.32 - 0.35 * burn));
	}

	float young = exp(-age * 9.0);
	vec3 deep = tone.rgb * tone.rgb * vec3(0.60, 0.16, 0.80);
	vec3 light = mix(deep * 0.7, tone.rgb * vec3(1.05, 0.60, 1.05), smoothstep(0.05, 0.55, hot));
	light = mix(light, mix(tone.rgb, vec3(1.0), 0.55) * 1.4, smoothstep(0.70, 1.25, hot + 0.40 * young));
	light = mix(light, vec3(2.8, 2.4, 3.0), smoothstep(0.90, 1.4, hot + 0.7 * young)) * body;
	light += threads * mix(tone.rgb * 1.8, vec3(2.2, 1.7, 2.4), clamp(0.10 + young, 0.0, 1.0)) * max(body, 0.35);
	light += tone.rgb * 0.16 * exp(-max(abs(lean) - broad * 0.6, 0.0) / 0.07) * shape * (1.0 - burn);        // the glow around it
	float going = 1.0 - smoothstep(0.80, 1.0, age);
	ALBEDO = light * going;
	ALPHA = clamp(body * mix(0.35, 0.75, hot), 0.0, 1.0) * going;
}
