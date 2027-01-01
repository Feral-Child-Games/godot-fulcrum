// A hull seen from a few metres, as in a port or shipyard. It is not used in flight. The textures
// of the hull give the material: bare metal, or paint, fibre and rubber, by their roughness. A
// grown hull has horn, hide and wet flesh, without lacquer. This file adds details finer than those
// textures, and the reflections of uneven plates. Lengths are in metres, whatever the unit of the
// hull.

const float DENTS = 1.4;                     // distance between two bulges of a plate
const float DUST_ROUGH = 0.80;
const float GLOSS = 0.70;                    // factor on the roughness of intact paint under lacquer
const float SOUND = 0.90;                    // factor on the brightness of white paint, compared to space
const float HIGHEST = 3.0;                   // brightness at which highlights level off
const float DULL = 0.15;                     // share of the reflection of a lamp that dull paint shows, compared to lacquer
const float EDGE_DULL = 0.40;                // share of the light at an edge of lacquer or metal that dull paint, hide and rubber show
const float EDGE_MOST = 0.7;                 // the largest share of that light that is visible
const float DRY = 0.25;                      // SPECULAR of dry hide and horn; at 0.5 a dark back would look white
const float HIDE = 1.6;                      // factor on the brightness of hide, compared to flight
const float WET = 0.5;                       // the same for wet flesh, eyes and the worn edge of a horn
const float LACQUER = 0.62;                  // SPECULAR of intact paint; at 0.82 white paint would look like steel

// Global shader parameters. A game sets them for the place in which a ship is shown.
global uniform mat3 fc_around_ship;             // light from the right, the left and above
global uniform mat3 fc_around_ship_more;        // light from below, the side of the camera and the far side
global uniform bool fc_has_around;              // if false, the sky of the scene is used, as in flight
global uniform vec4 fc_ground_dust;             // color of the dust in this place, and how much of it lies on a ship
global uniform float fc_sun_share;
global uniform float fc_edge_light;             // how much of the light behind a ship shows at its edges
uniform bool own_shade = false;              // the baked occlusion fits the visible surface. In the model for flight, two walls can share a place in the texture, so there it is used only for ambient light.
uniform float grown = 0.0;                   // 1 for a hull of horn, hide and flesh

varying float close_open;                    // values that light() needs
varying float close_straight;
varying float close_lacquer;                 // how much of the reflection in the lacquer is seen from here
varying float close_edge;                    // how much of the light at edges a point gets; a flat deck seen from a low angle is not an edge

// Returns the light that a surface gets from its surroundings, by its direction in the world. The
// floor counts as an area, so an upright side sees half of it.
vec3 comes_back(vec3 way) {
	vec3 share = way * way;
	return (way.x > 0.0 ? fc_around_ship[0] : fc_around_ship[1]) * share.x + fc_around_ship[2] * (way.y > 0.0 ? share.y : 0.0) + fc_around_ship_more[0] * pow(max(0.5 - 0.5 * way.y, 0.0), 1.4) + (way.z > 0.0 ? fc_around_ship_more[1] : fc_around_ship_more[2]) * share.z;
}

// Returns how much of the light of a lamp a point reflects, by the angle. In a grown hull, light
// enters the surface and comes out red beyond the edge of the shadow.
vec3 taken_in(float facing) {
	return vec3(max(facing, 0.0)) + grown * vec3(0.085, 0.030, 0.026) * smoothstep(-0.45, 0.10, facing) * smoothstep(0.55, 0.0, facing);
}

// Light from a lamp does not reach the bottom of a joint either. Only half of `open` counts,
// because the other half is the occlusion of the whole hull, which has its own shadows.
float reaches(float open, float facing) {
	float part = 0.5 + 0.5 * open;
	return clamp(facing + 2.0 * part * part - 1.0, 0.0, 1.0);
}

// On a hull so large that a pixel covers more than about ten centimetres, lacquer looks like paint
// and not like a mirror.
float lacquer_seen(float metres) {
	return smoothstep(0.25, 0.10, metres);
}

