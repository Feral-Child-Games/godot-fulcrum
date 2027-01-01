class_name FcHullShop
extends RefCounted
## Finds and loads the models of a campaign for ships, stations, weapons and asteroids. A ship is
## drawn with its 3D model, else with flat pictures, else with a generated placeholder. Each model
## is loaded once.
##
## Files are read in other threads. While something is missing, the methods return
## [code]null[/code]. [method is_ready], [method are_there] and [method has_look] start to load it
## and return [code]true[/code] once it is there. Call all methods in the main thread.


## Opens a picture. It gets the text in the record, and the file of the mask if it takes a second
## argument, and returns an [Image] or [code]null[/code]. It is called in other threads. A game
## whose pictures are not files can set its own.
var open_picture: Callable = FcMedia.picture

## If [code]true[/code], large textures of models are loaded at half size. Set it before anything is
## loaded.
var is_small := false
## If [code]false[/code], [method order_of_close_up] returns nothing, and no such model is loaded.
var has_close_ups := true

## For each shader of a hull, the one that can leave out pixels.
const THIN: Dictionary[Shader, Shader] = {
	preload("shaders/hull.gdshader"): preload("shaders/hull_thin.gdshader"),
	preload("shaders/part.gdshader"): preload("shaders/part_thin.gdshader"),
	preload("shaders/hull_finish.gdshader"): preload("shaders/hull_finish_thin.gdshader"),
	preload("shaders/part_finish.gdshader"): preload("shaders/part_finish_thin.gdshader"),
}

## Emitted when something is wrong with the file of a model. If [param is_left_out] is
## [code]true[/code], the file is no longer used.
signal spoiled(path: String, wrong: String, is_left_out: bool)

## Metadata of a material with small parts that disappear at a distance: their size in units.
const GIVES_WAY := &"gives_way"

static var _plain: ShaderMaterial   ## The material of generated hulls.

## Path of the models of asteroids, with [code]%s[/code] in place of their material.
var rock_files := ""

var _campaign: FcCampaignDb
var _arms := ""                     ## File with the standard weapon models of the campaign.
var _peoples_arms := ""             ## File with the weapon models that have a [enum FcWeaponRecord.Make].
## Models that do not come unchanged out of a file, by [method name_of].
var _made: Dictionary[StringName, FcHullModel] = {}
var _models := FcModelShelf.new()   ## Models out of files.
var _found: Dictionary[Array, String] = {} ## The first file that exists, for each list of files.
## Files with something wrong in them. [code]true[/code] if the file is no longer used.
var _broken: Dictionary[String, bool] = {}
## The pictures of each look, or [code]null[/code] if it has none.
var _sprites: Dictionary[StringName, FcSpriteSet] = {}
var _reading: Dictionary[StringName, int] = {} ## The task that reads the pictures of a look.
var _read: Dictionary[StringName, Array] = {} ## The result of that task.
var _others: Array[int] = []        ## Tasks whose result is no longer needed.
var _upkeep := FcUpkeep.new()       ## What was needed in the last visits.
var _finishes: Dictionary[StringName, FcFinishRecord] = {} ## The finishes of the campaign.
var _sizes: Dictionary[StringName, Vector3] = {} ## Sizes of ships whose model is not loaded yet.
var _to_ask: Array[FcActorRecord] = [] ## Actors that can appear soon, see [method go_on].


## Changes to another campaign and forgets all models of the last one.
func use(campaign: FcCampaignDb) -> void:
	if campaign == _campaign:
		return
	_models.forget()
	_others.append_array(_reading.values())
	for shelf: Variant in [_made, _sprites, _found, _broken, _reading, _read, _sizes, _to_ask]:
		shelf.clear()
	_campaign = campaign
	_arms = campaign.rules.weapon_models.path_join(FcWeaponModels.FILE)
	_peoples_arms = campaign.rules.weapon_models.path_join(FcWeaponModels.PEOPLES)
	rock_files = campaign.rules.rock_models.path_join("%s.glb")
	_finishes = {}                  # the old ones may still be in use on another thread
	for finish: FcFinishRecord in campaign.all(FcRecord.FINISH):
		_finishes[finish.id] = finish


