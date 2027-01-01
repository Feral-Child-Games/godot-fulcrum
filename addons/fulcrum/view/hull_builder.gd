class_name FcHullBuilder
extends RefCounted
## Builds a placeholder model for a ship that has neither a model nor pictures, and for weapons and
## stations without a model. The role of a ship decides its shape.
##
## The alpha of a vertex color tells the shader what a face is: plain hull or one of the constants
## below.

const PLAIN := 1.0                  ## Plain hull.
const PAINT := 0.8                  ## Hull in the paint color of the owner.
const WINDOW := 0.6                 ## A lit window.
const ENGINE := 0.4                 ## The inside of an engine.

const CHALK := Color("#D9D2C3")
const BONE := Color("#B9AE9A")
const GRAPHITE := Color("#3B3A40")
const MUSTARD := Color("#C99A2E")
const OXIDE := Color("#8E3B2C")
const CERAMIC := Color("#E4E2DC")
const METAL := Color("#77736C")

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _dice := RandomNumberGenerator.new() ## Chooses the details of the shape.
var _model := FcHullModel.new()
var _l := 1.0                       ## Length of the hull, in units.


## Returns a model for a record. [param length] is in units. Ships with the same look get the same
## shape.
static func build(record: FcActorRecord, length: float) -> FcHullModel:
	var b := FcHullBuilder.new()
	b._dice.seed = hash(record.look if record.look else record.face())      # variants of a ship share its shape
	b._l = length
	var ship := record as FcShipRecord
	match ship.role if ship else FcShipRecord.Role.MEDIUM:
		FcShipRecord.Role.WARSHIP:
			b._navy()
		FcShipRecord.Role.FREIGHTER:
			b._merchant()
		FcShipRecord.Role.FIGHTER:
			if b._dice.randf() < 0.5:
				b._raider()
			else:
				b._dart()
		_:
			match b._dice.randi() % 3:
				0: b._frontier()
				1: b._company()
				_: b._raider()
	return b._finish()


## Completes the model: its mesh, size, openings, pieces and lamps.
func _finish() -> FcHullModel:
	_model.mesh = _mesh()
	_model.is_made_up = true
	var box := _model.mesh.get_aabb()
	_model.size = Vector3(box.size.x, box.size.y, _l)
	_model.surfaces = [_arrays()]
	_model.find_openings()
	_model.work_out_pieces(_dice.randi())
	var half := box.size.x * 0.5
	_model.lamp_port = Vector3(half, 0.0, 0.0)
	_model.lamp_starboard = Vector3(-half, 0.0, 0.0)
	_model.lamp_stern = Vector3(0.0, 0.0, -_l * 0.5)
	return _model


## Returns all faces as a mesh.
func _mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays())
	return mesh


## Returns all faces as the arrays of a surface.
func _arrays() -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	return arrays


# --- Families -------------------------------------------------------------

## Builds a warship: long parallel sides, a flat stern and a stepped ridge.
func _navy() -> void:
	var w := _dice.randf_range(0.19, 0.23)
	var bow := _dice.randf_range(0.3, 0.38)
	_slab(_mirror([[0.42, -0.5], [0.5, -0.46], [0.5, bow], [0.2, 0.5]], w), -0.05, -0.012, -0.012, GRAPHITE)
	_slab(_mirror([[0.44, -0.49], [0.5, -0.45], [0.5, bow], [0.2, 0.49]], w), -0.012, 0.018, 0.014, CHALK)
	for side: float in [-1.0, 1.0]:
		_box(side * w * 0.36, 0.019, -0.02, w * 0.1, 0.004, 0.66, METAL, PAINT)
		for z: float in [-0.3, 0.02]:
			_slab(_rect(side * w * 0.52, z, w * 0.2, 0.13), -0.035, 0.008, 0.008, BONE)
			_box(side * w * 0.6, -0.012, z, w * 0.1, 0.012, 0.09, GRAPHITE)
	var steps := _dice.randi_range(3, 4)
	for i in steps:
		var front := 0.2 - i * 0.075
		var back := -0.44 + i * 0.035
		_slab(_rect(0.0, (front + back) * 0.5, w * (0.4 - i * 0.07), front - back),
				0.018 + i * 0.02, 0.038 + i * 0.02, 0.005, BONE if i % 2 else CHALK)
	var top := 0.018 + steps * 0.02
	for i in 9:
		_box(0.0, top - 0.004, -0.36 + i * 0.045, w * 0.3, 0.02 if i % 2 else 0.012, 0.014, GRAPHITE)
	_slab(_rect(0.0, -0.12, w * 0.32, 0.07), top, top + 0.03, 0.006, CHALK)
	_box(0.0, top + 0.012, -0.083, w * 0.24, 0.008, 0.004, GRAPHITE, WINDOW)
	for x: float in [-0.3, 0.0, 0.3]:
		_nozzle(x * w, -0.016, -0.5, w * 0.12)


