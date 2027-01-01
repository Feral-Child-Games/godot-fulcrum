class_name FcShellPlates
extends RefCounted
## Splits a hull that consists of separate shapes, such as wing cases, a back plate and claws, into
## the pieces it breaks into. The largest shapes become pieces of their own. Small ones stay with
## the shape they are next to. A shape nearly as long as the ship is cut along the keel and across.
##
## [FcHullModel] uses it for ships whose final explosion has [code]shell[/code] in
## [code]look.json[/code]. This takes a while, so it runs on a worker thread, once for each model.

const MOST := 9                     ## Largest number of shapes that become pieces.
const LEAST := 0.16                 ## Smallest length of a piece, as a share of the ship's length.
const SPLITS := 0.6                 ## Length from which a shape is cut, as a share of the ship's length.
## Smallest width of a shape that is cut along the keel, as a share of the ship's length.
const WIDE := 0.32
## How far a cut across runs back toward the sides, for each unit of width.
const CHEVRON := 0.35
const THICK := 0.012                ## Thickness of the shell, as a share of the ship's length.
## Distance from a cut up to which it is stored in the mesh, as a share of the ship's length.
const FAR := 0.14
## Vertices closer to each other than 1 divided by this are treated as one, in units.
const WELD := 50.0


## The vertices of one surface. A cut adds more.
class FcHide:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var places := PackedVector2Array()
	var colours := PackedColorArray()
	var away := PackedVector2Array() ## Distance from a cut in units (x), and 0 on a cut or 1 elsewhere (y).
	var order := PackedInt32Array()

	static func of(arrays: Array, far: float) -> FcHide:
		var made := FcHide.new()
		made.points = arrays[Mesh.ARRAY_VERTEX].duplicate()
		for part: Array in [[&"normals", Mesh.ARRAY_NORMAL], [&"places", Mesh.ARRAY_TEX_UV], [&"colours", Mesh.ARRAY_COLOR]]:
			if arrays[part[1]]:
				made.set(part[0], arrays[part[1]].duplicate())
		made.order = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] else PackedInt32Array(range(made.points.size()))
		made.away.resize(made.points.size())
		made.away.fill(Vector2(far, 1.0))
		return made

	## Adds a vertex on a cut and returns its index. [param share] is its place between the two
	## others, from 0 to 1.
	func between(a: int, b: int, share: float) -> int:
		points.append(points[a].lerp(points[b], share))
		if normals:
			normals.append(normals[a].lerp(normals[b], share).normalized())
		if places:
			places.append(places[a].lerp(places[b], share))
		if colours:
			colours.append(colours[a])
		away.append(Vector2.ZERO)
		return points.size() - 1

	## Adds a copy of a vertex, moved [param deep] units inward and with the normal [param facing].
	## Returns its index.
	func again(corner: int, deep: float, facing: Vector3) -> int:
		points.append(points[corner] - (normals[corner] if normals else Vector3.ZERO) * deep)
		if normals:
			normals.append(facing)
		if places:
			places.append(places[corner])
		if colours:
			colours.append(colours[corner])
		away.append(Vector2.ZERO)
		return points.size() - 1


## A connected part of the mesh. [member order] holds its triangles.
class FcIsland:
	var from := 0                   ## Index of its surface.
	var order := PackedInt32Array()
	var box := AABB()
	var few := PackedVector3Array() ## Some of its vertices.

	## Returns the product of its two longer sides.
	func area() -> float:
		var sides := [box.size.x, box.size.y, box.size.z]
		sides.sort()
		return sides[1] * sides[2]


