class_name FcScenery
extends Node3D
## Draws the planets, stations, gates, asteroids and loose cargo of a system.

## Emitted when a planet has been added. That can be some time after [method show_system], if its
## files are still loading.
signal planet_came

## Distance from the plane down to the top of a station, in units. Ships fly over it.
const STATION_BELOW := 46.0
## Smallest and largest distance from the plane down to the top of an asteroid, in units.
const ROCKS_BELOW := Vector2(10.0, 90.0)
const LUMP := 8.0                   ## Width of a piece of cargo, in units.
const LUMP_LIFT := -8.0             ## Height of loose cargo above the plane, in units.
## Distance from the edge of a gate, in units, at which it opens for a ship that lands on it, or for
## the player's ship if that has nearly stopped.
const GATE_OPENS := 150.0
## Speed below which the player's ship has nearly stopped, in units per tick.
const NEARLY_STOPPED := 2.5
## Ticks ahead for which the course of the player's ship is checked. A gate on it opens.
const SEES_AHEAD := 75.0
const STAYS_OPEN := 2.0             ## Seconds that a gate stays open after the last ship.
## Seconds in which a model changes between its detailed and its simple version.
const FADE_TAKES := 0.35
## How far the mesh that casts a shadow hangs below the visible one, as a share of the width.
const SUNK := 0.004
## Radius of a gate's opening, as a share of its width, if its model does not mark one.
const RING := 0.36
## Width of a stellar without a picture or [code]play_size[/code], in units. The simulation uses the
## same.
const DEFAULT_WIDTH := 128.0
const OPENS := FcMovingParts.DOING[&"open"]
const LAMPS_TAKE := 0.35            ## Seconds in which the lamps of a port turn on or off.


## A stellar as drawn.
class FcPlace:
	var record: FcStellarRecord
	## The station or gate: a model, an [FcFlatPlace] or an [FcBlackHole]. For a planet, the model
	## around it.
	var node: MeshInstance3D
	var planet: FcPlanet            ## The planet, or [code]null[/code].
	var seen: FcPlanetPicture       ## What its sprite shows, or [code]null[/code].
	var ruined := false
	var wide := DEFAULT_WIDTH       ## Width in units.
	var long := DEFAULT_WIDTH       ## Length of its model, in units.
	var lift := -STATION_BELOW      ## Height for [method FcStage.raised], in units.
	var box := AABB()               ## Bounds of its model and moving parts. Empty for a sprite or wormhole.
	var moving: FcMovingParts       ## Its moving parts, or [code]null[/code].
	var guns: FcPlaceGuns           ## Its turrets, or [code]null[/code].
	var mouth: FcGateMouth          ## The opening of a gate or wormhole, or [code]null[/code].
	var mouth_at := Vector3.ZERO    ## Position of the opening on [member node].
	var open_until := -1.0          ## Time until which the gate stays open.
	var gives_way := 0.0            ## See [member FcHullModel.gives_way].
	## Version of the model that is shown: 0 for the detailed one, 1 for the simple one, -1 before
	## the first frame.
	var far := -1.0
	## If [code]true[/code], it uses shaders that can leave out pixels. See
	## [method FcHullShop.thin].
	var is_thin := false
	var is_dressed := false         ## If [code]false[/code], its files are still loading.

	## Returns its position in the scene.
	func at() -> Vector3:
		return FcStage.raised(record.position, lift)


var _places: Array[FcPlace] = []
var _rocks: Dictionary[int, MeshInstance3D] = {}
## If [code]true[/code], Godot's physics turns at least one asteroid around all axes.
var _any_tumble := false
var _boxes: Dictionary[int, MeshInstance3D] = {}
var _field := FcStones.new()
var _lamps := FcPortLamps.new()
var _lamps_of: StringName           ## Id of the planet whose port has the lamps.
var _burning := 0.0                 ## Brightness of the lamps, 0 to 1.


func _init() -> void:
	add_child(_field)
	add_child(_lamps)