## Builds a freighter: an open spine with containers on both sides.
func _merchant() -> void:
	var bays := _dice.randi_range(3, 5)
	var half := _dice.randf_range(0.13, 0.17)
	_box(0.0, 0.0, -0.02, 0.055, 0.05, 0.86, GRAPHITE)
	_box(0.0, 0.03, -0.02, 0.022, 0.02, 0.8, METAL)
	var first := -0.27
	var pitch := 0.58 / bays
	var loads: Array[Color] = [BONE, OXIDE, MUSTARD, METAL, CHALK]
	for i in bays:
		var z := first + (i + 0.5) * pitch
		_box(0.0, 0.0, z - pitch * 0.5, half * 1.7, 0.018, 0.014, METAL)
		for side: float in [-1.0, 1.0]:
			if _dice.randf() < 0.12:
				continue
			var colour := loads[_dice.randi() % loads.size()]
			var kind := PAINT if _dice.randf() < 0.35 else PLAIN
			var tall := _dice.randf_range(0.032, 0.05)
			_slab(_rect(side * (half * 0.5 + 0.035), z, half * 0.82, pitch * 0.74), -0.04, tall, 0.008, colour, kind)
			_box(side * (half * 0.5 + 0.035), tall, z, half * 0.5, 0.006, pitch * 0.08, GRAPHITE)
			_box(side * (half * 0.5 + 0.035), tall, z + pitch * 0.2, half * 0.72, 0.005, 0.008, GRAPHITE)
	_slab(_mirror([[0.42, 0.33], [0.5, 0.36], [0.5, 0.43], [0.3, 0.5]], half * 1.5), -0.045, 0.03, 0.012, CHALK)
	_slab(_rect(0.0, 0.4, half * 0.8, 0.05), 0.03, 0.055, 0.006, BONE)
	_box(0.0, 0.043, 0.427, half * 0.6, 0.009, 0.004, GRAPHITE, WINDOW)
	_slab(_mirror([[0.36, -0.49], [0.5, -0.45], [0.5, -0.34], [0.3, -0.3]], half * 1.9), -0.05, 0.035, 0.014, BONE)
	_box(0.0, 0.035, -0.4, half * 1.1, 0.014, 0.05, METAL, PAINT)
	for i in 4:
		_nozzle((i - 1.5) * half * 0.42, -0.005, -0.495, half * 0.15)


## Builds a short, thick ship that is heavier on one side, with a tall mast.
func _frontier() -> void:
	var lean := 1.0 if _dice.randf() < 0.5 else -1.0
	_slab([Vector2(-0.24 * lean, -0.42), Vector2(0.2 * lean, -0.46), Vector2(0.3 * lean, -0.2),
			Vector2(0.27 * lean, 0.2), Vector2(0.09 * lean, 0.44), Vector2(-0.1 * lean, 0.44),
			Vector2(-0.22 * lean, 0.12)], -0.1, 0.05, 0.03, BONE)
	_slab([Vector2(0.18 * lean, -0.4), Vector2(0.4 * lean, -0.34), Vector2(0.42 * lean, 0.1),
			Vector2(0.3 * lean, 0.26), Vector2(0.19 * lean, 0.2)], -0.07, 0.09, 0.03, METAL)
	_slab(_rect(0.0, 0.33, 0.14, 0.14), 0.05, 0.1, 0.02, CHALK)
	_box(0.0, 0.074, 0.402, 0.1, 0.02, 0.012, GRAPHITE, WINDOW)
	_box(-0.1 * lean, 0.05, -0.02, 0.17, 0.012, 0.2, MUSTARD, PLAIN)
	_box(0.29 * lean, 0.09, -0.1, 0.14, 0.012, 0.22, OXIDE, PAINT)
	for i in 4:
		_box(0.29 * lean, 0.1, 0.03 + i * 0.035, 0.13, 0.008, 0.012, GRAPHITE)
	_box(0.04 * lean, 0.05, -0.27, 0.2, 0.04, 0.16, GRAPHITE)
	_box(-0.17 * lean, 0.05, -0.3, 0.02, 0.3, 0.02, METAL)
	_box(-0.17 * lean, 0.33, -0.3, 0.09, 0.012, 0.012, METAL)
	_nozzle(-0.06 * lean, -0.03, -0.45, 0.1)
	_nozzle(0.3 * lean, 0.0, -0.37, 0.055)


