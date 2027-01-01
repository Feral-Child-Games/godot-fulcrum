// Computes how a hull looks at a point. Whole hulls and pieces of wreckage share it. These defines
// change it:
// WRECK    a piece of a broken hull
// PANE     a clear pane
// THIN     pixels can be left out, for a cloak or a gate
// MOVES    a moving part
// FINISH   a hull with a finish
// CLOSE    a hull seen from a few metres
// Only WRECK and THIN use `discard`: with some graphics cards, every object whose shader contains
// it is drawn more slowly.

#include "hull.gdshaderinc"
#include "cloak.gdshaderinc"
#ifdef FINISH
#include "finish.gdshaderinc"
#endif
#ifdef CLOSE
#include "close.gdshaderinc"
#endif

varying float sunlit;
varying vec3 outward;                       // normal in the space of the mesh
#ifdef MOVES
varying vec3 stands;                        // position and normal after the movement; `local` and `outward` are those in the mesh
varying vec3 out_now;
#define STANDS stands
#define FACES out_now
#else
#define STANDS local
#define FACES outward
#endif

#ifdef WRECK
// Returns what is seen through a hole in a piece of wreckage: decks and walls, some of them torn
// away. It follows the line of sight from the hole to the hull behind it. The result is the light
// (rgb) and the brightness of the metal (a).
vec4 inside_of(vec3 wall, vec3 eye_at, float deep, float size, float since) {
	vec3 room = vec3(1.35, 0.85, 1.7) * clamp(size / 70.0, 0.8, 2.4);
	vec3 way = normalize(wall - eye_at);
	vec3 p = wall - way * deep;
	vec3 step_way = sign(way);
	vec3 per = room / max(abs(way), vec3(0.0001));
	vec3 cell = floor(p / room);
	vec3 to_next = ((cell + max(step_way, vec3(0.0))) * room - p) / (way + step_way * 0.00001);
	for (int i = 0; i < 7; i++) {
		vec3 pick = to_next.x <= to_next.y && to_next.x <= to_next.z ? vec3(1.0, 0.0, 0.0) : to_next.y <= to_next.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);
		float gone = dot(to_next, pick);
		if (gone >= deep) {
			break;
		}
		vec3 at = (p + way * gone) / room;
		vec3 plate = mix(floor(at), floor(at + 0.5), pick);
		float dice = hash12(vec2(dot(plate, vec3(1.0, 57.0, 113.0)), dot(pick, vec3(3.0, 11.0, 23.0))));
		// Most decks are intact, and most of the thin walls are gone.
		if (dice < (pick.y > 0.5 ? 0.86 : 0.42)) {
			vec3 in_plate = abs(fract(at) - 0.5) * (1.0 - pick);
			float rim = max(in_plate.x, max(in_plate.y, in_plate.z));
			float beam = smoothstep(0.43, 0.48, rim);
			float near_break = 1.0 - gone / deep;
			// Fire spreads across the rooms and is brightest far inside. The rest is dark steel,
			// darkest in the corners. Beams near the hole still glow.
			vec3 hit = p + way * gone;
			float fire = textureLod(noise, hit.xz / 46.0 + hit.y * 0.035, 0.0).r * 0.6 + textureLod(noise, hit.zx / 13.0 + hit.y * 0.11, 0.0).r * 0.4;
			float burns = smoothstep(0.56, 0.76, fire) * smoothstep(0.0, 0.35, gone / deep) * (1.0 - 0.45 * smoothstep(0.2, 0.5, rim));
			float grime = 0.55 + 0.9 * textureLod(noise, hit.xz / 7.0 + hit.y * 0.2, 0.0).g;
			float hot = burns + 0.45 * beam * near_break * near_break * near_break;
			return vec4(cooling_of(hot, since * (1.4 - 0.8 * burns)), (0.05 * (1.0 - 0.7 * smoothstep(0.25, 0.5, rim)) + 0.13 * beam) * grime);
		}
		cell += pick * step_way;
		to_next += pick * per;
	}
	return vec4(cooling_of(0.03, since), 0.012);
}
#endif