// Returns how much of a lamp at a low angle is reflected: all of it by lacquer and metal, a seventh
// by dull paint, almost nothing by dry hide. `straight` is as in light().
float glare(float straight, float rough, float bare) {
	return mix(mix(1.0, DULL, (1.0 - bare) * (1.0 - close_lacquer * smoothstep(0.50, 0.28, rough))), min(straight / (0.16 * WET * WET), 1.0), grown);
}

// Returns the light from behind that shows at the edge of a shape, where nothing covers it. Metal
// and lacquer keep its color, colored lacquer mostly has its own hue. Dull paint and hide show
// less, in their own color.
vec3 turned_away(vec3 normal, vec3 eye, float open, vec3 tone, float rough, float bare) {
	float bright = max(bare, close_lacquer * smoothstep(0.50, 0.28, rough)) * (1.0 - grown);
	// On lacquer and hide it is a narrow line.
	float away = pow(1.0 - clamp(dot(normal, eye), 0.0, 1.0), mix(4.0, 10.0, max(bright * (1.0 - bare), grown)));
	float most_ = max(tone.r, max(tone.g, tone.b));
	vec3 hue = tone / max(most_, 0.05);
	float coloured = smoothstep(0.05, 0.40, (most_ - min(tone.r, min(tone.g, tone.b))) / (most_ + 0.1)) * (1.0 - bare);
	return fc_edge_light * away * open * open * mix(EDGE_DULL * (0.3 + 0.7 * hue), mix(vec3(1.0), hue, 0.8 * coloured), bright);
}

// Returns how much a lamp is behind the object, on the side of this edge.
float from_behind(vec3 lamp, vec3 eye) {
	return smoothstep(0.35, -0.45, dot(lamp, eye));
}

// Paint stays visible under a lamp, however close it is.
vec3 held(vec3 edge) {
	return edge / (1.0 + max(edge.r, max(edge.g, edge.b)) / EDGE_MOST);
}

// The bright surroundings behind the ship, where a surface seen at a low angle reflects them.
vec3 far_side(vec3 mirrored) {
	return (mirrored.x > 0.0 ? fc_around_ship[0] : fc_around_ship[1]) * abs(mirrored.x) + fc_around_ship[2] * max(mirrored.y, 0.0) + fc_around_ship_more[2] * max(-mirrored.z, 0.0);
}

// Paint keeps its color under a lamp. Only the middle of the highlight is visible, and on colored
// paint it has the hue of the paint.
vec3 over_paint(vec3 mirrored, vec3 tone, float bare) {
	float most_ = max(tone.r, max(tone.g, tone.b));
	float coloured = smoothstep(0.05, 0.40, (most_ - min(tone.r, min(tone.g, tone.b))) / (most_ + 0.1));
	float level = max(mirrored.r, max(mirrored.g, mirrored.b));
	vec3 seen = mirrored * level / (level + 0.6) * mix(vec3(1.0), tone / max(most_, 0.05), 0.7 * coloured * smoothstep(2.0, 0.3, level));
	return mix(seen, mirrored, max(bare, grown));
}

// With more light a highlight gets wider, and only its middle is nearly white.
vec3 levelled(vec3 mirrored) {
	return mirrored / (1.0 + max(mirrored.r, max(mirrored.g, mirrored.b)) / HIGHEST);
}

// Returns the tilt of a plate at a point. No plate is perfectly flat, and reflections show it.
vec3 swelling(vec3 at, vec3 out_way) {
	const float STEP = 0.10;
	vec3 share = pow(abs(out_way), vec3(4.0));
	vec2 flat_at = share.y > max(share.x, share.z) ? at.xz : share.x > share.z ? at.zy : at.xy;
	flat_at /= DENTS * 21.0;
	float here = texture(noise, flat_at).g;
	vec2 slope = vec2(texture(noise, flat_at + vec2(STEP / (DENTS * 21.0), 0.0)).g, texture(noise, flat_at + vec2(0.0, STEP / (DENTS * 21.0))).g) - here;
	return share.y > max(share.x, share.z) ? vec3(slope.x, 0.0, slope.y) : share.x > share.z ? vec3(0.0, slope.y, slope.x) : vec3(slope, 0.0);
}

