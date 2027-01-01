class_name FcSolidBody
extends FcShipBody
## Draws a ship or actor with a 3D model. On its mounts stand its own guns and turrets, the models
## of weapons that were fitted later, and covers on empty mounts.

const SOME := 120                   ## Number of points of a weapon that are kept for [method points_of].
## How many times faster than other wreckage parts turn that come off before the final explosion.
const FLUTTERS := 4.0
## Seconds for which a part that comes out to fire stays out after a shot.
const FIRES_FOR := 1.5

var _hull := MeshInstance3D.new()
var _record: FcActorRecord
var _mounts: Array[FcShipMount] = []
## The weapon on each mount, or [code]null[/code] if it is part of the hull.
var _weapons: Array[FcTurret] = []
## How the ship or its faction wants each weapon to look, or [code]null[/code].
var _looks: Array[FcWeaponLook] = []
## For each mount, the length of the ship that it launches in units, or 0.
var _opens: Array[float] = []
## The rotating rings that carry weapons, by their slot.
var _rings: Dictionary[FcShipRecord.FcSlot, FcTurret] = {}
## Everything on the hull, the rings first. The weapons on a ring are its children.
var _standing: Array[FcTurret] = []
## All meshes besides the hull: those in [member _standing] and the moving parts.
var _beside: Array[MeshInstance3D] = []
var _marks := FcMountMarks.new()
var _pose: FcFlightPose
var _shown: Dictionary[StringName, Variant] = {} ## The last value of each shader parameter.
var _moving: FcMovingParts          ## The moving parts, or [code]null[/code].
var _fired_at := -10.0              ## Time of the last shot.
var _worn: FcFinishRecord           ## The finish that the campaign gives it, or [code]null[/code].
var _shop: FcHullShop
var _close: FcCloseUp               ## Its shaders for a close camera, or [code]null[/code].
## The order for its more detailed model while that is loading, or [code]null[/code].
var _finer: FcModelOrder
var _ship: FcActor                  ## The actor whose weapons it shows.
var _said: Dictionary               ## The [code]moves[/code] of the campaign entry.
var _points: Callable               ## Marks the same mounts again after the model has changed.
var _is_cut := false                ## If [code]true[/code], the opening of a gate cuts it.
var _lights: FcHullLights           ## Its lamps, or [code]null[/code] until they are turned on.
var _folds := false
## If [code]true[/code], it uses shaders that can leave out pixels. See [method FcHullShop.thin].
var _is_thin := false

## The materials for a cloaked ship, by whether the player still sees it and whether the part moves.
static var _ghosts: Dictionary[Array, ShaderMaterial] = {}


func _init(from: FcHullModel, mass: float, paint: Color, tint: Color) -> void:
	model = from
	_pose = FcFlightPose.new(from.size.z, mass)
	weight = _pose.weight
	_hull.mesh = from.mesh
	add_child(_hull)
	_shown = {&"paint": paint, &"tint": tint}
	_finish(_hull)


func _finish(piece: MeshInstance3D) -> void:
	if piece.mesh.get_surface_count() and not piece.mesh.surface_get_material(0):
		piece.material_override = FcHullShop.plain_material()
	_dress(piece)
	piece.cast_shadow = _hull.cast_shadow
	piece.material_overlay = _hull.material_overlay
	for key in _shown:
		if piece is FcTurret:
			_tell(piece, key, _shown[key])
		else:
			piece.set_instance_shader_parameter(key, _shown[key])


func give_finish(said: FcFinishRecord, shop: FcHullShop) -> void:
	_worn = said
	_shop = shop
	_dress(_hull)


## Gives a mesh the materials for its finish and its present state.
func _dress(piece: MeshInstance3D) -> void:
	FcHullShop.thin(piece, _is_thin, _dress_of(piece.mesh, _moving != null and piece in _moving.nodes))


func _dress_of(mesh: Mesh, is_moving := false) -> Array[ShaderMaterial]:
	var worn: Array[ShaderMaterial] = []
	if _worn:
		worn = _shop.dressed(mesh, _worn, is_moving)
	return _close.dress(mesh, worn) if _close else worn


func come_close(record: FcActorRecord, shop: FcHullShop) -> void:
	_shop = shop
	_close = FcCloseUp.new(record, shop)
	_dress_all()
	_finer = shop.order_of_close_up(record)