## Returns the pictures of a look, or [code]null[/code] if it has none or they are not loaded yet.
func sprites(look: StringName) -> FcSpriteSet:
	return _sprites.get(look) if has_look(look) else null


## Starts to load the pictures of a look. Returns [code]true[/code] once they are loaded, or if it
## has none. With [param of_world], they are also prepared for a planet.
func has_look(look: StringName, of_world := false) -> bool:
	if look.is_empty() or not _campaign:
		return true
	_upkeep.want(look)
	if _sprites.has(look):
		return true
	if not _reading.has(look):
		var record := _campaign.find(FcRecord.SPRITE, look) as FcWorldRecords.FcLook
		if not record or not record.sheets.has(&"hull"):
			_sprites[look] = null
			return true
		var into: Array[FcSpriteSet] = []
		var open := open_picture
		var owner := [open.get_object()]    # kept alive while the task runs, but no longer
		_read[look] = into
		_reading[look] = WorkerThreadPool.add_task(func() -> void:
			into.append(FcSpriteSet.open(record, open, of_world) if owner[0] else null)
			owner.clear())
		return false
	if not WorkerThreadPool.is_task_completed(_reading[look]):
		return false
	WorkerThreadPool.wait_for_task_completion(_reading[look])
	_reading.erase(look)
	_sprites[look] = _read[look][0]
	_read.erase(look)
	return true


## Starts to load the models of everything that can appear in a system. Those of the ships in
## [param there] and of the system's own actors come first. The others follow with [method go_on].
func prepare(system: FcSystemRecord, there: Array[FcShipState]) -> void:
	are_there([_arms], 0.0)
	var here: Dictionary[StringName, FcShipRecord] = {}
	for ship in there:
		FcSystemRecord.expect(_campaign, ship.record, here)
	var first: Array[String] = []       # they may already be in the queue, behind others that only might come
	for ship: FcShipRecord in here.values():
		first.append_array(_ask_all_of(ship))
	for placed in system.actors:
		first.append_array(_ask_all_of(_campaign.find(FcRecord.ACTOR, placed.actor)))
	_models.bring_first(first)
	_to_ask.assign(_who_comes(system, there).slice(here.size()))


## Prepares for the system to which the player is flying. [method go_on] then loads the models of
## everything that can appear there.
func prepare_ahead(system: FcSystemRecord) -> void:
	_to_ask.assign(_who_comes(system, []))
	for placed in system.actors:
		_to_ask.append(_campaign.find(FcRecord.ACTOR, placed.actor))


## Starts to load the models of one more actor. Call it in each frame.
func go_on() -> void:
	if _to_ask:
		_ask_all_of(_to_ask.pop_front())


## Returns the ships in a system and those that can appear there.
func _who_comes(system: FcSystemRecord, there: Array[FcShipState]) -> Array[FcShipRecord]:
	var ships: Dictionary[StringName, FcShipRecord] = {}
	for ship in there:
		FcSystemRecord.expect(_campaign, ship.record, ships)
	system.who_comes(_campaign, ships)
	return ships.values()


## Starts to load all models of an actor and its weapons. Returns their keys.
func _ask_all_of(ship: FcActorRecord) -> Array[String]:
	var asked: Array[String] = [_ask_hull(ship)]
	if asked[0].is_empty():
		has_look(ship.look)
	for mount in ship.mounts:
		var weapon := _campaign.find(FcRecord.WEAPON, mount.weapon) as FcWeaponRecord
		if weapon:
			has_look(weapon.look)           # the color of its shots
			asked.append_array(_ask_arms(weapon, look_on(ship, weapon)))
	return asked