## Builds a flat ship with its weight in front, two arms that reach forward and a notch in the
## stern.
func _raider() -> void:
	var reach := _dice.randf_range(0.4, 0.5)
	var wide := _dice.randf_range(0.68, 0.84)
	_slab(_mirror([[0.0, -0.14], [0.13, -0.42], [0.25, -0.5], [0.33, -0.28], [0.47, 0.02],
			[0.5, reach], [0.38, 0.5], [0.3, 0.16], [0.14, 0.24], [0.0, 0.3]], wide),
			-0.035, 0.02, 0.022, GRAPHITE.lerp(CHALK, 0.8))
	_slab(_mirror([[0.0, -0.06], [0.1, -0.02], [0.13, 0.12], [0.0, 0.25]], wide), 0.02, 0.055, 0.02, CHALK)
	_box(0.0, 0.05, 0.13, 0.05, 0.01, 0.06, GRAPHITE, WINDOW)
	for side: float in [-1.0, 1.0]:
		_slab([Vector2(side * wide * 0.35, -0.12), Vector2(side * wide * 0.44, 0.04),
				Vector2(side * wide * 0.465, 0.36), Vector2(side * wide * 0.41, 0.36),
				Vector2(side * wide * 0.36, 0.06)], 0.02, 0.028, 0.004, OXIDE, PAINT)
		_box(side * wide * 0.2, 0.02, -0.3, 0.05, 0.012, 0.16, METAL)
		_nozzle(side * wide * 0.23, -0.006, -0.47, 0.038)


## Builds a small wedge with a pod on each side.
func _dart() -> void:
	_slab(_mirror([[0.1, -0.42], [0.2, -0.3], [0.13, 0.2], [0.03, 0.5]], 0.9), -0.05, 0.05, 0.04, CHALK)
	for side: float in [-1.0, 1.0]:
		_slab([Vector2(side * 0.1, -0.22), Vector2(side * 0.36, -0.36), Vector2(side * 0.36, -0.22),
				Vector2(side * 0.1, 0.06)], -0.02, 0.015, 0.008, GRAPHITE)
		_slab(_rect(side * 0.37, -0.2, 0.075, 0.4), -0.04, 0.04, 0.02, BONE, PAINT)
		_nozzle(side * 0.37, 0.0, -0.4, 0.036)
	_box(0.0, 0.05, 0.02, 0.07, 0.025, 0.16, GRAPHITE, WINDOW)
	_nozzle(0.0, 0.0, -0.42, 0.055)


