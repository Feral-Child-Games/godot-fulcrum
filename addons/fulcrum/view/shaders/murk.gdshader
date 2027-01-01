shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never, depth_test_disabled, skip_vertex_transform;
// Hides objects that are far from the watched ship. It draws the sky again on top of everything,
// more opaque with distance. A planet or station fades as a whole, by the distance to its closest
// edge. It is fully visible while the ship is over any part of it. Ships above it are as visible as
// it is, or they would leave holes in it. Beyond its edge, that changes gradually to the value for
// their own distance.

#include "backdrop.gdshaderinc"

const int MOST = 16;                         // as in FcDeepSpace

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec2 round_ship;                     // position of the watched ship on the plane
uniform float ship_reach = 0.0;              // distance from its middle to its farthest point, within which nothing is dimmed
uniform float murk = 0.0;                    // share of light lost at a distance of 1 unit; it grows with the square of the distance
uniform int body_count = 0;                  // number of planets and stations
uniform vec4 bodies[MOST];                   // center, and radius with everything around it
uniform vec4 boxes[MOST];                    // half the size of a station; for a planet, w is the radius with its air

varying vec3 ray;
varying flat vec2 seen[MOST];                // share that each has lost, and how much smaller it looks than on the plane

float lost_at(float away) {
	return min(murk * away * away, 1.0) * smoothstep(ship_reach, ship_reach * 1.5 + 1.0, away);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
	vec4 far = INV_PROJECTION_MATRIX * vec4(VERTEX.xy, 0.5, 1.0);
	ray = (INV_VIEW_MATRIX * vec4(far.xyz / far.w, 0.0)).xyz;
	vec3 ship = vec3(round_ship.x, 0.0, round_ship.y) - CAMERA_POSITION_WORLD;
	for (int i = 0; i < body_count; i++) {
		vec3 to = bodies[i].xyz - CAMERA_POSITION_WORLD;
		float times = CAMERA_POSITION_WORLD.y / -to.y;
		// The distance from the ship to where the body is seen, up to the edge of its cone.
		vec3 way = to * times - ship;
		way /= max(length(way), 0.001);
		float wide = bodies[i].w / length(to);
		to = normalize(to);
		float a = dot(to, way) * dot(to, way) - 1.0 + wide * wide;
		float b = dot(to, way) * dot(to, ship) - (1.0 - wide * wide) * dot(ship, way);
		float c = dot(to, ship) * dot(to, ship) - (1.0 - wide * wide) * dot(ship, ship);
		seen[i] = vec2(c < 0.0 ? lost_at(-c / (b + sqrt(max(b * b - a * c, 0.0)))) : 0.0, times);
	}
}

void fragment() {
	vec3 way = normalize(ray);
	float lost = lost_at(length(CAMERA_POSITION_WORLD.xz - way.xz * (CAMERA_POSITION_WORLD.y / min(way.y, -0.0001)) - round_ship));
	if (body_count > 0) {
		vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_texture, SCREEN_UV, 0.0).r, 1.0);
		vec3 solid = (INV_VIEW_MATRIX * vec4(behind.xyz / behind.w, 1.0)).xyz;
		float over = lost;                       // for ships and other objects above it
		float own = -1.0;                        // for the body at this pixel: a station first, then a planet, then what circles it
		float first = 3.0;
		for (int i = 0; i < body_count; i++) {
			vec3 to = bodies[i].xyz - CAMERA_POSITION_WORLD;
			float miss = length(cross(to, way));
			float beside = max(miss - bodies[i].w, 0.0) * seen[i].y * sqrt(murk);     // 1 is the distance at which nothing is visible
			over = min(over, mix(seen[i].x, lost, smoothstep(0.0, 0.5, beside)));
			vec3 in_box = abs(solid - bodies[i].xyz) / max(boxes[i].xyz, 0.001);
			float inside = max(in_box.x, max(in_box.y, in_box.z));
			float place = inside < 1.0 ? inside : miss < boxes[i].w ? 1.0 + miss / boxes[i].w : boxes[i].w > 0.0 && miss < bodies[i].w ? 2.0 + miss / bodies[i].w : 3.0;
			if (place < first) {
				first = place;
				own = seen[i].x;
			}
		}
		lost = own < 0.0 ? over : own;
	}
	if (lost <= 0.0) {
		discard;
	}
	ALBEDO = backdrop(SCREEN_UV, ray, VIEWPORT_SIZE.y);
	ALPHA = lost;
}
