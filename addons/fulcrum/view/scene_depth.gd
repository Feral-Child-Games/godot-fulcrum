class_name FcSceneDepth
extends CompositorEffect
## Compositor effect that copies the depth of the scene into a texture. The interface needs it to
## hide marks behind ships. See [method FcWorldView.scene_depth].

const SHADER := preload("shaders/scene_depth.glsl")
## Frames for which an old copy is kept after the window has changed its size.
const KEPT := 6

## The depth of every pixel, from 0 (far) to 1 (near). Empty until the first frame.
var picture := Texture2DRD.new()
var is_wanted := false              ## If [code]false[/code], nothing is copied.

var _device: RenderingDevice
var _shader: RID
var _pipeline: RID
var _sampler: RID
var _copy: RID
var _size := Vector2i.ZERO
## Copies of another size, and the frames left until they are freed. The interface may still be
## drawing them.
var _worn: Array[Array] = []


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_OPAQUE
	access_resolved_depth = true
	RenderingServer.call_on_render_thread(_set_up)


## Does nothing without a graphics card, as in a headless run.
func _set_up() -> void:
	_device = RenderingServer.get_rendering_device()
	if not _device:
		return
	var tools := FcCompute.know(SHADER)
	_shader = tools[0]
	_pipeline = tools[1]
	_sampler = _device.sampler_create(RDSamplerState.new())


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _device:
		for each: RID in _worn.map(func(old: Array) -> RID: return old[0]) + [_copy, _sampler]:
			if each.is_valid():
				_device.free_rid(each)


func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not is_wanted or not _pipeline.is_valid() or not buffers:
		return
	for i in range(_worn.size() - 1, -1, -1):
		_worn[i][1] -= 1
		if _worn[i][1] <= 0:
			_device.free_rid(_worn[i][0])
			_worn.remove_at(i)
	# As large as the window, because the resolution of the 3D picture changes.
	var size := buffers.get_target_size()
	if size.x == 0 or size.y == 0:
		return
	if size != _size:
		_make_copy(size)
	var from := RDUniform.new()
	from.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	from.binding = 0
	from.add_id(_sampler)
	from.add_id(buffers.get_depth_layer(0))
	var to := RDUniform.new()
	to.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	to.binding = 1
	to.add_id(_copy)
	var both := UniformSetCacheRD.get_cache(_shader, 0, [from, to])
	var list := _device.compute_list_begin()
	_device.compute_list_bind_compute_pipeline(list, _pipeline)
	_device.compute_list_bind_uniform_set(list, both, 0)
	_device.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	_device.compute_list_end()


func _make_copy(size: Vector2i) -> void:
	if _copy.is_valid():
		_worn.append([_copy, KEPT])
	var form := RDTextureFormat.new()
	form.format = RenderingDevice.DATA_FORMAT_R32_SFLOAT
	form.width = size.x
	form.height = size.y
	form.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	_copy = _device.texture_create(form, RDTextureView.new())
	_size = size
	picture.texture_rd_rid = _copy
