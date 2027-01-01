shader_type spatial;
render_mode world_vertex_coords;
// Hundreds of asteroids below the ships. They are on a tile that repeats without end, so no script
// has to move them.

#define FIELD
#include "rock.gdshaderinc"
#include "spin.gdshaderinc"

uniform float tile = 3400.0;
uniform vec4 built[16];                      // center and radius of the stations and gates here
uniform int built_count = 0;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	mat3 turning = spin(normalize(INSTANCE_CUSTOM.xyz), fc_now * INSTANCE_CUSTOM.w);
	vec3 off = turning * (VERTEX - origin);
	vec2 at = origin.xz + tile * round((CAMERA_POSITION_WORLD.xz - origin.xz) / tile);
	local = (VERTEX - origin) / size;
	tone = COLOR.rgb;
	below = -origin.y;
	NORMAL = turning * NORMAL;
	TANGENT = turning * TANGENT;
	BINORMAL = turning * BINORMAL;
	vec3 place = vec3(at.x, origin.y, at.y);
	for (int i = 0; i < built_count; i++) {
		if (distance(place, built[i].xyz) < built[i].w + size) {
			off = vec3(0.0);
		}
	}
	VERTEX = place + off;
}