## Frees the models that neither this visit nor the last ones needed.
func let_go() -> void:
	_models.let_go()
	_others = _others.filter(func(task: int) -> bool:
		if WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task)
			return false
		return true)
	for key: StringName in _upkeep.unwanted():
		_made.erase(key)
		_sprites.erase(key)
		if _reading.has(key):           # loaded early for a ship that never came
			_others.append(_reading[key])
			_reading.erase(key)
			_read.erase(key)


## Stops all threads and frees the models. Call it before the game quits.
func close() -> void:
	_models.close()
	for task: int in _reading.values() + _others:
		WorkerThreadPool.wait_for_task_completion(task)
	_reading.clear()
	_others.clear()


## Returns [code]true[/code] once an actor can be drawn with the weapons on these mounts. Starts to
## load what is missing.
func is_ready(record: FcActorRecord, mounts: Array[FcShipMount]) -> bool:
	return has_arms(record, mounts) and hull(record) != null


## Returns [code]true[/code] once the weapons on these mounts can be drawn. Starts to load what is
## missing.
func has_arms(record: FcActorRecord, mounts: Array[FcShipMount]) -> bool:
	var has_all := true
	for mount in mounts:
		for order in orders_of_arms(mount.weapon, look_on(record, mount.weapon)):
			has_all = is_there(order) and has_all
	return has_all


## Loads the models of these ships before all others, the first ship first. For a list that the
## player goes through: pass the chosen ship and then those beside it. Ships of an earlier call that
## are still in the queue are not loaded.
func choose(ships: Array[FcShipRecord]) -> void:
	var orders: Array[FcModelOrder] = []
	for ship in ships:
		var its := order_of_hull(ship)
		if its:
			orders.append(its)
	_models.choose(orders)
	for ship in ships:
		has_arms(ship, FcShipMount.fit(ship, ship.stock(), _campaign))


## Returns the model of an actor, or [code]null[/code] until it is loaded.
func hull(record: FcActorRecord) -> FcHullModel:
	var its := name_of(record)
	if not _made.has(its):
		var wanted := order_of_hull(record)
		if not is_there(wanted):
			return null
		var solid := _models.find(wanted.key()) if wanted else null
		if solid and not record.whirl:
			return solid
		var is_flat := not solid and record.whirl.is_empty() and record.ether.is_empty()
		if is_flat and not has_look(record.look):
			return null
		_made[its] = _make(record, solid)
	_upkeep.want(its)
	return _made[its]


## Returns [code]true[/code] once [member FcHullModel.beneath] is known for a ship, or if it has no
## file. Starts to work it out. Only for ships that are set down on something.
func knows_beneath(record: FcActorRecord) -> bool:
	var its := hull(record)
	var wanted := order_of_hull(record)
	if its and its.beneath or _made.has(name_of(record)) or not wanted:
		return true
	wanted.is_beneath = true
	if not is_there(wanted) or not its:
		return false
	var felt := _models.find(wanted.key())
	if felt:
		its.beneath = felt.beneath
	return true


## Returns the width, height and length of a ship in units, even before its model is loaded.
func size_of(record: FcActorRecord) -> Vector3:
	var made := hull(record)
	if made:
		return made.size
	var its := name_of(record)
	if not _sizes.has(its):
		var file := FcGlbFile.look_into(_first(_files(record)))
		_sizes[its] = FcHullMarks.read(file, FcHullMarks._beside(_first(_files(record))), _length_of_hull(record)).size if file else Vector3.ONE
	return _sizes[its]


## Returns the key of an actor. It differs from the id, because a ship and another actor can have
## the same one.
static func name_of(record: FcActorRecord) -> StringName:
	return record.id if record.kind == FcRecord.SHIP else StringName("actors/%s" % record.id)


## Returns the files that an actor can be drawn with, the best first.
static func _files(record: FcActorRecord) -> Array[String]:
	return [record.model, "models/%ss/%s.glb" % [record.kind, record.id], "models/sprites/%s.glb" % record.look]