#ifdef THIN
// A large model has a simple version for a distant camera. While it changes, both are drawn and
// each pixel shows one of them.
uniform float gives_way = 0.0;              // above 0 for the detailed version, below 0 for the simple one, 0 if there is no change
instance uniform vec4 mouth = vec4(0.0);    // the opening of a gate: the direction out of it, and its position in that direction. Without a direction, w is how far the model has changed to the simple version, 0 to 1 (set by FcScenery).
global uniform vec3 fc_mouth_light;
instance uniform vec4 folds = vec4(0.0);    // for a ship that folds into a point: the point, and how far it is pulled in, in units. Below 0: how far the last light on the hull still is from the point. 0 for none.
varying vec2 from_eye;                      // distance from that point in the mesh, and now, in units
#endif
#ifdef PANE
uniform float cover = 0.1;                  // how much of what is behind a pane it hides, seen from the front
#endif

#ifdef WRECK
instance uniform float broke = 0.0;         // time it broke off
instance uniform float hollow = 0.0;        // 1 for the inside of the hull, 2 for the frame of a grown ship, -1 for a part that came off in one piece, -2 for a plate of a shell
varying vec2 whole;                         // distance from the break in units; 0 where it is black with soot, 1 where it is clean
varying flat vec3 eye;                      // position of the camera, relative to the hull
#endif

void vertex() {
	local = VERTEX;
	outward = NORMAL;
#ifdef FINISH
	if (!by_part) {
		COLOR = vec4(brushed.z / PI, 1.0, 0.0, 1.0);
	}
#endif
#ifdef MOVES
	mat3 facing = mat3(TANGENT, BINORMAL, NORMAL);
	move_part(VERTEX, facing);
	TANGENT = facing[0];
	BINORMAL = facing[1];
	NORMAL = facing[2];
	stands = VERTEX;
	out_now = NORMAL;
#endif
#ifdef THIN
	if (folds.w != 0.0) {
		vec3 off = VERTEX - folds.xyz;
		float left = max(1.0 - max(folds.w, 0.0) / max(length(off), 0.001), 0.0);
		// It rotates around its keel as it goes in, and gets thinner near the point.
		float turn = 1.9 * (1.0 - left);
		mat3 winds = mat3(vec3(cos(turn), sin(turn), 0.0), vec3(-sin(turn), cos(turn), 0.0), vec3(0.0, 0.0, 1.0));
		from_eye = vec2(length(local - folds.xyz), length(off) * left);
		VERTEX = folds.xyz + winds * off * left;
		NORMAL = winds * NORMAL;
		TANGENT = winds * TANGENT;
		BINORMAL = winds * BINORMAL;
#ifdef MOVES
		stands = VERTEX;
#endif
	}
#endif
#ifdef WRECK
	whole = abs(hollow + 1.0) < 0.5 ? vec2(1000.0, 1.0) : UV2;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
#endif
}