## Changes to the more detailed model once that is loaded. Moving parts continue from where they
## are. Returns [code]true[/code] in the frame in which the model changes.
func sharpen() -> bool:
	if not _finer or not _shop.is_there(_finer):
		return false
	model = _shop.pick_up(_finer)
	_finer = null
	_close.is_sharp = true
	_hull.mesh = model.mesh
	_dress(_hull)
	if _lights:
		_lights.queue_free()
		_lights = null
	if _moving and _moving.take(model.moving):
		for node in _moving.nodes:
			_dress(node)
	else:                           # its moving parts differ from those of the first model
		for node in _moving.nodes if _moving else [] as Array[MeshInstance3D]:
			node.queue_free()
		give_moves(_said)
	arm(_ship, _shop)
	if _points:
		_points.call()
	return true


## Cancels the order for the more detailed model if the ship is freed first.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _finer:
		_shop.leave(_finer)


func _dress_all() -> void:
	for piece: MeshInstance3D in [_hull] + _beside:
		_dress(piece)


func arm(ship: FcActor, shop: FcHullShop) -> void:
	_marks.clear()
	for old in _standing:
		old.queue_free()
	_standing.clear()
	_ship = ship
	_record = ship.record
	_mounts = ship.mounts
	_weapons.clear()
	_looks.clear()
	_opens.clear()
	var stood := _rings.duplicate()
	_rings.clear()
	var stock := ship.record.stock()        # models in the file of the hull are its original weapons
	for ring in ship.record.rings:
		if model.parts.has(ring.part):
			_rings[ring] = FcTurret.new(ring, model.parts[ring.part], [], ring.arc)
			_add(_rings[ring], self)
			if stood.has(ring):
				_rings[ring].stand_as(stood[ring])
	for mount in _mounts:
		var slot := mount.slot
		var said := shop.look_on(ship.record, mount.weapon)
		# A model at this mount shows the original weapon, and that
		# has priority over what the faction says.
		var is_own := mount.weapon and stock.has(mount.weapon.id) and model.parts.has(slot.part) and said not in ship.record.weapon_looks
		var look := null if is_own else said
		var part := look.part if look and look.part else slot.part
		var weapon: FcTurret = null
		if model.parts.has(part) and (slot.built_in or is_own or look and look.part):
			weapon = FcTurret.new(slot, model.parts[part], model.mouths[part], FcWeaponModels.arc_of(slot, mount.weapon) if mount.weapon else 0.0)
		elif not slot.built_in and not model.is_unseen:
			weapon = shop.weapon(mount, look)
		_weapons.append(weapon)
		_looks.append(look)
		_opens.append(shop.length_carried(mount.weapon))
		if weapon:
			var holder := _moving.holder(slot.on) if _moving and slot.on else null
			_add(weapon, _rings[slot.ring] if _rings.has(slot.ring) else holder if holder else self)
	_list()


## Adds a weapon or ring. [param base] is the body, or the ring or moving part that carries it.
func _add(piece: FcTurret, base: Node3D) -> void:
	_standing.append(piece)
	piece.base = base if base != self else null
	base.add_child(piece)
	_finish(piece)
	var stands := piece.position + (base.position if base is FcTurret else Vector3.ZERO)
	piece.set_instance_shader_parameter(&"mounted", Vector4(stands.x, stands.y, stands.z, piece.scale.x))


func _list() -> void:
	_beside.assign(_standing)
	if _moving:
		_beside.append_array(_moving.nodes)


func mark(which: PackedInt32Array, are_full: bool, rules: FcCampaignRules) -> void:
	_points = mark.bind(which, are_full, rules) if which else Callable()
	_marks.clear()
	for i in which:
		_marks.add(_mounts[i], _weapons[i], self, FcViewLook.colour("mount_full" if are_full else "mount_mark"),
				not are_full and which.size() <= FcMountMarks.FIELDS, _record, model.size.z, rules)
	_marks.open(self)


func corners_of(mount: int) -> PackedVector3Array:
	var weapon := _weapons[mount]
	if not weapon:
		var room := Vector3(1.0, 0.5, 1.0) * _opens[mount]      # for a bay, the size of the ship that it launches
		var box := AABB(FcHullMarks.swap(_mounts[mount].slot.place()) - room / 2.0, room)
		return global_transform * PackedVector3Array(range(8).map(box.get_endpoint))
	return weapon.global_transform * PackedVector3Array(range(8).map(weapon.mesh.get_aabb().get_endpoint))