## Returns [code]true[/code] if an actor is drawn as a 3D shape and not with flat pictures. Loads
## nothing.
func is_solid(record: FcActorRecord) -> bool:
	var its := name_of(record)
	if _made.has(its):
		return _made[its].mesh != null
	var look := _campaign.find(FcRecord.SPRITE, record.look) as FcWorldRecords.FcLook
	return _campaign.find(FcRecord.ETHER, record.ether) or _campaign.find(FcRecord.WHIRL, record.whirl) \
			or has_model(_files(record)) or not look or look.sheets.is_empty()


## Starts to load the model file of an actor. Returns its key, or an empty string if it has none.
func _ask_hull(record: FcActorRecord) -> String:
	return _want(order_of_hull(record))


## Returns the order for the model file of an actor, or [code]null[/code] if it is not drawn with
## one.
func order_of_hull(record: FcActorRecord) -> FcModelOrder:
	if _campaign.find(FcRecord.ETHER, record.ether):
		return null
	var made := order(_files(record), _length_of_hull(record))
	if made:
		made.outline = record.outline if record.whirl.is_empty() and not record.outline_is_from_model else PackedVector2Array()
		made.is_shell = FcEnding.looks_of(FcWorldRecords.FcExplosion.of(_campaign, record)).get("shell", false)
		if record.moves.values().any(func(words: Dictionary) -> bool: return "fire" in words.get("when", "") or words.get("leans", {}).has("fire")):
			made.moves = record.moves
	return made


## Creates the model of an actor that is not drawn unchanged from a file. [param solid] is what its
## file holds, or [code]null[/code].
func _make(record: FcActorRecord, solid: FcHullModel) -> FcHullModel:
	var length := footprint(record)
	var ether := _campaign.find(FcRecord.ETHER, record.ether) as FcEtherRecord
	if ether:
		var woven := FcEtherModel.build(ether, length)
		_others.append(WorkerThreadPool.add_task(func() -> void: woven.work_out_boundary()))
		return woven
	var whirl := _campaign.find(FcRecord.WHIRL, record.whirl) as FcWhirlRecord
	if whirl:
		var alive := FcWhirlModel.build(whirl, length, solid)
		_others.append(WorkerThreadPool.add_task(func() -> void: alive.work_out_boundary()))
		return alive
	var flat := sprites(record.look)
	if flat:
		var made := FcHullModel.new()
		made.pictures = flat
		made.grown = length / maxf(flat.size.x, flat.size.y)
		var drawn := flat.size * made.grown
		made.size = Vector3(drawn.x * 0.7, drawn.x * 0.25, drawn.y * 0.9)
		made.engines = [Vector4(0.0, 0.0, -drawn.y * 0.42, drawn.x * 0.07)]
		made.lamp_port = Vector3(made.size.x * 0.5, 0.0, 0.0)
		made.lamp_starboard = -made.lamp_port
		made.lamp_stern = Vector3(0.0, 0.0, -made.size.z * 0.5)
		return made
	return _unseen(length) if record.movement is FcBodyMovement else FcHullBuilder.build(record, length)


## Returns a model for an actor that the game draws itself: a sphere for its shield and its wounds.
static func _unseen(length: float) -> FcHullModel:
	var ball := SphereMesh.new()
	ball.radius = length * 0.5
	ball.height = length
	var made := FcHullModel.new()
	made.is_unseen = true
	made.mesh = ArrayMesh.new()
	made.size = Vector3.ONE * length
	made.surfaces = [ball.get_mesh_arrays()]
	made.work_out_boundary()
	return made


## Returns the model on a mount, or [code]null[/code] if there is nothing to see. Call it once
## [method has_arms] returns [code]true[/code].
func weapon(mount: FcShipMount, look: FcWeaponLook) -> FcTurret:
	var files := _ask_arms(mount.weapon, look)
	var arms := _models.find(files[0])
	return FcWeaponModels.for_mount(mount, look, arms, _models.find(files[1])) if arms or not files[0] else null


## Starts to load the files that show a weapon. Returns their keys.
func _ask_arms(shown: FcWeaponRecord, look: FcWeaponLook) -> PackedStringArray:
	return orders_of_arms(shown, look).map(_want)


