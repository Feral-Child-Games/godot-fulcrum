class_name FcEasel
extends Node
## Paints a texture once with a compute shader and keeps it. A large texture is painted in strips,
## so that the game does not stall: one strip per frame for all easels together. In a headless run,
## nothing is painted.

## Emitted when the last strip is painted. Not emitted for a texture that is painted in one strip.
signal finished

const GROUP := 8                    ## Width and height of the blocks that a shader paints, in pixels.

static var _waiting: Array[FcEasel] = [] ## Easels that still have strips to paint. The first one paints.

var texture := Texture2DRD.new()    ## The texture.

## The graphics card, or [code]null[/code] in a headless run.
var _device := RenderingServer.get_rendering_device()
var _tools: Array                   ## The [RID]s of the shader and its pipeline.
var _size: Vector2i
var _picture: RID
var _sheet: RID                     ## The uniform set that holds the texture.
var _values := PackedFloat32Array()
var _high := 0                      ## Height of a strip in pixels.
var _top := 0                       ## First row of the next strip.


## [param room] is the size of the texture in pixels. With [param deep_colour], it has 16 bits per
## channel instead of 8. [param strips] is the number of strips. For [param kind], see
## [method FcCompute.know].
func _init(shader: RDShaderFile, room: Vector2i, deep_colour: bool, strips := 1, kind := 0) -> void:
	_size = room
	_high = ceili(float(room.y) / strips / GROUP) * GROUP
	if not _device:
		return
	var form := RDTextureFormat.new()
	form.width = room.x
	form.height = room.y
	form.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT if deep_colour else RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
	form.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT \
			| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	_picture = _device.texture_create(form, RDTextureView.new())
	texture.texture_rd_rid = _picture
	var end := RDUniform.new()
	end.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	end.binding = 0
	end.add_id(_picture)
	_tools = FcCompute.know(shader, kind)
	_sheet = _device.uniform_set_create([end], _tools[0], 0)


func _ready() -> void:
	set_process(self in _waiting)


## Starts to paint. [param values] are the push constants of the shader, in its order. The first row
## of the strip is added after them. Colors are converted to linear space. A texture in one strip is
## ready when this frame is drawn.
func start(values: Array) -> void:
	_values.clear()
	for value: Variant in values:
		if value is Color:                   # converted to linear space
			var linear: Color = value.srgb_to_linear()
			_values.append_array([linear.r, linear.g, linear.b])
		elif value is Vector3:
			_values.append_array([value.x, value.y, value.z])
		elif value is Vector2:
			_values.append_array([value.x, value.y])
		elif value is Basis:
			for column: Vector3 in [value.x, value.y, value.z]:
				_values.append_array([column.x, column.y, column.z, 0.0])
		else:
			_values.append(value)
	_top = 0
	if _high >= _size.y:
		_paint()
		return
	if self not in _waiting:
		_waiting.append(self)
	set_process(true)


func _process(_delta: float) -> void:
	if _waiting[0] != self:
		return
	if _top >= _size.y:
		_leave()
		finished.emit()
		return
	_paint()
	_top += _high


func _paint() -> void:
	if not _device:
		return
	var sent := _values.duplicate()
	sent.append(_top)
	sent.resize(ceili(sent.size() / 4.0) * 4)
	var list := _device.compute_list_begin()
	_device.compute_list_bind_compute_pipeline(list, _tools[1])
	_device.compute_list_bind_uniform_set(list, _sheet, 0)
	_device.compute_list_set_push_constant(list, sent.to_byte_array(), sent.size() * 4)
	_device.compute_list_dispatch(list, ceili(float(_size.x) / GROUP), ceili(float(mini(_high, _size.y - _top)) / GROUP), 1)
	_device.compute_list_end()


## Reads the texture without a stall. [param then] is called some frames later with the data as a
## [PackedByteArray].
func fetch(then: Callable) -> void:
	_device.texture_get_data_async(_picture, 0, then)


func _exit_tree() -> void:
	_leave()


func _leave() -> void:
	_waiting.erase(self)
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _picture.is_valid():
		texture.texture_rd_rid = RID()
		_device.free_rid(_picture)
