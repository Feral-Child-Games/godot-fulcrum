class_name FcGrid
extends RefCounted
## Finds bodies near a point without testing all of them. The simulation fills it again in every
## step.

const CELL := 128.0                 ## Size of a cell in units.
const SHARE := 1.0 / CELL

var cells: Dictionary[Vector2i, Array] = {}  ## The bodies filed under each cell.


## Files a body under every cell within [param out] units of it. A point in one of these cells then
## finds the body with a single lookup.
func add(thing: FcBody, out: float) -> void:
	var at := thing.position
	var low := Vector2i(((at - Vector2(out, out)) * SHARE).floor())
	var high := Vector2i(((at + Vector2(out, out)) * SHARE).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var key := Vector2i(x, y)
			if cells.has(key):
				cells[key].append(thing)
			else:
				cells[key] = [thing]
