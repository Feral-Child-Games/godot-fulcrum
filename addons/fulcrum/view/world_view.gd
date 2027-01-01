class_name FcWorldView
extends Node
## Draws the world of an [FcSimulation] in 3D: ships, shots, planets, the sky and all effects. It
## reads the world and its events and never changes them.
##
## A game adds an [FcPlayerView], which is this view with the player's graphics settings:
## [codeblock]
## var view := FcPlayerView.new()
##
##
## func _ready() -> void:
## 	add_child(view)
## 	sim.enter_system(&"arena")
## 	view.show(sim.world)            # once for each visit to a system
##
##
## func _physics_process(_delta: float) -> void:
## 	if not view.is_reading():       # false once the models are loaded
## 		sim.step()
## 		view.take_events()          # after every step
##
##
## func _process(_delta: float) -> void:
## 	view.draw(Engine.get_physics_interpolation_fraction())
## [/codeblock]
## In an [FcGameMode], pass [method FcMain.blend] to [method draw] instead.
##
## Models are loaded in the background. A ship far from the player appears as soon as its model is
## there. The scene stands still while the simulation does, except after a visit has ended; see
## [method is_settling].

## Emitted when [method zoom_by] or [method zoom_to] has changed the zoom. [FcPlayerView] then saves
## [member zooms].
signal zoom_changed(zoom: float)

## Value of [member follow] for the actor that the player controls.
const NOBODY := -1
## Distance along each axis from the followed actor, in units, within which the models of ships and
## actors must be loaded before [method is_reading] returns [code]false[/code].
const SEEN_AT_ONCE := Vector2(700.0, 500.0)
## Seconds for which [method is_settling] returns [code]true[/code], by the event that ended the
## visit. 0 for events that are not listed.
const SETTLE := {FcSimEvent.Kind.JUMPED: 0.2, FcSimEvent.Kind.SHIP_DESTROYED: 3.0, FcSimEvent.Kind.ACTOR_DESTROYED: 3.0}

## The graphics settings. Change them with [method apply_settings].
var settings := FcViewSettings.new()
## Id of the actor that the camera follows, or [constant NOBODY] for the one that the player
## controls. If the actor is gone, the camera stays where it was.
var follow := NOBODY
var shop := FcHullShop.new()        ## Loads the models and pictures of the campaign and keeps them.
## Ids of the stellars that are destroyed already when a visit begins. Set it before [method show].
var ruined: Array[StringName] = []
## Id of the planet the player wants to land on, or empty. Lights mark its landing places.
var bound_for: StringName:
	set(value):
		bound_for = value
		_stage.bound_for = value
## The camera. Use [method FcViewCamera.to_screen] and [method FcViewCamera.to_world] to convert
## positions, and [method use_camera] to replace it.
var camera := FcViewCamera.new()
## How close the camera is. At 1, a unit is one pixel on a screen that is 1080 pixels high, and at 2
## it is twice as close. The camera moves there smoothly and stays within [method zoom_span]. An
## [FcSpaceCamera] does not use it.
var zoom: float:
	get: return camera.wanted_zoom
	set(value):
		camera.wanted_zoom = clampf(value, zoom_span().x, zoom_span().z)
		camera.pace = FcViewCamera.AT_ONCE
## The zooms the player has chosen, by the id of the class or ship that sets the zoom range. Ships
## without a range of their own share the empty id.
var zooms: Dictionary[StringName, float] = {}
## Multiplies the default zoom of every ship. Call [method take_zoom] after a change.
var usual_zoom := 1.0
## If [code]true[/code], the viewport draws nothing in 3D. Set it while a title or menu covers the
## scene.
var is_hidden := false:
	set(to):
		is_hidden = to
		_rests = false
		_cover()                    # at once, or the first frame without the menu would be black
## How far the camera has moved closer while your game fades the picture out or in, from 0 to 1. At
## 1 it is 5 percent closer. Stays 0 if [member FcViewSettings.shake] is 0, and an [FcSpaceCamera]
## does not use it.
var leaning := 0.0:
	set(to):
		leaning = to if settings.shake > 0.0 else 0.0

var _world: FcWorldState
var _seen_from: FcActorRecord       ## The record of the followed ship.
## The id under which the zoom of the followed ship is kept in [member zooms].
var _zooms_as: StringName
var _class_zoom: Array[float] = []  ## Closest, usual and farthest zoom of the followed ship.
var _stage := FcStage.new()
var _views: Dictionary[int, FcActorView] = {} ## The views of all ships and actors, by id.
var _leaving: Array[FcActorView] = []
var _gone: Dictionary[int, bool] = {} ## Ids of those whose view is gone already.
var _layers: Array[FcGuestLayer] = [] ## The layers added with [method add_guest].
## Ships that arrived while their model was loading, and whether they came by a jump.
var _to_arrive: Dictionary[int, bool] = {}
var _space := FcDeepSpace.new()
var _surroundings := WorldEnvironment.new()
var _scenery := FcScenery.new()
var _shots := FcShotLayer.new()
var _effects := FcEffects.new()
var _spare := FcSpareDetail.new()
var _lanes := FcLanes.new()
var _depth := FcSceneDepth.new()
var _wall_marks := FcWallMarks.new()
var _custom_camera := false
var _is_first := true               ## If [code]true[/code], no frame of this visit has been drawn.
var _taken_step := -1
var _drawn_to := 0.0                ## The step that was drawn last, with its fraction.
var _visit_over := false
## If [code]true[/code], the view is hidden and has nothing to do until the next step.
var _rests := false
var _settle := 0.0
## The point that the camera looks at. It stays there when the ship is gone.
var _rested := Vector2.ZERO
var _rocks_to_come: Array[Array] = [] ## Asteroid models to load for the next system.
var _samples := Viewport.MSAA_4X    ## Antialiasing to use as soon as the shaders for it are ready.


