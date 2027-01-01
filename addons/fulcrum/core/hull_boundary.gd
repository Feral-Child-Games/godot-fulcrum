class_name FcHullBoundary
extends RefCounted
## Surface of a ship's shield: a smooth shape around the hull and its guns, computed from the
## geometry of a model. The view uses it as the shield mesh and to place hits.
##
## It is computed on a grid of [constant CELLS] cells along the longest side. The surface lies
## [constant MARGIN] cells outside the hull and closes gaps narrower than twice [constant BRIDGES].
## Coordinates are those of [FcHullModel]: in units, with the nose along +Z and up +Y.
## [method around] is slow, so call it on a worker thread.

const CELLS := 44                   ## Cells along the longest side of the hull.
const MARGIN := 0.85                ## Distance from the hull to the surface, in cells.
## Half the width of the widest gap that is closed, as a share of the hull's length.
const BRIDGES := 0.055

## Outline of the largest part from above: x and z of each corner, in order.
var outline := PackedVector2Array()
## The other parts of the shield, if it has several. They only have an [member outline].
var others: Array[FcHullBoundary] = []
var points := PackedVector3Array()  ## Vertices of the whole surface.
var normals := PackedVector3Array()  ## Normals of [member points].
## For each vertex, how sharp the edge is there (x, from -1 to 1) and how far below it the hull lies
## (y, from 0 to 1). A mesh stores it as UV.
var marks := PackedVector2Array()
var order := PackedInt32Array()     ## Triangle indices into [member points].

## Lowest and highest hit position at each corner of [member outline].
var _rim := PackedVector2Array()
var _cell := 1.0                    ## Size of a cell in units.
var _corner := Vector3.ZERO         ## Middle of the first cell.
var _many := Vector3i.ONE           ## Number of cells along each axis.
var _step := Vector3i.ONE           ## Index offset from one cell to the next along each axis.
## Depth of each cell below the surface, in cells. Negative outside.
var _depth := PackedFloat32Array()
## Height of the highest point of the hull above each cell of the ground, or -INF if there is none.
var _top := PackedFloat32Array()


## Computes the surface around a hull. [param surfaces] holds arrays as in
## [method ArrayMesh.add_surface_from_arrays], relative to the middle of the ship. [param margin] is
## the distance from the hull in units; if negative, it is [constant MARGIN] cells. If
## [param is_drawn] is [code]true[/code], the geometry already has the shape of a shield, so gaps
## between its parts stay open.
static func around(surfaces: Array, margin := -1.0, is_drawn := false) -> FcHullBoundary:
	var made := FcHullBoundary.new()
	var box := AABB()
	for arrays: Array in surfaces:
		for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			box = box.expand(point) if box.has_surface() or box.position != Vector3.ZERO else AABB(point, Vector3.ZERO)
	if box.get_longest_axis_size() <= 0.0:
		return made
	var cell := box.get_longest_axis_size() / CELLS
	var off := margin / cell if margin >= 0.0 else 0.0 if is_drawn else MARGIN
	made._lay_grid(box, ceili(off) + 4)
	var bridges := 0.0 if is_drawn else box.get_longest_axis_size() * BRIDGES / cell
	var far := made._distances(made._fill(surfaces), ceili(maxf(bridges, off)) + 2)
	made._wrap(far, bridges, off)
	made._make_surface(far)
	made._draw_outline()
	return made


func _lay_grid(box: AABB, spare: int) -> void:
	_cell = box.get_longest_axis_size() / CELLS
	_many = Vector3i((box.size / _cell).ceil()) + Vector3i.ONE * (spare * 2 + 1)
	_corner = box.get_center() - Vector3(_many - Vector3i.ONE) * _cell * 0.5
	_step = Vector3i(1, _many.x * _many.z, _many.x)