## Removes everything, except the nodes in [param kept].
func clear(kept: Array[Node3D] = []) -> void:
	for child: Node3D in get_children():
		if child == _field or child == _lamps or child in kept:
			child.visible = true        # a port hides everything but its planet, and the first two are kept in every system
		else:
			child.queue_free()
	_places.clear()
	_rocks.clear()
	_any_tumble = false
	_boxes.clear()
	_lamps.clear()
	_lamps_of = &""
	_burning = 0.0


## Starts to load what [method show_system] needs, or with [param is_port] only what
## [method keep_planet_of] needs. Returns [code]true[/code] once it is loaded.
static func prepare(system: FcSystemRecord, campaign: FcCampaignDb, shop: FcHullShop, is_port := false) -> bool:
	var has_all := true
	for id in system.stellars:
		var record := campaign.find(FcRecord.STELLAR, id) as FcStellarRecord
		if not record or is_port and shop.has_model(_models(record)):
			continue
		has_all = _is_read(record, false, shop) and has_all
	if is_port:
		return has_all
	for id in system.asteroid_types if system.asteroid_count else [] as Array[StringName]:
		var rock := campaign.find(FcRecord.ASTEROID, id) as FcWorldRecords.FcAsteroid
		if rock:
			has_all = shop.are_there(FcRockBodies.files(rock, shop), 0.0) and has_all
	return shop.are_there(FcRockBodies.files_of(&"dust", shop), 0.0) and has_all


static func _is_read(record: FcStellarRecord, is_ruined: bool, shop: FcHullShop) -> bool:
	var has_all := true
	for order in orders(record, shop):
		has_all = shop.is_there(order) and has_all
	if shop.has_model(_models(record)):
		return has_all
	return shop.has_look(record.look, true) and (not is_ruined or shop.has_look(record.destroyed_look, true)) and has_all


## Returns the orders for the models of a stellar, see [FcHullShop].
static func orders(record: FcStellarRecord, shop: FcHullShop) -> Array[FcModelOrder]:
	if shop.has_model(_models(record)):
		return [shop.order(_models(record), _wide(record, shop))]
	if not record.planet.has("around"):
		return []
	var look := FcPlanetLook.of_stellar(record, null, false)
	return [shop.order([look.around], FcPlanet.length_around(look))]


## Shows the stellars and asteroids of a system and clears the last one. A planet that is in both is
## not painted again.
##
## [param ruined] lists the stellars that are already destroyed. With [param is_port], nothing is
## added; call [method keep_planet_of] for the planet.
func show_system(world: FcWorldState, shop: FcHullShop, ruined: Array[StringName], settings: FcViewSettings, is_port := false) -> void:
	if not world.system:
		clear()
		return
	var hung: Dictionary[FcStellarRecord, FcPlanet] = {}    # already painted, for example when the player takes off again
	var seen: Dictionary[FcStellarRecord, FcPlanetPicture] = {}
	for place in _places:
		var id := place.record.id
		if place.planet and place.planet.is_for(settings) and place.ruined == (id in ruined) \
				and id in world.system.stellars and world.campaign.find(FcRecord.STELLAR, id) == place.record:
			hung[place.record] = place.planet
			seen[place.record] = place.seen
	var kept: Array[Node3D] = []
	kept.assign(hung.values())
	clear(kept)
	var kinds: Array[FcRockBodies] = []
	for id in world.system.asteroid_types if world.system.asteroid_count and not is_port else [] as Array[StringName]:
		var rock := world.campaign.find(FcRecord.ASTEROID, id) as FcWorldRecords.FcAsteroid
		var kind := FcRockBodies.of(rock, shop) if rock else null
		if kind and kind not in kinds:
			kinds.append(kind)
	if not is_port:
		if kinds.is_empty() and FcRockBodies.usual(&"dust", shop):
			kinds.append(FcRockBodies.usual(&"dust", shop))        # pebbles drift in every system
		_field.fill(world.system.asteroid_count, kinds, hash(world.system.id), settings.particle_share)
	for id in world.system.stellars:
		var record := world.campaign.find(FcRecord.STELLAR, id) as FcStellarRecord
		if record:
			var place := FcPlace.new()
			place.record = record
			place.wide = _wide(record, shop)
			place.ruined = id in ruined
			_places.append(place)
			if hung.has(record):
				place.seen = seen[record]
				place.planet = hung[record]
				place.planet.place(record.position)
				_furnish(place, place.planet.around)
			elif not is_port:
				_dress(place, shop, settings)
	if is_port:
		return
	var built := PackedVector4Array()
	for place in _places:
		if not place.planet:
			var at := place.at()
			built.append(Vector4(at.x, at.y, at.z, place.wide * 0.6))
	_field.keep_out_of(built)