func _init() -> void:
	_stage.shop = shop
	_stage.camera = camera
	_stage.strokes = FcStrokes.new()
	_stage.views = _views
	_stage.lights = FcEventLights.new()
	_stage.effects = _effects
	_stage.places = _scenery
	_effects.lights = _stage.lights
	_effects.blows = _stage.blows
	_effects.wrecks = FcWrecks.new()
	_surroundings.environment = _space.environment
	_scenery.planet_came.connect(_share_planets)
	camera.compositor = Compositor.new()
	camera.compositor.compositor_effects = [_depth, _effects.pull]
	for part: Node in [_surroundings, _space, _scenery, camera, _effects, _effects.wrecks, _shots,
			_stage.strokes, _stage.lights, _spare, _wall_marks]:
		add_child(part)


func _ready() -> void:
	var root := get_tree().root
	if not root.tree_exiting.is_connected(_end):
		root.tree_exiting.connect(_end)
	camera.make_current()
	get_window().size_changed.connect(_start_resolution)
	_spare.changed.connect(_fit_resolution)
	apply_settings(settings)


func _cover() -> void:
	get_viewport().disable_3d = is_hidden or not FcRehearsal.is_ready


## Hides the 3D view until its shaders are ready.
func _process(_delta: float) -> void:
	_cover()
	if _samples != get_viewport().msaa_3d and not FcRehearsal.is_at_work():
		get_viewport().msaa_3d = _samples


func _exit_tree() -> void:
	FcPlanet.finish()
	shop.close()


## Ends what all views share. The root leaves the tree only when the game closes.
static func _end() -> void:
	FcRehearsal.close()
	FcPicturePress.close()


## Replaces the camera, for example by an [FcChaseCamera], and frees the old one. With
## [code]null[/code], the default camera returns, which looks down on the plane.
func use_camera(own: FcViewCamera = null) -> void:
	var next := own if own else FcViewCamera.new()
	next.compositor = camera.compositor
	next.shake_scale = camera.shake_scale
	next.zoom = camera.zoom
	next.wanted_zoom = camera.wanted_zoom
	camera.queue_free()
	camera = next
	_stage.camera = next
	_custom_camera = next is FcSpaceCamera
	_space.reset_space()
	add_child(next)
	next.make_current()


## Adds a layer of your own to the scene. Add it before [method show], which calls
## [method FcGuestLayer.on_show].
func add_guest(layer: FcGuestLayer) -> void:
	if layer not in _layers:
		_layers.append(layer)
		add_child(layer)


## Takes a layer out of the scene. It is not freed.
func remove_guest(layer: FcGuestLayer) -> void:
	if layer in _layers:
		_layers.erase(layer)
		remove_child(layer)


## Applies graphics settings. Call it again after you change one of them.
func apply_settings(chosen: FcViewSettings) -> void:
	settings = chosen
	_stage.settings = chosen
	shop.is_small = chosen.level == FcViewSettings.Level.LOW
	camera.shake_scale = chosen.shake
	_tell_engine()
	_start_resolution()
	_space.apply_settings(chosen)
	_stage.lights.strength = chosen.flash * FcViewLook.light("events")
	_stage.lights.set_budget(chosen.event_lights)
	_effects.set_budget(chosen)
	_effects.wrecks.most = chosen.pieces
	_effects.wrecks.shadows = chosen.level == FcViewSettings.Level.HIGH
	RenderingServer.global_shader_parameter_set(&"fc_simple", chosen.level == FcViewSettings.Level.LOW)
	if _world:
		_light_system(_recipe())


## Applies settings for which Godot compiles all shaders again. It waits until none is being
## compiled.
func _tell_engine() -> void:
	var tree := Engine.get_main_loop() as SceneTree    # the view may leave the tree while it waits
	while FcRehearsal.is_at_work():
		await tree.process_frame
	if settings.tell_engine():      # true if the settings for shadows have changed
		FcRehearsal.run(settings)


## Chooses the resolution of the 3D picture. It starts low and rises while there is time to spare.
## Text and interface always have the full resolution.
func _start_resolution() -> void:
	_spare.start(settings.level != FcViewSettings.Level.LOW, minf(float(settings.lines) / maxf(get_window().size.y, 1.0), 1.0))
	_fit_resolution()


