// How a shield looks when it is hit. The position, reach, duration and strength of a hit are the
// same for all looks, from the table (blows.gdshaderinc).
//
// GLASS and LATTICE: cold light spreads over the hull from the hit, bright on edges and faint on
// flat plates (cold_light()), and a small ring opens on the shield (ring_light()). LATTICE shows a
// pattern in that ring.
// SMOOTH, THREADS and HEXAGONS: light runs over the shield, and more faintly over the hull
// (running_light()).

// Returns the size of a pixel in units, whatever the angle of the surface. `at` is relative to the
// camera.
float dot_at(vec3 at, mat4 projection, float dots) {
	return 2.0 * (projection[3][3] > 0.5 ? 1.0 : max(-at.z, 0.01)) / (abs(projection[1][1]) * dots);
}

// Returns how much of a weak shield is visible here: it flickers, breaks up and fades.
float still_holds(sampler2D noise_map, float time, vec3 at, float share, float long) {
	float weak = smoothstep(0.38, 0.12, share);
	if (weak <= 0.0) {
		return 1.0;
	}
	float patches = textureLod(noise_map, (at.xz + at.y) * 0.9 / long + floor(time * 11.0) * 0.137, 0.0).r;
	float flicker = 1.0 - 0.7 * step(0.6, hash12(vec2(floor(time * 24.0), 7.0)));
	return mix(1.0, smoothstep(0.50, 0.56, patches) * flicker * 0.8, weak);
}

// Returns the light of a shield on the hull. `edge` is 0 on flat plates and 1 on edges and sides,
// and `pixel` the size of a pixel in units.
vec3 cold_light(sampler2D noise_map, float time, vec3 at, float edge, float pixel) {
	float sum = 0.0;
	vec3 marks = vec3(0.0);              // light in the color of the weapon
	for (int i = 0; i < BLOWS; i++) {
		vec4 place = told(4 + i * 4);
		vec4 how = told(7 + i * 4);
		float done = (time - place.w) / how.y;
		if (done < 0.0 || done > 1.0) {
			continue;
		}
		float far = max(how.x, pixel * 34.0);           // at least a few pixels
		vec4 way = told(5 + i * 4);
		vec4 shot = told(6 + i * 4);
		int kind = int(shot.w + 0.5);
		vec3 off = at - place.xyz - (kind == TRAIL ? vec3(0.0) : way.xyz * how.w);
		if (kind == TRAIL) {
			// The trail of a beam: here the direction holds how far it went.
			float share = clamp(dot(off, way.xyz) / max(dot(way.xyz, way.xyz), 0.01), 0.0, 1.0);
			sum += bell(length(off - way.xyz * share) / (far * 0.16)) * (1.0 - done) * (1.0 - done) * how.z;
			continue;
		}
		// A shot that grazed the ship reaches farther ahead than back.
		float along = dot(off, way.xyz);
		float d = length(vec2(along / (along > 0.0 ? 1.0 + way.w * 0.7 : 1.0 - way.w * 0.4), length(off - way.xyz * along)));
		if (d > far) {
			continue;
		}
		float since = done * 0.6;
		float ends = smoothstep(1.0, 0.55, d / far);           // fades before it stops
		float spark = bell(d / (far * 0.11)) * exp(-since * 6.0);
		float light = 0.0;
		if (kind == BEAM) {
			light = bell(d / (far * 0.20)) + 0.35 * bell(d / (far * 0.45)) * (0.6 + 0.4 * cos(d * 40.0 / far - time * 50.0));
			light *= 1.0 - done;
		} else if (kind == ION) {
			light = 0.5 * bell(d / (far * 0.3)) * exp(-since * 5.0);
			marks += mix(shot.rgb, vec3(0.8, 0.85, 1.0), 0.5) * arcs_of(noise_map, at.xz + at.y + place.w * 40.0, time) * ends * (1.0 - done) * how.z * 1.6;
		} else if (kind == PLASMA) {
			// It stays where it hit and moves there.
			float boil = textureLod(noise_map, at.xz / far * 0.7 - time * 0.12, 1.0).g;
			light = smoothstep(0.42, 0.10, d / far + (boil - 0.5) * 0.4) * (1.0 - done);
		} else if (kind == FLAK) {
			// Many small points on the side that faces the hit.
			vec2 grid = at.xz / clamp(far * 0.05, pixel * 6.0, 4.0 + pixel * 6.0);
			vec2 dice = hash22(floor(grid) + place.w);
			light = 3.0 * bell(length(fract(grid) - 0.25 - 0.5 * dice) / 0.2) * step(0.5, dice.y) * step(dice.x * 0.4, done) * exp(-max(done - dice.x * 0.4, 0.0) * 9.0) * ends;
		} else {
			// A soft band that runs outward: narrow and fast for a shell, two of them for a heavy
			// warhead.
			float quick = kind == SLUG ? 1.7 : 1.0;
			float front = since * quick * far * 2.4;
			float wide = (far * 0.035 + since * far * 0.35) * (kind == SLUG ? 0.6 : 1.0);
			light = bell((d - front) / wide) * exp(-since * 5.0);
			if (kind == TORPEDO) {
				light += bell((d - front * 0.45) / wide) * exp(-since * 5.0) * 0.5;
			}
			if (kind >= MISSILE && kind <= ROCKET) {
				light *= exp(-1.6 * d / far);        // bright, but never all of a large ship
			}
			light *= ends;
		}
		sum += (light + spark) * how.z;
	}
	// Limits many hits at once, so that the ship stays visible.
	sum = sum / sqrt(sqrt(1.0 + sum * sum * sum * sum));
	return (told(1).rgb * sum + marks) * (0.35 + 3.2 * edge) * still_holds(noise_map, time, at, told(0).y, told(3).w);
}

