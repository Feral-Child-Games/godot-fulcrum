shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_front, shadows_disabled, fog_disabled;
// An opening in space, for a ship that folds into itself. It is tilted, so that the ship is visible
// as it goes in. It opens with a white light and shows fibers of color around a black pupil. Then
// it closes to a line, which shrinks from both ends.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
global uniform float fc_now;
uniform float soft = 1.0;                   // below 1 if the player wants weaker flashes

const float WIDE = 0.40;                    // radius of the open eye, as a share of its reach
const vec3 FACES = vec3(0.0, 0.64, -0.768); // the direction it faces: up, and back at the ship; +Z is the keel
const vec2 SEEN = vec2(0.62, 0.86);         // smallest and largest cosine of the angle between that direction and the camera, for any heading of the ship

varying flat vec4 info;                     // start time, life, number
varying flat vec4 tone;
varying flat vec3 eye;
varying flat vec3 faces;
varying flat vec3 lids;                     // direction of the long axis
varying vec3 spot;

void vertex() {
	info = INSTANCE_CUSTOM;
	tone = COLOR;
	spot = VERTEX;
	float size = max(length(MODEL_MATRIX[2].xyz), 0.0001);
	eye = transpose(mat3(MODEL_MATRIX)) / (size * size) * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	vec3 seen_from = normalize(eye);
	float turned = dot(FACES, seen_from);
	float open = clamp(turned, SEEN.x, SEEN.y);
	faces = seen_from * open + normalize(FACES - seen_from * turned + vec3(0.0001)) * sqrt(1.0 - open * open);
	lids = normalize(vec3(1.0, 0.0, 0.0) - faces * faces.x);
}

