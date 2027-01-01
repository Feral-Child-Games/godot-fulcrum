class_name FcBlowTable
extends RefCounted
## Keeps the latest hits on every ship in a small texture, for the shaders of hulls and shields.
## Each ship has a row. [code]shaders/blows.gdshaderinc[/code] describes the columns.

const ROWS := 96                    ## Most ships with a row.
## Index of an extra row for the places at which explosions pull in smoke and debris. See
## [code]shaders/holes.gdshaderinc[/code].
const HOLES := ROWS
const HURT := 1000                  ## Added to the row number of a ship, for its shader, once its armor has marks.
const COLUMNS := 84                 ## Number of columns.
const BLOWS := 12                   ## Most hits on one shield at once. A further one replaces the oldest.
const FIRST := 4                    ## Column of the first hit.
const EACH := 4                     ## Columns for each hit and each mark.
const WOUNDS := 8                   ## Most marks on the armor of one ship.
const FIRST_WOUND := 52             ## Column of the first mark.

var _image := Image.create_empty(COLUMNS, ROWS + 1, false, Image.FORMAT_RGBAF)
var _texture := ImageTexture.create_from_image(_image)
var _owners: Array[WeakRef] = []    ## The view that has each row.
var _is_changed := false


func _init() -> void:
	_owners.resize(ROWS)
	RenderingServer.global_shader_parameter_set(&"fc_blows", _texture.get_rid())


## Frees all rows.
func clear() -> void:
	_owners.fill(null)


## Returns a free row for a ship, which keeps it until its view is freed, or -1 if there is none.
func take(ship: FcActorView) -> int:
	for row in ROWS:
		if not _owners[row] or not _owners[row].get_ref():
			_owners[row] = weakref(ship)
			_image.fill_rect(Rect2i(0, row, COLUMNS, 1), Color(-1000.0, -1000.0, -1000.0, -1000.0))
			_is_changed = true
			return row
	return -1


## Stores four values in a column.
func write(row: int, column: int, value: Vector4) -> void:
	_image.set_pixel(column, row, Color(value.x, value.y, value.z, value.w))
	_is_changed = true


## Returns the four values of a column.
func read(row: int, column: int) -> Vector4:
	var value := _image.get_pixel(column, row)
	return Vector4(value.r, value.g, value.b, value.a)


## Updates the texture if a value has changed. Call it once per frame before drawing.
func send() -> void:
	if _is_changed:
		_is_changed = false
		_texture.update(_image)
