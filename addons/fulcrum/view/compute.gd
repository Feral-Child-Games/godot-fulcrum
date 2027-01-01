class_name FcCompute
extends Object
## Keeps the compute shaders and their pipelines. Each is created once, by the first thread that
## asks for it. On the main thread this can stall the game, so [FcRehearsal] creates them on others
## in advance.

## The shader and its pipeline by shader file and kind. Empty while they are being created.
static var _made: Dictionary[Array, Array] = {}
static var _lock := Mutex.new()


## Returns the [RID]s of a shader and its pipeline. Can be called from any thread, and waits while
## another one creates them. [param kind] is the value of the shader's specialization constant.
static func know(shader: RDShaderFile, kind := 0) -> Array:
	var key := [shader, kind]
	_lock.lock()
	var is_new := not _made.has(key)
	if is_new:
		_made[key] = []
	_lock.unlock()
	if is_new:
		var device := RenderingServer.get_rendering_device()
		var made := device.shader_create_from_spirv(shader.get_spirv())
		var fixed := RDPipelineSpecializationConstant.new()
		fixed.value = kind
		var pipeline := device.compute_pipeline_create(made, [fixed])
		_lock.lock()
		_made[key] = [made, pipeline]
		_lock.unlock()
	while true:
		_lock.lock()
		var ready: Array = _made[key]
		_lock.unlock()
		if ready:
			return ready
		OS.delay_msec(1)
	return []


## Frees all shaders. Called when the game ends.
static func close() -> void:
	for made: Array in _made.values():
		RenderingServer.get_rendering_device().free_rid(made[0])    # the pipeline goes with its shader
	_made.clear()
