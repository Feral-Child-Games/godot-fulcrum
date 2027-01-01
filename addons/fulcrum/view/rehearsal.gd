class_name FcRehearsal
extends Object
## Compiles all shaders of the view and creates their pipelines before they are needed. Godot does
## this when something with the shader first appears, and the game stands still meanwhile.
## The first [FcWorldView] starts it, on other threads. Once begun, it runs to its end, also if that
## view leaves, and the next views use the result. It has three steps:
## [codeblock lang=text]
## first_things()   Draws a few small pictures with all rendering features that the view uses.
##                  Godot compiles shaders only for features that it has seen in use.
## Shaders          Loaded, and compiled by Godot's own threads. Until are_read, do not draw
##                  materials that use them, or the frame waits for them.
## Pipelines        Creates a mesh with one triangle for each shader and vertex format, because
##                  Godot creates the pipelines on the thread that creates the mesh.
## [/codeblock]
## Godot keeps the results on disk. The first start takes about ten seconds, later ones about one.

## Vertex format of the primitive meshes of Godot.
const PLAIN := Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_TEX_UV \
		| Mesh.ARRAY_FORMAT_INDEX | RenderingServer.ARRAY_FLAG_FORMAT_CURRENT_VERSION
const COLOURED := PLAIN | Mesh.ARRAY_FORMAT_COLOR ## Vertex format of models with vertex colors.
## Vertex format of models with vertex colors and a second set of texture coordinates.
const RICH := COLOURED | Mesh.ARRAY_FORMAT_TEX_UV2
const COMPUTE: Dictionary[String, int] = { ## The compute shaders, and the number of variants of each.
	"res://addons/fulcrum/view/shaders/scene_depth.glsl": 1, "res://addons/fulcrum/view/shaders/pull.glsl": 1, "res://addons/fulcrum/view/shaders/nebula_paint.glsl": 1,
	"res://addons/fulcrum/view/shaders/planet_paint.glsl": 6,
}
const LONGEST := 10000              ## Longest wait for Godot's threads, in milliseconds.
## Features that are drawn together with a sky, each with those before it: none, a reflection probe,
## volumetric fog, and screen-space reflections.
enum Air { SPACE, ROOM, MISTY, GLOSSY }

## Folders with shaders. A game adds its own before it creates its view.
static var folders: Array[String] = ["res://addons/fulcrum/view/shaders/", "res://addons/fulcrum/view/flat/", "res://addons/fulcrum/view/ether/", "res://addons/fulcrum/view/whirl/"]
## Vertex formats of the shaders that do not use [constant PLAIN], by file name without extension.
static var forms: Dictionary[String, int] = {
	"skeleton": RICH, "rock": RICH, "hull_close": RICH, "hull_finish_close": RICH, "part_close": RICH, "part_finish_close": RICH,
	"hull_lights": Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_CUSTOM0 | Mesh.ARRAY_FORMAT_INDEX
			| Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | RenderingServer.ARRAY_FLAG_FORMAT_CURRENT_VERSION,
}
## Sky shaders, which Godot compiles only when it draws them, and the features of their scene.
static var skies: Dictionary[String, FcRehearsal.Air] = {"res://addons/fulcrum/view/shaders/surroundings.gdshader": FcRehearsal.Air.SPACE}
## Canvas shaders of the game's interface, and whether they are drawn in HDR. A game fills this
## list.
static var flat: Dictionary[String, bool] = {}
static var many: Array[String] = [] ## Canvas shaders that a game uses on a [MultiMeshInstance2D].

## If [code]true[/code], all shaders are compiled. Always [code]true[/code] in a headless run.
static var are_read := DisplayServer.get_name() == "headless"
static var is_ready := are_read     ## If [code]true[/code], all pipelines have been created at least once.

static var _is_over := false
static var _shaders: Array[Shader] = [] ## The loaded shaders. They are kept, so that they stay compiled.
## One material for each shader, for the meshes with one triangle.
static var _worn: Dictionary[Shader, ShaderMaterial] = {}
static var _known: Dictionary[Array, bool] = {}
static var _to_do: Array[Callable] = []
static var _at_work := 0
static var _making := 0             ## Number of threads that are creating a pipeline.
static var _is_held := false        ## If [code]true[/code], no thread may start to create one.
static var _lock := Mutex.new()
static var _threads: Array[Thread] = []


## Draws [method first_things] one after the other, then calls [method begin].
static func run(settings: FcViewSettings) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame        # until then, the root can be busy with the first scene
	for thing in first_things(settings):
		tree.root.add_child(thing)
		await tree.process_frame
		thing.queue_free()
	begin()


