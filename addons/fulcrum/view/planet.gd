class_name FcPlanet
extends MeshInstance3D
## Draws a planet or moon: a turning sphere with clouds, and rings or a model around it. It lies far
## below the plane, behind its landing place as the default camera sees it, so ships over the
## landing place are in front of its face.

## Distance from the landing place to the center of a planet, along the view direction of the
## default camera, in units. It is the same for all, so that their sizes and distances on the screen
## match the campaign.
const DEEP := 950.0
## Outer edge of the air, as a multiple of the radius. The shader uses the same value.
const AIR := 1.3
const CLOUDS_AHEAD := 1.3           ## Turn rate of the clouds, as a multiple of that of the ground.
const RING_CUTS := 180              ## Number of segments in the disc of the rings.
const RING_TURN := 0.0025           ## Turn rate of the rings, in radians per second.
## Number of frames in which the surface is painted. A rough one is shown until then.
const STRIPS := 48
const ROUGH := 4                    ## How many times smaller the rough surface is, along each side.
## Width of the texture that holds the shadow of the model around it, in pixels.
const SHADE := 1024
## Distances from the camera, in units. Up to the first the rings are single rocks, and past the
## second a flat disc.
const RING_BREAKS := Vector2(120.0, 520.0)

var radius := 400.0                 ## Radius in units.
var reach := 400.0                  ## Radius with its rings and the model around it, in units.
var worn: FcPlanetLook              ## The look that it shows.
var around: FcHullModel             ## The model around it, or [code]null[/code].
## The node of that model, or [code]null[/code]. Its turrets and moving parts are children of this.
var circling: MeshInstance3D
## Casts the shadow of the model on the planet: its least detailed version, slightly lower.
var _dark: MeshInstance3D
## Light that it reflects onto ships by day, as a linear color. It includes the glow of molten
## ground.
var shine := Vector3.ZERO

var _times := 1.0                   ## How many times larger than in flight it is drawn; see [method stand].
var _paint: ShaderMaterial
var _easel: FcEasel
var _rough: FcEasel
var _frame: Basis                   ## Orientation in the scene. Z points to the camera.
## Its own axes, relative to [member _frame]. Z points to the pole that can be seen.
var _own: Basis
## Orientation of its rings and of the model around it. Y points to the north pole.
var _level: Basis
var _tip := Vector3.UP              ## Direction of its north pole, relative to [member _frame].
var _rings: MeshInstance3D
## The rocks of its rings, or [code]null[/code] until the camera is near them.
var _rocks: FcRingRocks
var _ring_look: FcPlanetLook
var _day := 700.0                   ## Seconds for one rotation.
var _turned := 0.0                  ## How far it has turned, in radians.
var _settings: FcViewSettings
var _shop: FcHullShop
## Number of times that it was painted. An older result that arrives late is dropped.
var _painted := 0
var _cube: Cubemap                  ## The painted surface. A worker thread creates it.
var _shrinking := -1                ## Id of that task, or -1.

static var _left: Array[int] = []   ## Such tasks whose planet no longer waits for them.


func _init(look: FcPlanetLook, shop: FcHullShop, settings: FcViewSettings) -> void:
	radius = look.size
	_settings = settings
	_shop = shop
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = radius * 4.0
	_paint = FcViewMaterials.make(preload("shaders/planet.gdshader"))
	_paint.render_priority = -10
	_paint.set_shader_parameter(&"fine", FcViewMaterials.solid_noise(false))
	_paint.set_shader_parameter(&"noise", FcViewMaterials.noise())
	_paint.set_shader_parameter(&"rough", FcViewMaterials.solid_noise(true))
	_paint.set_shader_parameter(&"radius", radius)
	material_override = _paint
	reach = radius
	if look.ring_amount > 0.0:
		reach = radius * maxf(1.0, look.ring[1])
		_put_rings(look)
	_frame = _facing(-FcViewCamera.AWAY)
	show_look(look)
	if look.around:
		_put_around(look, shop)