## Builds a wide, pale hull with two thin booms in front of it.
func _company() -> void:
	var wide := _dice.randf_range(0.66, 0.78)
	_slab(_mirror([[0.16, -0.46], [0.42, -0.3], [0.5, -0.1], [0.3, 0.1], [0.12, 0.14]], wide), -0.045, 0.0, -0.015, METAL)
	_slab(_mirror([[0.16, -0.46], [0.42, -0.3], [0.5, -0.1], [0.3, 0.1], [0.12, 0.14]], wide), 0.0, 0.035, 0.035, CERAMIC)
	_slab(_mirror([[0.1, -0.36], [0.26, -0.22], [0.26, -0.08], [0.1, 0.04]], wide), 0.035, 0.06, 0.02, CERAMIC)
	_box(0.0, 0.06, -0.02, 0.12, 0.012, 0.02, GRAPHITE, WINDOW)
	for i in 4:
		_box(0.0, 0.06, -0.12 - i * 0.045, 0.16 - i * 0.02, 0.008, 0.016, GRAPHITE)
	for side: float in [-1.0, 1.0]:
		_box(side * wide * 0.3, 0.036, -0.16, 0.05, 0.008, 0.2, METAL, PAINT)
		_box(side * wide * 0.22, 0.0, 0.26, 0.016, 0.016, 0.36, METAL)
		_box(side * wide * 0.22, -0.01, 0.45, 0.075, 0.035, 0.02, BONE)
		_box(side * wide * 0.22, 0.005, 0.485, 0.02, 0.012, 0.05, GRAPHITE)
		_nozzle(side * wide * 0.09, 0.0, -0.455, 0.035)


# --- Parts. Positions and sizes are in lengths of the ship. ---