## Returns every cell between the lowest and the highest point of the hull above each cell of the
## ground.
func _fill(surfaces: Array) -> PackedInt32Array:
	var low := PackedFloat32Array()
	var top := _top
	low.resize(_many.x * _many.z)
	top.resize(low.size())
	low.fill(INF)
	top.fill(-INF)
	var share := 1.0 / _cell
	var x0 := _corner.x * share - 0.5
	var z0 := _corner.z * share - 0.5
	var small := _cell * _cell
	for arrays: Array in surfaces:
		var from: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for point in from:
			var i := int(point.x * share - x0) + int(point.z * share - z0) * _many.x
			if point.y < low[i]:
				low[i] = point.y
			if point.y > top[i]:
				top[i] = point.y
		if arrays[Mesh.ARRAY_INDEX] == null:
			continue
		var turns: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, turns.size(), 3):
			var a := from[turns[t]]
			var b := from[turns[t + 1]] - a
			var c := from[turns[t + 2]] - a
			var long := maxf(b.length_squared(), c.length_squared())
			if long <= small:
				continue
			var steps := mini(ceili(sqrt(long) * share), 90)
			for i in steps + 1:
				for j in steps + 1 - i:
					var at := a + (b * i + c * j) / steps
					var k := int(at.x * share - x0) + int(at.z * share - z0) * _many.x
					low[k] = minf(low[k], at.y)
					top[k] = maxf(top[k], at.y)
	_top = top
	var found := PackedInt32Array()
	for i in low.size():
		if top[i] > -INF:
			for y in range(roundi((low[i] - _corner.y) * share), roundi((top[i] - _corner.y) * share) + 1):
				found.append(i + y * _step.y)
	return found


## Returns the distance from each cell to the nearest of [param seeds], in cells. Distances above
## [param most] are not exact.
func _distances(seeds: PackedInt32Array, most: int) -> PackedFloat32Array:
	var none := float((most + 1) * (most + 1))
	var now := PackedFloat32Array()
	now.resize(_many.x * _many.y * _many.z)
	now.fill(none)
	for i in seeds:
		now[i] = 0.0
	for axis: int in [Vector3i.AXIS_X, Vector3i.AXIS_Z, Vector3i.AXIS_Y]:
		var next := now.duplicate()
		var step := _step[axis]
		var size := now.size()
		for i in size:
			var here := now[i]
			if here >= none:
				continue
			for k in range(1, most + 1):
				var there := here + k * k
				if there >= none:
					break
				var a := i + step * k
				var b := i - step * k
				if a < size and next[a] > there:
					next[a] = there
				if b >= 0 and next[b] > there:
					next[b] = there
		now = next
	for i in now.size():
		now[i] = sqrt(now[i])
	return now


## Fills [member _depth]: grows the hull by [param bridges] cells to close gaps, shrinks it back to
## [param off] cells outside the hull and smooths it.
func _wrap(far: PackedFloat32Array, bridges: float, off: float) -> void:
	var beyond := PackedInt32Array()
	for i in far.size():
		if far[i] > bridges and far[i] < bridges + 1.8:
			beyond.append(i)
	var into := _distances(beyond, ceili(bridges) + 2)
	_depth.resize(far.size())
	for i in far.size():
		_depth[i] = (into[i] - 0.5 - bridges if far[i] <= bridges else -far[i]) + off
	for axis in 3:
		var step := _step[axis]
		var was := _depth.duplicate()
		for i in range(step, was.size() - step):
			_depth[i] = (was[i - step] + was[i + step] + was[i] * 2.0) * 0.25
	for i in _depth.size():
		# The smoothing takes a little off everywhere, and thin tips altogether.
		_depth[i] = maxf(_depth[i] + 0.12, 0.55 - far[i])


func _middle(cell: Vector3i) -> int:
	return cell.x + cell.z * _step.z + cell.y * _step.y


## Returns the depth of a point below the surface, in cells, interpolated between the cells around
## it.
func _inside(at: Vector3) -> float:
	var place := ((at - _corner) / _cell).clamp(Vector3.ZERO, Vector3(_many) - Vector3.ONE * 1.001)
	var cell := Vector3i(place)
	var part := place - Vector3(cell)
	var i := _middle(cell)
	var near := lerpf(lerpf(_depth[i], _depth[i + 1], part.x), lerpf(_depth[i + _step.z], _depth[i + _step.z + 1], part.x), part.z)
	i += _step.y
	return lerpf(near, lerpf(lerpf(_depth[i], _depth[i + 1], part.x), lerpf(_depth[i + _step.z], _depth[i + _step.z + 1], part.x), part.z), part.y)