func _fit_resolution() -> void:
	# More samples if the resolution stays at that of the window or below. Small hulls gain the most.
	_samples = Viewport.MSAA_8X if settings.level == FcViewSettings.Level.HIGH and _spare.is_settled and _spare.scale <= 1.0 else settings.msaa
	# The shaders are compiled for one number of samples. With another one, the game would stop briefly
	# whenever something is drawn for the first time.
	if ProjectSettings.get_setting(FcViewSettings.SAMPLES) != _samples:
		ProjectSettings.set_setting(FcViewSettings.SAMPLES, _samples)
		FcRehearsal.begin()
	var screen := get_viewport()
	if _samples < screen.msaa_3d or not FcRehearsal.is_ready:
		screen.msaa_3d = _samples       # before the scale changes, to avoid a large picture with many samples in between
	screen.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if _spare.scale >= 1.0 \
			else Viewport.SCALING_3D_MODE_METALFX_SPATIAL if OS.get_name() == "macOS" else Viewport.SCALING_3D_MODE_FSR
	screen.scaling_3d_scale = _spare.scale
	screen.mesh_lod_threshold = FcStage.DOT
	# Multisampling does not smooth edges within the shading of a surface. This does.
	screen.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA


## Shows a visit to a system and clears the last one. Call it once after
## [method FcSimulation.enter_system], and after [method FcSimulation.enter_level] if there is a
## level. The view must be in the scene tree.
func show(world: FcWorldState) -> void:
	_show(world)
	camera.make_current()
	if world.system:
		shop.prepare(world.system, world.ships.values())
	var me := world.player_actor()
	_follow_class(_watched())
	_let_go()
	if me:
		_rested = me.position
		camera.look_at_point(_rested, 0.0)      # to_world() can be called before the first frame is drawn
		if me.velocity.length() > me.top_speed * 0.6:
			_to_arrive[me.id] = true
	take_events()                   # what happened on arrival, such as a launch


## Shows a visit. With [param stands_still], some details are only prepared when they are needed.
func _show(world: FcWorldState, stands_still := false) -> void:
	FcUpkeep.visit += 1
	_world = world
	_stage.world = world
	_stage.now = 0.0
	_drawn_to = world.step
	_taken_step = -1
	_visit_over = false
	_is_first = true
	FcStage.grain = FcStage.METRES if world.level else 1.0
	_effects.wrecks.falls = world.level != null
	var has_own_sky := world.level != null and not world.level.find_children("*", "WorldEnvironment", true, false).is_empty()
	_space.visible = not has_own_sky
	_scenery.visible = not has_own_sky
	_surroundings.environment = null if has_own_sky else _space.environment
	shop.use(world.campaign)
	_clear_flight()
	if world.has_space != _shots is FcSpaceShotLayer:
		_shots.queue_free()
		_shots = FcSpaceShotLayer.new() if world.has_space else FcShotLayer.new()
		add_child(_shots)
	_scenery.show_system(world, shop, ruined, settings, stands_still)
	_light_system(_recipe())
	for layer in _layers:
		layer.on_show(world)


## Frees models that neither this visit nor the last ones needed.
func _let_go() -> void:
	shop.let_go()


## Starts to load the models of another system and of the ships that can appear there. Call it while
## the player is on the way there, so that the next visit starts without a wait. Needs an earlier
## call of [method show].
func prepare_all(system: StringName) -> void:
	var next := _world.campaign.find(FcRecord.SYSTEM, system) as FcSystemRecord
	if next:
		FcScenery.prepare(next, _world.campaign, shop)
		shop.prepare_ahead(next)
		_rocks_to_come = [[FcRockBodies.files_of(&"dust", shop), &"dust"]]
		for id in next.asteroid_types if next.asteroid_count else [] as Array[StringName]:
			var rock := _world.campaign.find(FcRecord.ASTEROID, id) as FcWorldRecords.FcAsteroid
			if rock:
				_rocks_to_come.append([FcRockBodies.files(rock, shop), rock.made_of])


## Returns [code]true[/code] while shaders, the planets and stations of the system, or the models of
## ships near the followed actor are still loading. Do not step the simulation until it returns
## [code]false[/code]. In a headless run it always does.
func is_reading() -> bool:
	if DisplayServer.get_name() == "headless" or not _world:
		return false
	if not FcRehearsal.is_ready or _world.system and not FcScenery.prepare(_world.system, _world.campaign, shop):
		return true
	var middle := _middle()
	var is_awaited := func(ship: FcActor) -> bool:
		var off := (ship.position - middle).abs()
		return off.x < SEEN_AT_ONCE.x and off.y < SEEN_AT_ONCE.y and not shop.is_ready(ship.record, ship.mounts) \
				and not _is_drawn_by_guest(ship)
	return _world.ships.values().any(is_awaited) or _world.actors.any(is_awaited)


func _clear_flight() -> void:
	_rests = false
	for view: FcActorView in _views.values() + _leaving:
		view.queue_free()
	_views.clear()
	_leaving.clear()
	_gone.clear()
	_to_arrive.clear()
	_shots.clear()
	_effects.clear()
	_effects.wrecks.clear()
	_stage.lights.clear()
	_stage.blows.clear()
	_lanes.clear()
	for layer in _layers:
		layer.on_clear()
	_wall_marks.clear()


