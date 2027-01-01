class_name FcBreakage
extends RefCounted
## Cuts a hull into the pieces into which it breaks. Small parts of the model stay whole, so that a
## broken edge consists of beams, boxes and plates of the ship. This is done once for each model, on
## the thread that loads it.

const GRAIN := 0.035                ## Size of a lump that stays together, as a share of the hull's length.
const PLATE := 2.2                  ## Longest edge of a face, in lumps. Longer ones are cut first.
## Most cuts for one hull, so that a faulty model cannot keep it busy without end.
const MOST_CUTS := 250000
const THICK := 0.011                ## Thickness of the skin at a broken edge, as a share of the hull's length.
## Size of the cells in which the height of a piece is measured, as a share of the distance in
## [constant TORN].
const PLACE := 0.3
## Distance from a break within which the metal is blackened, as a share of the hull's length.
const TORN := 0.14


## One piece of a hull.
class FcPiece:
	## Its mesh, with its middle at the origin. UV2 holds the distance from the break in units (x)
	## and how clean the metal is, from 0 at the break to 1 (y).
	var mesh: ArrayMesh
	var middle := Vector3.ZERO      ## Its position on the hull.
	var size := 10.0                ## Its longest side, in units.
	var inside := AABB()            ## The room inside it, where it is thick enough to have one.
	## Its lowest and highest point in each cell. Empty once the piece is finished.
	var heights: Dictionary[Vector2i, Vector2] = {}


## Returns the number of pieces for a hull of this length, from 4 to 9.
static func count_for(length: float) -> int:
	return clampi(roundi(2.6 + sqrt(length) * 0.42), 4, 9)


## Returns the points around which the pieces form: along the hull, in turn left and right.
static func hearts_of(size: Vector3, dice: RandomNumberGenerator) -> PackedVector3Array:
	var made := PackedVector3Array()
	var many := count_for(size.z)
	for i in many:
		var along := (i + dice.randf_range(0.3, 0.7)) / many - 0.5
		var side := -1.0 if i % 2 else 1.0
		made.append(Vector3(side * dice.randf_range(0.04, 0.32) * size.x, dice.randf_range(-0.12, 0.12) * size.y, along * size.z))
	return made


## Returns the pieces of a hull. [param surfaces] holds the arrays of each surface of its mesh, and
## [param size] is its size in units. The same [param seed_value] gives the same pieces.
static func pieces_of(surfaces: Array, size: Vector3, seed_value: int) -> Array[FcPiece]:
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_value
	var hearts := hearts_of(size, dice)
	var grain := maxf(size.z * GRAIN, 0.2)
	var far := size.z * TORN
	var thick := clampf(size.z * THICK, 0.35, 1.8)
	var owner_of: Dictionary[Vector3i, int] = {}
	var made: Array[FcPiece] = []
	for i in hearts.size():
		var piece := FcPiece.new()
		piece.mesh = ArrayMesh.new()
		piece.middle = hearts[i]
		made.append(piece)
	var cuts := MOST_CUTS
	for whole: Array in surfaces:
		var arrays := _cut_up(whole, grain * PLATE, cuts)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		cuts -= points.size() - whole[Mesh.ARRAY_VERTEX].size()
		var cells: Array[Vector3i] = []
		cells.resize(order.size() / 3)
		for t in cells.size():
			var key := Vector3i(((points[order[t * 3]] + points[order[t * 3 + 1]] + points[order[t * 3 + 2]]) / (3.0 * grain)).floor())
			cells[t] = key
			if not owner_of.has(key):
				owner_of[key] = _nearest(hearts, (Vector3(key) + Vector3.ONE * 0.5) * grain, size)
		var on_break := _find_break(points, order, cells, owner_of)
		var shares: Array[PackedInt32Array] = []
		for heart in hearts:
			shares.append(PackedInt32Array())
		for t in cells.size():
			var mine: int = owner_of[cells[t]]
			var a := order[t * 3]
			var b := order[t * 3 + 1]
			var c := order[t * 3 + 2]
			var share := shares[mine]
			if on_break[a] and on_break[b] and on_break[c]:
				# All three corners are on the break, so it gets a point in the middle that is not.
				var middle := _add_middle(arrays, a, b, c)
				on_break.append(0)
				for corner: int in [a, b, middle, b, c, middle, c, a, middle]:
					share.append(corner)
			else:
				share.append(a)
				share.append(b)
				share.append(c)
				if on_break[a] + on_break[b] + on_break[c] == 2:
					var free := c if not on_break[c] else a if not on_break[a] else b
					_add_lip(arrays, share, on_break, a if free != a else b, c if free != c else b, free, thick)
			shares[mine] = share
		for i in hearts.size():
			if not shares[i].is_empty():
				_add_share(made[i], arrays, shares[i], on_break, i, hearts, far)
	var left := made.filter(func(piece: FcPiece) -> bool: return piece.mesh.get_surface_count() > 0)
	for piece: FcPiece in left:
		var box := piece.mesh.get_aabb()
		piece.size = box.get_longest_axis_size()
		piece.inside = _room_in(piece.heights, far * PLACE)
		piece.heights.clear()
	var out: Array[FcPiece] = []
	out.assign(left)
	return out