func _ready() -> void:
	set_process(_rings != null)


static func _facing(way: Vector3) -> Basis:
	var across := Vector3.UP.cross(way).normalized()
	return Basis(across, way.cross(across), way)


## Turns the planet so that the side that is seen in flight faces the direction [param way].
func _face(way: Vector3) -> void:
	_frame = _facing(way)
	var up := (_frame * _tip).normalized()
	_paint.set_shader_parameter(&"pole", up)
	_paint.set_shader_parameter(&"frame", (_frame * _own).transposed())
	var ahead := up.cross(Vector3.RIGHT).normalized()
	_level = Basis(up.cross(ahead), up, ahead)
	_turn_what_circles()
	if _rings:
		_rings.basis = _level.scaled(Vector3.ONE * radius)
		(_rings.material_override as ShaderMaterial).set_shader_parameter(&"pole", up)
	if _rocks:
		_rocks.stand(position, _level)


## Turns the model around the planet with the ground. The shader turns the ground by the same time.
func turn(now: float) -> void:
	_turned = fposmod(now / _day, 1.0) * TAU
	_turn_what_circles()


func _turn_what_circles() -> void:
	if circling:
		circling.basis = (_level * Basis(Vector3.UP, _turned)).scaled(Vector3.ONE * _times)
		_dark.basis = circling.basis
		_dark.position = circling.basis.y * -FcScenery.SUNK * around.size.z
		_paint.set_shader_parameter(&"round_it", (_level * Basis(Vector3.UP, _turned)).transposed())


## Places the planet for another camera, such as in a port. That side of it which is seen in flight
## faces against [param seen_along], the view direction. [method place] puts it back.
##
## [param times] draws it larger and as many times farther from the origin, so that it looks the
## same from there and leaves room in front of it. [param near_by] adds hills, torn clouds and city
## districts, for a camera close to the ground.
func stand(at: Vector3, seen_along: Vector3, times := 1.0, near_by := false) -> void:
	position = at * times
	if times != _times:
		_grow(times / _times)
		_times = times
	_paint.set_shader_parameter(&"near_by", float(near_by))
	_face(-seen_along)
	_throw_shadows(false)


func _grow(by: float) -> void:
	radius *= by
	reach *= by
	extra_cull_margin = radius * 4.0
	_paint.set_shader_parameter(&"radius", radius)
	if _rings:
		(_rings.material_override as ShaderMaterial).set_shader_parameter(&"radius", radius)
	if _rocks:
		_rocks.queue_free()
		_rocks = null               # they are made again to its size
	if around:
		_shade_around()