## Returns some points of the weapon on a mount, relative to the body, to test whether it is
## visible. For a gun that is part of the hull, returns the position of its mount.
func points_of(mount: int, many: int) -> PackedVector3Array:
	var weapon := _weapons[mount]
	if not weapon:
		return [FcHullMarks.swap(_mounts[mount].slot.place())]
	if not weapon.mesh.has_meta(&"some_points"):
		var faces := weapon.mesh.get_faces()
		weapon.mesh.set_meta(&"some_points", FcHullModel.every(faces, maxi(faces.size() / SOME, 1)))
	var some: PackedVector3Array = weapon.mesh.get_meta(&"some_points")
	return global_transform.affine_inverse() * weapon.global_transform * FcHullModel.every(some, maxi(some.size() / many, 1))


func give_moves(said: Dictionary) -> void:
	_said = said
	_moving = FcMovingParts.of(model.moving, said, model.size.z, self)
	for node in _moving.nodes if _moving else [] as Array[MeshInstance3D]:
		_dress(node)
		for key in _shown:
			_tell(node, key, _shown[key])
	_list()


func move_parts(doing: int, flight: Vector3, is_dead: bool, now: float) -> void:
	if _moving:
		_moving.live(doing | (FcMovingParts.DOING[&"fire"] if now - _fired_at < FIRES_FOR else 0), is_dead, now, false, flight)


func is_out() -> bool:
	return _moving != null and _moving.is_out()


func reaches(step: float) -> PackedVector3Array:
	return _moving.reaches(step) if _moving else PackedVector3Array()


func fly(ship: FcActor, turn: float, push: float, climb: float, stage: FcStage) -> void:
	var dead := 1.0 if ship.disabled or ship.dying > 0.0 else 0.0
	var seconds := stage.seconds
	var now := stage.now
	_pose.fly(turn, push, climb, dead, ship.id, seconds)
	basis = _pose.basis()
	tumble = (get_parent() as Node3D).global_basis * _pose.tumble() + Vector3.DOWN * deg_to_rad(ship.spin) * FcStage.TICKS
	if seconds <= 0.0:
		return
	var target := stage.world.actor(ship.target) if not dead else null
	var there := target.drawn_position(stage.blend) if target else Vector2.ZERO
	var place := ship.drawn_position(stage.blend)
	var fires := now - _fired_at < FIRES_FOR
	for i in _standing.size():
		var weapon := _standing[i]
		var bearing := NAN
		if target and weapon.is_led:
			var from := weapon.global_position
			bearing = bearing_of(rad_to_deg((there - Vector2(from.x, from.z).lerp(place, 0.5)).angle()) + 90.0)
		# While its guns fire, a ring turns quickly to where the simulation has it. Without a target that is its rest position.
		if fires and i < _rings.size():
			weapon.aim(deg_to_rad(weapon.slot.facing) if is_nan(bearing) else bearing)
		weapon.follow(bearing, now, seconds, dead > 0.0)


func fly_in_space(ship: FcActor, stage: FcStage) -> void:
	var dead := 1.0 if ship.disabled or ship.dying > 0.0 else 0.0
	var stands := (get_parent() as Node3D).global_basis
	_pose.fly(0.0, 0.0, 0.0, dead, ship.id, stage.seconds)
	basis = _pose.basis()
	tumble = stands * _pose.tumble() + ship.space.attitude * ship.space.turning * FcStage.TICKS
	if stage.seconds <= 0.0:
		return
	var target := stage.world.actor(ship.target) if not dead else null
	var there := FcInSpace.drawn(target, stage.blend).origin if target else ship.intent.aim if not dead else Vector3.INF
	var inward := stands.inverse()
	var fires := stage.now - _fired_at < FIRES_FOR
	for i in _standing.size():
		var weapon := _standing[i]
		var to := inward * (there - weapon.global_position) if there.is_finite() and weapon.is_led else Vector3.ZERO
		var bearing := atan2(-to.x, to.z) if to else NAN
		if fires and i < _rings.size():
			weapon.aim(deg_to_rad(weapon.slot.facing) if is_nan(bearing) else bearing)
		weapon.follow(bearing, stage.now, stage.seconds, dead > 0.0)
		weapon.rise_to(atan2(to.y, Vector2(to.x, to.z).length()), FcSpaceGunnery.rises(weapon.slot, model.size.z, ship.record.movement is FcBodyMovement), stage.seconds)


func show_value(key: StringName, value: Variant) -> void:
	_shown[key] = value
	_hull.set_instance_shader_parameter(key, value)
	if key == &"power":
		_wear_ghost((value as Vector4).w)
	for piece in _beside:
		_tell(piece, key, value)