## Returns the room at the place where a piece is thickest. The middle of a bent piece can lie
## outside the piece.
static func _room_in(all: Dictionary[Vector2i, Vector2], wide: float) -> AABB:
	var most := Vector2i.ZERO
	for key in all:
		if not all.has(most) or all[key].y - all[key].x > all[most].y - all[most].x:
			most = key
	var heights: Dictionary[Vector2i, Vector2] = {}
	for key in all:
		if (key - most).length_squared() < 26:
			heights[key] = all[key]
	var sum := 0.0
	var middle := Vector3.ZERO
	for key in heights:
		var deep := heights[key].y - heights[key].x
		sum += deep * deep
		middle += Vector3((key.x + 0.5) * wide, (heights[key].x + heights[key].y) * 0.5, (key.y + 0.5) * wide) * deep * deep
	if sum <= 0.0:
		return AABB()
	middle /= sum
	var spread := Vector3(wide * wide / 12.0, 0.0, wide * wide / 12.0)
	for key in heights:
		var deep := heights[key].y - heights[key].x
		var off := (Vector2(key) + Vector2(0.5, 0.5)) * wide - Vector2(middle.x, middle.z)
		spread += Vector3(off.x * off.x, deep, off.y * off.y) * deep * deep / sum
	var room := Vector3(sqrt(spread.x * 12.0), spread.y, sqrt(spread.z * 12.0))      # as wide as an even box with that spread
	return AABB(middle - room * 0.5, room)


## Halves all faces with an edge longer than [param most], so that a large flat plate breaks along a
## ragged line. Stops after [param cuts] cuts.
static func _cut_up(arrays: Array, most: float, cuts: int) -> Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] else PackedInt32Array(range(points.size()))
	var normals: Variant = arrays[Mesh.ARRAY_NORMAL].duplicate() if arrays[Mesh.ARRAY_NORMAL] else null
	var places: Variant = arrays[Mesh.ARRAY_TEX_UV].duplicate() if arrays[Mesh.ARRAY_TEX_UV] else null
	var colours: Variant = arrays[Mesh.ARRAY_COLOR].duplicate() if arrays[Mesh.ARRAY_COLOR] else null
	var kept := PackedInt32Array()
	var far := most * most
	var enough := points.size() + cuts
	for t in range(0, order.size(), 3):
		var stack := PackedInt32Array([order[t], order[t + 1], order[t + 2]])
		while not stack.is_empty():
			var at := stack.size() - 3
			var a := stack[at]
			var b := stack[at + 1]
			var c := stack[at + 2]
			stack.resize(at)
			var ab := points[a].distance_squared_to(points[b])
			var bc := points[b].distance_squared_to(points[c])
			var ca := points[c].distance_squared_to(points[a])
			if maxf(ab, maxf(bc, ca)) <= far or points.size() >= enough:
				kept.append(a)
				kept.append(b)
				kept.append(c)
				continue
			if bc >= ab and bc >= ca:               # turn it so that the longest side is a to b
				var first := a
				a = b
				b = c
				c = first
			elif ca >= ab and ca >= bc:
				var first := a
				a = c
				c = b
				b = first
			var middle := points.size()
			points.append((points[a] + points[b]) * 0.5)
			if normals != null:
				normals.append((normals[a] + normals[b]).normalized())
			if places != null:
				places.append((places[a] + places[b]) * 0.5)
			if colours != null:
				colours.append(colours[a])
			stack.append_array([a, middle, c, middle, b, c])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV] = places
	out[Mesh.ARRAY_COLOR] = colours
	out[Mesh.ARRAY_INDEX] = kept
	return out