## Returns the look of a planet that is not shown, or [code]null[/code] if the stellar is not a
## planet. [method prepare] must have loaded its sprite.
static func look_ahead(record: FcStellarRecord, shop: FcHullShop) -> FcPlanetLook:
	var place := FcPlace.new()
	place.record = record
	return FcPlanetLook.of_stellar(record, place.seen, false) if _is_planet(place, shop) else null


## Returns [code]true[/code] if a stellar is drawn as a planet: it is no gate or station, and has no
## model of its own.
static func _is_planet(place: FcPlace, shop: FcHullShop) -> bool:
	var record := place.record
	if not may_be_planet(record) or shop.has_model(_models(record)):
		return false
	var pictures := shop.sprites(record.look)
	place.seen = pictures.world() if pictures else null
	return not place.seen or place.seen.is_ball or not record.planet.is_empty()


## Returns [code]true[/code] if a stellar is drawn as a planet unless it has a model: it is no gate
## and no station.
static func may_be_planet(record: FcStellarRecord) -> bool:
	return record.gate == FcStellarRecord.Gate.NONE and not record.has(&"station") and "station" not in record.type_name.to_lower()


static func _models(record: FcStellarRecord) -> Array[String]:
	return [record.model, "models/stellars/%s.glb" % record.id]


static func _wide(record: FcStellarRecord, shop: FcHullShop) -> float:
	if record.play_size > 0:
		return record.play_size
	var wide := shop.frame_size(record.look).x
	return wide if wide > 0.0 else DEFAULT_WIDTH


## Returns the planets that are shown.
func planets() -> Array[FcPlanet]:
	var found: Array[FcPlanet] = []
	for place in _places:
		if place.planet:
			found.append(place.planet)
	return found


## Returns the center (x, y, z) and the radius (w) of a stellar as drawn, or [constant Vector4.ZERO]
## if it is not shown.
func sphere_of(id: StringName) -> Vector4:
	for place in _places:
		if place.record.id == id:
			var ball := place.planet
			var at := ball.position if ball else place.at()
			return Vector4(at.x, at.y, at.z, ball.radius if ball else place.wide * 0.5)
	return Vector4.ZERO


## Returns what [code]murk.gdshader[/code] needs to know about the planets and stations, starting
## with the one nearest to [param near]. The first array holds the center and radius of each, the
## second half the size of its bounds and the radius of its air.
func bodies(near: Vector2) -> Array[PackedVector4Array]:
	var middles := PackedVector4Array()
	var boxes := PackedVector4Array()
	var there := _places.filter(func(place: FcPlace) -> bool: return place.planet or place.node)
	there.sort_custom(func(a: FcPlace, b: FcPlace) -> bool:
		return a.record.position.distance_squared_to(near) < b.record.position.distance_squared_to(near))
	for place: FcPlace in there:
		var at := place.planet.position if place.planet else place.at() + place.box.get_center()
		var air := place.planet.radius * FcPlanet.AIR if place.planet else 0.0
		var half := place.box.size * 0.5 if not place.planet else Vector3.ZERO
		middles.append(Vector4(at.x, at.y, at.z, maxf(place.planet.reach, air) if place.planet else maxf(place.wide * 0.5, maxf(half.x, half.z))))
		boxes.append(Vector4(half.x, half.y, half.z, air))
	return [middles, boxes]


