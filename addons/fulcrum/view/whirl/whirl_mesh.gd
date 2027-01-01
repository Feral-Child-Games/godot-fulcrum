class_name FcWhirlMesh
extends Object
## Creates the meshes for [FcWhirlBody] and [FcWoundLance]. They consist of flat strips whose
## vertices hold only numbers, and the shaders work out their positions in every frame. Along a
## strip, UV.x runs from 0 to 1, and UV.y is -1 on one edge and 1 on the other.

enum Sort { VEIL, THREAD, MOTE, FALL }
const VEILS := 7
const THREADS := 46
const MOTES := 70
const FALLS := 16                   ## Number of threads that run from a pod into the middle.
const BURSTS := 420
const PER_STRAND := 17
const CORE := 6                     ## Number of the strip that is the core of a lance, after its strands.
const HALO := 7                     ## Number of the strip that is the glow of a lance.

static var _arms: Dictionary[int, ArrayMesh] = {}
static var _burst: ArrayMesh
static var _lances: Dictionary[int, ArrayMesh] = {}


## Collects the strips of one mesh.
class FcStrips:
	var points := PackedVector3Array()
	var places := PackedVector2Array()
	var colours := PackedColorArray()
	var more := PackedFloat32Array()
	var order := PackedInt32Array()

	func add(many: int, colour: Color, extra := Color()) -> void:
		var first := points.size()
		for i in many + 1:
			for side: float in [-1.0, 1.0]:
				points.append(Vector3(float(i) / many, side, 0.0))
				places.append(Vector2(float(i) / many, side))
				colours.append(colour)
				more.append_array([extra.r, extra.g, extra.b, extra.a])
		for i in many:
			var k := first + i * 2
			order.append_array([k, k + 1, k + 2, k + 2, k + 1, k + 3])

	func mesh(reach: AABB) -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_TEX_UV] = places
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_CUSTOM0] = more
		arrays[Mesh.ARRAY_INDEX] = order
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		made.custom_aabb = reach
		return made


## Returns the mesh of an arm of light. The same [param number] always gives the same mesh. Its
## color holds the sort, the place across, the place in height and a random number. CUSTOM0 holds
## the length, half the width, the brightness and the place of a mote along the arm.
static func arm(number: int) -> ArrayMesh:
	if not _arms.has(number):
		var dice := RandomNumberGenerator.new()
		dice.seed = 40 + number
		var strips := FcStrips.new()
		var own := func(sort: FcWhirlMesh.Sort, across: float, high: float, chance: float) -> Color:
			return Color(sort / 4.0, across * 0.5 + 0.5, high * 0.5 + 0.5, chance)
		for k in VEILS:
			strips.add(110, own.call(Sort.VEIL, dice.randf_range(-0.55, 0.55), dice.randf_range(-0.8, 0.8), dice.randf()),
					Color(dice.randf_range(0.62, 1.0), dice.randf_range(0.045, 0.095), 0.62, 0.0))
		for k in THREADS:
			var across := (k + 0.5) / THREADS * 2.0 - 1.0
			strips.add(110, own.call(Sort.THREAD, across * 0.98, dice.randf_range(-0.9, 0.9), dice.randf()),
					Color(dice.randf_range(0.45, 1.0) * (1.0 - 0.2 * absf(across)),
							dice.randf_range(0.0010, 0.0034) * (2.0 if k % 9 == 0 else 1.0), dice.randf_range(0.35, 1.1), 0.0))
		for k in MOTES:
			strips.add(2, own.call(Sort.MOTE, dice.randf_range(-0.98, 0.98), dice.randf_range(-0.98, 0.98), dice.randf()),
					Color(1.0, dice.randf_range(0.0035, 0.0065), dice.randf_range(0.5, 1.5), dice.randf()))
		for k in FALLS:
			strips.add(60, own.call(Sort.FALL, dice.randf_range(-0.98, 0.98), dice.randf_range(-0.98, 0.98), dice.randf()),
					Color(dice.randf_range(2.1, 3.6), dice.randf_range(0.0016, 0.0052), dice.randf_range(0.5, 1.1), 0.0))
		_arms[number] = strips.mesh(AABB(Vector3(-2.2, -2.2, -0.8), Vector3(4.4, 4.4, 1.6)))
	return _arms[number]


## Returns the mesh for the burst at its end. Its color holds the arm, the angle, the speed and the
## height.
static func burst() -> ArrayMesh:
	if not _burst:
		var dice := RandomNumberGenerator.new()
		dice.seed = 9
		var strips := FcStrips.new()
		for k in BURSTS:
			strips.add(24, Color((k % 6 + 0.5) / 6.0, dice.randf(), pow(dice.randf(), 1.6), dice.randf()))
		_burst = strips.mesh(AABB(Vector3(-3.0, -3.0, -2.0), Vector3(6.0, 6.0, 4.0)))
	return _burst


## Returns the mesh of a lance. The red of its color is the strand, and green and blue are the place
## of a thread in it.
static func lance(strands: int) -> ArrayMesh:
	if not _lances.has(strands):
		var strips := FcStrips.new()
		strips.add(60, Color(HALO / 8.0, 0.0, 0.0))
		for k in PER_STRAND * strands:
			strips.add(260, Color((k % strands) / 8.0, fmod(k * 0.618, 1.0), fmod(k * 0.381 + 0.2, 1.0)))
		strips.add(60, Color(CORE / 8.0, 0.0, 0.0))
		_lances[strands] = strips.mesh(AABB(Vector3(-1.0, -1.0, -1.0), Vector3(2.0, 2.0, 100.0)))
	return _lances[strands]
