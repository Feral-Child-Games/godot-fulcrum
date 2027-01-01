// Returns the light of an ion charge: thin arcs over the hull that move and fade. Three sets take
// turns. Each moves to another place only while it is dark, so nothing jumps. `at` is in units and
// `charge` from 0 to 1.
vec3 ion_arcs(sampler2D noise_map, float time, vec2 at, float charge) {
	float sum = 0.0;
	for (int i = 0; i < 3; i++) {
		float life = time * 0.9 + float(i) * 0.333;
		float go = floor(life);
		float age = life - go;
		vec2 p = at / 80.0 + fract(vec2(go * 0.618 + float(i) * 0.37, go * 0.414 + float(i) * 0.71));
		vec2 stray = texture(noise_map, p * 0.7 + vec2(time * 0.06, -time * 0.045)).rg - 0.5;
		float web = abs(texture(noise_map, p + stray * 0.06).r - 0.5);
		// A wave of light along the hull.
		float when = texture(noise_map, p * 0.2 + 0.3).g * 0.6;
		float burns = smoothstep(when - 0.1, when, age) * (1.0 - smoothstep(when + 0.15, when + 0.45, age))
				* smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.8, 1.0, age));
		sum += smoothstep(0.008 + 0.014 * burns, 0.0, web) * burns;
	}
	return vec3(0.58, 0.48, 1.0) * sum * 5.5 * charge;
}