## Returns the point on the ground of a planet that is seen behind a point on the plane, with the
## default camera above that point. For other stellars, returns the point on the plane.
func ground_under(id: StringName, at: Vector2) -> Vector3:
	for place in _places:
		if place.record.id == id and place.planet:
			for spot in place.record.landing_places:
				if spot.deep > 0.0 and at.is_equal_approx(place.record.position + spot.position):
					return FcStage.at(at) + FcViewCamera.AWAY * spot.deep
			return place.planet.ground(at)
	return FcStage.at(at)


## Turns on lamps at the landing places of the planet that the player wants to land on. Elsewhere
## they stay off.
func _light_port(chosen: StringName, seconds: float) -> void:
	var step := seconds / LAMPS_TAKE
	_burning = clampf(_burning + (step if chosen and chosen == _lamps_of else -step), 0.0, 1.0)
	_lamps.burn(_burning)
	if chosen == _lamps_of or _burning > 0.0:
		return
	_lamps_of = chosen
	_lamps.clear()
	for place in _places:
		if place.record.id == chosen and place.planet and place.record.has(&"landable") and not place.ruined:
			for spot in place.record.places_to_land(place.wide):
				var ground := ground_under(chosen, place.record.position + spot.position)
				var up := place.planet.north() if spot.deep > 0.0 else (ground - place.planet.position).normalized()
				_lamps.add(ground, up, place.record.has(&"uninhabited"))


## Fires a turret of the stellar at [param at] toward the point [param to], and returns the position
## of its muzzle in the scene. Returns [constant Vector3.INF] if it has no turrets.
func mouth_of(at: Vector2, to: Vector2, now: float) -> Vector3:
	for place in _places:
		if place.guns and place.record.position.distance_squared_to(at) < 4.0:
			return place.guns.fire(to, now)
	return Vector3.INF


## Returns the look of a planet that is shown, or [code]null[/code] for other stellars.
func look_of(id: StringName) -> FcPlanetLook:
	for place in _places:
		if place.record.id == id and place.planet:
			return place.planet.worn
	return null


## Returns the opening of a gate, moved to where it is in this frame, or [code]null[/code].
func gate_mouth(id: StringName) -> FcGateMouth:
	for place in _places:
		if place.mouth and place.record.id == id:
			place.mouth.position = place.at() + place.mouth_at
			return place.mouth
	return null


## Hides everything except the planet that a port is on. For a station, keeps the nearest planet.
## Returns it, or [code]null[/code] if there is none.
func keep_planet_of(id: StringName, shop: FcHullShop, settings: FcViewSettings) -> FcPlanet:
	var here: Vector2
	for place in _places:
		if place.record.id == id:
			here = place.record.position
	var best: FcPlace
	var nearest := INF
	for place in _places:
		var away := place.record.position.distance_to(here)
		if away < nearest and (place.planet or not place.node and _is_planet(place, shop)):
			best = place
			nearest = away
	if best and not best.planet:
		_paint(best, shop, settings)
	for child: Node3D in get_children():
		child.visible = best and child == best.planet
	return best.planet if best else null


## Returns another planet of the system, hidden, for example to show it in the sky over a port.
## Returns [code]null[/code] if there is no such planet.
func planet_of(id: StringName, shop: FcHullShop, settings: FcViewSettings) -> FcPlanet:
	for place in _places:
		if place.record.id == id and not place.node and _is_planet(place, shop):
			if not place.planet:
				_paint(place, shop, settings)
			place.planet.visible = false
			return place.planet
	return null


func _paint(place: FcPlace, shop: FcHullShop, settings: FcViewSettings) -> void:
	place.planet = FcPlanet.new(FcPlanetLook.of_stellar(place.record, place.seen, place.ruined), shop, settings)
	place.planet.place(place.record.position)
	add_child(place.planet)
	_furnish(place, place.planet.around)
	planet_came.emit()


