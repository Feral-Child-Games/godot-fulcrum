class_name FcDeepSpace
extends Node3D
## Draws the background of a system: stars, clouds of gas and haze. It also holds the light of the
## sun and the environment that shiny hulls reflect.

const ACROSS := 3.0                 ## Size of the painted clouds, in heights of the screen.
## Most wormholes that bend the background in one frame. The shader has the same number.
const HOLES := 4
## Column of the first wormhole in the values for the shaders, see [member _facts].
const HOLE_FACTS := 3
const LIGHT_FACTS := 7              ## Column of the first light in the gas.
const TONE_FACTS := LIGHT_FACTS + FcEventLights.IN_GAS ## Column of the first color of those lights.
## Most planets and stations that the [code]murk[/code] of a system hides. The shader has the same
## number.
const BODIES := 16
const SHUTTER := 1.0 / 120.0        ## Seconds of movement over which a star is drawn as a line.
## Movement in one frame, in heights of the screen, above which stars are not drawn as lines,
## because the camera has jumped.
const CUT := 1.0

var sun := DirectionalLight3D.new() ## The light of the sun.
## How far below the ships something that circles a planet can be, in units, so that it still casts
## a shadow. 0 if nothing does.
var deepest := 0.0
var environment := Environment.new() ## The environment of the scene.

var _clouds: FcEasel                ## The clouds, painted once for each system.
## Values that change in every frame, for the shaders of the background.
var _facts := Image.create_empty(TONE_FACTS + FcEventLights.IN_GAS, 1, false, Image.FORMAT_RGBAF)
var _facts_sent := ImageTexture.create_from_image(_facts)
var _seen_from := Vector2.INF       ## Position of the camera in the last frame, or [constant Vector2.INF].
var _was_space := false             ## If [code]true[/code], the camera of the last frame was an [FcSpaceCamera].
var _was_look := Basis.IDENTITY     ## Orientation of that camera.
var _passed := Vector2.ZERO         ## Distance the camera has moved, in heights of the screen at the zoom it had.
var _beyond: MeshInstance3D         ## The background behind a room that has an environment of its own.
var _backdrop: ShaderMaterial       ## The material of [member _beyond].
var _murk: MeshInstance3D           ## The background again, drawn over what the [code]murk[/code] hides.
var _murk_paint: ShaderMaterial
var _veil: MeshInstance3D           ## Thin gas in front of the ships, in systems with thick clouds.
var _veil_paint: ShaderMaterial
var _sky_paint := ShaderMaterial.new()
var _holes := 0                     ## Number of wormholes in this frame.
## Movement of the plane while a star is drawn as a line, in heights of the screen.
var _drawn_out := Vector2.ZERO
var _storm := 0.0                   ## How often there is lightning, from 0 to 1.
var _storm_colour := Color.WHITE
var _next_bolt := 0.0               ## Time of the next lightning.


func _init() -> void:
	_beyond = _whole_screen(preload("shaders/backdrop.gdshader"), -100)
	_beyond.visible = false
	_backdrop = _beyond.material_override
	_sky_paint.shader = preload("shaders/surroundings.gdshader")
	_murk = _whole_screen(preload("shaders/murk.gdshader"), 100)
	_murk.visible = false
	_murk_paint = _murk.material_override
	_paint({&"across": ACROSS, &"noise": FcViewMaterials.noise(), &"facts": _facts_sent})
	_veil = _whole_screen(preload("shaders/veil.gdshader"), 5)
	_veil_paint = _veil.material_override
	_veil_paint.set_shader_parameter(&"noise", FcViewMaterials.noise())
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	# The light has no width (light_angular_distance), because the engine draws the soft shadows for
	# that with so few samples that they look grainy. The plain filter is smooth, but its blur
	# widens this margin: at 0.6, a shadow began far from its object.
	sun.shadow_bias = 0.1
	sun.shadow_normal_bias = 1.0
	sun.light_volumetric_fog_energy = 0.8       # only a hangar has air
	add_child(sun)
	_prepare_environment()