## Changes the look and paints the surface again. Until the new one is painted, it shows a rough
## version.
func show_look(look: FcPlanetLook) -> void:
	worn = look
	_tip = _pole(look)
	var seen_pole := _tip if _tip.z > 0.0 else -_tip
	var across := Vector3.UP.cross(seen_pole).normalized()
	_own = Basis(across, seen_pole.cross(across), seen_pole)
	_face(_frame.z)
	_leave_shrinking()
	_drop_easels()
	_painted += 1
	_rough = FcEasel.new(preload("shaders/planet_paint.glsl"), Vector2i(3, 2) * (_settings.planet_size / ROUGH), false, 1, look.kind)
	_easel = FcEasel.new(preload("shaders/planet_paint.glsl"), Vector2i(3, 2) * _settings.planet_size, false, STRIPS, look.kind)
	for easel: FcEasel in [_rough, _easel]:
		add_child(easel)
		easel.start([_own, _tip, look.seed % 1000 * 0.173, look.clouds, look.relief])
	var row := PackedVector3Array()
	for i in 5:
		row.append(_bright(Color(look.colours[i]), 1.0))
	_day = look.day
	var pace := TAU / _day * (1.0 if _tip.z > 0.0 else -1.0)
	shine = (row[1] + row[2] + row[3]) / 3.0 * (1.0 - look.clouds * 0.6) + _bright(look.cloud_colour, 0.6) * look.clouds \
			+ _bright(look.air, 0.35) * look.air_amount + _bright(look.glow, 0.5)
	for pair: Array in [[&"painting", _rough.texture], [&"is_whole", false], [&"colours", row],
			[&"cloud_colour", _bright(look.cloud_colour, 1.0)], [&"has_clouds", look.clouds > 0.0 and look.kind != FcPlanetLook.Kind.GAS],
			[&"air", _bright(look.air, 1.0).normalized() * look.air_amount], [&"glow", _bright(look.glow, 5.0)],
			[&"lamps", _bright(look.lamps, 1.6)], [&"sea", look.sea], [&"people", (1.0 if look.sea > 0.0 else 0.35) * smoothstep(120.0, 380.0, radius)],
			[&"relief", look.relief], [&"threads", 1.0 if look.kind == FcPlanetLook.Kind.GAS else 0.0], [&"ring", _ring_facts(look)], [&"turning", Vector2(pace, pace * _day / look.winds if look.winds > 0.0 else pace * CLOUDS_AHEAD)]]:
		_paint.set_shader_parameter(pair[0], pair[1])
	_tell_happenings(look)
	if DisplayServer.get_name() != "headless":   # nothing is painted without a screen
		_easel.finished.connect(_fetch.bind(_painted), CONNECT_ONE_SHOT)


func _drop_easels() -> void:
	for easel: FcEasel in [_rough, _easel]:
		if easel:
			easel.queue_free()
	_rough = null
	_easel = null


## Passes its storms and lightning to the shader. Storms turn the other way in the southern half.
func _tell_happenings(look: FcPlanetLook) -> void:
	var front := (Vector3.BACK - _tip * _tip.z).normalized()
	var east := _tip.cross(front)
	var places := PackedVector4Array()
	var facts := PackedVector4Array()
	var tones := PackedVector3Array()
	for one in look.happenings():
		var lon := deg_to_rad(one.at.x)
		var lat := deg_to_rad(one.at.y)
		var way := ((front * cos(lon) + east * sin(lon)) * cos(lat) + _tip * sin(lat)) * _own
		places.append(Vector4(way.x, way.y, way.z, deg_to_rad(one.size)))
		facts.append(Vector4(one.kind, one.seconds, look.seed % 89 * 0.37 + places.size() * 3.1, 1.0 if one.at.y < 0.0 else -1.0))
		tones.append(_bright(one.colour, 1.0))
	_paint.set_shader_parameter(&"event_count", places.size())
	_paint.set_shader_parameter(&"north_is_z", _tip.z > 0.0)
	for list: Array in [[&"event_at", places], [&"event_facts", facts], [&"event_tones", tones]]:
		list[1].resize(FcPhenomenon.MOST)
		_paint.set_shader_parameter(list[0], list[1])


static func _ring_facts(look: FcPlanetLook) -> Vector4:
	return Vector4(look.ring[0], look.ring[1], look.ring_amount, look.seed % 97 * 0.071)


## Returns the direction of the north pole. It leans to the side, so that seas and cities face the
## camera instead of polar ice. With rings or a model around the planet it also leans toward the
## camera, so that their far side is seen above the planet.
static func _pole(look: FcPlanetLook) -> Vector3:
	var lean := deg_to_rad(look.tilt + look.seed % 17 - 8.0)
	return Vector3(sin(lean), cos(lean), 0.62 if look.ring_amount > 0.0 or look.around else -0.35).normalized()


static func _bright(colour: Color, times: float) -> Vector3:
	var c := FcStage.linear(colour)
	return Vector3(c.r, c.g, c.b) * times


## Reads the painted surface back from the graphics card. The result arrives some frames later.
func _fetch(which: int) -> void:
	var here: WeakRef = weakref(self)       # it may be gone by then
	_easel.fetch(func(data: PackedByteArray) -> void:
		var planet: FcPlanet = here.get_ref()
		if planet and planet._painted == which:
			planet._keep(data))