## Returns a planet to its place and size in flight.
func hang(planet: FcPlanet) -> void:
	for place in _places:
		if place.planet and place.planet == planet:
			planet.place(place.record.position)


## Returns the size of the explosion that destroys a stellar, in units: the width of a station, or a
## fixed size on a planet.
func reach_of(id: StringName) -> float:
	for place in _places:
		if place.record.id == id and place.node:
			return place.long if place.planet else place.wide
	return 160.0


## Shows a stellar as destroyed.
func ruin(id: StringName, shop: FcHullShop, settings: FcViewSettings) -> void:
	for place in _places:
		if place.record.id == id:
			place.ruined = true
			if place.planet:
				place.planet.show_look(FcPlanetLook.of_stellar(place.record, place.seen, true))
				_furnish(place, place.planet.around)
			else:
				_dress(place, shop, settings)


## Adds the planet or model of a stellar. While its files are loading it does nothing; [method draw]
## calls it again.
func _dress(place: FcPlace, shop: FcHullShop, settings: FcViewSettings) -> void:
	place.is_dressed = _is_read(place.record, place.ruined, shop)
	if not place.is_dressed:
		return
	if not place.node and _is_planet(place, shop):
		_paint(place, shop, settings)
		return
	if place.node:
		place.node.queue_free()
		place.node = null
		place.moving = null
		place.guns = null
	if place.mouth:
		place.mouth.queue_free()
		place.mouth = null
	var record := place.record
	var shape := absi(hash(record.face()))
	var wide := place.wide
	var solid := shop.model(_models(record), wide)
	var pictures := shop.sprites(record.destroyed_look if place.ruined and record.destroyed_look else record.look) if not solid else null
	if solid:
		_stand(place, solid.mesh, null)
		if solid.has_simpler:
			_shade(place.node, wide * SUNK)
		place.lift = -STATION_BELOW - maxf(solid.mesh.get_aabb().end.y, FcMovingParts.top_of(solid.moving))
		for part in solid.moving:
			place.box = place.box.merge(part.place * part.mesh.get_aabb())
		_furnish(place, solid)
	elif record.gate == FcStellarRecord.Gate.WORMHOLE:
		place.node = FcBlackHole.new(wide, settings.level)
		add_child(place.node)
	elif pictures:
		place.node = FcFlatPlace.new(pictures, wide)
		add_child(place.node)
	elif record.gate != FcStellarRecord.Gate.NONE:
		_stand(place, FcHullBuilder.station(shape, wide, true), FcHullShop.plain_material())
	else:
		_stand(place, FcHullBuilder.station(shape, wide, false), FcHullShop.plain_material())
	if record.gate != FcStellarRecord.Gate.NONE:
		_give_mouth(place, solid)


## Adds the moving parts and turrets of a model, or the damage of a destroyed one. The model is a
## station, or stands around a planet. [param solid] is [code]null[/code] for a planet without one.
static func _furnish(place: FcPlace, solid: FcHullModel) -> void:
	if not solid:
		return
	if place.planet:
		place.node = place.planet.circling
		for child in place.node.get_children():     # from the last visit, or from before it was destroyed
			child.free()
	place.gives_way = solid.gives_way
	place.far = -1.0
	place.is_thin = false
	place.long = solid.size.z
	place.moving = FcMovingParts.of(solid.moving, place.record.moves, solid.size.length(), place.node)
	place.guns = null if place.ruined else FcPlaceGuns.on(place.node, solid)
	if place.ruined:
		_burn_out(place)


## Darkens a destroyed model and adds burnt holes.
static func _burn_out(place: FcPlace) -> void:
	for body: MeshInstance3D in [place.node] + place.node.find_children("*", "MeshInstance3D", true, false):
		FcHullShop.thin(body, true)
		body.set_instance_shader_parameter(&"power", Vector4(0.0, 0.0, 0.0, -1.0))
		body.set_instance_shader_parameter(&"heat", Vector4(0.0, 2.5 + place.long * 0.055, 0.0, 0.0))
	place.is_thin = true