## Adds a layer that covers the whole screen.
func _whole_screen(shader: Shader, order: int) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var sheet := MeshInstance3D.new()
	sheet.mesh = quad
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6)
	var paint := FcViewMaterials.make(shader)
	paint.render_priority = order
	sheet.material_override = paint
	add_child(sheet)
	return sheet


## Sets shader parameters of everything that draws the background. Do not call it in flight, because
## Godot then renders all reflections again. What changes in every frame goes into [member _facts].
func _paint(values: Dictionary) -> void:
	for key: StringName in values:
		_backdrop.set_shader_parameter(key, values[key])
		_murk_paint.set_shader_parameter(key, values[key])
		_sky_paint.set_shader_parameter(key, values[key])


func _prepare_environment() -> void:
	var e := environment
	# Only a sky is always drawn after everything solid and before everything transparent.
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.radiance_size = Sky.RADIANCE_SIZE_256
	e.sky.process_mode = Sky.PROCESS_MODE_QUALITY       # all at once, or the light of the last system stays for five frames
	e.sky.sky_material = _sky_paint
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Exposure never adapts: the world must not dim whenever something explodes.
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.glow_enabled = true
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	e.glow_hdr_threshold = 1.5      # only what is truly hot, so that glows stay tight
	e.ssao_radius = 9.0
	e.ssao_intensity = 2.5
	e.ssao_light_affect = 0.25


## Applies graphics settings.
func apply_settings(chosen: FcViewSettings) -> void:
	environment.ssao_enabled = chosen.hull_occlusion
	if _clouds:
		_clouds.queue_free()
	_clouds = FcEasel.new(preload("shaders/nebula_paint.glsl"), Vector2i.ONE * chosen.sky_size, true)
	add_child(_clouds)
	_paint({&"painted": _clouds.texture})


## Sets the sun, the clouds and the colors of a system.
func use(recipe: FcSystemRecipe) -> void:
	var toward := recipe.toward_sun()
	sun.look_at_from_position(toward, Vector3.ZERO)
	sun.light_color = recipe.sun
	sun.light_energy = recipe.strength
	environment.ambient_light_energy = recipe.fill
	environment.glow_intensity = FcViewLook.light("glow")
	environment.tonemap_exposure = FcViewLook.light("exposure")
	environment.tonemap_agx_white = FcViewLook.light("white")
	environment.tonemap_agx_contrast = FcViewLook.light("contrast")
	var on_screen := recipe.sun_on_screen()
	_clouds.start([recipe.deep, recipe.seed, recipe.cloud, recipe.amount, recipe.other, ACROSS, recipe.bright, 0.0, recipe.ember, 0.0, on_screen])
	var paces: Dictionary = FcViewLook.section("skies")["paces"]
	_paint({&"stars": recipe.stars,
			&"paces": PackedFloat32Array(paces["stars"] + [paces["clouds"]]), &"dust": recipe.dust * FcViewLook.section("skies")["dust"], &"dust_paces": PackedFloat32Array(paces["dust"]),
			&"glare": _strong(recipe.bright.lerp(recipe.sun, 0.35), FcViewLook.light("sunward") * (0.4 + recipe.amount * 1.2) * (1.0 - 0.5 * recipe.veil)),
			&"sun_way": on_screen,
			# In thick clouds, each part is dimmer.
			&"strength": FcViewLook.light("backdrop") * (1.0 - 1.05 * minf(recipe.veil, 0.6)),
			&"depth_of": FcViewLook.light("backdrop_depth"),
			&"colour": _strong(recipe.cloud, FcViewLook.light("haze")), &"lit": _strong(recipe.bright, FcViewLook.light("haze")),
			&"amount": recipe.amount * 0.45, &"near_amount": 1.0 + recipe.veil * 1.6,
			&"toward_sun_flat": Vector2(on_screen.x, on_screen.y),
			&"wisps": recipe.veil, &"wisp_colour": _strong(recipe.cloud, 1.5), &"wisp_lit": _strong(recipe.bright, 0.55)})
	_murk_paint.set_shader_parameter(&"murk", recipe.murk)
	_veil_paint.set_shader_parameter(&"amount", recipe.veil * FcViewLook.section("skies")["over_ships"])
	_veil_paint.set_shader_parameter(&"colour", _strong(recipe.cloud, 1.5))
	_veil_paint.set_shader_parameter(&"lit", _strong(recipe.bright, 0.55))
	_storm = recipe.storm
	_next_bolt = _until_bolt()      # no lightning right on arrival
	_storm_colour = FcStage.linear(recipe.bright.lerp(Color("#B8A8FF"), 0.6))
	RenderingServer.global_shader_parameter_set(&"fc_sky_tone", _strong(recipe.bright, 0.5) + _strong(recipe.cloud, 1.5))
	for pair: Array in [[&"toward_sun", toward], [&"sun", recipe.sun], [&"cloud", recipe.cloud],
			[&"bright", recipe.bright], [&"deep", recipe.deep]]:
		_sky_paint.set_shader_parameter(pair[0], pair[1])


