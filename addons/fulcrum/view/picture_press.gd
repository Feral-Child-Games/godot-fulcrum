class_name FcPicturePress
extends RefCounted
## Compresses textures to a quarter of their size (BPTC) on the graphics card. Godot itself can do
## this only in the editor.
##
## There is one compressor for the whole game. It has its own thread, because a local
## [RenderingDevice] works only on the thread that created it. If the card cannot compress, or a
## test picture does not come back right, textures stay uncompressed.

const SHADER := preload("shaders/picture_press.glsl")
const MOST_OFF := 6                 ## Largest error in any channel of the test picture, out of 255.


## A picture that waits for the compressor. [member image] is replaced by the result.
class FcJob:
	var image: Image
	var is_done := Semaphore.new()


static var _thread: Thread
static var _bell := Semaphore.new()
static var _lock := Mutex.new()
static var _jobs: Array[FcJob] = []

var _device: RenderingDevice
var _shader: RID
var _pipeline: RID


## Starts the thread, if it is not running. [method pack] does this too. The graphics driver draws
## nothing for about a third of a second while the device is created, so call it while the game
## starts.
static func begin() -> void:
	_lock.lock()
	if not _thread and _can_draw():
		_thread = Thread.new()
		_thread.start(_work)
	_lock.unlock()


static func _can_draw() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.has_os_feature("bptc")


## Returns a compressed copy of a picture, with mipmaps. If it cannot be compressed, returns the
## picture as it is, for example because its width or height is not a multiple of 4. Any thread may
## call it. It waits for the result.
static func pack(image: Image) -> Image:
	if not _can_draw():
		return image
	begin()
	var job := FcJob.new()
	job.image = image
	_lock.lock()
	_jobs.append(job)
	_lock.unlock()
	_bell.post()
	job.is_done.wait()
	return job.image


## Ends the thread. Call it when the game closes and no thread waits in [method pack].
static func close() -> void:
	if _thread:
		_bell.post()
		_thread.wait_to_finish()
		_thread = null


static func _work() -> void:
	var press := FcPicturePress.new()
	while true:
		_bell.wait()
		_lock.lock()
		var job: FcJob = null if _jobs.is_empty() else _jobs.pop_front()
		_lock.unlock()
		if not job:
			break
		job.image = press._pack(job.image)
		job.is_done.post()
	press._free()


func _init() -> void:
	_device = RenderingServer.create_local_rendering_device()
	if not _device:
		return
	_shader = _device.shader_create_from_spirv(SHADER.get_spirv())
	if _shader.is_valid():
		_pipeline = _device.compute_pipeline_create(_shader)
	if not _pipeline.is_valid() or not _works():
		push_warning("Pictures of ships cannot be packed on this graphics card and take four times the memory.")
		_free()


## Compresses a small test picture and compares the result with it.
func _works() -> bool:
	var plain := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	for i in 256:
		plain.set_pixel(i % 16, i / 16, Color8(40 + i / 2, 200 - i / 2, 60 + i / 4))
	var back := _pack(plain)
	if not back.is_compressed() or back.decompress() != OK:
		return false
	back.convert(Image.FORMAT_RGBA8)
	for i in 256:
		var a := plain.get_pixel(i % 16, i / 16)
		var b := back.get_pixel(i % 16, i / 16)
		if maxi(maxi(absi(a.r8 - b.r8), absi(a.g8 - b.g8)), maxi(absi(a.b8 - b.b8), absi(a.a8 - b.a8))) > MOST_OFF:
			return false
	return true


func _free() -> void:
	if _device:
		for made: RID in [_pipeline, _shader]:
			if made.is_valid():
				_device.free_rid(made)
		_device.free()
		_device = null


func _pack(image: Image, again := true) -> Image:
	if not _device or image.is_compressed() or image.get_width() % 4 or image.get_height() % 4:
		return image
	if image.get_format() != Image.FORMAT_RGBA8:
		image = image.duplicate()
		image.convert(Image.FORMAT_RGBA8)
	if not image.has_mipmaps():
		image.generate_mipmaps()
	var copies := PackedInt32Array()        # of each mipmap: width, height, first pixel, first word
	var pixels := 0
	var words := 0
	for i in image.get_mipmap_count() + 1:
		var wide := maxi(image.get_width() >> i, 1)
		var high := maxi(image.get_height() >> i, 1)
		copies.append_array([wide, high, pixels, words])
		pixels += wide * high
		words += ceili(wide / 4.0) * ceili(high / 4.0) * 4
	var from := _device.storage_buffer_create(pixels * 4, image.get_data())
	var into := _device.storage_buffer_create(words * 4)
	var ends: Array[RDUniform] = []
	for i in 2:
		var end := RDUniform.new()
		end.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		end.binding = i
		end.add_id([from, into][i])
		ends.append(end)
	var ports := _device.uniform_set_create(ends, _shader, 0)
	var list := _device.compute_list_begin()
	_device.compute_list_bind_compute_pipeline(list, _pipeline)
	_device.compute_list_bind_uniform_set(list, ports, 0)
	for i in range(0, copies.size(), 4):
		_device.compute_list_set_push_constant(list, copies.slice(i, i + 4).to_byte_array(), 16)
		_device.compute_list_dispatch(list, ceili(copies[i] / 32.0), ceili(copies[i + 1] / 32.0), 1)
	_device.compute_list_end()
	_device.submit()
	_device.sync()
	var packed := _device.buffer_get_data(into)
	for made: RID in [ports, from, into]:
		_device.free_rid(made)
	if packed.size() != words * 4 or not packed.decode_u32(0) or not packed.decode_u32(packed.size() - 16):      # a block is never all 0: the card has skipped it, which happens to one picture in some hundreds
		return _pack(image, false) if again else image
	return Image.create_from_data(image.get_width(), image.get_height(), true, Image.FORMAT_BPTC_RGBA, packed)