// Returns how much of the surroundings a point reflects if `open` is the visible share of the sky.
// From Lagarde and de Rousiers, "Moving Frostbite to PBR".
float mirrors(float open, float facing, float rough) {
	return clamp(pow(facing + open, exp2(-16.0 * rough - 1.0)) - 1.0 + open, 0.0, 1.0);
}

// A lamp seen from close by: paler and brighter from the front, less so for a saturated color.
// Light from a grown hull looks as in flight.
vec3 tube_light(vec3 own, float faces) {
	float most_ = max(own.r, max(own.g, own.b));
	float pale = min(own.r, min(own.g, own.b)) / max(most_, 0.0001);
	return mix(mix(own, vec3(most_), 0.45 * pow(faces, 3.0) * pale) * mix(0.8, 2.6, faces * faces), own, grown);
}

// The texture of lamps has faint squares from compression where there are no lamps. This removes
// them.
vec3 without_squares(vec3 lamp) {
	return max(lamp - 0.0012, 0.0);
}

// Limits how bright a lamp is in a reflection. Lacquer shows it as a small spot; metal and rough
// hide show it all over, so it must be dimmer there.
float gloss_of(float said, float bare, float rough) {
	return mix(0.5 * said, 1.0, bare * smoothstep(0.12, 0.35, rough));
}

void come_close(vec3 at, vec3 out_way, mat3 seen_by, vec3 eye, float open, inout vec3 normal, inout vec3 colour, inout float rough, inout float metal, inout float straight) {
	vec4 broad = laid_on(noise, at, out_way, 9.0);
	vec4 fine = laid_on(noise, at, out_way, 0.9);
	float smooth_ = smoothstep(0.62, 0.30, rough) * (1.0 - metal) * (1.0 - grown);    // intact paint
	normal = normalize(normal + seen_by * swelling(at, out_way) * mix(0.03, 0.035, smooth_) * (1.0 - grown));
	// Dust of the place on surfaces that face up. It is thicker on dull plates than on smooth ones,
	// and in joints and hollows. There is little on hide.
	float faces_up = smoothstep(0.25, 0.95, out_way.y);
	float held_there = smoothstep(0.96, 0.55, open) * mix(0.35, 0.9, faces_up);
	float lies = fc_ground_dust.a * mix(1.0, 0.15, grown) * max(faces_up * mix(0.15, 0.6, smoothstep(0.30, 0.65, rough)) * (0.7 + 0.6 * fine.g), held_there);
	rough = clamp(mix(rough + (fine.g - 0.5) * 0.06, DUST_ROUGH, lies), 0.07, 1.0) * mix(1.0, GLOSS, smooth_ * (1.0 - lies));
	metal *= 1.0 - lies;
	float held = mirrors(open, clamp(dot(normal, eye), 0.0, 1.0), rough);
	straight = mix(mix(0.5, LACQUER, smoothstep(0.55, 0.30, rough)), mix(DRY, WET, smoothstep(0.36, 0.16, rough)), grown) * held;
	colour *= mix(1.0, held, metal) * mix(1.0, HIDE, grown);
	float brightest = max(colour.r, max(colour.g, colour.b));
	float white = 1.0 - (brightest - min(colour.r, min(colour.g, colour.b))) / max(brightest, 0.01);
	colour *= mix(1.0, SOUND, smoothstep(0.04, 0.30, dot(colour, vec3(0.3, 0.6, 0.1))) * white * (1.0 - metal));
	colour = mix(colour, fc_ground_dust.rgb, lies * 0.8);
}