func _tell(piece: MeshInstance3D, key: StringName, value: Variant) -> void:
	if key == &"power" and value.w > 0.0:
		# The cloak moves over the ship from one end to the other. This finds out when it reaches this part.
		var along := (piece as FcTurret).slot.place().y if piece is FcTurret else piece.position.z
		# At the end, all parts are hidden equally.
		value.w = clampf(value.w + along / (1.24 * model.size.z) * (1.0 - smoothstep(0.92, 1.0, value.w)), 0.0, 1.0)
	elif key == &"row" and _moving and piece in _moving.nodes:
		key = &"set_in"
		value = Vector4(piece.position.x, piece.position.y, piece.position.z, value if piece.basis.is_equal_approx(Basis.IDENTITY) else -1.0)
	piece.set_instance_shader_parameter(key, value)


func cut(mouth: Plane) -> bool:
	_is_cut = mouth.normal != Vector3.ZERO
	show_value(&"mouth", Vector4(mouth.normal.x, mouth.normal.y, mouth.normal.z, mouth.d))
	if _lights:
		_lights.set_instance_shader_parameter(&"mouth", _shown[&"mouth"])
	_wear_thin()
	return true


func light(bright: float, number: int) -> void:
	if not _lights:
		if bright <= 0.0:
			return
		_lights = FcHullLights.new(model)
		_lights.set_instance_shader_parameter(&"mouth", _shown.get(&"mouth", Vector4.ZERO))
		add_child(_lights)
	_lights.burn(bright, number)


func fold(eye: Vector3, by: float, _reach: float) -> void:
	if not _folds:
		_folds = true
		light(0.0, 0)
		_wear_thin()
	for piece: MeshInstance3D in [_hull] + _beside:
		var its := piece.global_transform.affine_inverse() * (global_transform * eye)
		piece.set_instance_shader_parameter(&"folds", Vector4(its.x, its.y, its.z, by / piece.scale.x))


## Uses the shaders that can leave out pixels as long as that is needed.
func _wear_thin() -> void:
	var is_thin := _is_cut or _folds or _hull.material_overlay != null
	if is_thin == _is_thin:
		return
	_is_thin = is_thin
	_dress_all()


## Adds a transparent layer to a cloaked hull. The player's own ship stays visible through it.
func _wear_ghost(cloak: float) -> void:
	if (cloak > 0.0) == (_hull.material_overlay != null):
		return
	for mesh: MeshInstance3D in [_hull] + _standing:
		mesh.material_overlay = ghost_material(is_mine) if cloak > 0.0 else null
	if _moving:
		for mesh in _moving.nodes:
			mesh.material_overlay = ghost_material(is_mine, true) if cloak > 0.0 else null
	_wear_thin()


static func ghost_material(stays: bool, is_moving := false) -> ShaderMaterial:
	var key := [stays, is_moving]
	if not _ghosts.has(key):
		var made := FcViewMaterials.make(preload("shaders/ghost_part.gdshader") if is_moving else preload("shaders/ghost.gdshader"))
		made.set_shader_parameter(&"noise", FcViewMaterials.noise())
		made.set_shader_parameter(&"stays", 1.0 if stays else 0.0)
		_ghosts[key] = made
	return _ghosts[key]


func cast(is_shadow: bool) -> void:
	_hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_shadow \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for piece in _beside:
		piece.cast_shadow = _hull.cast_shadow


func look_at_mount(mount: int) -> FcWeaponLook:
	return _looks[mount] if mount >= 0 and mount < _looks.size() else null


func muzzle_of(mount: int, barrel: int, place: Vector2, way: float, now: float) -> FcMuzzle:
	_fired_at = now
	if mount < 0 or mount >= _mounts.size():
		return FcMuzzle.on(self, on_body(place, model.size.y * 0.25))
	var weapon := _weapons[mount]
	if not weapon or weapon.mouths.is_empty():
		var slot := _mounts[mount].slot
		return FcMuzzle.on(self, on_body(place, slot.at.z + slot.muzzle(barrel).z))
	var found := nearest_mouth(FcMuzzle.on(self, weapon.mouth(barrel), weapon), place, way)
	found.turret.fire(bearing_of(way), now)
	return found