## Returns the pieces of a hull. [param surfaces] are the arrays of its meshes and [param size] is
## its size in units. The same [param seed_value] gives the same cuts.
static func pieces_of(surfaces: Array, size: Vector3, seed_value: int) -> Array[FcBreakage.FcPiece]:
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_value
	var own: Array[FcHide] = []
	var islands: Array[FcIsland] = []
	for i in surfaces.size():
		own.append(FcHide.of(surfaces[i], size.z * FAR))
		islands.append_array(_islands_of(own[i], i))
	islands.sort_custom(func(a: FcIsland, b: FcIsland) -> bool: return a.area() > b.area())
	var plates: Array[Array] = []               # of islands
	var small: Array[FcIsland] = []
	for island in islands:
		var long := island.box.get_longest_axis_size()
		if plates.size() >= MOST or long < size.z * LEAST and not plates.is_empty():
			small.append(island)
		elif long > size.z * SPLITS:
			for half in _split(own[island.from], island, size, dice):
				plates.append([half])
		else:
			plates.append([island])
	for island in small:
		var best := 0
		var least := INF
		for i in plates.size():
			var away := _apart(island, plates[i][0])
			if away < least:
				least = away
				best = i
		plates[best].append(island)
	var made: Array[FcBreakage.FcPiece] = []
	for plate in plates:
		made.append(_piece_of(plate, own))
	return made


static func _islands_of(skin: FcHide, from: int) -> Array[FcIsland]:
	var points := skin.points
	var order := skin.order
	var known: Dictionary[Vector3i, int] = {}
	var above := PackedInt32Array()             # for each vertex another one that it is connected to, or itself
	above.resize(points.size())
	for i in points.size():
		above[i] = known.get_or_add(Vector3i((points[i] * WELD).round()), i)
	for t in range(0, order.size(), 3):
		var a := _top(above, order[t])
		for k in [1, 2]:
			var b := _top(above, order[t + k])
			if a != b:
				above[maxi(a, b)] = mini(a, b)
				a = mini(a, b)
	var all: Dictionary[int, FcIsland] = {}
	for t in range(0, order.size(), 3):
		var top := _top(above, order[t])
		var island: FcIsland = all.get(top)
		if not island:
			island = FcIsland.new()
			island.from = from
			island.box = AABB(points[order[t]], Vector3.ZERO)
			all[top] = island
		for k in 3:
			island.order.append(order[t + k])
			island.box = island.box.expand(points[order[t + k]])
	var made: Array[FcIsland] = []
	made.assign(all.values())
	for island in made:
		_pick_few(island, points)
	return made


static func _top(above: PackedInt32Array, i: int) -> int:
	while above[i] != i:
		above[i] = above[above[i]]
		i = above[i]
	return i


static func _pick_few(island: FcIsland, points: PackedVector3Array) -> void:
	const FEW := 40
	for i in range(0, island.order.size(), maxi(1, island.order.size() / FEW)):
		island.few.append(points[island.order[i]])


static func _apart(a: FcIsland, b: FcIsland) -> float:
	var least := INF
	var middle := a.box.get_center()
	for point in b.few:
		least = minf(least, point.distance_squared_to(middle))
	return least


## Cuts a shape across, once in the middle or twice if it is narrow, and along the keel if it is
## wide.
static func _split(skin: FcHide, whole: FcIsland, size: Vector3, dice: RandomNumberGenerator) -> Array[FcIsland]:
	var parts: Array[FcIsland] = [whole]
	var is_wide := whole.box.size.x > size.z * WIDE
	var middle := whole.box.get_center()
	var many := 0 if whole.box.size.z < size.z * 0.4 else 1 if is_wide else 2
	for i in many:
		var at := middle.z + ((i + 1.0) / (many + 1.0) - 0.5 + dice.randf_range(-0.06, 0.06)) * whole.box.size.z
		parts = _cut(skin, parts, func(p: Vector3) -> float: return p.z - at + absf(p.x) * CHEVRON, size.z)
	if is_wide:
		var lean := dice.randf_range(-0.12, 0.12)
		parts = _cut(skin, parts, func(p: Vector3) -> float: return p.x + (p.z - middle.z) * lean, size.z)
	return parts


