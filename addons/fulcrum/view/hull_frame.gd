class_name FcHullFrame
extends RefCounted
## Builds the metal frame inside an organic hull: ribs that follow the shape of the hull, a keel,
## beams and machines. It remains when the hull peels off a destroyed ship. A model can bring a
## skeleton of its own instead, see [FcHullMarks].

const RIBS := 17                    ## Number of ribs.
const ROUND := 16                   ## Number of corners of a rib.
const FITS := 0.86                  ## Size of a rib relative to the hull around it.
const SAMPLES := 9000               ## About how many vertices of the hull are read.


## Returns the frame in three parts, from stern to bow, each at its place in the hull.
## [param surfaces] are the arrays of the hull, and [param size] is as in [member FcHullModel.size].
## The x of UV2 is how much light is left at a point, from 0 to 1.
static func of(surfaces: Array, size: Vector3, seed_value: int) -> Array[ArrayMesh]:
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_value + 5
	var middles := PackedVector3Array()
	var reaches: Array[PackedFloat32Array] = []
	_measure(surfaces, size, middles, reaches)
	var made: Array[ArrayMesh] = []
	var thick := clampf(size.z * 0.0075, 0.3, 1.5)
	for part in 3:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var first := part * RIBS / 3
		var last := (part + 1) * RIBS / 3
		for i in range(first, last):
			_rib(tool, middles[i], reaches[i], thick, dice)
			if i + 1 < RIBS:
				_beams(tool, middles, reaches, i, thick, dice, i + 1 == last)
		if part == 1:
			_heart(tool, middles[RIBS / 2], _least(reaches[RIBS / 2]) * 0.62, thick)
		_machines(tool, middles, reaches, first, last, thick, dice)
		tool.generate_normals()
		made.append(tool.commit())
	return made


## Finds the middle of the hull at each rib, and how far it reaches from there in each direction.
## Wings and horns are left out.
static func _measure(surfaces: Array, size: Vector3, middles: PackedVector3Array, reaches: Array[PackedFloat32Array]) -> void:
	var many := 0
	for arrays: Array in surfaces:
		many += arrays[Mesh.ARRAY_VERTEX].size()
	var at_rib: Array[PackedVector2Array] = []
	for i in RIBS:
		at_rib.append(PackedVector2Array())
	var step := maxi(1, many / SAMPLES)
	for arrays: Array in surfaces:
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in range(0, points.size(), step):
			var rib := roundi((points[i].z / size.z * 1.22 + 0.5) * (RIBS - 1))
			if rib >= 0 and rib < RIBS:
				at_rib[rib].append(Vector2(points[i].x, points[i].y))
	for i in RIBS:
		var heights := PackedFloat32Array()
		var near := PackedVector2Array()
		for point in at_rib[i]:
			if absf(point.x) < size.x * 0.16:
				near.append(point)
				heights.append(point.y)
		heights.sort()
		var high := (heights[heights.size() / 10] + heights[heights.size() * 9 / 10]) * 0.5 if heights else 0.0
		middles.append(Vector3(0.0, high, (float(i) / (RIBS - 1) - 0.5) / 1.22 * size.z))
		var found: Array[PackedFloat32Array] = []
		for k in ROUND:
			found.append(PackedFloat32Array())
		for point in at_rib[i]:
			var off := point - Vector2(0.0, high)
			found[posmod(roundi(off.angle() / TAU * ROUND), ROUND)].append(off.length())
		var reach := PackedFloat32Array()
		for each in found:
			each.sort()
			reach.append(each[each.size() * 6 / 10] if each else 0.0)
		var usual := reach.duplicate()
		usual.sort()
		var fits := maxf(usual[ROUND / 2], size.z * 0.02)
		for k in ROUND:
			reach[k] = clampf(reach[k] if reach[k] > 0.0 else fits, fits * 0.5, minf(fits * 2.6, size.x * 0.36)) * FITS
		var even := PackedFloat32Array()
		for k in ROUND:
			even.append(reach[k - 1] * 0.25 + reach[k] * 0.5 + reach[(k + 1) % ROUND] * 0.25)
		reaches.append(even)
	for round_ in 3:                    # a keel runs straight, and no rib is far wider than the next
		for i in range(1, RIBS - 1):
			middles[i].y = (middles[i - 1].y + middles[i].y + middles[i + 1].y) / 3.0
			for k in ROUND:
				reaches[i][k] = reaches[i][k] * 0.5 + (reaches[i - 1][k] + reaches[i + 1][k]) * 0.25
	middles[0].y = middles[1].y
	middles[RIBS - 1].y = middles[RIBS - 2].y


## Returns the shortest reach.
static func _least(reach: PackedFloat32Array) -> float:
	var least := INF
	for each in reach:
		least = minf(least, each)
	return least


## Returns a corner of a rib. [param share] multiplies its distance from the middle.
static func _corner(middle: Vector3, reach: PackedFloat32Array, k: int, share := 1.0) -> Vector3:
	var angle := TAU * k / ROUND
	return middle + Vector3(cos(angle), sin(angle), 0.0) * reach[posmod(k, ROUND)] * share