## Returns the orders for the files that show a weapon: one of the campaign's two, and the weapon's
## own, which can be [code]null[/code].
func orders_of_arms(shown: FcWeaponRecord, look: FcWeaponLook) -> Array[FcModelOrder]:
	var is_plain := not shown or shown.shown_family() == FcWeaponRecord.Family.SHED \
			or FcWeaponModels.make_of(shown, look) == FcWeaponRecord.Make.ANY
	var file := look.model if look else shown.model if shown else ""
	return [order([_arms if is_plain else _peoples_arms], 0.0), order([file], 0.0)]


## Returns the length of the ship that a bay launches, in units, or 0 for any other weapon.
func length_carried(by: FcWeaponRecord) -> float:
	var ship := _campaign.find(FcRecord.SHIP, by.carried_ship) as FcShipRecord if by else null
	return _campaign.length_of(ship) if ship else 0.0


## Returns how a ship or its faction shows a weapon, or [code]null[/code] if they do not change it.
func look_on(ship: FcActorRecord, weapon: FcWeaponRecord) -> FcWeaponLook:
	return FcWeaponLook.of(ship, weapon, _campaign) if weapon else null


## Returns the materials of a mesh with the finish of its ship or faction: one for each surface,
## [code]null[/code] where the surface keeps its own.
func dressed(mesh: Mesh, finish: FcFinishRecord, is_moving := false) -> Array[ShaderMaterial]:
	var worn: Array[ShaderMaterial] = []
	for i in mesh.get_surface_count():
		var own := mesh.surface_get_material(i) as ShaderMaterial
		worn.append(null)
		if own and not own.has_meta(FcHullFinish.NAMED) and own.get_shader_parameter(&"has_surface"):
			var by_finish: Dictionary = own.get_meta(&"dressed", {})
			if not by_finish.has(finish):
				by_finish[finish] = FcHullFinish.dressed(own, finish, is_moving)
				own.set_meta(&"dressed", by_finish)
			worn[i] = by_finish[finish]
	return worn


## Returns the material of generated hulls, whose colors are in the mesh.
static func plain_material() -> ShaderMaterial:
	if not _plain:
		_plain = FcViewMaterials.make(preload("shaders/hull.gdshader"))
		_plain.set_shader_parameter(&"noise", FcViewMaterials.noise())
	return _plain


## Changes a mesh to shaders that can leave out pixels, or back. [param worn] is what
## [method dressed] returned for it.
static func thin(body: MeshInstance3D, is_thin: bool, worn: Array[ShaderMaterial] = []) -> void:
	if body.material_override:
		body.material_override = thin_of(plain_material()) if is_thin else plain_material()
		return
	for i in body.mesh.get_surface_count() if body.mesh else 0:
		var over := worn[i] if worn else null
		body.set_surface_override_material(i, thin_of(over if over else body.mesh.surface_get_material(i) as ShaderMaterial) if is_thin else over)


## Returns the same material with a shader that can leave out pixels, or the material itself if
## there is none.
static func thin_of(own: ShaderMaterial) -> ShaderMaterial:
	if not own or own.shader not in THIN:
		return own
	if not own.has_meta(&"thin"):
		var made := FcViewMaterials.make(THIN[own.shader])
		for its in own.shader.get_shader_uniform_list():
			made.set_shader_parameter(its.name, own.get_shader_parameter(its.name))
		made.set_shader_parameter(GIVES_WAY, own.get_meta(GIVES_WAY, 0.0))
		own.set_meta(&"thin", made)
	return own.get_meta(&"thin")


## Returns the length of an actor in units, the same that the simulation uses for hits.
func footprint(record: FcActorRecord) -> float:
	return _campaign.length_of(record)


## Returns the length of what the file of an actor shows. For circling pods, that is only the seed
## in their middle.
func _length_of_hull(record: FcActorRecord) -> float:
	return footprint(record) * (FcWhirlRecord.SEED if record.whirl else 1.0)