## Returns the index of the piece that a point belongs to. Breaks run across the hull rather than
## along it.
static func _nearest(hearts: PackedVector3Array, at: Vector3, size: Vector3) -> int:
	var best := 0
	var least := INF
	var bend := sin(at.x / size.x * 9.0 + at.y * 0.7) * size.z * 0.03
	for i in hearts.size():
		var off := at - hearts[i]
		var away := off.x * off.x * 0.5 + off.y * off.y * 0.5 + (off.z + bend) * (off.z + bend)
		if away < least:
			least = away
			best = i
	return best


## Returns 1 for each vertex at which two pieces meet, and 0 for all others.
static func _find_break(points: PackedVector3Array, order: PackedInt32Array, cells: Array[Vector3i],
		owner_of: Dictionary[Vector3i, int]) -> PackedByteArray:
	var beside: Dictionary[Vector3i, bool] = {}
	for cell in owner_of:
		var mine := owner_of[cell]
		for i in 27:
			if owner_of.get(cell + Vector3i(i % 3 - 1, (i / 3) % 3 - 1, i / 9 - 1), mine) != mine:
				beside[cell] = true
				break
	const SHARED := -1
	var owner_at: Dictionary[Vector3i, int] = {}
	for t in cells.size():
		if beside.has(cells[t]):
			var mine := owner_of[cells[t]]
			for i in range(t * 3, t * 3 + 3):
				var place := Vector3i(points[order[i]] * 50.0)
				if owner_at.get_or_add(place, mine) != mine:
					owner_at[place] = SHARED
	var made := PackedByteArray()
	made.resize(points.size())
	for t in cells.size():
		if beside.has(cells[t]):
			for i in range(t * 3, t * 3 + 3):
				if owner_at[Vector3i(points[order[i]] * 50.0)] == SHARED:
					made[order[i]] = 1
	return made


## Adds the broken edge of a plate, as deep as the plate is thick, with a torn inner side.
static func _add_lip(arrays: Array, share: PackedInt32Array, on_break: PackedByteArray, a: int, b: int, free: int, thick: float) -> void:
	if arrays[Mesh.ARRAY_NORMAL] == null:
		return
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var along := points[b] - points[a]
	var out := points[a] - points[free]
	out = (out - along * (out.dot(along) / maxf(along.length_squared(), 0.0001))).normalized()
	var first := points.size()
	for i in 4:
		var corner := a if i % 2 == 0 else b
		var place := points[corner]
		if i >= 2:                              # torn, but the same for the next plate at this corner
			var torn := absf(sin(place.x * 12.9 + place.y * 78.2 + place.z * 37.7))
			place -= normals[corner] * thick * (0.45 + 0.9 * torn) + out * thick * 0.5 * torn
		points.append(place)
		normals.append(out)
		for part: int in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR]:
			if arrays[part] != null:
				arrays[part].append(arrays[part][corner])
		on_break.append(1 if i < 2 else 0)
	for corner: int in [0, 1, 2, 1, 3, 2]:
		share.append(first + corner)


## Adds a vertex in the middle of a face and returns its index.
static func _add_middle(arrays: Array, a: int, b: int, c: int) -> int:
	var made: int = arrays[Mesh.ARRAY_VERTEX].size()
	for part: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
		if arrays[part] != null:
			arrays[part].append((arrays[part][a] + arrays[part][b] + arrays[part][c]) / 3.0)
	if arrays[Mesh.ARRAY_COLOR] != null:
		arrays[Mesh.ARRAY_COLOR].append(arrays[Mesh.ARRAY_COLOR][a])
	return made