## Lets explosions and lightning light the gas around them. Call it last in each frame, because it
## also sends the values of the frame to the shaders.
func light_gas(lights: FcEventLights) -> void:
	var many := mini(lights.gas_spots.size(), FcEventLights.IN_GAS)
	for i in many:
		_note(LIGHT_FACTS + i, lights.gas_spots[i])
		var tone := lights.gas_colours[i]
		_note(TONE_FACTS + i, Vector4(tone.x, tone.y, tone.z, 0.0))
	_facts.set_pixel(2, 0, Color(_holes, many, _drawn_out.x, _drawn_out.y))
	_facts_sent.update(_facts)
	if _veil.visible:
		_veil_paint.set_shader_parameter(&"light_count", many)
		if many:
			lights.gas_spots.resize(FcEventLights.IN_GAS)
			lights.gas_colours.resize(FcEventLights.IN_GAS)
			_veil_paint.set_shader_parameter(&"light_spots", lights.gas_spots)
			_veil_paint.set_shader_parameter(&"light_colours", lights.gas_colours)


## Stores four values in a column of [member _facts].
func _note(column: int, fact: Vector4) -> void:
	_facts.set_pixel(column, 0, Color(fact.x, fact.y, fact.z, fact.w))


## Bends the background behind wormholes. [param holes] has the form that [method FcPull.hold]
## takes.
func bend_round(holes: PackedFloat32Array) -> void:
	_holes = mini(holes.size() / FcPull.NUMBERS, HOLES)
	for i in _holes:
		var at := i * FcPull.NUMBERS
		_note(HOLE_FACTS + i, Vector4(holes[at], holes[at + 1], holes[at + 2] * holes[at + 4], holes[at + 3]))


## Adds lightning in the gas at random, more often in systems with more static.
func strike(lights: FcEventLights, camera: FcViewCamera, now: float) -> void:
	if _storm <= 0.0 or now < _next_bolt:
		return
	var reach := camera.reach()
	var at := Vector3(camera.centre.x + randf_range(-1.0, 1.0) * reach.x, randf_range(-520.0, -160.0),
			camera.centre.y + randf_range(-1.0, 1.0) * reach.y)
	var wide := randf_range(170.0, 330.0)
	var peak := randf_range(0.16, 0.36) * (0.6 + 0.6 * _storm)
	var born := now + 0.02
	for flicker in randi_range(2, 4):               # each a short while after the last, and weaker
		lights.flash(born, at, Vector3.ZERO, wide, peak, _storm_colour, 0.015, 0.02, 0.05, true)
		born += randf_range(0.05, 0.13)
		peak *= randf_range(0.45, 0.95)
		at += Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3)) * wide
	_next_bolt = now + _until_bolt()


## Returns the seconds until the next lightning.
func _until_bolt() -> float:
	return lerpf(4.5, 0.8, _storm) * randf_range(0.5, 1.6)


## Returns a color in linear space, multiplied by [param times].
static func _strong(colour: Color, times: float) -> Vector3:
	var c := FcStage.linear(colour)
	return Vector3(c.r, c.g, c.b) * times


