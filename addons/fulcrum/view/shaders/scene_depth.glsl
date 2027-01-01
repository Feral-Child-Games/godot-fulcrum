#[compute]
#version 450
// How near the nearest solid thing is at every point of the picture, for marks of the
// display that lie under the ships.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform sampler2D depth;
layout(r32f, set = 0, binding = 1) uniform restrict writeonly image2D copy;

void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = imageSize(copy);
	if (at.x < size.x && at.y < size.y) {
		imageStore(copy, at, vec4(textureLod(depth, (vec2(at) + 0.5) / vec2(size), 0.0).r));
	}
}