void fragment() {
	float age = (fc_now - info.x) / info.y;
	vec3 way = normalize(spot - eye);
	float slant = dot(way, faces);
	float far = -dot(eye, faces) / (abs(slant) < 0.05 ? 0.05 * sign(slant + 0.00001) : slant);
	vec3 hit = eye + way * far;
	vec2 at = vec2(dot(hit, lids), dot(hit, cross(faces, lids)));       // along the long axis (x) and across it (y)
	float b = length(at);
	if (age < 0.0 || age >= 1.0 || far < 0.0 || b >= 1.0) {
		discard;
	}
	float pixel = length(fwidth(way)) * far * 0.7;
	vec4 in_view = PROJECTION_MATRIX * vec4(VERTEX * far / length(spot - eye), 1.0);      // not MODEL_MATRIX, which is the same for all eyes here
	DEPTH = in_view.z / in_view.w;

	float opens = 1.0 - pow(1.0 - smoothstep(0.0, 0.26, age), 2.0);
	float shuts = smoothstep(0.62, 0.88, age);
	float ends = smoothstep(0.86, 1.0, age);
	float out_turn = atan(at.y, at.x) / TAU;
	float torn = textureLod(noise, vec2(out_turn + info.z, age * 0.3 + info.z * 3.0), 4.0).r - 0.5;     // makes the outline uneven
	float wide = WIDE * mix(0.35, 1.0, opens) * (1.0 + 0.35 * shuts) * (1.0 - ends) * (1.0 + 0.30 * torn * (1.0 - shuts));
	float high = WIDE * opens * (1.0 - shuts) * (1.0 + 0.30 * torn);

	// The outline: round while it is open, with a corner at each end as it closes.
	float u = abs(at.x) / max(wide, 0.0001);
	float lid = high * pow(max(1.0 - u * u, 0.0), mix(0.5, 1.4, shuts));
	float over = u > 1.0 ? length(vec2((u - 1.0) * wide, at.y)) / WIDE : (abs(at.y) - lid) / WIDE;       // distance beyond the outline, as a share of the radius
	float inside = smoothstep(max(pixel / WIDE, 0.03), -max(pixel / WIDE, 0.03), over);

	// The iris: strands of different length and brightness that run outward from the pupil and wind
	// slightly. They are white near the pupil and turn to a redder violet farther out.
	vec2 p = at / (WIDE * mix(0.6, 1.0, opens));        // the outline closes over the iris, which does not get flatter
	float q = length(p);
	float turn = out_turn + 0.16 * age + 0.10 * q;
	float pupil = mix(0.30, 0.46, smoothstep(0.04, 0.30, age)) * (1.0 - 0.25 * smoothstep(0.35, 0.60, age)) * (1.0 + 0.35 * torn);
	float broad = textureLod(noise, vec2(turn * 6.0 + info.z * 5.0, q * 0.16 + info.z), 0.0).r;
	float fine = textureLod(noise, vec2(turn * 19.0 - info.z, q * 0.13 - age * 0.1), 0.0).r;
	float hair = textureLod(noise, vec2(turn * 43.0 + info.z * 2.0, q * 0.26), 0.0).r;
	float strand = smoothstep(0.40, 0.66, broad * 0.30 + fine * 0.42 + hair * 0.30);
	float reach = mix(0.45, 1.25, smoothstep(0.32, 0.68, fine * 0.6 + hair * 0.4));       // where this strand ends
	float along = clamp((q - pupil) / max(reach - pupil, 0.05), 0.0, 1.0);
	float ring = smoothstep(pupil - 0.03, pupil + 0.05, q);
	vec3 deep = mix(tone.rgb, vec3(tone.r * 1.5, tone.g * 0.45, tone.b * 0.8), 0.7);
	vec3 light = mix(mix(tone.rgb, vec3(1.0), 0.80) * 2.6, mix(tone.rgb, deep, broad) * 1.1, smoothstep(0.0, 0.55, along)) * strand * (1.0 - 0.85 * along) * ring;
	light += deep * 0.05 * ring + mix(tone.rgb, vec3(1.0), 0.6) * 0.9 * exp(-pow((q - pupil) / 0.06, 2.0)) * (0.3 + 0.9 * strand);
	light *= inside;

	// The edge glows unevenly, with small flames. When it is closed, it is a white line.
	float ragged = mix(0.10 + 0.7 * smoothstep(0.35, 0.70, broad * 0.5 + fine * 0.5), 1.0, shuts);
	float thin = max(mix(0.055, 0.045, shuts) * (1.0 - 0.6 * ends), pixel / WIDE);
	float edge = exp(-pow(over / thin, 2.0)) * smoothstep(0.0, 0.05, age);
	light += mix(tone.rgb * 1.5, vec3(1.9, 1.7, 2.0), shuts) * edge * ragged * (0.9 + 3.6 * shuts * (1.0 - ends));
	float winds = out_turn + 0.16 * age + 0.22 * b;
	float strands = textureLod(noise, vec2(winds * 11.0 + info.z * 9.0, 0.5 + age * 0.2), 1.0).r * 0.6 + textureLod(noise, vec2(winds * 3.0 - info.z, 0.2), 1.0).r * 0.4;
	float licks = max(over, 0.0) / mix(0.07, 0.15, smoothstep(0.36, 0.64, strands));
	light += tone.rgb * (0.60 * exp(-licks) + 0.16 * exp(-max(over, 0.0) / 0.40)) * (1.0 - inside) * opens * (1.0 - ends);

	// The flash in the middle at the start. It lasts for a few frames.
	float seconds = fc_now - info.x;
	float struck = exp(-seconds / 0.035) * exp(-pow(b / (WIDE * mix(0.40, 0.56, smoothstep(0.36, 0.64, strands))), 1.5))
			* mix(1.0, 5.0, smoothstep(0.3, 1.0, soft)) * (1.0 - smoothstep(0.09, 0.14, seconds));
	light += mix(tone.rgb, vec3(1.0, 0.95, 1.0), smoothstep(0.2, 2.5, struck)) * struck;

	ALBEDO = light * (1.0 - smoothstep(0.85, 1.0, b));
	ALPHA = inside * mix(1.0, 0.80, ring) * smoothstep(0.02, 0.10, age);
}