## Cuts each part in two where the result of [param side] changes its sign. Both halves get an edge
## as thick as the shell.
static func _cut(skin: FcHide, parts: Array[FcIsland], side: Callable, length: float) -> Array[FcIsland]:
	var made: Array[FcIsland] = []
	var sides: Dictionary[int, float] = {}
	var thick := clampf(length * THICK, 0.4, 2.4)
	for part in parts:
		var halves: Array[FcIsland] = [FcIsland.new(), FcIsland.new()]
		var order := part.order
		for t in range(0, order.size(), 3):
			var above := 0
			for k in 3:
				var i := order[t + k]
				if not sides.has(i):
					sides[i] = side.call(skin.points[i])
					skin.away[i].x = minf(skin.away[i].x, absf(sides[i]))
				above += 1 if sides[i] >= 0.0 else 0
			if above == 0 or above == 3:
				var half := halves[1 if above else 0]
				for k in 3:
					half.order.append(order[t + k])
				continue
			# One vertex is alone on its side. That half is one triangle, the other half two.
			var alone := 0
			while (sides[order[t + alone]] >= 0.0) != (above == 1):
				alone += 1
			var a := order[t + alone]
			var b := order[t + (alone + 1) % 3]
			var c := order[t + (alone + 2) % 3]
			var ab := skin.between(a, b, sides[a] / (sides[a] - sides[b]))
			var ac := skin.between(a, c, sides[a] / (sides[a] - sides[c]))
			var own := halves[1 if above == 1 else 0]
			var other := halves[0 if above == 1 else 1]
			own.order.append_array([a, ab, ac])
			other.order.append_array([ab, b, c, ab, c, ac])
			_add_edge(skin, own, ab, ac, a, thick)
			_add_edge(skin, other, ac, ab, b, thick)
		for half in halves:
			if half.order.is_empty():
				continue
			half.from = part.from
			half.box = AABB(skin.points[half.order[0]], Vector3.ZERO)
			for i in half.order:
				half.box = half.box.expand(skin.points[i])
			_pick_few(half, skin.points)
			made.append(half)
	return made


## Adds the edge along a cut from vertex [param a] to [param b], inward. [param within] is a vertex
## on the same half.
static func _add_edge(skin: FcHide, into: FcIsland, a: int, b: int, within: int, thick: float) -> void:
	var line := skin.points[b] - skin.points[a]
	var out := skin.points[a] - skin.points[within]
	out = (out - line * (out.dot(line) / maxf(line.length_squared(), 0.0001))).normalized()
	var outer := [skin.again(a, 0.0, out), skin.again(b, 0.0, out)]
	var inner := [skin.again(a, thick, out), skin.again(b, thick, out)]
	into.order.append_array([outer[0], outer[1], inner[0], outer[1], inner[1], inner[0]])


static func _piece_of(plate: Array, own: Array[FcHide]) -> FcBreakage.FcPiece:
	var piece := FcBreakage.FcPiece.new()
	var mesh := ImporterMesh.new()
	var box: AABB = plate[0].box
	piece.middle = box.get_center()
	for from in own.size():
		var skin := own[from]
		var new_of: Dictionary[int, int] = {}
		var order := PackedInt32Array()
		var kept := FcHide.new()
		for island: FcIsland in plate:
			if island.from != from:
				continue
			box = box.merge(island.box)
			for old in island.order:
				if not new_of.has(old):
					new_of[old] = kept.points.size()
					kept.points.append(skin.points[old] - piece.middle)
					kept.away.append(skin.away[old])
					if skin.normals:
						kept.normals.append(skin.normals[old])
					if skin.places:
						kept.places.append(skin.places[old])
					if skin.colours:
						kept.colours.append(skin.colours[old])
				order.append(new_of[old])
		if order.is_empty():
			continue
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = kept.points
		out[Mesh.ARRAY_NORMAL] = kept.normals if kept.normals else null
		out[Mesh.ARRAY_TEX_UV] = kept.places if kept.places else null
		out[Mesh.ARRAY_COLOR] = kept.colours if kept.colours else null
		out[Mesh.ARRAY_TEX_UV2] = kept.away
		out[Mesh.ARRAY_INDEX] = order
		mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, out)
	mesh.generate_lods(FcModelReader.MERGE, FcModelReader.SPLIT, [])       # levels of detail, as the whole hull has
	piece.mesh = mesh.get_mesh()
	piece.size = box.get_longest_axis_size()
	return piece