func _recipe() -> FcSystemRecipe:
	return FcSystemRecipe.of_system(_world.system if _world.system else FcSystemRecord.new(FcRecord.SYSTEM, &""), _world.campaign, _world.murk_change)


func _light_system(recipe: FcSystemRecipe) -> void:
	_space.use(recipe)
	var toward := recipe.toward_sun()
	_share_colour(&"fc_bounce", FcStage.linear(recipe.cloud))
	_share_colour(&"fc_haze", FcStage.linear(recipe.cloud))
	var sky := FcStage.linear(recipe.cloud.lerp(recipe.bright, 0.35))
	sky = sky.lerp(Color.WHITE * sky.get_luminance(), 0.68) * (FcViewLook.light("night") * (1.0 + recipe.veil) / 0.12)
	_share_colour(&"fc_night_sky", sky)
	_share_planets()
	RenderingServer.global_shader_parameter_set(&"fc_sun_strength", recipe.on_hulls)
	RenderingServer.global_shader_parameter_set(&"fc_world_light", recipe.on_planets)
	RenderingServer.global_shader_parameter_set(&"fc_toward_sun", toward)
	_share_colour(&"fc_sun", FcStage.linear(recipe.sun))
	RenderingServer.global_shader_parameter_set(&"fc_sun_way", Vector2(toward.x, toward.z).normalized())


## Tells the shaders where the planets are and what light they reflect.
func _share_planets() -> void:
	var planets := _scenery.planets()
	var worlds := Projection()
	var tones := Projection()
	_space.deepest = 0.0
	for i in planets.size():
		if planets[i].circling:
			_space.deepest = maxf(_space.deepest, FcPlanet.DEEP + planets[i].reach)
		if i < 4:
			var at := planets[i].position
			var tone := planets[i].shine * FcViewLook.light("planet_shine")
			worlds[i] = Vector4(at.x, at.y, at.z, planets[i].radius)
			tones[i] = Vector4(tone.x, tone.y, tone.z, 0.0)
	RenderingServer.global_shader_parameter_set(&"fc_world_count", mini(planets.size(), 4))
	RenderingServer.global_shader_parameter_set(&"fc_worlds", worlds)
	RenderingServer.global_shader_parameter_set(&"fc_world_tones", tones)


static func _share_colour(key: StringName, linear: Color) -> void:
	RenderingServer.global_shader_parameter_set(key, Vector3(linear.r, linear.g, linear.b))


## Returns [code]true[/code] for a moment after the player's ship has jumped or was destroyed, so
## that its departure or explosion can be seen. Keep calling [method draw], and cover the scene with
## another screen when it returns [code]false[/code].
func is_settling() -> bool:
	return _visit_over and _settle > 0.0


# --- One drawn frame ----------------------------------------------------------

## Draws the world. Call it every frame. [param blend], from 0 to 1, is how far the frame lies
## between the last two steps; see [method FcMain.blend].
func draw(blend: float) -> void:
	shop.go_on()
	if _rocks_to_come and FcRockBodies.prepare(_rocks_to_come[0][0], _rocks_to_come[0][1], shop):
		_rocks_to_come.pop_front()
	if not _world:
		return
	take_events()
	var drawn := _world.step + blend
	if _rests and drawn == _drawn_to and not _visit_over:
		return
	_rests = is_hidden and not is_reading()     # after this frame, which draws everything that has just been loaded
	_stage.blend = blend
	_stage.seconds = maxf(drawn - _drawn_to, 0.0) / FcCampaignRules.STEPS_PER_SECOND
	_drawn_to = drawn
	if _visit_over:
		_stage.seconds = get_process_delta_time()
		_settle -= _stage.seconds
	_stage.now += _stage.seconds
	RenderingServer.global_shader_parameter_set(&"fc_now", _stage.now)
	var me := _watched()
	if me:
		_rested = me.drawn_position(blend)
		if _world.in_space:
			_rested += camera.beneath(followed(Transform3D.IDENTITY).origin.y)
	_follow_class(me)
	camera.lean = leaning * float(FcViewLook.section("dip")["closer"]) if leaning > 0.0 else 0.0
	camera.look_at_point(_rested, get_process_delta_time())
	FcStage.eye = camera.eye() if _custom_camera else camera.position
	_stage.pixel = camera.pixel()
	FcHullLights.look_at_scale(_stage.pixel)
	if _custom_camera:
		_space.follow_space(camera as FcSpaceCamera, _stage.now)
	else:
		var watched: FcActorView = _views.get(me.id) if me else null
		_space.follow(camera, _rested, Vector2(watched.model.size.x, watched.model.size.z).length() * 0.5 if watched else 0.0, _stage.now, _stage.seconds)
	var seen := camera.reach() * 2.0
	_stage.lights.screen_area = seen.x * seen.y
	_stage.strokes.begin()
	_draw_ships()
	_scenery.draw(_stage)
	_space.hide_far(_scenery, _rested)
	for layer in _layers:
		layer.sync(_world, blend)
		layer.sync_stage(_stage)
	_space.bend_round(_effects.wormholes)
	_shots.draw(_stage)
	_effects.draw(_stage.now, _stage.seconds)
	_effects.wrecks.draw(_stage)
	_space.strike(_stage.lights, camera, _stage.now)
	_stage.lights.draw(_stage.now)
	_space.light_gas(_stage.lights)
	_stage.strokes.finish()
	_stage.blows.send()