void fragment() {
#ifdef THIN
	if (gives_way != 0.0 && !IN_SHADOW_PASS) {
		float dice = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		float far = mouth.xyz == vec3(0.0) ? mouth.w : 0.0;
		if (gives_way > 0.0 ? dice < far : dice >= far) {
			discard;
		}
	}
#endif
	vec3 glow;
	// Detail finer than a pixel would flicker. The smaller the hull is on the screen, the lower the
	// resolution of its textures.
	float pixel = length(fwidth(local)) * 0.7;               // size of a pixel in units
	float calm = smoothstep(calm_from.x, calm_from.y, pixel);
	float many = texel / max(pixel, 0.000001);
	float near = has_surface ? smoothstep(1.1, 2.4, many) : 0.0;
	ALBEDO = hull_colour(COLOR, UV, calm, many, near, glow).rgb;
	ROUGHNESS = 0.8;
	float open = 1.0;
#ifdef FINISH
	vec3 even = normalize(NORMAL);              // normal of the plate, without the normal map
#endif
	float form = 0.0;                    // edges and hollows, on which the light of a shield shows
	if (has_surface) {
		vec3 bump = texture(normals, UV, calm * 1.5).xyz;
		vec3 made_of = texture(surface, UV, calm * 1.5).rgb;
		if (near > 0.0) {
			bump = mix(bump, smoothly(normals, UV).xyz, near);
			made_of = mix(made_of, smoothly(surface, UV).rgb, near);
		}
		bump = bump * 2.0 - 1.0;
		float blurred = max(1.0 - length(bump), 0.0);    // relief that is too small to see becomes roughness
		bump.z = sqrt(max(1.0 - dot(bump.xy, bump.xy), 0.0));
		form = clamp(length(bump.xy) * 1.6 + blurred * 1.2, 0.0, 1.0);
		bump.xy *= finish.z * (1.0 - 0.45 * calm);
		NORMAL = normalize(TANGENT * bump.x + BINORMAL * bump.y + NORMAL * bump.z);
		// The same for edges narrower than a pixel, which would flicker.
		vec3 across = dFdx(NORMAL);
		vec3 along = dFdy(NORMAL);
		float rough = made_of.g * finish.x;
		rough = sqrt(rough * rough + blurred + min(0.5 * (dot(across, across) + dot(along, along)), 0.25));
		ROUGHNESS = clamp(mix(rough, max(rough, 0.55), calm), 0.05, 1.0);
		METALLIC = made_of.b * finish.y;
#ifndef CLOSE
		if (near > 0.0) {
			// Details for a close camera: duller and smoother areas, grain, and paint worn off at
			// the edges.
			vec4 broad = laid_on(noise, local, outward, texel * 420.0);
			vec4 fine = laid_on(noise, local, outward, texel * 64.0);
			float worn = smoothstep(0.30, 0.75, form) * smoothstep(0.50, 0.62, fine.g * 0.5 + broad.r * 0.5);
			ALBEDO *= 1.0 + near * ((broad.r - 0.5) * 0.16 + (fine.g - 0.5) * 0.12);
			ALBEDO = mix(ALBEDO, vec3(0.42, 0.42, 0.44), near * worn * 0.55);
			METALLIC = mix(METALLIC, 0.9, near * worn * 0.7);
			ROUGHNESS = clamp(ROUGHNESS + near * ((broad.r - 0.5) * 0.34 + (fine.g - 0.5) * 0.24 - worn * 0.2), 0.12, 1.0);
		}
#endif
		open = mix(1.0, texture(hollows, UV, calm * 2.2).r, finish.w * (1.0 - 0.35 * calm));
		form = clamp(form * 0.6 + (1.0 - open) * 0.7, 0.0, 1.0);
#ifdef CLOSE
		close_open = own_shade ? open : 1.0;
		come_close(local * length(MODEL_MATRIX[0].xyz), outward, mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) / length(MODEL_MATRIX[0].xyz), VIEW, close_open, NORMAL, ALBEDO, ROUGHNESS, METALLIC, SPECULAR);
		close_straight = 0.16 * SPECULAR * SPECULAR;
		close_lacquer = lacquer_seen(pixel * length(MODEL_MATRIX[0].xyz));
		close_edge = 1.0 - 0.8 * smoothstep(0.90, 0.99, outward.y);
		IRRADIANCE = vec4(comes_back((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), fc_has_around ? 1.0 : 0.0);
		if (fc_has_around) {
			glow += far_side((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz) * turned_away(NORMAL, VIEW, close_open, ALBEDO, ROUGHNESS, METALLIC) * close_edge;
		}
#endif
#ifdef CLOSE
		vec3 own = without_squares(texture(lights, UV).rgb) * lit * (lit_by_engine ? power.x : power.y);
#else
		vec3 own = texture(lights, UV).rgb * lit * (lit_by_engine ? power.x : power.y);
#endif
		// From close by, a lamp is brightest from the front and slightly uneven.
		float lens = smoothstep(0.06, 0.015, pixel * length(MODEL_MATRIX[0].xyz));
		if (lens > 0.0) {
			float faces = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
#ifdef CLOSE
			own = tube_light(own, faces);
#endif
			own *= mix(1.0, (0.35 + 0.95 * faces * faces) * (0.8 + 0.4 * laid_on(noise, local, outward, texel > 0.0 ? texel * 30.0 : 2.0).g), lens);
		}
#ifdef MOVES
		own *= lamp_share(local.z);
#endif
		glow += own;
	}
#ifdef FINISH
	float dead = clamp(COLOR.b + deadened.x, 0.0, 1.0);
	float strong = COLOR.r > 0.001 ? brushed.x * (1.0 - dead) : 0.0;
	mute = 1.0 - 0.95 * dead;
	most = mix(MOST, MOST_FAR, smoothstep(0.18, 0.45, pixel));
	film = vec4(coated.x * COLOR.g * (1.0 - dead), coated.y, coated.z * COLOR.a, coated.w);
	// Brushed metal: fine and coarse streaks in the direction of each part.
	float brushed_to = COLOR.r * PI;
	vec3 along_it = vec3(-sin(brushed_to), 0.0, cos(brushed_to));
	vec3 beside_it = vec3(along_it.z, 0.7, -along_it.x);
	vec2 streak_at = vec2(dot(local, beside_it), dot(local, along_it) * 0.035) / brushed.y;
	float close = clamp(1.4 - pixel / brushed.y * 1.6, 0.0, 1.0);
	float streak = texture(noise, streak_at / 26.0).g - 0.5 + (texture(noise, streak_at / 7.0 + 0.37).g - 0.5) * close;
	vec3 way = (VIEW_MATRIX * MODEL_MATRIX * vec4(along_it, 0.0)).xyz;
	way -= NORMAL * dot(way, NORMAL);
	float lies = length(way);
	way = lies > 0.05 ? way / lies : TANGENT;
	vec3 lean = lean_of(local, along_it, way, cross(NORMAL, way), COLOR.r) * (1.0 - dead);
	even = normalize(even + lean);
	NORMAL = normalize(NORMAL + lean + cross(NORMAL, way) * streak * 0.16 * strong);
	ROUGHNESS = clamp(ROUGHNESS * (1.0 - 0.75 * deadened.z) * (1.0 + streak * 0.9 * strong), 0.05, 1.0);
	grain_way = way * strong * smoothstep(0.05, 0.35, lies);
	// Dead black: a surface that reflects almost nothing.
	ALBEDO = mix(ALBEDO, vec3(0.68, 0.96, 1.50) * dot(ALBEDO, vec3(0.3, 0.5, 0.2)) * 0.3, dead);
	ALBEDO *= 1.0 - 0.45 * film.x;              // lacquer makes the color under it darker
	ROUGHNESS = mix(ROUGHNESS, 0.92, dead);
	METALLIC *= 1.0 - dead;
	SPECULAR = 0.5 - 0.45 * dead;
	vec2 wave = vec2(texture(noise, local.xz / 19.0 + local.y * 0.04).g, texture(noise, local.zx / 23.0 + 0.5).g) - 0.5;
	film_way = normalize(even + NORMAL * 0.35 + (TANGENT * wave.x + BINORMAL * wave.y) * 0.35 * brushed.w);
	float edge_on = pow(1.0 - clamp(dot(film_way, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(ALBEDO, shift_color * max(dot(ALBEDO, vec3(0.34)), 0.02) * 2.2, film.z * 0.5 * edge_on);
	ANISOTROPY = 0.8 * strong;
	TANGENT = way;
	BINORMAL = cross(NORMAL, way);
	// In flight, edges reflect light only on the side of the sun. Otherwise the whole ship would
	// have an outline.
	float to_sun = smoothstep(0.0, 0.8, dot((INV_VIEW_MATRIX * vec4(film_way, 0.0)).xyz, fc_toward_sun));
	to_sun = fc_in_port ? 1.0 : to_sun * smoothstep(0.08, 0.40, dot(even, VIEW));       // a bevel that faces away is thinner than a pixel and would flicker
	CLEARCOAT = film.x * mix(0.15, 1.0, to_sun);
	SPECULAR *= mix(0.2, 1.0, to_sun);
	CLEARCOAT_ROUGHNESS = film.y;
	// Reflections of the gas of a nebula at the edges, and of planets in the lacquer. In a port,
	// those of its lamps instead.
	vec3 gleam = mix(vec3(1.0), shift_color * 1.6, film.z);
	vec3 here = (MODEL_MATRIX * vec4(STANDS, 1.0)).xyz;
	vec3 back = normalize(CAMERA_POSITION_WORLD - here);
	vec3 out_of_it = (INV_VIEW_MATRIX * vec4(film_way, 0.0)).xyz;
	float glance = 0.05 + 0.95 * pow(1.0 - clamp(dot(out_of_it, back), 0.0, 1.0), 5.0);
	if (fc_in_port) {
		float fine = smoothstep(0.5, 0.15, length(fwidth(even)));         // curves within one pixel would flicker
		glow += fine * mirrored_lamps(reflect(-back, out_of_it), max(film.y, ROUGHNESS * (1.0 - film.x))) * mix(vec3(1.0), gleam, 0.5) * open * (1.0 - dead) * (glance * film.x + 0.10 * METALLIC);
	} else {
		glow += fc_sky_tone * gleam * edge_on * open * (0.05 + 0.35 * film.x) * (1.0 - dead) * to_sun;
	}
	if (fc_world_count > 0 && !fc_in_port && shaded_by <= 0.0 && deadened.y > 0.0) {
		glow += mirrored_worlds(here, out_of_it, back, max(film.y, ROUGHNESS * (1.0 - film.x))) * gleam * mix(0.15, 1.0, to_sun) * open * deadened.y * (1.0 - dead)
				* (glance * film.x + 0.10 * METALLIC);
	}
#endif
#ifdef WRECK
	// Broken edges are white hot at first, turn red within seconds and end black. The inside is
	// dark, with some fire in its corners.
	float since_broke = max(fc_now - broke, 0.0);
	float ragged = texture(noise, local.xz / 30.0 + local.y * 0.05).g;
	// A plate of a shell has a torn edge of the same width everywhere. With whole.y, the width
	// would follow the size of the surface.
	float torn = smoothstep(0.55, 0.0, (hollow < -1.5 ? whole.x * 0.4 : whole.y) + (ragged - 0.5) * 0.35);
	if (hollow > 1.5) {
		torn = 0.0;
	} else if (hollow > 0.5) {
		ALBEDO *= 0.12;
		torn = 0.10 + 0.80 * smoothstep(0.58, 0.82, ragged);
	}
	// Horn is pale at a break; metal is black with soot.
	ALBEDO = mix(ALBEDO, hollow < -1.5 ? vec3(0.115, 0.095, 0.11) * (0.6 + 0.8 * ragged) : vec3(0.014, 0.012, 0.012), clamp(torn * 1.2, 0.0, 0.93));
	METALLIC *= 1.0 - torn;
#ifdef FINISH
	film *= 1.0 - torn;
	grain_way *= 1.0 - torn;
	CLEARCOAT *= 1.0 - torn;
#endif
	ROUGHNESS = mix(ROUGHNESS, 0.95, torn);
	float embers = smoothstep(0.50, 0.78, texture(noise, local.xz / 13.0 + local.y * 0.07).g);
	float rim = hollow > 0.5 ? torn * torn * torn : smoothstep(0.9, 0.0, whole.x + (ragged - 0.3) * 1.5);
	glow = cooling_of(rim * (0.25 + 0.75 * embers), since_broke);
	if (heat.x < 0.0) {
		glow += cooling_of(0.55 * leaking(), since_broke);
	}
	if (hollow > 1.5) {
		// The frame: dull, scratched steel, with light left in its joints.
		if (!FRONT_FACING) {
			NORMAL = -NORMAL;
		}
		float grime = laid_on(noise, local, outward, 5.0).g;
		ALBEDO = vec3(0.052, 0.055, 0.064) * (0.35 + 1.0 * grime);
		METALLIC = 0.8;
		ROUGHNESS = 0.42 + 0.3 * grime;
		open = 1.0;
		glow = cooling_of(whole.x * whole.x * whole.x * (0.8 + 1.6 * embers) * 3.0, since_broke * 0.45);
	} else if (hollow < -1.5 && !FRONT_FACING) {
		// The inside of the shell: rings of horn, whose light goes out.
		NORMAL = -NORMAL;
		float rings = abs(fract(local.z / 4.2 + laid_on(noise, local, outward, 60.0).r * 2.0) - 0.5) * 2.0;
		ALBEDO = mix(vec3(0.030, 0.024, 0.032), vec3(0.095, 0.078, 0.092), smoothstep(0.0, 1.0, rings) * (0.45 + 0.7 * ragged));
		METALLIC = 0.0;
		ROUGHNESS = 0.38;
		glow = cooling_of(0.05 + 0.40 * smoothstep(0.35, 0.05, rings) * embers + rim, since_broke);
	} else if (!FRONT_FACING) {
		NORMAL = -NORMAL;
		float size = (abs(heat.y) - 2.5) / 0.055;
		vec4 seen = vec4(0.0, 0.0, 0.0, 0.02);
		if (abs(hollow) < 0.5) {
			seen = inside_of(local, eye, clamp(whole.y * size * 0.14, 0.05, 14.0), size, since_broke);
		}
		ALBEDO = vec3(1.0, 0.97, 0.93) * seen.a;
		glow = seen.rgb + cooling_of(rim * 0.5, since_broke);
#ifdef FINISH
		film = vec4(0.0);                       // the finish is only on the outside
		grain_way = vec3(0.0);
		mute = 0.3;
		CLEARCOAT = 0.0;
#endif
	}
#endif
#ifdef HAS_SPOTS
	float seen = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	glow += on_plating(noise, fc_now, STANDS * mounted.w + mounted.xyz, normalize(FACES), seen, form,
			dot_at(VERTEX, PROJECTION_MATRIX, VIEWPORT_SIZE.y));
#endif
	if (fc_world_count > 0 && shaded_by <= 0.0) {
		vec3 at = (MODEL_MATRIX * vec4(STANDS, 1.0)).xyz;
		vec3 out_way = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
		glow += ALBEDO * (1.0 - METALLIC * 0.6) * open * planet_shine(at, out_way, normalize(CAMERA_POSITION_WORLD - at));
	}
	EMISSION = glow;
#ifdef CLOSE
	AO = 0.28 + 0.72 * open;                    // so that the seat of the pilot is not too dark
#else
	AO = open;
#endif
	sunlit = past_planet((MODEL_MATRIX * vec4(STANDS, 0.0)).xyz);
	if (sheen.a > 0.0) {
		float turned = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), sheen.a);
		float sunny = smoothstep(-0.5, 0.7, dot((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz, fc_toward_sun)) * sunlit;
		EMISSION += sheen.rgb * turned * open * (0.3 + 0.7 * sunny);
	}
#ifdef WRECK
	// At the end of its life it crumbles.
	if (power.w > 0.0 && texture(noise, local.xz / 40.0).g < power.w * 1.15) {
		discard;
	}
#endif
#ifdef THIN
	// Cloak: a line of light moves from the bow to the stern, and the hull behind it disappears.
	if (power.w > 0.0) {
		float left = not_yet_gone(local, power.w, heat.y);
		if (left < 0.0) {
			discard;
		}
		EMISSION += vec3(0.35, 0.78, 1.0) * (exp(-left / 0.35) * 5.0 + exp(-left / 3.5) * 0.45);
	}
	// Folding: the light of the hull runs to the point in two waves and leaves the hull dark. Then
	// the point lights the hull that goes in.
	if (folds.w != 0.0) {
		vec3 its = hue_of(heat.zw);
		float whole = (abs(heat.y) - 2.5) / 0.055;
		if (folds.w < 0.0) {
			float behind = (from_eye.x + folds.w) / whole;
			EMISSION *= mix(1.0, 0.04, smoothstep(0.0, 0.10, behind));
			float swell = exp(-pow(behind / (behind > 0.0 ? 0.11 : 0.025), 2.0)) + 0.6 * exp(-pow((behind - 0.40) / 0.08, 2.0));
			float seams = leaking();
			float veins = dot(texture(lights, UV).rgb, vec3(1.0)) + 1.1 * seams * seams;      // the light runs along these
			EMISSION += mix(its, vec3(1.0), 0.35 * clamp(swell * veins, 0.0, 1.0)) * swell * (0.10 + 1.9 * min(veins, 2.0)) * (0.3 + 0.7 * open);
		} else {
			EMISSION = EMISSION * 0.04 + its * 3.0 * exp(-from_eye.y / (0.13 * whole)) * open
					* pow(0.5 + 0.5 * dot(NORMAL, normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(folds.xyz - STANDS, 0.0)).xyz)), 2.0);
		}
	}
	// A destroyed station: dark, burnt and full of holes. Its glass is gone.
	if (power.w < 0.0) {
		float left = left_standing(local, heat.y);
#ifdef PANE
		left = -1.0;
#endif
		if (is_stone) {                           // rock is burnt, but has no holes
			left = abs(left);
		}
		if (left < 0.0) {
			discard;
		}
		float burnt = smoothstep(0.7, 0.0, left);
		ALBEDO = mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.3, 0.6, 0.1))) * 0.7, 0.8) * mix(0.36, 0.07, burnt);      // soot covers the paint
		EMISSION *= 0.3;
		METALLIC *= 1.0 - burnt;
		ROUGHNESS = mix(ROUGHNESS, 0.95, burnt);
	}
	// A gate: what is beyond the opening is hidden, and the hull glows at the opening.
	if (mouth.xyz != vec3(0.0)) {
		vec3 at = (MODEL_MATRIX * vec4(STANDS, 1.0)).xyz;
		float left = dot(mouth.xyz, at) - mouth.w + (texture(noise, at.xz / 23.0 + fc_now * vec2(0.7, -0.5)).g - 0.5) * 1.6;
		if (left < 0.0) {
			discard;
		}
		EMISSION += fc_mouth_light * (exp(-left / max(0.9, pixel * 2.2)) * 5.0 + exp(-left / 8.0) * 0.4);
	}
