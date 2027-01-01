// Thin gas far below the ships, in layers at different depths that move at different speeds with
// the camera. It is part of the backdrop, so it is never drawn over a ship, station, asteroid or
// planet.

uniform vec3 colour;
uniform vec3 lit;                            // color where the sun shines through
uniform float amount = 0.5;
uniform float near_amount = 1.0;              // amount of gas close below the ships, more inside a cloud
uniform float wisps = 0.0;                   // amount of drifting clouds, in a nebula or storm
uniform vec3 wisp_colour;
uniform vec3 wisp_lit;
uniform vec2 toward_sun_flat = vec2(-0.7, -0.7);
const int LIGHTS = 7;                        // first column of `facts` with the lights near the ships: position and reach
const int LIGHT_COLOURS = 23;                // first column with the colors of those lights

vec2 at_depth(vec3 eye, vec3 ray, float below) {
	return eye.xz + ray.xz * ((eye.y + below) / -ray.y);
}

float gas(vec2 p, float wide) {
	float broad = texture(noise, p / wide).r;
	float torn = texture(noise, p / wide * 2.7 + broad * 0.22).r;
	return smoothstep(0.42, 0.95, broad * 0.62 + torn * 0.42);
}

float wisp(vec2 p, float wide) {
	float broad = texture(noise, p / wide).r;
	float torn = texture(noise, p / wide * 3.1 + broad * 0.3).r;
	return smoothstep(0.50, 0.86, broad * 0.6 + torn * 0.45);
}

// Returns the light of the gas, and in alpha the share of the light behind it that it hides. `spot`
// is the position on the screen, and `open` how much of the starlight the painted clouds let
// through.
vec4 haze(vec3 eye, vec3 ray, vec2 spot, float open) {
	float now = fact(0).w;
	int light_count = int(fact(2).y);
	vec2 low = at_depth(eye, ray, 230.0);
	vec2 mid = at_depth(eye, ray, 130.0);
	vec2 high = at_depth(eye, ray, 45.0);
	float near_gas = gas(high + 300.0, 800.0);
	float mid_gas = gas(mid, 1150.0);
	float g = gas(low + 700.0, 1700.0) * 0.34;
	g += mid_gas * 0.30 * (1.0 - g);
	g += min(near_gas * 0.16 * near_amount * near_amount, 0.6) * (1.0 - g);
	g *= amount;
	vec3 way = normalize(ray);
	// A light makes the gas around it visible, less with distance. It works only where there is
	// gas: in front of a cloud, or inside one. Empty space stays black.
	vec3 lit_up = vec3(0.0);
	if (light_count > 0) {
		float torn = texture(noise, high / 260.0).r * 0.7 + texture(noise, high / 84.0 + 0.2).r * 0.3;
		float thick = 0.42 + 0.60 * mid_gas + (0.42 + 0.4 * near_gas) * smoothstep(0.28, 0.80, torn);
		for (int i = 0; i < light_count; i++) {
			vec4 spot_of = fact(LIGHTS + i);
			vec3 to = spot_of.xyz - eye;
			float off = length(to - way * dot(to, way)) / spot_of.w;
			// It fades well before the end of its reach, so its edge is not visible.
			float near = max(1.0 - off, 0.0);
			// The pattern of the gas depends on the size of the light, or a small light would look
			// like a disk.
			float own = texture(noise, (high - spot_of.xz) / (spot_of.w * 1.7) + float(i) * 0.37).r;
			near *= mix(0.62, 1.22, smoothstep(0.30, 0.70, own));
			lit_up += fact(LIGHT_COLOURS + i).rgb * near * near * (0.35 + 0.95 * near);
		}
		lit_up *= thick * max(smoothstep(0.08, 0.55, 1.0 - open), min((near_amount - 1.0) * 1.5, 1.0));
	}
	float sunny = clamp(0.5 + dot(spot - 0.5, toward_sun_flat) * 0.9, 0.0, 1.0);
	vec3 c = mix(colour, lit, 0.15 + sunny * sunny * 0.6) * g;
	if (wisps > 0.0) {
		float w = wisp(high + vec2(now * 4.0, now * 1.5), 1250.0) * 0.6 + wisp(mid + vec2(-now * 3.0, now * 5.0) + 400.0, 900.0) * 0.5;
		float a = min(w * wisps * 0.34, 0.24) * mix(0.35, 1.0, smoothstep(2300.0, 1000.0, eye.y));      // weaker from far away, where they would be too small
		c = c * (1.0 - a) + mix(wisp_colour, wisp_lit, w * 0.5) * a;
		g += a * (1.0 - g);
	}
	return vec4(c + lit_up, g);
}