func _watched() -> FcActor:
	return _world.actor(follow) if follow != NOBODY else _world.player_actor()


## Returns the position and orientation of the followed actor as drawn in this frame, with its nose
## along -Z. Returns [param last] if the actor is gone.
func followed(last: Transform3D) -> Transform3D:
	return FcInSpace.drawn(_watched(), _stage.blend) if _watched() else last


## Returns the length of the followed actor in units, or [param last] if it is gone.
func followed_length(last: float) -> float:
	var ship := _watched()
	if not ship:
		return last
	var view: FcActorView = _views.get(ship.id)
	return view.length if view else _world.campaign.length_of(ship.record)


func _middle() -> Vector2:
	return _watched().position if _watched() else _rested


func _draw_ships() -> void:
	var drawn: Array[FcActorView] = []
	var whom: Array[FcActor] = []
	var solid: Array[FcActorView] = []
	var seen := _world.ships.duplicate()
	for pod in _world.pods:
		seen[pod.id] = pod
	for id: int in seen:
		if _gone.has(id):
			continue
		var ship: FcShipState = seen[id]
		var view := _view_of(ship)
		if view:
			drawn.append(view)
			whom.append(ship)
			if ship.cloak < 1.0:
				solid.append(view)
	for one in _world.actors:
		var view := _view_of_actor(one) if not _gone.has(one.id) else null
		if view:
			drawn.append(view)
			whom.append(one)
			solid.append(view)
	if _is_first:
		_is_first = false
		_lanes.settle(solid, _world.in_space)
	_lanes.draw(solid, _stage.now, _stage.seconds, _world.in_space)
	for i in drawn.size():
		drawn[i].draw(whom[i], _stage)
	for id: int in _views.keys():
		if not seen.has(id) and not _world.actor(id):
			_send_off(id, FcActorView.Exit.GONE)
	for i in range(_leaving.size() - 1, -1, -1):
		if _leaving[i].draw_exit(_stage):
			_leaving[i].queue_free()
			_leaving.remove_at(i)


## Returns the view of a ship, or [code]null[/code] while its model is loading.
func _view_of(ship: FcShipState) -> FcShipView:
	var view: FcShipView = _views.get(ship.id)
	if view and (view.record != ship.record or view.painted != ship.paint):     # the player changed hull, or had it painted
		view.queue_free()
		_views.erase(ship.id)
		view = null
	if not view and shop.is_ready(ship.record, ship.mounts) and not _is_drawn_by_guest(ship):
		var way := FcShipClasses.rules_of(_world.campaign, ship.record).movement
		if FcTumblingView.tumbles(way):
			view = FcTumblingView.new(ship, _world.campaign, shop)
		else:
			view = FcSpaceShipView.new(ship, _world.campaign, shop) if _world.has_space else FcShipView.new(ship, _world.campaign, shop)
		_views[ship.id] = view
		add_child(view)
		view.place(ship, _stage.blend)
		if _to_arrive.has(ship.id):
			view.arrive(_to_arrive[ship.id], _stage)
			_to_arrive.erase(ship.id)
	return view


func _view_of_actor(one: FcActor) -> FcActorView:
	var view: FcActorView = _views.get(one.id)
	if not view and shop.is_ready(one.record, one.mounts) and not _is_drawn_by_guest(one):
		view = FcBodyView.new(one, _world.campaign, shop) if one.space else FcActorView.new(one, _world.campaign, shop)
		_views[one.id] = view
		add_child(view)
		view.place(one, _stage.blend)
	return view


func _is_drawn_by_guest(one: FcActor) -> bool:
	return _layers.any(func(layer: FcGuestLayer) -> bool: return layer.draws_actor(one))


func _send_off(id: int, how: FcActorView.Exit) -> void:
	var view: FcActorView = _views.get(id)
	if view:
		_views.erase(id)
		_gone[id] = true
		view.leave(how, _stage)
		_leaving.append(view)


# --- What the simulation reported ----------------------------------------------

## Shows what happened in the last step, such as hits and explosions. Call it after every
## [method FcSimulation.step], because the next step clears the events.
func take_events() -> void:
	if not _world or _world.step == _taken_step:
		return
	_taken_step = _world.step
	var blasts: Array[Vector2] = []
	if _world.in_space:
		for event in _world.events:
			var subject := _known(event.subject)
			_show_event(event, subject, FcSpaceShotLayer.place_of(event, subject), blasts)
		return
	for event in _world.events:
		var subject := _known(event.subject)
		_show_event(event, subject, FcStage.raised(event.position, subject.lift if subject else _shots.lift_near(event.position)), blasts)


