shader_type spatial;
render_mode world_vertex_coords;
// The rocks of a planet's rings, for a close camera. They are on a tile that repeats around the
// position of the camera and turns with the rings. The disk fades where they appear.

#define FIELD
#include "rock.gdshaderinc"
#include "spin.gdshaderinc"
#include "planet_ring.gdshaderinc"

uniform vec3 heart;                          // center of the planet
uniform mat3 level;                          // from the axes of the disk, with Y toward the pole, to the scene
uniform float radius = 400.0;
uniform float tile = 1200.0;
uniform float turning_round = 0.0;           // rate at which the disk turns, in radians per second

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	mat3 turning = spin(normalize(INSTANCE_CUSTOM.xyz), fc_now * INSTANCE_CUSTOM.w);
	vec3 off = turning * (VERTEX - origin);
	vec3 eye = (CAMERA_POSITION_WORLD - heart) * level;
	vec2 swing = vec2(cos(fc_now * turning_round), sin(fc_now * turning_round));
	mat2 on = mat2(vec2(swing.x, swing.y), vec2(-swing.y, swing.x));
	vec2 foot = eye.xz * on;
	vec2 at = on * (origin.xz + tile * round((foot - origin.xz) / tile));
	// As many as the density of the disk there, and only where a single rock can be made out.
	float r = length(at) / radius;
	float away = length(vec3(at.x, origin.y, at.y) - eye);
	float there = step(fract(origin.x * 7.31), ring_at(r, 0.003)) * smoothstep(0.5, 0.36, away / tile);
	local = (VERTEX - origin) / size;
	tone = COLOR.rgb;
	below = 0.0;
	vec3 place = heart + level * vec3(at.x, origin.y, at.y);
	// Dark in the shadow of the planet.
	vec3 out_from = (place - heart) / radius;
	float back = dot(out_from, fc_toward_sun);
	tone *= back < 0.0 ? smoothstep(0.98, 1.03, length(out_from - fc_toward_sun * back)) : 1.0;
	NORMAL = level * (turning * NORMAL);
	TANGENT = level * (turning * TANGENT);
	BINORMAL = level * (turning * BINORMAL);
	VERTEX = place + level * off * there;
}
