#[compute]
#version 450
// Packs a picture into BC7 blocks, a quarter of its size on the card. Every block of
// 4 x 4 pixels becomes two colours and sixteen steps between them (BC7 mode 6).

layout(local_size_x = 8, local_size_y = 8) in;

layout(set = 0, binding = 0, std430) readonly buffer Pixels { uint pixels[]; };
layout(set = 0, binding = 1, std430) writeonly buffer Blocks { uint blocks[]; };
layout(push_constant) uniform Copy {
	uint wide;
	uint high;
	uint first_pixel;
	uint first_block;
} copy;

const float STEPS[16] = float[](0.0, 4.0, 9.0, 13.0, 17.0, 21.0, 26.0, 30.0, 34.0, 38.0, 43.0, 47.0, 51.0, 55.0, 60.0, 64.0);

vec4 pixel[16];
int step_of[16];

// The nearest colour an end can be: seven bits a channel and one bit they share.
void settle(vec4 wanted, out ivec4 kept, out int shared_bit) {
	float best = 1e9;
	for (int p = 0; p < 2; p++) {
		ivec4 q = ivec4(clamp(floor((wanted - float(p)) * 0.5 + 0.5), 0.0, 127.0));
		vec4 off = vec4(q * 2 + p) - wanted;
		float wrong = dot(off, off);
		if (wrong < best) {
			best = wrong;
			kept = q;
			shared_bit = p;
		}
	}
}

float choose_steps(vec4 a, vec4 b) {
	vec4 way = b - a;
	float long_squared = max(dot(way, way), 0.0001);
	float wrong = 0.0;
	for (int i = 0; i < 16; i++) {
		float t = clamp(dot(pixel[i] - a, way) / long_squared, 0.0, 1.0) * 64.0;
		int s = int(t * 15.0 / 64.0 + 0.5);
		if (s > 0 && abs(STEPS[s - 1] - t) < abs(STEPS[s] - t)) {
			s--;
		}
		if (s < 15 && abs(STEPS[s + 1] - t) < abs(STEPS[s] - t)) {
			s++;
		}
		step_of[i] = s;
		vec4 off = floor((a * (64.0 - STEPS[s]) + b * STEPS[s] + 32.0) / 64.0) - pixel[i];
		wrong += dot(off, off);
	}
	return wrong;
}

void main() {
	uvec2 many = max((uvec2(copy.wide, copy.high) + 3u) / 4u, uvec2(1u));
	uvec2 at = gl_GlobalInvocationID.xy;
	if (at.x >= many.x || at.y >= many.y) {
		return;
	}
	vec4 middle = vec4(0.0);
	for (int i = 0; i < 16; i++) {
		uvec2 p = min(at * 4u + uvec2(i % 4, i / 4), uvec2(copy.wide, copy.high) - 1u);
		pixel[i] = floor(unpackUnorm4x8(pixels[copy.first_pixel + p.y * copy.wide + p.x]) * 255.0 + 0.5);
		middle += pixel[i] / 16.0;
	}
	// The line through the colours along which they differ most.
	mat4 spread = mat4(0.0);
	for (int i = 0; i < 16; i++) {
		vec4 off = pixel[i] - middle;
		spread += outerProduct(off, off);
	}
	vec4 way = spread[0] + spread[1] + spread[2] + spread[3] + vec4(0.01, 0.012, 0.011, 0.0);
	for (int i = 0; i < 6; i++) {
		way = spread * way;
		way /= max(max(abs(way.x), abs(way.y)), max(max(abs(way.z), abs(way.w)), 0.0001));
	}
	way = dot(way, way) > 0.0001 ? normalize(way) : vec4(0.577, 0.577, 0.577, 0.0);
	float least = 1e9;
	float most = -1e9;
	for (int i = 0; i < 16; i++) {
		float t = dot(pixel[i] - middle, way);
		least = min(least, t);
		most = max(most, t);
	}
	vec4 a = clamp(middle + way * least, 0.0, 255.0);
	vec4 b = clamp(middle + way * most, 0.0, 255.0);

	ivec4 kept_a;
	ivec4 kept_b;
	int bit_a;
	int bit_b;
	int steps[16];
	float best = 1e12;
	for (int round = 0; round < 4; round++) {
		ivec4 qa;
		ivec4 qb;
		int pa;
		int pb;
		settle(a, qa, pa);
		settle(b, qb, pb);
		float wrong = choose_steps(vec4(qa * 2 + pa), vec4(qb * 2 + pb));
		if (wrong < best) {
			best = wrong;
			kept_a = qa;
			kept_b = qb;
			bit_a = pa;
			bit_b = pb;
			steps = step_of;
		}
		// With those steps chosen, the ends that suit them best.
		float aa = 0.0;
		float bb = 0.0;
		float ab = 0.0;
		vec4 ax = vec4(0.0);
		vec4 bx = vec4(0.0);
		for (int i = 0; i < 16; i++) {
			float t = STEPS[step_of[i]] / 64.0;
			aa += (1.0 - t) * (1.0 - t);
			bb += t * t;
			ab += t * (1.0 - t);
			ax += pixel[i] * (1.0 - t);
			bx += pixel[i] * t;
		}
		float whole = aa * bb - ab * ab;
		if (abs(whole) < 0.0001) {
			break;
		}
		a = clamp((ax * bb - bx * ab) / whole, 0.0, 255.0);
		b = clamp((bx * aa - ax * ab) / whole, 0.0, 255.0);
	}
	// The first step is stored without its top bit, so it must lie in the lower half.
	if (steps[0] > 7) {
		ivec4 q = kept_a;
		kept_a = kept_b;
		kept_b = q;
		int p = bit_a;
		bit_a = bit_b;
		bit_b = p;
		for (int i = 0; i < 16; i++) {
			steps[i] = 15 - steps[i];
		}
	}
	uint word[4] = uint[](1u << 6, 0u, 0u, 0u);
	int place = 7;
	for (int c = 0; c < 4; c++) {
		for (int e = 0; e < 2; e++) {
			uint value = uint(e == 0 ? kept_a[c] : kept_b[c]);
			word[place >> 5] |= value << (place & 31);
			if ((place & 31) > 25) {
				word[(place >> 5) + 1] |= value >> (32 - (place & 31));
			}
			place += 7;
		}
	}
	word[1] |= uint(bit_a) << 31;
	word[2] |= uint(bit_b);
	place = 65;
	for (int i = 0; i < 16; i++) {
		word[place >> 5] |= uint(steps[i]) << (place & 31);
		if (i > 0 && (place & 31) > 28) {
			word[(place >> 5) + 1] |= uint(steps[i]) >> (32 - (place & 31));
		}
		place += i == 0 ? 3 : 4;
	}
	uint out_at = copy.first_block + (at.y * many.x + at.x) * 4u;
	for (int i = 0; i < 4; i++) {
		blocks[out_at + uint(i)] = word[i];
	}
}