func _show_event(event: FcSimEvent, subject: FcActorView, at: Vector3, blasts: Array[Vector2]) -> void:
	var whom := event.subject
	var weapon := _world.campaign.find(FcRecord.WEAPON, event.record) as FcWeaponRecord
	var look := _shots.look_of(weapon, shop) if weapon else null
	match event.kind:
		FcSimEvent.Kind.SHIELD_HIT:
			_blast(event, at, blasts)
			if subject:
				var ship := _world.actor(whom)
				subject.shield_struck(event, at, event.amount / maxf(ship.max_shield, 1.0) if ship else 0.0, weapon, look, _stage)
				_shake(whom, 0.25)
		FcSimEvent.Kind.ARMOR_HIT:
			_blast(event, at, blasts)
			if subject:
				var ship := _world.actor(whom)
				subject.armor_struck(event, at, event.amount / maxf(ship.max_shield, 1.0) if ship else 0.0, _shield_just_lost(whom), weapon, look, _stage)
				_shake(whom, 0.5)
		FcSimEvent.Kind.SHOT_BURST:
			_blast(event, at, blasts)
		FcSimEvent.Kind.WALL_HIT:
			_mark_wall(event, at, weapon, look)
		FcSimEvent.Kind.SHOT_FIRED, FcSimEvent.Kind.BEAM_FIRED:
			pass                    # very frequent, and the shots and beams are drawn anyway
		FcSimEvent.Kind.SHIP_DISABLED:
			if subject:
				_effects.play(&"disabled", subject.scene_at(subject.position, subject.length))
		FcSimEvent.Kind.SHIP_REPAIRED:
			if subject:
				_effects.play(&"repaired", subject.scene_at(subject.position, subject.length))
		FcSimEvent.Kind.SHIP_BREAKING_UP:
			if subject:
				subject.body.model.is_lost = true
		FcSimEvent.Kind.SHIP_DESTROYED:
			_destroyed(event, at, subject)
		FcSimEvent.Kind.SHIP_ARRIVED, FcSimEvent.Kind.LAUNCHED:
			var ship := _world.ship(event.subject if event.subject >= 0 else event.actor)
			var view := _view_of(ship) if ship else null
			var carrier := _known(event.actor) if event.subject >= 0 and event.actor != event.subject else null
			if view and carrier and event.kind == FcSimEvent.Kind.LAUNCHED:
				view.launch(carrier, event.mount, _stage)
			elif view:
				# A ship that jumped in is moving fast; one that took off is not.
				view.arrive(event.kind == FcSimEvent.Kind.SHIP_ARRIVED and ship.velocity.length() > 2.0, _stage)
			elif ship and not _is_drawn_by_guest(ship):
				_to_arrive[ship.id] = event.kind == FcSimEvent.Kind.SHIP_ARRIVED and ship.velocity.length() > 2.0
		FcSimEvent.Kind.SHIP_LEFT, FcSimEvent.Kind.JUMPED:
			_left(event)
		FcSimEvent.Kind.LANDED:
			var place: FcStellarRecord = _world.campaign.find(FcRecord.STELLAR, event.record)
			if not place or place.gate == FcStellarRecord.Gate.NONE:
				_end_visit(event.kind)      # the ship stays in sight until another scene takes over
		FcSimEvent.Kind.SHIP_BOARDED:
			if subject:
				_effects.play(&"boarded", subject.scene_at(at, subject.length))
		FcSimEvent.Kind.ROCK_HIT, FcSimEvent.Kind.ROCK_BROKEN:
			_scenery.strike_rock(event, _stage)
		FcSimEvent.Kind.CROSSED_OVER:
			_space.carry(event.way)
		FcSimEvent.Kind.CARGO_COLLECTED:
			_effects.play(&"collected", _loose(at, 20.0))
		FcSimEvent.Kind.STELLAR_DESTROYED:
			var place: FcStellarRecord = _world.campaign.find(FcRecord.STELLAR, event.record)
			FcEnding.new(_world.campaign.find(FcRecord.EXPLOSION, place.explosion) if place else null).blow(_effects, _loose(at, _scenery.reach_of(event.record)))
			_scenery.ruin(event.record, shop, settings)
		FcSimEvent.Kind.ACTOR_BREAKING_UP:
			if subject:
				subject.body.model.is_lost = true
		FcSimEvent.Kind.ACTOR_DESTROYED:
			_destroyed(event, at, subject)


func _known(id: int) -> FcActorView:
	var ship := _world.ship(id)
	return _view_of(ship) if ship and not _gone.has(id) else _views.get(id)


static func _loose(at: Vector3, length: float) -> FcEffects.FcScene:
	var scene := FcEffects.FcScene.new()
	scene.at = at
	scene.length = length
	return scene