## Creates a cubemap with mipmaps from the painted surface, on a worker thread.
func _keep(data: PackedByteArray) -> void:
	var side := _settings.planet_size
	var cube := Cubemap.new()
	_cube = cube
	_shrinking = WorkerThreadPool.add_task(func() -> void:
		var painted := Image.create_from_data(side * 3, side * 2, false, Image.FORMAT_RGBA8, data)
		var faces: Array[Image] = []
		for i in 6:
			var face := painted.get_region(Rect2i(Vector2i(i % 3, i / 3) * side, Vector2i.ONE * side))
			face.generate_mipmaps()
			faces.append(face)
		cube.create_from_images(faces))
	set_process(true)


func _process(_delta: float) -> void:
	if _rings:
		_watch_rings()
	if _shrinking >= 0 and WorkerThreadPool.is_task_completed(_shrinking):
		_leave_shrinking()
		_paint.set_shader_parameter(&"surface", _cube)
		_paint.set_shader_parameter(&"is_whole", true)
		_paint.set_shader_parameter(&"painting", null)
		_drop_easels()


## Shows the rocks of the rings while the camera is near them.
func _watch_rings() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var eye := (camera.global_position - position) * _level
	var across := Vector2(eye.x, eye.z).length()
	var off := Vector2(across - clampf(across, _ring_look.ring[0] * radius, _ring_look.ring[1] * radius), eye.y).length()
	var is_near := off < FcRingRocks.TILE * 0.5
	if is_near and not _rocks:
		_rocks = FcRingRocks.new(radius, _ring_facts(_ring_look), _ring_look.ring_colour, RING_TURN, _settings.particle_share, _shop)
		add_child(_rocks)
		_rocks.stand(position, _level)
	if _rocks:
		_rocks.visible = is_near


## Stops waiting for the cubemap. The task still runs; [method finish] releases it later.
func _leave_shrinking() -> void:
	set_process(_rings != null)
	if _shrinking >= 0:
		_left.append(_shrinking)
		_shrinking = -1
	finish(false)


## Releases the worker tasks of all planets that are done. With [param is_over], waits for the
## others too. [FcWorldView] calls it at the end.
static func finish(is_over := true) -> void:
	_left = _left.filter(func(task: int) -> bool:
		if not is_over and not WorkerThreadPool.is_task_completed(task):
			return true
		WorkerThreadPool.wait_for_task_completion(task)
		return false)


func _exit_tree() -> void:
	_leave_shrinking()


## Creates the disc of the rings, for a planet with radius 1. The shader draws the edges, so the
## disc is slightly wider than the rings.
func _put_rings(look: FcPlanetLook) -> void:
	var points := PackedVector3Array()
	var order := PackedInt32Array()
	for i in RING_CUTS:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / RING_CUTS)
		points.append_array([way * look.ring[0] * 0.98, way * look.ring[1] * 1.02])
		var next := (i + 1) % RING_CUTS * 2
		order.append_array([i * 2, i * 2 + 1, next, next, i * 2 + 1, next + 1])
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = points
	parts[Mesh.ARRAY_INDEX] = order
	var disc := ArrayMesh.new()
	disc.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	var paint := FcViewMaterials.make(preload("shaders/planet_rings.gdshader"))
	paint.render_priority = -9              # after the ball, which it knows how to pass behind
	paint.set_shader_parameter(&"noise", FcViewMaterials.noise())
	paint.set_shader_parameter(&"radius", radius)
	paint.set_shader_parameter(&"ring", _ring_facts(look))
	paint.set_shader_parameter(&"ring_colour", _bright(look.ring_colour, 1.0))
	paint.set_shader_parameter(&"turning", RING_TURN)
	paint.set_shader_parameter(&"breaks", RING_BREAKS)
	_ring_look = look
	_rings = MeshInstance3D.new()
	_rings.mesh = disc
	_rings.material_override = paint
	_rings.cast_shadow = SHADOW_CASTING_SETTING_OFF
	add_child(_rings)


