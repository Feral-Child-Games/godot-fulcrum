#[compute]
#version 450
// Bends the finished picture round one point, planet, hulls, beams and all, within a circle.
// Where something falls in on itself, everything is seen nearer to the middle than it is; round a
// wormhole, what lies beside it farther out. Always straight toward the middle or away from it, so
// that all that bends runs in circles round it. Run twice: the first time it only copies the
// circle's part of the picture, which the second reads from.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform sampler2D from;
layout(rgba16f, set = 0, binding = 1) uniform restrict writeonly image2D to;
layout(push_constant) uniform Pull {
	vec2 middle;                // pixels
	float reach;                // pixels
	float strength;             // 0 to 1; below 0 it copies
	float rim;                  // of a wormhole: how far out its own light ends, in shares of the reach; 0 for a fall
	float spare;
	float spare2;
	float spare3;
} pull;

#include "beside_hole.gdshaderinc"

void main() {
	ivec2 size = imageSize(to);
	ivec2 at = ivec2(floor(pull.middle - pull.reach)) - 2 + ivec2(gl_GlobalInvocationID.xy);     // the copy has a rim to spare, for what is read at the edge
	if (at.x < 0 || at.y < 0 || at.x >= size.x || at.y >= size.y) {
		return;
	}
	if (pull.strength < 0.0) {
		imageStore(to, at, texelFetch(from, at, 0));
		return;
	}
	vec2 off = vec2(at) + 0.5 - pull.middle;
	float r = length(off) / pull.reach;
	if (r >= 1.0 || r <= 0.0) {
		return;
	}
	if (pull.rim > 0.0) {
		float s = r / pull.rim;
		if (s > 1.0) {          // the hole itself stays as it is, to the pixel
			vec2 place = pull.middle + off * (1.0 - drawn_out(s, pull.strength) / s);
			imageStore(to, at, vec4(textureLod(from, 1.0 - abs(1.0 - abs(place / vec2(size))), 0.0).rgb, 1.0));
		}
		return;
	}
	float seen = r + pull.strength * (sqrt(r) - r) * (1.0 - r);     // how far out it is in truth
	vec2 way = off / (r * pull.reach);
	// Squeezed together along the way in: as many looks as pixels fall on this one, up to six.
	float squeezed = 1.0 + pull.strength * (0.5 / sqrt(r) - 1.0) * (1.0 - r);
	int looks = clamp(int(ceil(squeezed)), 1, 6);
	vec3 sum = vec3(0.0);
	for (int i = 0; i < looks; i++) {
		vec2 place = pull.middle + way * (seen * pull.reach + squeezed * ((float(i) + 0.5) / float(looks) - 0.5));
		sum += textureLod(from, 1.0 - abs(1.0 - abs(place / vec2(size))), 0.0).rgb;        // mirrored past the edge of the picture
	}
	imageStore(to, at, vec4(sum / float(looks), 1.0));
}