## Starts the work on other threads. The first time it uses half of the processor cores, later two
## threads. Call it again after a change to the antialiasing in the project settings, because
## pipelines are created only for that number of samples.
static func begin() -> void:
	if DisplayServer.get_name() == "headless" or _at_work and not are_read:
		return
	var many := 2 if is_ready else maxi(OS.get_processor_count() / 2, 2)
	_lock.lock()
	_known.clear()
	_at_work += many
	if are_read:
		_to_do.clear()
		_go_through()
	else:
		_to_do.append(_read)
		_to_do.append_array(_compute())
	_lock.unlock()
	for i in many:
		_threads.append(Thread.new())
		_threads[-1].start(_work)


## Returns [code]true[/code] while threads are working.
static func is_at_work() -> bool:
	return _at_work > 0


## Calls [param change] while no thread creates a pipeline. Use it for settings that make Godot
## discard its shaders, because Godot does not allow both at the same time.
static func while_none_is_made(change: Callable) -> void:
	_lock.lock()
	_is_held = true
	while _making:
		_lock.unlock()
		OS.delay_msec(1)
		_lock.lock()
	change.call()
	_known.clear()
	_is_held = false
	_lock.unlock()


## Stops the work and waits for the threads. [FcWorldView] calls it when the game closes, never when
## only the view leaves.
static func close() -> void:
	_lock.lock()
	_is_over = true
	_to_do.clear()
	_lock.unlock()
	for thread in _threads:
		FcOurThreads.wait_for(thread)
	_threads.clear()
	FcCompute.close()


static func _work() -> void:
	while true:
		_lock.lock()
		var next: Callable = _to_do.pop_front() if _to_do else Callable()
		var is_done := next.is_null() and (are_read or _is_over)
		if is_done:
			_at_work -= 1
			is_ready = is_ready or _at_work == 0
		_lock.unlock()
		if is_done:
			break
		if next.is_null():
			OS.delay_msec(1)        # until there is more
		else:
			next.call()


static func _read() -> void:
	FcViewMaterials.noise()           # textures of the first planet
	FcViewMaterials.solid_noise(false)
	for folder in folders:
		for file in ResourceLoader.list_directory(folder):
			if file.get_extension() == "gdshader":
				_shaders.append(load(folder + file))
	for shader in _shaders:
		shader.get_rid()            # starts to compile it
	_wait_for_the_others()
	for each in _compute():
		each.call()                 # waits for those that other threads have started
	_dress.call_deferred()


## Creates the materials. Runs on the main thread.
static func _dress() -> void:
	_lock.lock()
	for shader in _shaders if not _is_over else [] as Array[Shader]:
		if shader.get_mode() == Shader.MODE_SPATIAL:
			_worn[shader] = FcViewMaterials.make(shader)
			_worn[shader].get_rid()
	_go_through()
	are_read = true
	_lock.unlock()


static func _compute() -> Array[Callable]:
	var all: Array[Callable] = []
	for path in COMPUTE:
		for kind in COMPUTE[path]:
			all.append(FcCompute.know.bind(load(path), kind))
	return all


static func _go_through() -> void:
	for shader in _worn:
		_to_do.append(know.bind(shader, forms.get(shader.resource_path.get_file().get_basename(), PLAIN)))


## Waits until Godot's threads have finished what they were given. Godot has no call for this, so it
## gives each thread a small task and waits until all have run one.
static func _wait_for_the_others() -> void:
	var seen: Dictionary[int, bool] = {}
	var lock := Mutex.new()
	var many := OS.get_processor_count()
	var until := Time.get_ticks_msec() + LONGEST
	while seen.size() < many and Time.get_ticks_msec() < until:
		var asked := WorkerThreadPool.add_group_task(func(_i: int) -> void:
			lock.lock()
			seen[OS.get_thread_caller_id()] = true
			lock.unlock()
			OS.delay_usec(300), many, many, true)
		WorkerThreadPool.wait_for_group_task_completion(asked)