## Forgets the last orientation of the camera. Call it when an [FcSpaceCamera] is replaced, so that
## the stars do not jump.
func reset_space() -> void:
	_was_space = false


## Moves the background with an [FcSpaceCamera]. The stars move as the camera turns. There is no
## haze and no [code]murk[/code].
func follow_space(camera: FcSpaceCamera, now: float) -> void:
	_veil.visible = false
	_murk.visible = false
	sun.directional_shadow_max_distance = maxf(camera.distance() * 4.0, 900.0)
	if _was_space:
		var turned := _was_look.inverse() * (-camera.basis.z)
		_passed += Vector2(turned.x, -turned.y) / deg_to_rad(maxf(camera.fov, 1.0))
	_was_space = true
	_was_look = camera.basis
	_seen_from = camera.centre
	_drawn_out = Vector2.ZERO
	_note(0, Vector4(camera.position.x, camera.position.y, camera.position.z, now))
	_note(1, Vector4(_passed.x, _passed.y, camera.get_viewport().get_visible_rect().size.aspect(), 0.0))


## Moves the background with a camera that looks down on the plane. [param watched] is the position
## of the followed ship and [param reach] the distance from its middle to its farthest end, in
## units.
func follow(camera: FcViewCamera, watched: Vector2, reach: float, now: float, seconds: float) -> void:
	_murk_paint.set_shader_parameter(&"round_ship", watched)
	_murk_paint.set_shader_parameter(&"ship_reach", reach)
	_veil.visible = _veil_paint.get_shader_parameter(&"amount") > 0.05
	_murk.visible = _murk_paint.get_shader_parameter(&"murk") > 0.0
	sun.directional_shadow_max_distance = maxf(camera.distance() * 1.8, camera.distance() + deepest if deepest > 0.0 else 0.0)
	var way := Vector2.ZERO
	if _seen_from != Vector2.INF:
		way = (camera.centre - _seen_from) * Vector2(1.0, sin(deg_to_rad(FcViewCamera.TILT))) * camera.zoom / FcViewCamera.SCREEN_HEIGHT
	_seen_from = camera.centre
	_passed += way
	_drawn_out = way * SHUTTER / seconds if seconds > 0.0 and way.length() < CUT else Vector2.ZERO
	var eye := camera.position
	_note(0, Vector4(eye.x, eye.y, eye.z, now))
	_note(1, Vector4(_passed.x, _passed.y, camera.get_viewport().get_visible_rect().size.aspect(), 1.0))


## Tells the shaders where planets and stations are, so that [code]murk[/code] hides each as a
## whole. Call it after they have been placed for the frame.
func hide_far(scenery: FcScenery, watched: Vector2) -> void:
	if not _murk.visible:
		return
	var bodies := scenery.bodies(watched)
	_murk_paint.set_shader_parameter(&"body_count", mini(bodies[0].size(), BODIES))
	bodies[0].resize(BODIES)
	bodies[1].resize(BODIES)
	_murk_paint.set_shader_parameter(&"bodies", bodies[0])
	_murk_paint.set_shader_parameter(&"boxes", bodies[1])


## Call it when the camera and everything it shows have been moved by [param by] units, so that the
## stars do not jump.
func carry(by: Vector2) -> void:
	_seen_from += by


## Shows the background for a camera close to one ship, for example in a menu. [param distance] is
## that of the camera in units, and [param turned] how far it has turned, in heights of the screen.
func stand_at(distance: float, turned: Vector2) -> void:
	_veil.visible = false
	_murk.visible = false
	sun.directional_shadow_max_distance = distance * 1.8
	_note(1, Vector4(-turned.x, turned.y, get_viewport().get_visible_rect().size.aspect(), 0.0))
	_facts.set_pixel(2, 0, Color(0.0, 0.0, 0.0, 0.0))
	_facts_sent.update(_facts)


## Pass [code]true[/code] to show the background behind a room that has an environment of its own.
func show_beyond(hall: bool) -> void:
	_beyond.visible = hall