## Returns an outline from the points of one side. [param width] multiplies their x.
func _mirror(half: Array, width: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Array in half:
		out.append(Vector2(p[0] * width, p[1]))
	for i in range(half.size() - 1, -1, -1):
		if absf(half[i][0]) > 0.0001:
			out.append(Vector2(-half[i][0] * width, half[i][1]))
	return out


## Returns a rectangle around a middle.
func _rect(x: float, z: float, wide: float, long: float) -> PackedVector2Array:
	var w := wide * 0.5
	var l := long * 0.5
	return [Vector2(x + w, z - l), Vector2(x + w, z + l), Vector2(x - w, z + l), Vector2(x - w, z - l)]


## Returns a regular polygon around a middle.
func _ring(x: float, z: float, radius: float, sides: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		var a := TAU * (i + 0.5) / sides
		out.append(Vector2(x + cos(a) * radius, z + sin(a) * radius))
	return out


## Adds a box. (x, z) is its middle, and [param y] its lower side.
func _box(x: float, y: float, z: float, wide: float, tall: float, long: float, colour: Color, kind := PLAIN) -> void:
	_slab(_rect(x, z, wide, long), y, y + tall, 0.0, colour, kind)


## Adds an engine, also to [member FcHullModel.engines].
func _nozzle(x: float, y: float, z: float, radius: float) -> void:
	_box(x, y - radius * 0.8, z, radius * 2.0, radius * 1.6, radius * 1.3, GRAPHITE)
	_box(x, y - radius * 0.5, z - radius * 0.7, radius * 1.3, radius * 1.05, radius * 0.2, GRAPHITE, ENGINE)
	_model.engines.append(Vector4(-x, y, z - radius * 0.8, radius) * _l)


## Adds an upright prism over an outline. Its top is smaller by [param inset] on each side.
func _slab(outline: PackedVector2Array, y0: float, y1: float, inset: float, colour: Color, kind := PLAIN) -> void:
	var n := outline.size()
	var area := 0.0
	for i in n:
		area += outline[i].cross(outline[(i + 1) % n])
	if area < 0.0:
		outline.reverse()
	var top := PackedVector2Array()
	for i in n:
		var before := (outline[i] - outline[(i + n - 1) % n]).normalized()
		var after := (outline[(i + 1) % n] - outline[i]).normalized()
		var inward := (before + after).normalized().orthogonal() * -1.0
		var sharpness := maxf(inward.dot(before.orthogonal() * -1.0), 0.45)
		top.append(outline[i] + inward * (inset / sharpness))
	var side := Color(colour * 0.78, kind)
	var under := Color(GRAPHITE * 0.8, PLAIN)
	var run := 0.0
	for i in n:
		var j := (i + 1) % n
		var long := outline[i].distance_to(outline[j])
		var a := _at(outline[i], y0)
		var b := _at(outline[j], y0)
		var c := _at(top[j], y1)
		var d := _at(top[i], y1)
		var tall := (y1 - y0 + absf(inset)) * _l
		var u := Vector2(run, run + long) * _l
		_quad(a, b, c, d, Vector2(u.x, 0), Vector2(u.y, 0), Vector2(u.y, tall), Vector2(u.x, tall), side)
		run += long
	var cap := Geometry2D.triangulate_polygon(top)
	for i in range(0, cap.size(), 3):
		_cap(top[cap[i]], top[cap[i + 1]], top[cap[i + 2]], y1, Vector3.UP, Color(colour, kind))
	cap = Geometry2D.triangulate_polygon(outline)
	for i in range(0, cap.size(), 3):
		_cap(outline[cap[i]], outline[cap[i + 1]], outline[cap[i + 2]], y0, Vector3.DOWN, under)


## Returns a point of an outline as a position on the model.
func _at(p: Vector2, y: float) -> Vector3:
	return Vector3(-p.x, y, p.y) * _l


## Adds a face with four corners that points away from the hull.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, colour: Color) -> void:
	# Outlines run one way round, so the outside is always on the same side.
	var out := (b - a).cross(Vector3.UP)
	var normal := (b - a).cross(d - a).normalized()
	if normal.dot(out) < 0.0:
		normal = -normal
	_face(a, b, c, normal, ua, ub, uc, colour)
	_face(a, c, d, normal, ua, uc, ud, colour)


## Adds a triangle of the upper or lower side.
func _cap(a: Vector2, b: Vector2, c: Vector2, y: float, normal: Vector3, colour: Color) -> void:
	_face(_at(a, y), _at(b, y), _at(c, y), normal, a * _l, b * _l, c * _l, colour)


## Adds a triangle whose front is on the side of [param normal].
func _face(a: Vector3, b: Vector3, c: Vector3, normal: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, colour: Color) -> void:
	if (b - a).cross(c - a).dot(normal) > 0.0:
		var p := b
		b = c
		c = p
		var u := ub
		ub = uc
		uc = u
	_points.append_array([a, b, c])
	_normals.append_array([normal, normal, normal])
	_colors.append_array([colour, colour, colour])
	_uvs.append_array([ua, ub, uc])


# --- Other things ------------------------------------------------------------

## Returns a mesh for a weapon without a model: a block with a barrel, whose muzzle is 1 unit in
## front of the mount.
static func weapon() -> ArrayMesh:
	var b := FcHullBuilder.new()
	b._box(0.0, 0.0, 0.0, 0.5, 0.4, 0.6, METAL)
	b._box(0.0, 0.12, 0.6, 0.16, 0.16, 0.8, GRAPHITE)
	return b._mesh()


## Returns a mesh for a station without a model: a ring with spokes, or with [param gate] an open
## ring. [param shape] is the seed, and [param width] is in units.
static func station(shape: int, width: float, gate: bool) -> Mesh:
	var b := FcHullBuilder.new()
	b._dice.seed = shape
	b._l = width
	var parts := 16 if gate else b._dice.randi_range(8, 12)
	var missing := b._dice.randi() % parts
	for i in parts:
		if gate and i == missing:
			continue
		var turn := TAU * i / parts
		var block := PackedVector2Array()
		var wide := PI / parts * (0.78 if gate else 1.02)
		for p: Vector2 in [Vector2(0.36, -wide), Vector2(0.48, -wide), Vector2(0.48, wide), Vector2(0.36, wide)]:
			block.append(Vector2.from_angle(turn + p.y) * p.x)
		b._slab(block, -0.05, 0.03 if i % 2 else 0.05, 0.012, CHALK if i % 3 else BONE, PLAIN)
		if i % 2 == 0:
			var lamp := Vector2.from_angle(turn) * 0.42
			b._box(lamp.x, 0.05, lamp.y, 0.03, 0.01, 0.03, GRAPHITE, WINDOW)
	if not gate:
		b._slab(b._ring(0.0, 0.0, 0.15, 12), -0.07, 0.07, 0.03, CERAMIC)
		b._slab(b._ring(0.0, 0.0, 0.07, 8), 0.07, 0.10, 0.01, GRAPHITE, WINDOW)
		for i in 4:
			var way := Vector2.from_angle(TAU * i / 4.0 + 0.3)
			var side := way.orthogonal() * 0.018
			b._slab([way * 0.13 - side, way * 0.38 - side, way * 0.38 + side, way * 0.13 + side], -0.02, 0.02, 0.0, METAL)
	return b._mesh()
