class_name FcWallMarks
extends Node3D
## Draws the soot marks that shots leave on the walls of a level.

const MOST := 64                    ## Largest number of marks. A new one then replaces the oldest.

static var _soot: GradientTexture2D

var _next := 0


## Adds a mark. [param normal] is the normal of the wall, and [param wide] the width in units.
func add(at: Vector3, normal: Vector3, wide: float) -> void:
	if not _soot:
		_soot = GradientTexture2D.new()
		_soot.fill = GradientTexture2D.FILL_RADIAL
		_soot.fill_from = Vector2(0.5, 0.5)
		_soot.fill_to = Vector2(1.0, 0.5)
		_soot.gradient = Gradient.new()
		_soot.gradient.set_color(0, Color(0.02, 0.018, 0.016, 0.9))
		_soot.gradient.set_color(1, Color(0.02, 0.018, 0.016, 0.0))
	var mark := get_child(_next % MOST) as Decal if get_child_count() == MOST else Decal.new()
	if not mark.get_parent():
		mark.texture_albedo = _soot
		add_child(mark)
	_next += 1
	mark.size = Vector3(wide, wide, wide)
	mark.transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)) if normal.y > -0.999 else Basis(Vector3.RIGHT, PI), at)


## Removes all marks.
func clear() -> void:
	_next = 0
	for mark in get_children():
		mark.free()
