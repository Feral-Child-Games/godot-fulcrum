// Shared by the core and the gas of a ship of light (FcEtherBody): the line that the gas trails
// along, the hits, and how much of the ship is left. Lengths are in units. The nose points toward
// +Z.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler3D solid : repeat_enable, filter_linear;      // soft
uniform sampler3D rough : repeat_enable, filter_linear;      // with ridges
global uniform float fc_now;
uniform float whole_length = 40.0;
uniform float tail = 28.0;                   // length from the core to the end of the ship, at rest
uniform float known = 1.0;                   // length of the stored part of the line, as a multiple of `tail`
uniform vec3 colour : source_color = vec3(0.3, 0.55, 1.0);
uniform vec3 near_colour : source_color = vec3(1.0, 0.9, 0.75);
uniform vec3 far_colour : source_color = vec3(0.55, 0.35, 1.0);
uniform vec3 tint : source_color = vec3(1.0);     // color of the ship, as on other hulls; a material uniform, because all 16 instance uniforms are in use

instance uniform vec4 node0 = vec4(0.0);     // position on the trailing line, and roll
instance uniform vec4 node1 = vec4(0.0);
instance uniform vec4 node2 = vec4(0.0);
instance uniform vec4 node3 = vec4(0.0);
instance uniform vec4 node4 = vec4(0.0);
instance uniform vec4 node5 = vec4(0.0);
instance uniform vec4 node6 = vec4(0.0);
instance uniform vec4 node7 = vec4(0.0);
instance uniform vec4 state = vec4(0.0);     // thrust, how far it is drawn together, distance that thrust has moved its light, number
instance uniform vec4 life = vec4(1.0, 1.0, 0.0, 0.0);      // how much of it has formed, strength left, cloak, ion charge
instance uniform vec4 last = vec4(0.0);   // light from firing, how far it has come loose, number of motes (below 0: it breaks at once), what a cloak leaves visible
instance uniform vec4 hit0 = vec4(0.0, 0.0, 0.0, -100.0);   // position, time
instance uniform vec4 hit1 = vec4(0.0, 0.0, 0.0, -100.0);
instance uniform vec4 hit2 = vec4(0.0, 0.0, 0.0, -100.0);
instance uniform vec4 hard = vec4(0.0);      // strength of each hit
instance uniform vec4 mouth = vec4(0.0);     // the opening of a gate that it passes, see hull_body.gdshaderinc. This is the 16th instance uniform, the most that Godot allows.

// Returns 0 for a position in the world that is beyond the opening of the gate, else 1.
float this_side(vec3 world) {
	return mouth.xyz == vec3(0.0) ? 1.0 : smoothstep(0.0, 1.5, dot(mouth.xyz, world) - mouth.w);
}

vec4 node(int i) {
	return i < 4 ? (i < 2 ? (i < 1 ? node0 : node1) : (i < 3 ? node2 : node3))
			: (i < 6 ? (i < 5 ? node4 : node5) : (i < 7 ? node6 : node7));
}

struct Line {
	vec3 at;
	vec3 back;
	vec3 side;
	vec3 up;
};

// Returns a point of the trailing line. `s` is 0 at the core, 1 at the end of the ship, and below 0
// in front of the core.
Line line_at(float s) {
	float f = clamp(s / known, 0.0, 1.0) * 7.0;
	int i = min(int(f), 6);
	float t = f - float(i);
	vec4 b = node(i);
	vec4 c = node(i + 1);
	vec4 a = i > 0 ? node(i - 1) : b * 2.0 - c;
	vec4 d = i < 6 ? node(i + 2) : c * 2.0 - b;
	vec4 k1 = (c - a) * 0.5;
	vec4 k2 = a - b * 2.5 + c * 2.0 - d * 0.5;
	vec4 k3 = (d - a) * 0.5 + (b - c) * 1.5;
	vec4 p = b + (k1 + (k2 + k3 * t) * t) * t;
	vec3 way = (k1 + (k2 * 2.0 + k3 * 3.0 * t) * t).xyz;
	Line l;
	l.back = normalize(way);
	l.at = p.xyz + l.back * (s - clamp(s, 0.0, known)) * tail;
	vec3 side = normalize(cross(l.back, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(side, l.back);
	l.side = side * cos(p.w) + up * sin(p.w);
	l.up = up * cos(p.w) - side * sin(p.w);
	return l;
}

// The effect of a hit: it flares, and the gas is pulled toward it and swings back. Returns the
// offset (xyz) and the flare (w).
vec4 pulled(vec3 at, vec4 hit) {
	float age = fc_now - hit.w;
	if (age < 0.0 || age > 1.6) {
		return vec4(0.0);
	}
	vec3 to = hit.xyz - at;
	float far = length(to);
	float reach = 3.0 + whole_length * 0.20;
	float near = exp(-far * far / (reach * reach));
	float swing = exp(-age * 3.0) * cos(age * 10.0) * smoothstep(0.0, 0.06, age);
	float ring = far - age * whole_length * 1.1;
	float wide = reach * 0.30;
	float flare = near * near * exp(-age * 4.5) + exp(-ring * ring / (wide * wide)) * exp(-age * 4.0) * 0.45;
	return vec4(to * near * swing * 0.75, flare);
}

vec4 blows(vec3 at) {
	return pulled(at, hit0) * hard.x + pulled(at, hit1) * hard.y + pulled(at, hit2) * hard.z;
}

// How far the light has moved: by itself, and through thrust.
float flow() {
	return fc_now * 0.16 + state.z;
}

// Returns how much a cloak leaves visible at `s` on the line. It closes from the bow to the stern.
float uncloaked(float s) {
	return max(1.0 - smoothstep(0.0, 0.45, life.z * 2.3 - 0.40 - s), last.w);
}

// If true, the ship breaks at once when it is lost. Otherwise it comes loose slowly.
bool snaps() {
	return last.z < -0.5;
}

// How far it has slowly come loose, 0 to 1.
float adrift() {
	return snaps() ? 0.0 : last.y;
}

// An ion charge makes its light flicker, at a different time on each ship.
float steady() {
	float beat = 0.5 + 0.5 * sin(fc_now * 9.0 + state.w * 5.0 + 2.6 * sin(fc_now * 3.7 + state.w * 3.0));
	return 1.0 - life.w * 0.7 * beat * beat;
}