## Returns small viewports. Add each one to the scene for one frame, then free it. They draw what
## Godot compiles only when it is drawn, and the features of [enum Air] one after the other.
static func first_things(settings: FcViewSettings) -> Array[Node]:
	var all: Array[Node] = []
	for path in flat:
		var sheet := ColorRect.new()
		sheet.size = Vector2.ONE * 64.0
		all.append(_flat(sheet, path, flat[path]))
	for path in many:
		var swarm := MultiMeshInstance2D.new()
		swarm.multimesh = MultiMesh.new()
		swarm.multimesh.use_colors = true
		swarm.multimesh.use_custom_data = true
		swarm.multimesh.mesh = QuadMesh.new()
		swarm.multimesh.instance_count = 1
		all.append(_flat(swarm, path))
	for form in _forms():
		var sheet := Control.new()
		sheet.draw.connect(form.bind(sheet))
		all.append(_flat(sheet))
	for path in skies:
		var window := _window()
		window.own_world_3d = true
		window.msaa_3d = settings.msaa
		var eye := Camera3D.new()
		var air := Environment.new()
		air.background_mode = Environment.BG_SKY
		air.sky = Sky.new()
		air.sky.sky_material = ShaderMaterial.new()
		(air.sky.sky_material as ShaderMaterial).shader = load(path)
		air.glow_enabled = true
		air.tonemap_mode = Environment.TONE_MAPPER_AGX
		air.ssao_enabled = settings.hull_occlusion
		air.volumetric_fog_enabled = skies[path] >= Air.MISTY and settings.level != FcViewSettings.Level.LOW
		air.ssr_enabled = skies[path] >= Air.GLOSSY and settings.level == FcViewSettings.Level.HIGH
		eye.environment = air
		window.add_child(eye)
		if skies[path] >= Air.ROOM:
			var mirror := ReflectionProbe.new()
			mirror.size = Vector3.ONE * 20.0
			mirror.cull_mask = 0
			window.add_child(mirror)
		all.append(window)
	return all


static func _flat(sheet: CanvasItem, shader := "", in_deep_colour := false) -> SubViewport:
	var window := _window()
	window.disable_3d = true
	window.use_hdr_2d = in_deep_colour
	if shader:
		sheet.material = ShaderMaterial.new()
		(sheet.material as ShaderMaterial).shader = load(shader)
	window.add_child(sheet)
	return window


## Returns functions that draw lines and shapes in the ways that the interface uses.
static func _forms() -> Array[Callable]:
	var corners := PackedVector2Array([Vector2.ONE, Vector2(30.0, 1.0), Vector2(30.0, 30.0)])
	var plate := StyleBoxFlat.new()
	plate.set_corner_radius_all(4)
	return [
		func(on: Control) -> void: on.draw_line(corners[0], corners[2], Color.WHITE, 2.0, true),
		func(on: Control) -> void: on.draw_polyline(corners, Color.WHITE, 2.0, true),
		func(on: Control) -> void: on.draw_colored_polygon(corners, Color.WHITE),
		func(on: Control) -> void: on.draw_circle(corners[1], 9.0, Color.WHITE, true, -1.0, true),
		func(on: Control) -> void: on.draw_style_box(plate, Rect2(0.0, 0.0, 40.0, 40.0)),
	]


static func _window() -> SubViewport:
	var window := SubViewport.new()
	window.size = Vector2i(64, 64)      # the least that all the effects can work with
	window.render_target_update_mode = SubViewport.UPDATE_ONCE
	return window


## Creates the pipelines for all surfaces of a mesh. Any thread may call it.
static func know_mesh(mesh: ArrayMesh) -> void:
	var worn := FcViewMaterials.beside(mesh)
	for i in worn.size():
		know(worn[i].shader, mesh.surface_get_format(i))


## Creates the pipelines of a shader for a vertex format, unless they exist already. Any thread may
## call it.
static func know(shader: Shader, format: int) -> void:
	_lock.lock()
	while _is_held:
		_lock.unlock()
		OS.delay_msec(1)
		_lock.lock()
	var is_done := _known.has([shader, format]) or not _worn.has(shader)     # nothing is drawn before the materials exist
	_making += 0 if is_done else 1
	_lock.unlock()
	if is_done:
		return
	var triangle := {"primitive": Mesh.PRIMITIVE_TRIANGLES, "format": format, "vertex_count": 3, "aabb": AABB(Vector3.ZERO, Vector3.ONE),
			"material": _worn[shader].get_rid(), "vertex_data": _empty(RenderingServer.mesh_surface_get_format_vertex_stride(format, 3)
			+ RenderingServer.mesh_surface_get_format_normal_tangent_stride(format, 3)),
			"attribute_data": _empty(RenderingServer.mesh_surface_get_format_attribute_stride(format, 3))}
	if format & Mesh.ARRAY_FORMAT_INDEX:
		triangle["index_count"] = 3
		triangle["index_data"] = PackedByteArray([0, 0, 1, 0, 2, 0])
	RenderingServer.free_rid(RenderingServer.mesh_create_from_surfaces([triangle]))
	_lock.lock()
	_known[[shader, format]] = true     # only now, so that another thread that needs it meanwhile waits in the engine
	_making -= 1
	_lock.unlock()


static func _empty(stride: int) -> PackedByteArray:
	var made := PackedByteArray()
	made.resize(stride * 3)
	return made