## Shows the blast of a shot once, however many ships it hit.
func _blast(event: FcSimEvent, at: Vector3, blasts: Array[Vector2]) -> void:
	var weapon := _world.campaign.find(FcRecord.WEAPON, event.record) as FcWeaponRecord
	if not weapon or event.position in blasts:
		return
	var look := _shots.look_of(weapon, shop)
	var how: FcWorldRecords.FcExplosion = _world.campaign.find(FcRecord.EXPLOSION, weapon.explosion)
	var is_fire := not how or how.nature <= FcWorldRecords.FcExplosion.Nature.FIRE
	if is_fire and not look.is_solid() and weapon.blast_radius < FcShotLook.WIDE_BLAST * FcStage.grain:       # the mark on the ship is enough
		return
	if (is_fire or weapon.blast_radius <= 0.0) and _is_stopped(event):
		return
	blasts.append(event.position)
	var struck := _known(event.subject) if event.subject >= 0 else null
	var grown := FcShotLook.grown_by(_world.actor(event.actor), weapon.shown_size())
	var size := clampf(maxf(weapon.blast_radius * 0.8, (8.0 + sqrt(look.damage) * 1.3) * grown), 10.0 * FcStage.grain, 120.0 * grown)
	var scene := _loose(at, size)
	if struck:
		at = struck.edge_at(event, at)
		scene.at = at
		# Outside the hull and no larger than half of it, so that the ship is always seen.
		var out := (at - struck.position) * Vector3(1.0, 0.0, 1.0)
		scene.length = minf(size, maxf(struck.length * 0.5, 10.0 * FcStage.grain))
		scene.at += out.normalized() * scene.length * 0.25
		scene.velocity = struck.velocity * 0.7
	if not is_fire:         # shown at its true size, because it is only light and hides no ship
		scene.length = maxf(weapon.blast_radius, scene.length)
		var ending := FcEnding.new(how)
		ending.burst(_effects, scene)
		for ship: FcActorView in _views.values():
			ship.go_dark(_stage.now + Vector2(ship.position.x - at.x, ship.position.z - at.z).length() / scene.length * 0.25, ending.darkens_for(ship.position, scene))
		return
	scene.colour = look.colour
	_effects.play(&"flak" if look.kind == FcShotLook.Kind.CANISTER else &"blast", scene)


## Shows the mark that a shot leaves on a wall.
func _mark_wall(event: FcSimEvent, at: Vector3, weapon: FcWeaponRecord, look: FcShotLook) -> void:
	var entry := FcBlowLook.entry(FcBlowLook.kind_of(weapon, look))
	_wall_marks.add(at, event.normal, sqrt(look.damage) * entry.wide * 3.0 * FcShotLook.grown_by(_world.actor(event.actor), weapon.shown_size()))
	if entry.tears:
		var scene := _loose(at, 40.0 * FcStage.grain)
		scene.along = event.normal
		scene.strength = clampf(sqrt(look.damage / 12.0), 0.4, 2.2)
		scene.colour = look.colour
		_effects.play(entry.tears, scene)


## Returns [code]true[/code] if a shot hit the shield of one ship and nothing else in this step.
func _is_stopped(event: FcSimEvent) -> bool:
	var struck := -1
	for other in _world.events:
		if other.kind not in [FcSimEvent.Kind.SHIELD_HIT, FcSimEvent.Kind.ARMOR_HIT] or other.actor != event.actor or other.record != event.record:
			continue
		var subject := _known(other.subject)
		if not subject or event.position.distance_to(Vector2(subject.ground.x, subject.ground.z)) > 250.0 + subject.length:
			continue
		if other.kind == FcSimEvent.Kind.ARMOR_HIT or not subject.had_shield or struck >= 0 and struck != other.subject:
			return false
		struck = other.subject
	return struck >= 0


func _destroyed(event: FcSimEvent, at: Vector3, view: FcActorView) -> void:
	if not view and _layers.any(func(layer: FcGuestLayer) -> bool: return layer.ends_actor(event.subject)):
		return
	if view:
		var scene := view.scene_at(view.position, view.length)
		_send_off(event.subject, FcActorView.Exit.GONE)
		var is_inside := event.subject == _world.player and camera.global_position.distance_to(view.position) < view.length * 0.5
		if not is_inside:           # in first person, one's own explosion would fill the whole screen
			view.ending.blow(_effects, scene)
	else:
		_effects.play(&"small_death", _loose(at, 40.0 * FcStage.grain))
	if event.subject == _world.player:
		_end_visit(event.kind)
	var away := event.position.distance_to(camera.centre) / 500.0
	camera.kick(0.75 * clampf(1.0 - away, 0.0, 1.0) * (0.6 if not view or view.length < 55.0 else 1.0))


func _left(event: FcSimEvent) -> void:
	var id := event.actor if event.actor >= 0 else event.subject
	if event.kind != FcSimEvent.Kind.SHIP_LEFT:
		id = _world.player if _views.has(_world.player) else id
		_end_visit(event.kind)
	var view: FcShipView = _views.get(id)
	var is_aboard := event.kind == FcSimEvent.Kind.SHIP_LEFT and event.actor >= 0 and event.subject >= 0
	if view and not is_aboard and (event.kind == FcSimEvent.Kind.JUMPED or view.is_jumping):
		_send_off(id, FcActorView.Exit.JUMP)
	elif view:                      # it is in its carrier, and disappears at once
		_views.erase(id)
		_gone[id] = true
		view.queue_free()