## Adds a rib. It is torn open on its upper side, and its ends are bent outward.
static func _rib(tool: SurfaceTool, middle: Vector3, reach: PackedFloat32Array, thick: float, dice: RandomNumberGenerator) -> void:
	var opens := dice.randi_range(1, 7)         # on the upper side
	var gap := dice.randi_range(1, 4)
	for k in range(gap, ROUND):
		var from := opens + k
		var bent := 1.0 + 0.22 * pow(maxf(1.0 - minf(k - gap, ROUND - k) / 2.0, 0.0), 2.0)
		var next := 1.0 + 0.22 * pow(maxf(1.0 - minf(k + 1 - gap, ROUND - k - 1) / 2.0, 0.0), 2.0)
		bar(tool, _corner(middle, reach, from, bent), _corner(middle, reach, from + 1, next), thick * 0.75, thick * 1.7, 0.30)


## Adds the keel and the beams from one rib to the next, and struts between them. With
## [param is_break], they end on the way, because the frame breaks apart there.
static func _beams(tool: SurfaceTool, middles: PackedVector3Array, reaches: Array[PackedFloat32Array], i: int, thick: float, dice: RandomNumberGenerator, is_break: bool) -> void:
	bar(tool, middles[i], middles[i + 1] if not is_break else middles[i].lerp(middles[i + 1], 0.55), thick * 2.4, thick * 2.4, 0.55)
	for k in range(0, ROUND, 2):
		if dice.randf() < 0.24:
			continue
		var to := _corner(middles[i + 1], reaches[i + 1], k, 0.96)
		var from := _corner(middles[i], reaches[i], k, 0.96)
		if is_break or dice.randf() < 0.12:
			to = from.lerp(to, dice.randf_range(0.25, 0.7))
		bar(tool, from, to, thick * 0.55, thick * 0.55, 0.12)
	for k in range(dice.randi() % 4, ROUND, 4):         # struts to the keel
		bar(tool, middles[i], _corner(middles[i], reaches[i], k, 0.97), thick * 0.5, thick * 0.5, 0.35)


## Adds a cage of three rings in the middle of the hull.
static func _heart(tool: SurfaceTool, middle: Vector3, wide: float, thick: float) -> void:
	for ring in 3:
		var turned := Basis(Vector3(0.2, 1.0, 0.0).normalized() if ring else Vector3.RIGHT, ring * PI / 3.0)
		for k in 14:
			var a := turned * Vector3(cos(TAU * k / 14.0), sin(TAU * k / 14.0), 0.0) * wide
			var b := turned * Vector3(cos(TAU * (k + 1) / 14.0), sin(TAU * (k + 1) / 14.0), 0.0) * wide
			bar(tool, middle + a, middle + b, thick * 0.7, thick * 1.1, 1.0)


## Adds machines between the ribs.
static func _machines(tool: SurfaceTool, middles: PackedVector3Array, reaches: Array[PackedFloat32Array], first: int, last: int, thick: float, dice: RandomNumberGenerator) -> void:
	for n in 14:
		var i := dice.randi_range(first, last - 1)
		var angle := dice.randf() * TAU
		var room := _least(reaches[i])
		var at := middles[i] + Vector3(cos(angle), sin(angle), 0.0) * room * dice.randf_range(0.25, 0.6) + Vector3.BACK * dice.randf_range(-1.0, 1.0) * thick * 4.0
		var long := Vector3(0.0, 0.0, room * dice.randf_range(0.18, 0.55))
		var wide := room * dice.randf_range(0.10, 0.26)
		bar(tool, at - long, at + long, wide, wide, dice.randf_range(0.0, 0.4))


## Adds a straight bar with a rectangular section. [param wide] and [param deep] are its sides in
## units, and [param lit] is the light that is left in it, from 0 to 1.
static func bar(tool: SurfaceTool, from: Vector3, to: Vector3, wide: float, deep: float, lit: float) -> void:
	var way := (to - from).normalized()
	if way == Vector3.ZERO:
		return
	var side := way.cross(Vector3.BACK if absf(way.z) < 0.8 else Vector3.UP).normalized()
	var other := side.cross(way).normalized()
	var corners: Array[Vector3] = [side * wide + other * deep, side * -wide + other * deep, side * -wide - other * deep, side * wide - other * deep]
	tool.set_smooth_group(-1)
	tool.set_uv2(Vector2(lit, 1.0))
	for k in 4:
		var a := corners[k] * 0.5
		var b := corners[(k + 1) % 4] * 0.5
		for corner: Vector3 in [from + a, to + b, from + b, from + a, to + a, to + b]:
			tool.set_uv2(Vector2(lit, 1.0))
			tool.add_vertex(corner)
	for end: Array in [[from, false], [to, true]]:
		for corner: int in [0, 1, 2, 0, 2, 3] if end[1] else [0, 2, 1, 0, 3, 2]:
			tool.set_uv2(Vector2(lit, 1.0))
			tool.add_vertex(end[0] + corners[corner] * 0.5)