// Adds what is special for the kind of weapon. `x` is the direction from the hit as a share of its
// reach, and `done` runs from 0 to 1.
vec3 of_its_kind(sampler2D noise_map, int kind, vec3 off, vec3 way, vec3 face, vec2 flat_at, vec3 hue, vec4 how, float d, float x, float done, float age, float time) {
	float near = max(1.0 - x, 0.0);
	if (kind == BOLT) {
		// It splashes: drops of light fly outward.
		vec2 round_it = normalize(on_face(off, face) + 0.0001);
		float drops = textureLod(noise_map, round_it * 0.16 + how.w, 1.0).g;
		return hue * smoothstep(0.50, 0.72, drops) * bell((x - (1.0 - exp(-done * 5.0)) * 0.8) / 0.20) * exp(-done * 3.5) * 1.3;
	}
	if (kind == SLUG) {
		// A dent with a bright edge that closes again.
		float lip = 0.10 + 0.08 * done;
		return vec3(0.75, 0.9, 1.0) * bell((x - lip) / 0.045) * exp(-done * 7.0) * 1.2;
	}
	if (kind == ION) {
		float spread = 0.25 + 0.75 * sqrt(done);
		return mix(hue, vec3(0.85, 0.85, 1.0), 0.45) * arcs_of(noise_map, flat_at + how.w * 40.0, time) * smoothstep(spread, spread * 0.4, x) * (1.0 - done) * 4.0;
	}
	if (kind == PLASMA) {
		float boil = textureLod(noise_map, flat_at * 0.020 + vec2(how.w, -time * 0.16), 2.0).g;
		float body = smoothstep(done * 0.9, done * 0.9 + 0.40, 0.95 - x * 1.9 + (boil - 0.5) * 1.5);
		return mix(hue * (0.30 + 0.5 * body), vec3(1.0, 0.85, 0.65), exp(-done * 7.0) * near * 0.6) * body * (1.0 - done * 0.7) * (0.6 + 0.8 * boil);
	}
	if (kind == BEAM) {
		float hum = 0.5 + 0.5 * cos(d * 1.9 - time * 80.0);
		return mix(hue, vec3(1.0), 0.65) * bell(d / (0.8 + how.x * 0.05)) * 4.0 + hue * hum * hum * exp(-d / (how.x * 0.28)) * 0.9;
	}
	if (kind == MISSILE || kind == TORPEDO || kind == ROCKET) {
		vec3 thrown = off - way * how.x * (kind == ROCKET ? 0.35 : 0.08) * done;
		float wide = min(how.x * 0.50, 20.0) * (1.0 - exp(-done * 11.0)) + 0.5;
		float boil = textureLod(noise_map, on_face(thrown, face) * 0.42 / (wide + 6.0) + vec2(how.w, time * 0.10), 1.5).g;
		float left_of_it = 1.0 - length(thrown) / wide + (boil - 0.45) * 2.0;
		vec3 made = fire_of(smoothstep(done * 1.3, done * 1.3 + 0.8, left_of_it) * (1.0 - done * 0.7));
		if (kind == TORPEDO) {
			// All of the side that was hit lights up.
			made += vec3(0.45, 0.62, 1.0) * smoothstep(0.0, 0.8, dot(face, -way)) * exp(-done * 6.0) * 0.40 * exp(-x * 0.7)
					* (int(told(2).x + 0.5) == SMOOTH ? 1.0 : smoothstep(1.3, 0.4, x));
		}
		return made;
	}
	if (kind == FLAK) {
		// Many small points on the side that faces the hit.
		vec2 grid = flat_at / clamp(how.x * 0.06, 2.2, 4.4);
		vec2 number = floor(grid);
		vec2 dice = hash22(number + how.w * 91.0);
		float late = age - dice.x * 0.30;
		float prick = bell(length(fract(grid) - 0.25 - 0.5 * dice) / 0.16) * step(0.45, dice.y) * step(0.0, late) * exp(-late * 7.0);
		return vec3(1.0, 0.82, 0.55) * prick * smoothstep(-0.5, 0.4, dot(face, -way)) * (0.35 + near) * 5.0;
	}
	if (kind == HOLE) {
		float rim = how.x * 0.30 * (1.0 - done * done);
		return vec3(0.8, 0.95, 1.0) * bell((d - rim) / (0.5 + how.x * 0.03)) * (1.0 - done) * 2.2;
	}
	if (kind == TRACTOR) {
		float circle = 0.5 + 0.5 * cos((x + age * 1.3) * 6.2832 / 0.26);
		return hue * circle * circle * circle * near * (1.0 - done) * 0.45;
	}
	return vec3(0.0);
}