func _end_visit(kind: FcSimEvent.Kind) -> void:
	_visit_over = true
	_settle = SETTLE.get(kind, 0.0)


func _shield_just_lost(id: int) -> bool:
	var ship := _world.actor(id)
	return ship != null and ship.max_shield > 0.0 and ship.shield <= 0.0 and _views.has(id) and _views[id].had_shield


func _shake(id: int, strength: float) -> void:
	if id == _world.player:
		camera.kick(strength)


# --- For the app and screens ---------------------------------------------------

## Multiplies the zoom by [param factor], for example for the mouse wheel. Above 1 the camera moves
## closer. The new zoom is kept as in [method zoom_to].
func zoom_by(factor: float) -> void:
	zoom_to(zoom * factor)


## Sets the zoom and stores it in [member zooms] as the player's choice for ships of this class.
func zoom_to(to: float) -> void:
	zoom = to
	zooms[_zooms_as] = zoom
	zoom_changed.emit(zoom)


## Returns the farthest (x), default (y) and closest zoom (z) for the followed actor. They come from
## the [code]zoom[/code] of its entry or class. The default is multiplied by [member usual_zoom].
func zoom_span() -> Vector3:
	var span := Vector3(FcViewCamera.ZOOM_MIN, FcViewCamera.DEFAULT_ZOOM, FcViewCamera.ZOOM_MAX) if _class_zoom.is_empty() \
			else Vector3(_class_zoom[2], _class_zoom[1], _class_zoom[0])
	span.y = clampf(span.y * usual_zoom, span.x, span.z)
	return span


## Returns to the zoom that the player has chosen for ships of this class, or to the default if
## there is none.
func take_zoom() -> void:
	zoom = zooms.get(_zooms_as, zoom_span().y)


## Changes the zoom when the followed ship has another class.
func _follow_class(ship: FcActor) -> void:
	if not ship or ship.record == _seen_from:
		return
	var is_first := _seen_from == null
	_seen_from = ship.record
	_class_zoom.assign(ship.record.zoom)
	_zooms_as = ship.record.zoom_of
	take_zoom()
	if is_first:
		camera.zoom = zoom
	else:
		camera.pace = FcViewCamera.UNHURRIED


## Returns the screen position of a point on the plane.
func to_screen(place: Vector2) -> Vector2:
	return camera.to_screen(place)


## Returns the point on the plane under a screen position.
func to_world(screen: Vector2) -> Vector2:
	return camera.to_world(screen)


## Returns the middle (x, y) and the radius (z) of a stellar as drawn, on the screen. A planet lies
## far below its landing places and is much larger than they are.
func place_on_screen(place: FcStellarRecord) -> Vector3:
	var drawn := _scenery.sphere_of(place.id)
	var at := camera.unproject_position(Vector3(drawn.x, drawn.y, drawn.z))
	var edge := camera.unproject_position(Vector3(drawn.x + drawn.w, drawn.y, drawn.z))
	return Vector3(at.x, at.y, at.distance_to(edge))


## Returns the screen position of the ground of a planet below the point [param at] on the plane.
## For other stellars, returns that of the point itself.
func ground_on_screen(place: FcStellarRecord, at: Vector2) -> Vector2:
	return camera.unproject_position(_scenery.ground_under(place.id, at))


## Returns the size of the area that the camera shows, in units. Assign it to
## [member FcSimulation.view_size].
func world_size() -> Vector2:
	return camera.reach() * 2.0 / FcViewCamera.SPARE


## Returns the width, height and length of a ship as they look on the plane, in units, to place
## marks around it. A ship drawn above another looks larger. Returns [constant Vector3.ZERO] while
## its model is loading.
func drawn_hull(ship: FcActor) -> Vector3:
	var view: FcActorView = _views.get(ship.id)
	if not view:
		return Vector3.ZERO
	var eye := camera.position
	return view.model.size * eye.distance_to(view.ground) / maxf(eye.distance_to(view.position), 1.0)


## Returns the height of the lowest point of a ship as drawn, in units above the plane, or 0 while
## its model is loading.
func drawn_floor(ship: FcActor) -> float:
	var view: FcActorView = _views.get(ship.id)
	return view.position.y - view.model.size.y * 0.5 if view else 0.0


## Returns what a shader of the interface needs to be hidden behind objects in the scene, or an
## empty dictionary if it is not available. Pass [code]false[/code] if you no longer need it, so
## that it is not updated.
## [codeblock lang=text]
## depth    Texture with the depth of every pixel, from 0 (far) to 1 (near).
## clip     Near and far distance of the camera.
## eye      Height of the camera, vertical part of its view direction and of its up direction,
##          and tangent of half its field of view.
## [/codeblock]
func scene_depth(is_needed: bool) -> Dictionary:
	_depth.is_wanted = is_needed
	if not _depth.picture.texture_rd_rid.is_valid():
		return {}
	var looks := camera.basis
	return {&"depth": _depth.picture, &"clip": Vector2(camera.near, camera.far),
			&"eye": Vector4(camera.position.y, -looks.z.y, looks.y.y, tan(deg_to_rad(camera.fov * 0.5)))}