#endif
#ifdef PANE
	// Clear from the front. At a flat angle a pane reflects the dark sky more than it lets through,
	// so only the dust on it is lit. It stays smooth when it is small on the screen.
	ALPHA = mix(cover, 1.0, pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0));
	ALBEDO *= cover;
	ROUGHNESS = finish.x;
#endif
}

void light() {
	float reach = LIGHT_IS_DIRECTIONAL ? ATTENUATION * sunlit : ATTENUATION;
	// The sun or a lamp of a port, but not the light of an event.
	if (has_surface && (LIGHT_IS_DIRECTIONAL || SPECULAR_AMOUNT > 1.0)) {
		vec3 comes = LIGHT_COLOR * reach * (LIGHT_IS_DIRECTIONAL ? fc_sun_strength : 1.0);
#ifdef CLOSE
		comes *= reaches(close_open, max(dot(NORMAL, LIGHT), 0.0)) * (LIGHT_IS_DIRECTIONAL ? fc_sun_share : 1.0);
#endif
#ifdef FINISH
		float facing = dot(NORMAL, LIGHT);
		vec3 into = shift_color * film.w * smoothstep(-0.5, 0.3, facing) * smoothstep(0.7, 0.0, facing) * 0.35;
		DIFFUSE_LIGHT += comes / PI * (max(facing, 0.0) + into);
		vec3 bare_shine = brushed_shine(NORMAL, LIGHT, VIEW, mix(vec3(0.05 * (1.0 - film.x * 0.3)), ALBEDO, METALLIC) * mute, ROUGHNESS, grain_way);
		vec3 coat_shine = shine(film_way, LIGHT, VIEW, vec3(0.05), film.y) * 0.6;
		vec3 both = (bare_shine * (1.0 - 0.35 * film.x) + coat_shine * film.x) * comes;
		// Highlights level off below white, and take on the second color at their edges.
		float level = max(both.r, max(both.g, both.b)) / most;
		SPECULAR_LIGHT += both / (1.0 + level) * mix(vec3(1.0), shift_color * 1.9, film.z / (1.0 + level));
#else
#ifdef CLOSE
		DIFFUSE_LIGHT += comes / PI * taken_in(dot(NORMAL, LIGHT));
		SPECULAR_LIGHT += held(comes / PI * smoothstep(0.0, 0.35, dot(NORMAL, LIGHT)) * from_behind(LIGHT, VIEW) * turned_away(NORMAL, VIEW, close_open, ALBEDO, ROUGHNESS, METALLIC) * close_edge);
		vec3 mirrored = comes * shine(NORMAL, LIGHT, VIEW, mix(vec3(close_straight), ALBEDO, METALLIC), ROUGHNESS) * glare(close_straight, ROUGHNESS, METALLIC) * (LIGHT_IS_DIRECTIONAL ? 1.0 : gloss_of(SPECULAR_AMOUNT, max(METALLIC, grown), ROUGHNESS));
		SPECULAR_LIGHT += levelled(over_paint(mirrored, ALBEDO, METALLIC));
#else
		DIFFUSE_LIGHT += comes / PI * max(dot(NORMAL, LIGHT), 0.0);
		SPECULAR_LIGHT += comes * shine(NORMAL, LIGHT, VIEW, mix(vec3(0.04), ALBEDO, METALLIC), ROUGHNESS);
#endif
#endif
	} else {
		shade(NORMAL, LIGHT, VIEW, LIGHT_COLOR, reach, LIGHT_IS_DIRECTIONAL, ALBEDO, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#ifdef FINISH
		if (film.x > 0.0) {                      // light of shots and explosions on the lacquer
			SPECULAR_LIGHT += LIGHT_COLOR / PI * shine(film_way, LIGHT, VIEW, vec3(0.05), max(film.y, 0.25)) * event_falloff(reach) * film.x * 2.0;
		}
#endif
	}
}