## Adds the opening of a gate where its model marks it. Without a mark, it lies flat on a generated
## gate and faces the camera on a sprite or wormhole.
func _give_mouth(place: FcPlace, solid: FcHullModel) -> void:
	var is_marked := solid and solid.mouth_radius > 0.0
	place.mouth = FcGateMouth.new(solid.mouth_radius if is_marked else place.wide * RING)
	place.mouth_at = solid.mouth.origin if is_marked else Vector3.ZERO
	place.mouth.way = solid.mouth.basis.z if is_marked else -FcViewCamera.AWAY if place.node is FcFlatPlace or place.node is FcBlackHole else Vector3.UP
	if solid or not (place.node is FcBlackHole or place.node is FcFlatPlace):
		place.mouth.give_rim()
	add_child(place.mouth)


func _stand(place: FcPlace, mesh: Mesh, material: Material) -> void:
	place.node = MeshInstance3D.new()
	place.node.mesh = mesh
	place.node.material_override = material
	place.lift = -STATION_BELOW - mesh.get_aabb().end.y
	place.box = mesh.get_aabb()
	add_child(place.node)


## Lets the least detailed version of a mesh cast its shadow. It hangs slightly lower, so that the
## visible mesh is not in its shadow.
func _shade(node: MeshInstance3D, lower: float) -> void:
	var shade := MeshInstance3D.new()
	shade.mesh = node.mesh
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shade.lod_bias = 0.01
	shade.position.y = -lower
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(shade)


## Draws everything for this frame.
func draw(stage: FcStage) -> void:
	for place in _places:
		if not place.planet and not place.is_dressed:
			_dress(place, stage.shop, stage.settings)
		if place.planet:
			place.planet.turn(stage.now)
		elif place.node:
			place.node.position = place.at()
		if place.moving:
			_move(place, stage)
		if place.gives_way > 0.0:
			_fade(place, stage)
		if place.node and not place.ruined and stage.world.harms.get(place.record.id, 0.0) > 0.5:
			_smoulder(place, stage)
		if place.guns:
			place.guns.live(stage.world.ship(stage.world.aims.get(place.record.id, -1)), stage)
		if place.node is FcFlatPlace:
			var frame := 0
			if place.record.frame_time > 0.0 and (not place.ruined or place.record.has(&"animates_when_destroyed")):
				frame = int(stage.now * FcStage.TICKS / place.record.frame_time)
			(place.node as FcFlatPlace).show_frame(frame)
		elif place.node is FcBlackHole:
			(place.node as FcBlackHole).draw(stage)
		if place.mouth and place.mouth.is_awake():
			var between := place.moving.ends(OPENS, stage.now) if place.moving else PackedVector3Array()
			gate_mouth(place.record.id).draw(Transform3D(Basis.IDENTITY, place.at()) * between, stage)
	_light_port(stage.bound_for, stage.seconds)
	_draw_rocks(stage)
	_draw_boxes(stage)


## Lets a station glow through its seams once half of its strength is gone. [code]explosion[/code]
## of the stellar sets the color.
static func _smoulder(place: FcPlace, stage: FcStage) -> void:
	var leaks := FcEnding.new(stage.world.campaign.find(FcRecord.EXPLOSION, place.record.explosion)).leaks
	var glow := lerpf(0.10, 0.44, stage.world.harms[place.record.id] * 2.0 - 1.0) * (0.9 + 0.1 * sin(stage.now * 1.9))
	var tone := FcActorView.hue(leaks)
	var heat := Vector4(glow, 2.5 + place.long * 0.055, 0.0, 0.0) if leaks.a == 0.0 else Vector4(-glow, -2.5 - place.long * 0.055, tone.x, tone.y)
	for body: MeshInstance3D in [place.node] + (place.moving.nodes if place.moving else []):
		body.set_instance_shader_parameter(&"heat", heat)