// Returns the light that runs over the shield. `at` is the position and `face` the direction of the
// surface, `seen` runs from 0 (face on) to 1 (edge on), `form` is how much of an edge or hollow
// there is, and `pixel` the size of a pixel in units. On the hull below, only the wave is drawn and
// not the pattern of the shield.
vec3 running_light(sampler2D noise_map, float time, vec3 at, vec3 face, float seen, float form, float pixel, bool is_plating) {
	vec4 state = told(0);
	vec4 own = told(1);
	own.w *= exp2(ceil(log2(max(pixel * 5.0 / own.w, 1.0))));        // at least a few pixels
	vec4 skin_at = told(2);
	vec4 warn = told(3);
	int skin = int(skin_at.x + 0.5) - SMOOTH;
	vec2 flat_at = on_face(at, face);
	// Wide, and the same on both sides of an edge, so that light flows around it.
	vec2 broad = at.xz * 0.022 + at.y * vec2(0.013, 0.017);
	float grain = textureLod(noise_map, broad, 2.5).r - 0.5;
	float rim = seen * seen;
	float side = rim * seen;
	float pattern = 0.0;
	vec2 hexes = vec2(0.0);
	if (is_plating) {
		skin = 0;
	} else if (skin == 1) {
		pattern = threads(noise_map, flat_at, own.w * 0.75, time, pixel, 0.3);
	} else if (skin == 2) {
		hexes = cell_of(flat_at / own.w);
		pattern = smoothstep(0.045 + pixel / own.w * 0.7, 0.015, hexes.x);
	}
	vec3 sum = vec3(0.0);        // light of the shield
	vec3 extra = vec3(0.0);      // light of the weapon
	for (int i = 0; i < BLOWS; i++) {
		vec4 place = told(4 + i * 4);
		vec4 how = told(7 + i * 4);
		how.w = fract(place.w * 7.31 + float(i) * 0.137);       // a number for this hit
		float age = time - place.w;
		if (age < 0.0 || age > how.y) {
			continue;
		}
		vec4 way = told(5 + i * 4);
		vec4 shot = told(6 + i * 4);
		int kind = int(shot.w + 0.5);
		vec3 off = at - place.xyz;
		float done = age / how.y;
		if (kind == TRAIL) {
			// The trail of a beam: here the direction holds how far it went.
			float share = clamp(dot(off, way.xyz) / max(dot(way.xyz, way.xyz), 0.01), 0.0, 1.0);
			float wide = how.x * (0.30 + 0.35 * done);
			float ember = bell(length(off - way.xyz * share) / wide) * smoothstep(done, done + 0.35, 0.95 - done * 0.25 + grain);
			sum += mix(own.rgb, shot.rgb, 0.7 * (1.0 - done)) * ember * (1.0 - done) * how.z * (0.45 + 0.8 * rim + 0.5 * form + 0.7 * pattern);
			continue;
		}
		float along = dot(off, way.xyz);
		float aside = length(off - way.xyz * along);
		float d = length(vec2(along / (along > 0.0 ? 1.0 + way.w * 1.1 : 1.0 - way.w * 0.55), aside * (1.0 + way.w * 0.5)));
		float fade = (1.0 - done) * (1.0 - done) * how.z;
		// Bent by the pattern, and faster along edges, so that it is not a perfect ring.
		float x = d / how.x * (1.0 + grain * 1.1) - form * 0.05;
		float run = 1.0 - exp(-done * (kind == SLUG ? 2.4 : 3.4));
		float ahead = (x - run) / (0.07 + 0.16 * done);
		float wave = bell(ahead);
		float behind = smoothstep(0.6, -1.2, ahead);
		float near = max(1.0 - x, 0.0);
		// A soft wave that is faint on flat surfaces and bright on edges and sides.
		float light = wave * (0.11 + 1.1 * rim + 0.35 * form) * (0.35 + 0.65 * near) + behind * near * (0.05 + 0.40 * form + 0.55 * side);
		// Edges farther away light up faintly for a moment.
		light += bell((d * 0.55 / how.x - run) / 0.22) * side * 0.40 * exp(-d * 0.8 / how.x) * exp(-done * 5.0);
		if (skin == 0 || kind == SLUG) {
			float crest = 0.5 + 0.5 * cos((run - x) * 6.2832 / (kind == SLUG ? 0.24 : 0.17));
			crest *= crest;
			light += behind * near * crest * crest * (kind == SLUG ? 0.55 + 0.6 * rim : 0.22 + 0.5 * rim);
		}
		if (skin == 1) {
			light += pattern * near * (wave * 0.9 + behind * 0.75);
		} else if (skin == 2) {
			float mine = done - (1.0 - exp(-x * 1.2)) * 0.35 - hexes.y * 0.12;
			light += near * (pattern * (wave * 0.6 + behind * 0.55) + step(0.0, mine) * exp(-mine * (9.0 + 16.0 * hexes.y)) * 0.22);
		}
		light *= fade;
		if (kind == SLUG) {
			light *= smoothstep(0.02, 0.14, x);
		} else if (kind == FLAK) {
			light *= smoothstep(-0.2, 0.6, dot(face, -way.xyz));
		}
		vec3 hue = mix(own.rgb, shot.rgb, 0.6 * exp(-done * 6.0) * near);
		sum += mix(hue, vec3(0.75, 0.93, 1.0), smoothstep(0.6, 2.4, light) * 0.6) * light;
		float touch = exp(-dot(off, off) / (how.x * how.x * 0.004 + 0.3)) * exp(-age * 24.0) * how.z;
		extra += mix(shot.rgb, vec3(1.0), 0.6) * touch * 1.4;
		if (fc_simple) {
			extra += shot.rgb * near * near * exp(-done * 5.0) * how.z * 0.8;
		} else if (x < 1.6) {
			extra += of_its_kind(noise_map, kind, off, way.xyz, face, flat_at, shot.rgb, how, d, x, done, age, time) * (0.55 + 0.45 * rim + 0.25 * form);
		}
	}
	// A weak shield is uneven at first. Near the end it breaks up, flickers and changes its color.
	float worn = smoothstep(0.55, 0.25, state.y);
	float torn = smoothstep(0.28, 0.14, state.y);
	if (worn > 0.0) {
		float patches = textureLod(noise_map, broad * 1.7 + vec2(floor(time * 7.0) * 0.031, 0.0), 1.5).r;
		float gap = skin == 2 ? step(hexes.y, 0.42) : smoothstep(0.50, 0.44, patches);
		float lip = skin == 2 ? 0.0 : bell((patches - 0.52) / 0.018);
		float amount = dot(sum, vec3(0.33));
		sum *= mix(1.0, 0.45 + 1.1 * patches, worn) * (1.0 - gap * torn);
		sum += amount * lip * torn * 1.6;
		sum *= 1.0 - torn * 0.55 * step(0.55, hash12(vec2(floor(time * 26.0), 7.0)));
		sum = mix(sum, warn.rgb * dot(sum, vec3(0.6)), torn * 0.75);
	}
	float since = time - state.z;
	if (since >= 0.0 && since < 0.9) {
		// Collapse: from the last hit all of it flares once and breaks open.
		float far = length(at - skin_at.yzw) / warn.w;
		float front = 1.0 - exp(-since * 9.0);
		float wave = bell((far - front) / 0.10);
		float passed = smoothstep(front, front - 0.12, far);
		float shreds = textureLod(noise_map, broad * 2.2, 1.0).r;
		float holds = smoothstep(since * 0.75 + 0.22, since * 0.75 + 0.28, shreds) * (1.0 - since / 0.9);
		float lip = bell((shreds - since * 0.75 - 0.27) / 0.02) * (1.0 - since / 0.9);
		sum += mix(own.rgb, vec3(0.85, 0.95, 1.0), 0.3) * wave * (0.07 + 0.75 * rim + 0.30 * form);
		sum += mix(own.rgb, warn.rgb, smoothstep(0.1, 0.5, since)) * passed * (holds * (0.04 + 0.55 * side + 0.25 * pattern) + lip * 0.8);
	}
	since = time - state.w;
	if (since >= 0.0 && since < 1.1) {
		// Return: it closes over the ship from the stern.
		float place = at.z / warn.w + 0.5 + grain * 0.12;
		float line = since * 1.15 - 0.05;
		sum += own.rgb * (bell((place - line) / 0.022) * (0.55 + 0.9 * rim) + smoothstep(line, line - 0.30, place) * smoothstep(line - 0.7, line - 0.3, place) * (0.05 + 0.6 * side + 0.35 * pattern));
	}
	sum += extra * 0.6;
	// Limits many hits at once, so that the ship stays visible.
	return sum * 2.1 / (1.0 + 0.30 * dot(sum, vec3(1.0)));
}

// The share that falls on the hull.
vec3 on_plating(sampler2D noise_map, float time, vec3 at, vec3 face, float seen, float form, float pixel) {
	if (row < 0 || time > told(0).x) {
		return vec3(0.0);
	}
	if (int(told(2).x + 0.5) < SMOOTH) {
		return cold_light(noise_map, time, at, seen * seen, pixel);
	}
	return fc_simple ? vec3(0.0) : running_light(noise_map, time, at, face, seen, form, pixel, true);
}
