class_name FcPull
extends CompositorEffect
## Compositor effect that bends the picture toward some points, for explosions that collapse and
## around wormholes. It is turned off while there are none.

const SHADER := preload("shaders/pull.glsl")
const MOST := 8                     ## Largest number of points at once.
const NUMBERS := 5                  ## Numbers for each point, see [method hold].

var _device: RenderingDevice
var _shader: RID
var _pipeline: RID
var _sampler: RID
var _copy: RID
var _size := Vector2i.ZERO
var _places := PackedFloat32Array() ## The points. Only the render thread uses it.


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	enabled = false
	RenderingServer.call_on_render_thread(_set_up)


## Does nothing without a graphics card, as in a headless run.
func _set_up() -> void:
	_device = RenderingServer.get_rendering_device()
	if not _device:
		return
	var tools := FcCompute.know(SHADER)
	_shader = tools[0]
	_pipeline = tools[1]
	var smooth := RDSamplerState.new()
	smooth.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	smooth.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_sampler = _device.sampler_create(smooth)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _device:
		for each: RID in [_copy, _sampler]:
			if each.is_valid():
				_device.free_rid(each)


## Sets the points for this frame. Each has five numbers:
## [codeblock lang=text]
## x, y       Position, as shares of the width and height of the picture.
## reach      Radius, as a share of the height of the picture.
## strength   How hard it pulls, from 0 to 1.
## rim        For a wormhole: where its own light ends, as a share of the reach. Else 0.
## [/codeblock]
func hold(places: PackedFloat32Array) -> void:
	if enabled or places:
		enabled = not places.is_empty()
		RenderingServer.call_on_render_thread(_take.bind(places))


func _take(places: PackedFloat32Array) -> void:
	_places = places


func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not buffers or not _pipeline.is_valid():
		return
	var size := buffers.get_internal_size()
	if size.x == 0 or size.y == 0:
		return
	if size != _size:
		_make_copy(size)
	for i in mini(_places.size() / NUMBERS, MOST):
		var numbers := _places.slice(i * NUMBERS, (i + 1) * NUMBERS)
		numbers.resize(8)
		numbers[0] *= size.x
		numbers[1] *= size.y
		numbers[2] *= size.y
		var strength := numbers[3]
		numbers[3] = -1.0
		_run(buffers.get_color_layer(0), _copy, numbers)
		numbers[3] = strength
		_run(_copy, buffers.get_color_layer(0), numbers)


func _run(from: RID, to: RID, numbers: PackedFloat32Array) -> void:
	var read := RDUniform.new()
	read.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	read.binding = 0
	read.add_id(_sampler)
	read.add_id(from)
	var written := RDUniform.new()
	written.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	written.binding = 1
	written.add_id(to)
	var sent := numbers.to_byte_array()
	var groups := ceili((numbers[2] * 2.0 + 6.0) / 8.0)
	var list := _device.compute_list_begin()
	_device.compute_list_bind_compute_pipeline(list, _pipeline)
	_device.compute_list_bind_uniform_set(list, UniformSetCacheRD.get_cache(_shader, 0, [read, written]), 0)
	_device.compute_list_set_push_constant(list, sent, sent.size())
	_device.compute_list_dispatch(list, groups, groups, 1)
	_device.compute_list_end()


func _make_copy(size: Vector2i) -> void:
	if _copy.is_valid():
		_device.free_rid(_copy)
	var form := RDTextureFormat.new()
	form.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	form.width = size.x
	form.height = size.y
	form.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	_copy = _device.texture_create(form, RDTextureView.new())
	_size = size