## Blends between the detailed and the simple version of a model. Godot shows the simple one when
## the details that it lacks are smaller than [constant FcStage.DOT]. During the change,
## [code]lod_bias[/code] keeps both.
static func _fade(place: FcPlace, stage: FcStage) -> void:
	var wanted := float(_dots(place.node, place.gives_way, stage.camera) < FcStage.DOT)
	var far := wanted if place.far < 0.0 else move_toward(place.far, wanted, stage.seconds / FADE_TAKES)
	# Also in the first frame, so that the shader is ready before it is needed.
	var is_thin := place.ruined or place.far < 0.0 or far > 0.0 and far < 1.0
	if far == 0.0 and place.far == 0.0 and wanted == 0.0 and place.is_thin == place.ruined:
		return
	place.far = far
	var bodies: Array[MeshInstance3D] = [place.node]
	if place.moving:
		bodies += place.moving.nodes
	for body in bodies:
		if is_thin != place.is_thin:
			FcHullShop.thin(body, is_thin)
		var aim := FcStage.DOT / _dots(body, place.gives_way, stage.camera)
		body.set_instance_shader_parameter(&"mouth", Vector4(0.0, 0.0, 0.0, far))
		body.lod_bias = minf(1.0, aim / 1.4) if far == 1.0 else 1.0 if far == wanted else aim / 1.16
	place.is_thin = is_thin


## Returns how many pixels something of the size [param size] covers on [param node], measured like
## Godot does for its levels of detail.
static func _dots(node: MeshInstance3D, size: float, camera: FcViewCamera) -> float:
	var ahead := -camera.global_basis.z
	var nearest := (node.global_transform * node.get_aabb()).get_support(-ahead)
	return size * camera.get_window().size.y * 0.5 / tan(deg_to_rad(camera.fov * 0.5)) / maxf((nearest - camera.global_position).dot(ahead), 1.0)


func _move(place: FcPlace, stage: FcStage) -> void:
	if _is_wanted(place, stage.world):
		place.open_until = stage.now + STAYS_OPEN
	if not place.ruined:
		place.moving.let_out(stage.world.campaign, place.long)
	# At the start of a visit it is open at once, because the player may have come through it.
	place.moving.live(OPENS if stage.now < place.open_until else 0, place.ruined, stage.now, stage.now < 0.1)


## Returns [code]true[/code] if a gate must be open: a ship passes through or lands on it, or the
## player's ship comes near.
static func _is_wanted(place: FcPlace, world: FcWorldState) -> bool:
	for ship: FcShipState in world.ships.values():
		if ship.passage:
			if ship.passage.gate == place.record.id:
				return true
			continue
		var gap := place.record.position - ship.position
		var edge := place.wide * 0.5
		if ship.is_player:
			var soon := clampf(gap.dot(ship.velocity) / maxf(ship.velocity.length_squared(), 0.01), 0.0, SEES_AHEAD)
			if (gap - ship.velocity * soon).length() < edge or ship.velocity.length() < NEARLY_STOPPED and gap.length() < edge + GATE_OPENS:
				return true
		elif ship.intent.land_at == place.record.id and gap.length() < edge + GATE_OPENS:
			return true
	return false


func _draw_rocks(stage: FcStage) -> void:
	var alive: Dictionary[int, bool] = {}
	for rock in stage.world.rocks:
		alive[rock.id] = true
		# Each has its own height, below the ships.
		var wide := stage.world.campaign.width_of(rock.record)
		var deep := lerpf(ROCKS_BELOW.x, ROCKS_BELOW.y, fmod(rock.id * 0.618, 1.0)) + wide * 0.5
		var at := FcStage.raised(rock.drawn_position(stage.blend), -deep)
		var node: MeshInstance3D = _rocks.get(rock.id)
		if not node:
			var kind := FcRockBodies.of(rock.record, stage.shop)
			if not kind:
				continue
			var body := kind.body_for(rock.id, wide)
			node = MeshInstance3D.new()
			node.mesh = body.mesh
			node.material_override = kind.paint(preload("shaders/rock.gdshader"))
			node.scale = Vector3.ONE * wide / body.wide
			_rocks[rock.id] = node
			_any_tumble = _any_tumble or FcTumblingView.tumbles(rock.record.movement)
			add_child(node)
		node.position = at
		node.rotation = Vector3(rock.id * 1.7 + stage.now * 0.05, -deg_to_rad(rock.drawn_heading(stage.blend)), rock.id * 0.9)
	_drop_gone(_rocks, alive)
	if _any_tumble:
		for rock in stage.world.rocks:
			if rock.rigid and FcTumblingView.tumbles(rock.record.movement) and _rocks.has(rock.id):
				_rocks[rock.id].quaternion = rock.rigid.drawn(stage.blend).get_rotation_quaternion()