## Builds the mesh: one vertex in each cell that the surface passes through, joined to those of the
## neighboring cells.
func _make_surface(far: PackedFloat32Array) -> void:
	var numbers: Dictionary[int, int] = {}
	var corners: Array[Vector3i] = []
	for i in 8:
		corners.append(Vector3i(i & 1, i >> 2, (i >> 1) & 1))
	for y in range(1, _many.y - 2):
		for z in range(1, _many.z - 2):
			for x in range(1, _many.x - 2):
				var i := x + z * _step.z + y * _step.y
				if absf(_depth[i]) > 2.2:
					continue
				var held: Array[float] = []
				var inside := 0
				for corner in corners:
					var value := _depth[i + _middle(corner)]
					held.append(value)
					if value > 0.0:
						inside += 1
				if inside == 0 or inside == 8:
					continue
				var sum := Vector3.ZERO
				var many := 0
				for a in 8:
					for bit: int in [1, 2, 4]:
						if a & bit == 0 and (held[a] > 0.0) != (held[a | bit] > 0.0):
							sum += Vector3(corners[a]).lerp(Vector3(corners[a | bit]), held[a] / (held[a] - held[a | bit]))
							many += 1
				numbers[i] = points.size()
				points.append(_corner + (Vector3(x, y, z) + sum / many) * _cell)
	for at in points:
		var here := _inside(at)
		var sum := -6.0 * here
		var way := Vector3.ZERO
		for axis in 3:
			var off := Vector3.ZERO
			off[axis] = _cell * 1.2
			var before := _inside(at - off)
			var after := _inside(at + off)
			way[axis] = before - after
			sum += before + after
		normals.append(way.normalized())
		var cell := _middle(Vector3i(((at - _corner) / _cell).round()))
		marks.append(Vector2(clampf(-sum * 0.45, -1.0, 1.0), clampf((far[cell] - 1.6) * 0.4, 0.0, 1.0)))
	for i in numbers:
		for axis in 3:
			# The edge from this cell's first corner along this axis, and the four cells round it.
			var here := _depth[i] > 0.0
			if here == (_depth[i + _step[axis]] > 0.0):
				continue
			var u := _step[(axis + 1) % 3]
			var v := _step[(axis + 2) % 3]
			if not (numbers.has(i - u) and numbers.has(i - v) and numbers.has(i - u - v)):
				continue
			var a := numbers[i]
			var b := numbers[i - u]
			var c := numbers[i - u - v]
			var d := numbers[i - v]
			order.append_array([a, c, b, a, d, c] if here else [a, b, c, a, c, d])


## Traces the outline of the shield from above, at its widest over all heights.
func _draw_outline() -> void:
	var widest := PackedFloat32Array()
	widest.resize(_many.x * _many.z)
	widest.fill(-INF)
	for i in _depth.size():
		var under := i % _step.y
		widest[under] = maxf(widest[under], _depth[i])
	# From the middle of every side of a square that the edge passes, to the next.
	var next: Dictionary[Vector2, Vector2] = {}
	for z in _many.z - 1:
		for x in _many.x - 1:
			var at := [Vector2(x, z), Vector2(x + 1, z), Vector2(x + 1, z + 1), Vector2(x, z + 1)]
			var ends: Array[Vector2] = []
			for i in 4:
				var a: Vector2 = at[i]
				var b: Vector2 = at[(i + 1) % 4]
				var here := widest[int(a.x) + int(a.y) * _many.x]
				var there := widest[int(b.x) + int(b.y) * _many.x]
				if (here > 0.0) == (there > 0.0):
					continue
				# Always worked out from the same end, so that neighbours agree to the last bit.
				var cut := a.lerp(b, here / (here - there)) if i < 2 else b.lerp(a, there / (there - here))
				if here > 0.0:
					ends.push_front(cut)
				else:
					ends.append(cut)
			if ends.size() >= 2:
				next[ends[0]] = ends[1]
	var rounds: Array[Array] = []
	while not next.is_empty():
		var start: Vector2 = next.keys()[0]
		var round: Array[Vector2] = []
		var at := start
		while next.has(at):
			round.append(at)
			var to := next[at]
			next.erase(at)
			at = to
		if round.size() > 6:
			rounds.append(round)
	rounds.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())
	for round: Array[Vector2] in rounds:
		var part := self if outline.is_empty() else FcHullBoundary.new()
		if part != self:
			others.append(part)
		for at in _simpler(round, 0.22):
			part.outline.append(Vector2(_corner.x, _corner.z) + at * _cell)
			var height := height_at(part.outline[-1])
			part._rim.append(Vector2(height - _cell, height + _cell))