func nearest_mouth(from: FcMuzzle, place: Vector2, way: float) -> FcMuzzle:
	var mount := _weapons.find(from.turret) if from.turret else -1
	if mount < 0 or not _rings.has(_mounts[mount].slot.ring):
		return from
	var there := on_body(place, 0.0)
	var toward := on_body(FcBody.direction(way), 0.0)
	var least := INF
	var found := from
	for i in _mounts.size():
		if not _weapons[i] or _mounts[i].weapon != _mounts[mount].weapon or _mounts[i].slot.ring != _mounts[mount].slot.ring:
			continue
		for mouth in _weapons[i].mouths:
			var short := there - _weapons[i].base.transform * (_weapons[i].transform * mouth)
			var off := Vector2(short.x, short.z).length() + maxf(short.dot(toward), 0.0)       # farther back counts twice, because the shot would cross the ring from there
			if off < least:
				least = off
				found = FcMuzzle.on(self, mouth, _weapons[i])
	return found


func knock(where: Vector3, share: float) -> void:
	_pose.knock(Vector2(where.x / model.size.x, where.z / model.size.z) * 2.0, share)


func spot_at(out: float, angle: float) -> Vector3:
	return Vector3(cos(angle) * out * model.size.x * 0.5, model.size.y * 0.3, sin(angle) * out * model.size.z * 0.5)


## Returns a part that comes off in one piece. [param stands] is its transform on the body.
static func _loose(mesh: Mesh, stands: Transform3D, material: Material, values: Dictionary) -> FcWrecks.FcPart:
	var box := mesh.get_aabb()
	var part := FcWrecks.FcPart.make(mesh, material, stands.translated_local(box.get_center()), box.get_longest_axis_size(), values)
	part.within.origin = -box.get_center()
	return part


func shed(done: float, now: float) -> Array[FcWrecks.FcPart]:
	var parts: Array[FcWrecks.FcPart] = []
	if not _moving:
		return parts
	var fallen := _moving.fall(done, now)
	if fallen.is_empty():
		return parts
	var worn := _dress_of(model.mesh)
	var wreck := model.wreck_material(worn[0] if worn else null)
	var values := {&"paint": _shown[&"paint"], &"tint": _shown[&"tint"], &"hollow": -1.0}
	for i in fallen:
		parts.append(_loose(_moving.nodes[i].mesh, fallen[i], wreck, values))
	for weapon in _standing:
		if weapon.visible and weapon.base and not weapon.base.visible:
			weapon.visible = false
			parts.append(_torn_off(weapon, wreck, values))
	for part in parts:
		part.flutters = FLUTTERS
	return parts


func _torn_off(weapon: FcTurret, material: Material, values: Dictionary) -> FcWrecks.FcPart:
	return FcWrecks.FcPart.make(weapon.mesh, material, global_transform.affine_inverse() * weapon.global_transform, weapon.length, values)


func break_up(share: float) -> Array[FcWrecks.FcPart]:
	var parts: Array[FcWrecks.FcPart] = []
	var worn := _dress_of(model.mesh)
	var wreck := model.wreck_material(worn[0] if worn else null)
	var values := {}
	for key: StringName in [&"paint", &"tint"]:
		values[key] = _shown[key]
	values[&"heat"] = Vector4(0.0, 2.5 + model.size.z * 0.055, 0.0, 0.0)       # depends on the size of the ship; see FcActorView.show_heat
	var unbroken := values.duplicate()
	unbroken[&"hollow"] = -1.0
	if model.is_shell:
		values[&"hollow"] = -2.0
	for piece in model.pieces():
		parts.append(FcWrecks.FcPart.make(piece.mesh, wreck, Transform3D(Basis.IDENTITY, piece.middle), piece.size, values))
		parts[-1].inside = AABB() if model.is_shell else piece.inside
	if model.frame:
		var box := model.frame[0].get_aabb()
		for limb in model.frame:
			box = box.merge(limb.get_aabb())
		var bare := unbroken.duplicate()
		bare[&"hollow"] = 2.0
		parts.append(FcWrecks.FcPart.make(null, null if model.frame[0].surface_get_material(0) else wreck, Transform3D(Basis.IDENTITY, box.get_center()), box.get_longest_axis_size(), bare))
		parts[-1].within.origin = -box.get_center()
		parts[-1].limbs = model.frame
	for i in model.moving.size() if _moving else 0:
		if not model.moving[i].is_large and _moving.nodes[i].visible:
			parts.append(_loose(_moving.nodes[i].mesh, _moving.stood(i), wreck, unbroken))
	for weapon in _standing:
		if weapon.visible and randf() < share:
			parts.append(_torn_off(weapon, wreck, unbroken))
	return parts