## Shows a hit on an asteroid, or breaks it into pieces. Call it before the next [method draw],
## which removes a broken asteroid.
func strike_rock(event: FcSimEvent, stage: FcStage) -> void:
	var record := stage.world.campaign.find(FcRecord.ASTEROID, event.record) as FcWorldRecords.FcAsteroid
	var node: MeshInstance3D = _rocks.get(event.subject)
	var kind := FcRockBodies.of(record, stage.shop) if record and node else null
	if not kind:
		return
	var breaks := event.kind == FcSimEvent.Kind.ROCK_BROKEN
	var wide := stage.world.campaign.width_of(record)
	var struck_at := node.position - FcStage.raised(event.way * wide * 0.4, 0.0)
	var scene := FcEffects.FcScene.new()
	scene.at = struck_at.lerp(node.position, 0.4) if breaks else struck_at
	scene.length = wide
	scene.along = FcStage.raised(-event.way, 0.0)      # dust and crumbs fly back the way the blow came
	scene.velocity = FcStage.raised(event.drift * FcCampaignRules.TICKS_PER_SECOND, 0.0)
	stage.effects.play(StringName(("rock_%s" if breaks else "chip_%s") % kind.stuff), scene)
	if breaks:
		stage.effects.wrecks.scatter(kind.parts_of(event.subject, wide), node.global_transform.orthonormalized(),
				struck_at, wide, scene.velocity, stage.now)


## Draws loose cargo: pieces of the asteroid that held it, or containers from a ship.
func _draw_boxes(stage: FcStage) -> void:
	var alive: Dictionary[int, bool] = {}
	for box in stage.world.boxes:
		alive[box.id] = true
		var node: MeshInstance3D = _boxes.get(box.id)
		if not node and not box.good:
			node = MeshInstance3D.new()
			node.mesh = _container()
			_boxes[box.id] = node
			add_child(node)
		elif not node:
			var kind := FcRockBodies.of(stage.world.campaign.find(FcRecord.ASTEROID, box.rock) as FcWorldRecords.FcAsteroid, stage.shop)
			if not kind:
				continue
			var body := kind.body_for(box.id, LUMP)
			node = MeshInstance3D.new()
			node.mesh = body.mesh
			node.material_override = kind.paint(preload("shaders/rock.gdshader"))
			node.scale = Vector3.ONE * LUMP / body.wide
			_boxes[box.id] = node
			add_child(node)
		node.position = FcStage.raised(box.drawn_position(stage.blend), LUMP_LIFT)
		node.rotation = Vector3(stage.now * 0.5 + box.id, stage.now * 0.7, 0.0)
	_drop_gone(_boxes, alive)


static func _container() -> BoxMesh:
	var made := BoxMesh.new()
	made.size = Vector3(0.6, 0.6, 1.0) * LUMP
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.5, 0.42, 0.3)
	paint.metallic = 0.5
	paint.roughness = 0.5
	made.material = paint
	return made


static func _drop_gone(nodes: Dictionary[int, MeshInstance3D], alive: Dictionary[int, bool]) -> void:
	for id: int in nodes.keys():
		if not alive.has(id):
			nodes[id].queue_free()
			nodes.erase(id)