## Returns the diameter of the model around a planet, in units.
static func length_around(look: FcPlanetLook) -> float:
	return look.size * look.around_size * 2.0


## Creates the model around the planet, centered on it and level with its equator.
func _put_around(look: FcPlanetLook, shop: FcHullShop) -> void:
	around = shop.model([look.around], length_around(look))
	if not around:
		return
	circling = MeshInstance3D.new()
	circling.mesh = around.mesh
	_dark = MeshInstance3D.new()
	_dark.mesh = around.mesh
	_dark.lod_bias = 0.01 if around.has_simpler else 1.0
	_dark.cast_shadow = SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(_dark)
	add_child(circling)
	circling.cast_shadow = SHADOW_CASTING_SETTING_OFF
	reach = maxf(reach, around.size.z * 0.5)
	_shade_around()
	_draw_shade(look.around_size)
	_face(_frame.z)


## Lets the planet cast its shadow on the model around it.
func _shade_around() -> void:
	for its: Mesh in [around.mesh] + around.parts.values() + around.moving.map(func(part: FcMovingParts.FcPart) -> Mesh: return part.mesh):
		for i in its.get_surface_count():
			(its.surface_get_material(i) as ShaderMaterial).set_shader_parameter(&"shaded_by", radius)


## Lets the model around it cast its shadow on the planet. The shadow is the outline of the model
## from above, drawn once, so a thick model casts slightly less than it should.
func _draw_shade(wide: float) -> void:
	var picture := SubViewport.new()
	picture.size = Vector2i.ONE * SHADE
	picture.own_world_3d = true
	picture.transparent_bg = true
	picture.render_target_update_mode = SubViewport.UPDATE_ONCE
	var outline := MeshInstance3D.new()
	outline.mesh = around.mesh
	outline.material_override = StandardMaterial3D.new()
	(outline.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var eye := Camera3D.new()
	var high := around.size.y + 10.0
	eye.set_orthogonal(length_around(worn) * 1.02, 1.0, high * 2.0)
	eye.transform = Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3.UP * high)
	picture.add_child(outline)
	picture.add_child(eye)
	add_child(picture)
	_paint.set_shader_parameter(&"shade", picture.get_texture())
	_paint.set_shader_parameter(&"shade_wide", wide * 1.02)


## Returns the point on the ground that is seen behind a point on the plane, with the default camera
## above that point.
func ground(at: Vector2) -> Vector3:
	var from := FcStage.at(at)
	var off := from - position
	var along := off.dot(FcViewCamera.AWAY)
	var root := along * along - off.length_squared() + radius * radius
	return from + FcViewCamera.AWAY * (-along - sqrt(maxf(root, 0.0)))


## Returns the direction of its north pole in the scene.
func north() -> Vector3:
	return _level.y


## Places the planet for flight, with its landing place at a point on the plane.
func place(at: Vector2) -> void:
	stand(FcStage.at(at) + FcViewCamera.AWAY * DEEP, FcViewCamera.AWAY)
	_throw_shadows(true)


## Turns the shadow of the model around it on or off. In a port it would darken the whole scene.
func _throw_shadows(is_flight: bool) -> void:
	if circling:
		_dark.visible = is_flight
		for part: MeshInstance3D in circling.find_children("*", "MeshInstance3D", true, false):
			part.cast_shadow = SHADOW_CASTING_SETTING_ON if is_flight else SHADOW_CASTING_SETTING_OFF


## Sets how much air of another planet lies in front of it, from 0 to 1, while it hangs in the sky
## there.
func veil(share: float) -> void:
	_paint.set_shader_parameter(&"veiled", share)


## Returns [code]true[/code] if it was painted for these settings.
func is_for(settings: FcViewSettings) -> bool:
	return _settings == settings