## Returns the size of one picture of a look, in pixels, without loading it. Zero if it is not
## known.
func frame_size(look: StringName) -> Vector2:
	var record := _campaign.find(FcRecord.SPRITE, look) as FcWorldRecords.FcLook if _campaign else null
	return Vector2(record.frame_size) if record else Vector2.ZERO


## Returns [code]true[/code] if one of these files exists.
func has_model(paths: Array[String]) -> bool:
	return not _first(paths).is_empty()


## Returns the path of the first of these files that exists, or an empty string.
func _first(paths: Array[String]) -> String:
	if not _found.has(paths):
		_found[paths] = ""
		for path in paths:
			var place: String = _campaign.file(path) if path.get_extension() == "glb" else ""
			if place and not _broken.get(place, false):
				_found[paths] = place
				break
	return _found[paths]


## Starts to load a model, see [method model]. Returns [code]true[/code] once it is loaded, or if
## none of the files exists.
func are_there(paths: Array[String], length: float) -> bool:
	return is_there(order(paths, length))


## Starts to load a model. Returns [code]true[/code] once it is loaded, or for [code]null[/code].
## For a file that cannot be used, it returns [code]false[/code], and a new order gets the next best
## file.
func is_there(wanted: FcModelOrder) -> bool:
	var key := _want(wanted)
	if key.is_empty():
		return true
	if not _models.has(key):
		return false
	var wrong := _models.wrong_with(key)
	if wrong and not _broken.has(wanted.path):
		_broken[wanted.path] = _models.find(key) == null
		_found.clear()
		spoiled.emit(wanted.path, wrong, _broken[wanted.path])
	return not _broken.get(wanted.path, false)


## Returns the model in the first of these files that exists, or [code]null[/code] if there is none
## or it is not loaded yet. [param length] is in units; 0 keeps the size in the file. A
## [code].json[/code] file with the same name can turn and scale the model and mark points on it.
func model(paths: Array[String], length: float) -> FcHullModel:
	return _models.find(_want(order(paths, length)))


## Returns an order for the first of these files that exists, or [code]null[/code] if there is none.
func order(paths: Array[String], length: float) -> FcModelOrder:
	var path := _first(paths)
	if path.is_empty():
		return null
	var made := FcModelOrder.new()
	made.path = path
	made.length = length
	made.is_small = is_small
	made.finishes = _finishes
	return made


## Starts to load a model. Returns its key, or an empty string for [code]null[/code].
func _want(order: FcModelOrder) -> String:
	if not order:
		return ""
	_models.want(order)
	return order.key()


## Returns the order for the model that shows a ship from a few meters away, or [code]null[/code] if
## it has none: the file of the same name in [code]close-up/[/code]. Pass the order to
## [method is_there] to load it.
func order_of_close_up(record: FcActorRecord) -> FcModelOrder:
	var made := order_of_hull(record) if has_close_ups else null
	if made:
		made.path = _first(["close-up/" + made.path.get_file()])
		made.is_close_up = true
	return made if made and made.path else null


## Returns [code]true[/code] if the campaign has a model for [method order_of_close_up].
static func has_close_up(campaign: FcCampaignDb, record: FcActorRecord) -> bool:
	return _files(record).any(func(path: String) -> bool: return path and campaign.file("close-up/" + path.get_file()))


## Hands over the model of [method order_of_close_up] once [method is_there] returns
## [code]true[/code]. It is not kept here.
func pick_up(wanted: FcModelOrder) -> FcHullModel:
	var found := _models.pick_up(wanted.key())
	found.dress()
	return found


## Cancels an order of [method order_of_close_up].
func leave(wanted: FcModelOrder) -> void:
	_models.leave(wanted.key())


## Returns [code]true[/code] if the hull of a ship is organic. The nature of its explosion decides
## that.
func is_grown(record: FcActorRecord) -> bool:
	return FcEnding.looks_of(FcWorldRecords.FcExplosion.of(_campaign, record)).get("grown", false)