## Adds these faces to a piece as one surface.
static func _add_share(piece: FcPiece, arrays: Array, share: PackedInt32Array, on_break: PackedByteArray, mine: int,
		hearts: PackedVector3Array, far: float) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var from_break := PackedFloat32Array()
	from_break.resize(points.size())
	from_break.fill(far)
	for t in range(0, share.size(), 3):
		var broken := on_break[share[t]] + on_break[share[t + 1]] + on_break[share[t + 2]]
		if broken == 0:
			continue
		for i in 3:
			var free := share[t + i]
			if on_break[free]:
				from_break[free] = 0.0
				continue
			var at := points[free]
			var next := share[t + (i + 1) % 3]
			var last := share[t + (i + 2) % 3]
			var away := 0.0
			if broken == 2:
				away = at.distance_to(Geometry3D.get_closest_point_to_segment(at, points[next], points[last]))
			else:
				away = at.distance_to(points[next if on_break[next] else last])
			from_break[free] = minf(from_break[free], away)
	var new_of := PackedInt32Array()
	new_of.resize(points.size())
	new_of.fill(-1)
	var old_of := PackedInt32Array()
	for i in share.size():
		var old := share[i]
		if new_of[old] < 0:
			new_of[old] = old_of.size()
			old_of.append(old)
		share[i] = new_of[old]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var many := old_of.size()
	var spots := PackedVector3Array()
	var torn := PackedVector2Array()
	spots.resize(many)
	torn.resize(many)
	for i in many:
		var at := points[old_of[i]]
		var spot := at - piece.middle
		spots[i] = spot
		var key := Vector2i((Vector2(spot.x, spot.z) / (far * PLACE)).floor())
		var known: Vector2 = piece.heights.get(key, Vector2(spot.y, spot.y))
		piece.heights[key] = Vector2(minf(known.x, spot.y), maxf(known.y, spot.y))
		var other := INF
		for h in hearts.size():
			if h != mine:
				var off := at - hearts[h]
				other = minf(other, off.x * off.x * 0.5 + off.y * off.y * 0.5 + off.z * off.z)
		var own := at - hearts[mine]
		torn[i] = Vector2(from_break[old_of[i]],
				clampf((sqrt(other) - sqrt(own.x * own.x * 0.5 + own.y * own.y * 0.5 + own.z * own.z)) / far, 0.0, 1.0))
	out[Mesh.ARRAY_VERTEX] = spots
	out[Mesh.ARRAY_TEX_UV2] = torn
	out[Mesh.ARRAY_INDEX] = share
	out[Mesh.ARRAY_NORMAL] = _picked(arrays[Mesh.ARRAY_NORMAL], old_of)
	out[Mesh.ARRAY_TEX_UV] = _picked(arrays[Mesh.ARRAY_TEX_UV], old_of)
	out[Mesh.ARRAY_COLOR] = _picked(arrays[Mesh.ARRAY_COLOR], old_of)
	piece.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)


## Returns the entries with these indices, or [code]null[/code].
static func _picked(from: Variant, old_of: PackedInt32Array) -> Variant:
	if from == null:
		return null
	var out: Variant = from.duplicate()
	out.resize(old_of.size())
	for i in old_of.size():
		out[i] = from[old_of[i]]
	return out


## Returns the mesh that is shown inside broken hulls: decks, ribs and pipes, one unit in size.
static func guts() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	for deck in 3:
		_box(tool, Vector3(0.0, (deck - 1) * 0.30, 0.0), Vector3(0.86, 0.035, 0.94 - 0.1 * deck))
	for rib in 7:
		var z := (rib - 3) * 0.145
		for side: float in [-0.42, 0.42]:
			_box(tool, Vector3(side, 0.0, z), Vector3(0.05, 0.74, 0.04))
		_box(tool, Vector3(0.0, 0.36, z), Vector3(0.84, 0.05, 0.04))
	for i in 46:
		var at := Vector3(dice.randf_range(-0.40, 0.40), dice.randf_range(-0.38, 0.38), dice.randf_range(-0.46, 0.46))
		var long := dice.randf_range(0.10, 0.34)
		_box(tool, at, [Vector3(0.03, 0.03, long), Vector3(long, 0.03, 0.03), Vector3(0.09, 0.08, 0.10)][i % 3])
	return tool.commit()


static func _box(tool: SurfaceTool, at: Vector3, size: Vector3) -> void:
	for axis in 3:
		for face: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = face
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := out.cross(u)
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				tool.set_normal(out)
				tool.add_vertex(at + (out + u * corner.x + v * corner.y) * size * 0.5)