## Removes corners that are closer than [param near] to the line between the ones that stay.
static func _simpler(round: Array[Vector2], near: float) -> Array[Vector2]:
	if round.size() < 8:
		return round
	var half := round.size() / 2
	var kept := _thinned(round.slice(0, half + 1), near)
	kept.pop_back()
	var rest: Array[Vector2] = round.slice(half)
	rest.append(round[0])
	kept.append_array(_thinned(rest, near))
	kept.pop_back()
	return kept


static func _thinned(line: Array[Vector2], near: float) -> Array[Vector2]:
	var worst := 0
	var most := near
	for i in range(1, line.size() - 1):
		var off := line[i].distance_to(Geometry2D.get_closest_point_to_segment(line[i], line[0], line[-1]))
		if off > most:
			most = off
			worst = i
	if worst == 0:
		return [line[0], line[-1]]
	var before := _thinned(line.slice(0, worst + 1), near)
	before.pop_back()
	before.append_array(_thinned(line.slice(worst), near))
	return before


## Returns where something that flies level past [param place] in the direction [param way] meets
## the boundary, or the nearest point of the boundary if it misses. Uses only the outline and the
## height of [param place].
func meet(place: Vector3, way: Vector3) -> Vector3:
	var best := _meet(place, way)
	for part in others:             # the one nearest to where the simulation says it struck
		var at := part._meet(place, way)
		if at.distance_squared_to(place) < best.distance_squared_to(place):
			best = at
	return best


func _meet(place: Vector3, way: Vector3) -> Vector3:
	var flat := Vector2(place.x, place.z)
	var along := Vector2(way.x, way.z)
	var far := 1000.0 + flat.length()
	var from := flat - along * (along.dot(flat) + far)
	var found := Vector2.INF
	var nearest := INF
	for piece in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([from, from + along * far * 2.0]), outline):
		for point in piece:
			if from.distance_squared_to(point) < nearest:
				nearest = from.distance_squared_to(point)
				found = point
	var corner := 0
	var least := INF
	for i in outline.size():
		var off := outline[i] - found if nearest < INF else (outline[i] - from).cross(along) * Vector2.ONE
		if off.length_squared() < least:
			least = off.length_squared()
			corner = i
	if nearest == INF:
		found = outline[corner]
	return Vector3(found.x, clampf(place.y, _rim[corner].x, _rim[corner].y), found.y)


## Returns where something that flies through [param place] in the direction [param way] meets the
## surface, from any side. [param inward] is how far below the surface the point lies, in cells. If
## it misses, returns [param place], moved into the bounds of the grid.
func meet_in_space(place: Vector3, way: Vector3, inward := 0.0) -> Vector3:
	var box := AABB(_corner, Vector3(_many - Vector3i.ONE) * _cell)
	var first: Variant = box.intersects_ray(place - way * (box.size.length() + place.length()), way)
	var at: Vector3 = first if first != null else box.end * 2.0
	while box.grow(_cell).has_point(at):
		if _inside(at) > inward:
			return at
		at += way * _cell * 0.5
	return place.clamp(box.position, box.end)


## Returns the point on top of the hull that a hit at [param from] damages. The point lies
## [param inward] units along [param way] from the edge of the hull, so that a mark of that size is
## visible from above, but never beyond the far edge.
func plating(from: Vector3, way: Vector3, inward: float) -> Vector3:
	var at := from
	var found := from
	var since := -1.0
	for i in CELLS * 4:
		var cell := roundi((at.x - _corner.x) / _cell) + roundi((at.z - _corner.z) / _cell) * _many.x
		if cell >= 0 and cell < _top.size() and _top[cell] > -INF:
			found = Vector3(at.x, _top[cell], at.z)
			since = maxf(since, 0.0)
		elif since >= 0.0:
			break
		if since >= inward:
			break
		if since >= 0.0:
			since += _cell * 0.5
		at += way * _cell * 0.5
	return found


## Returns the height at which the shield reaches out farthest at a corner of its outline, given as
## x and z.
func height_at(spot: Vector2) -> float:
	var best := -INF
	var height := 0.0
	for y in _many.y:
		var at := Vector3(spot.x, _corner.y + y * _cell, spot.y)
		var worth := _inside(at)
		if worth > best:
			best = worth
			height = at.y
	return height
