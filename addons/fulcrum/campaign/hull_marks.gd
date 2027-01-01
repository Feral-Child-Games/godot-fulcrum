class_name FcHullMarks
extends RefCounted
## What the names of the nodes in a ship's model mean, such as slots and engines. Reads only the
## JSON part of the file, so the simulation knows the same slots as the view without loading
## geometry. [FcModelReader] adds the geometry.
## [codeblock lang=text]
## turret_1, gun_1, missile_1  Mesh of a weapon. It turns around its origin, and its barrels
##                             point to +Z. An empty child muzzle_1 marks the end of each.
## gun_1, missile_1, bay_1     Empty at a muzzle or hatch of the hull itself. With
##                             "built_in": false in its extras, a weapon model is added there.
## mount_1                     Either of these, for a mount kind of the campaign.
## ring_1                      Mesh that turns as a whole, with the slots below it.
## engine_1                    Empty in a nozzle. Extras: radius, in the units of the file,
##                             and exhaust, the id of an exhaust.
## lamp_port, lamp_star,       Empty at a running lamp.
## lamp_stern
## part_1                      Mesh that moves by itself, see FcPartMove. Can carry weapons.
## shield                      Mesh with the shape of the shield. It is not drawn.
## skeleton                    Mesh that is left when the ship is destroyed. skeleton_1 and
##                             so on are its limbs, in the order in which they come apart.
## mouth                       Empty in the opening of a gate, with +Z the way ships come
##                             out. Extras: radius, in the units of the file.
## [/codeblock]
## The extras of a slot can set [code]kind[/code], [code]size[/code] (S, M or L),
## [code]facing[/code], [code]arc[/code], [code]built_in[/code], [code]made_for[/code],
## [code]group[/code], [code]spins[/code] and [code]on[/code]; see [FcActorRecord.FcSlot]. Names
## must be unique.
##
## All other meshes are the hull. If a model has nothing but weapons and [code]part_[/code] meshes,
## the latter are the hull too. A model without any of these names also works.
##
## The vertices of a skeleton have their own data:
## [codeblock lang=text]
## COLOR_0     color, multiplied by that of the material; alpha is how exposed the point is
## TEXCOORD_0  how much light is left, and how far the point springs open, both from 0 to 1
## TEXCOORD_1  half the thickness at the point, and the greatest in this limb
## TANGENT     direction outward from the middle
## [/codeblock]

const KINDS: Dictionary[String, StringName] = {
	"gun": &"gun", "turret": &"turret", "missile": &"launcher", "bay": &"bay", "mount": &"gun",
}

## Transform from the file to the game: in units, with the nose along +Z and the middle at zero.
var place := Transform3D.IDENTITY
var size := Vector3.ONE             ## Width, height and length in units.
var hull: Array[FcGlbFile.FcPart] = []  ## The meshes of the hull.
## The weapons and rings of the model, by name.
var parts: Dictionary[StringName, FcGlbFile.FcPart] = {}
var slots: Array[FcShipRecord.FcSlot] = []
var shields: Array[FcGlbFile.FcPart] = []       ## The meshes with the shape of the shield.
var skeleton: Array[FcGlbFile.FcPart] = []  ## The meshes that are left when the ship is destroyed.
var rings: Array[FcShipRecord.FcSlot] = []
## Parts that move by themselves. They do not count for [member size].
var moving: Array[FcGlbFile.FcPart] = []
var engines: Array[Vector4] = []    ## Position (x, y, z) and radius (w) of each nozzle, in units.
## Exhausts that the model sets, by index in [member engines].
var exhausts: Dictionary[int, StringName] = {}
var lamps: Dictionary[String, Vector3] = {}  ## Positions of the running lamps, by name.
var mouth := Transform3D.IDENTITY           ## Opening of a gate, with +Z the way ships come out.
var mouth_radius := 0.0                     ## Radius of that opening in units. 0 if there is none.


## Reads the marks of a model. [param settings] is the JSON file beside it, with [code]yaw[/code] in
## degrees, [code]scale[/code], [code]offset[/code] and [code]points[/code] by name. The model is
## scaled to [param length] in units, or keeps the units of the file if that is 0.
static func read(file: FcGlbFile, settings: Dictionary, length: float) -> FcHullMarks:
	var made := FcHullMarks.new()
	var moves_whole := length > 0.0 and not file.parts.any(func(part: FcGlbFile.FcPart) -> bool:
		return not moves_by_itself(part) and not KINDS.has(_kind_of(part.name)) and is_seen(part, file))
	var turned := Transform3D(Basis(Vector3.UP, deg_to_rad(settings.get("yaw", 0.0))), Vector3.ZERO)
	var box := AABB()
	var spots: Dictionary[String, FcGlbFile.FcPart] = {}
	for part in file.parts:
		if part.mesh >= 0 and _kind_of(part.name) == "shield":
			made.shields.append(part)
		elif part.mesh >= 0 and _kind_of(part.name) == "skeleton":
			made.skeleton.append(part)
		elif moves_by_itself(part) and not moves_whole:
			made.moving.append(part)
		elif part.mesh >= 0:
			var own := file.box_of(part.mesh, turned * part.place)
			box = box.merge(own) if box.has_surface() else own
			if KINDS.has(_kind_of(part.name)) or _kind_of(part.name) == "ring":
				made.parts[StringName(part.name)] = part
				if _kind_of(part.name) == "ring":
					made.rings.append(_ring_of(part))
				else:
					spots[part.name] = part
			else:
				made.hull.append(part)
		elif not _is_on_part(part):
			spots[part.name] = part
	var points: Dictionary = settings.get("points", {})
	for name: String in points:
		var point := FcGlbFile.FcPart.new()
		point.name = name.to_lower()
		point.place.origin = vector(points[name])
		spots[point.name] = point
	var fit := float(settings.get("scale", 1.0))
	if length > 0.0:
		fit *= length / maxf(maxf(box.size.x, box.size.z), 0.001)
	made.size = box.size * fit
	made.place = Transform3D(Basis.from_scale(Vector3.ONE * fit), (vector(settings.get("offset")) - box.get_center()) * fit) * turned
	for ring in made.rings:
		ring.at = swap(made.place * made.parts[ring.part].place.origin)
	for name in spots:
		made._mark(name, spots[name], file, fit)
	return made


## Returns [code]true[/code] if a part has a visible size.
static func is_seen(part: FcGlbFile.FcPart, file: FcGlbFile) -> bool:
	var size := file.box_of(part.mesh, part.place).size if is_shown(part) else Vector3.ZERO
	return size.x > 0.0 or size.z > 0.0


## Returns [code]true[/code] if a part is drawn on an undamaged ship, so not for a shield or
## skeleton.
static func is_shown(part: FcGlbFile.FcPart) -> bool:
	return part.mesh >= 0 and _kind_of(part.name) not in ["shield", "skeleton"]


## Returns [code]true[/code] if a part is kept apart from the hull because it moves or blinks by
## itself, or is below a part that does.
static func moves_by_itself(part: FcGlbFile.FcPart) -> bool:
	return part.mesh >= 0 and not KINDS.has(_kind_of(part.name)) and (_kind_of(part.name) == "part" or part.extras.has("move") or part.extras.has("light") or carrier_of(part) != "")


## Returns the name of the moving part that carries this one, or an empty string.
static func carrier_of(part: FcGlbFile.FcPart) -> String:
	return part.above.name if part.above and moves_by_itself(part.above) else ""


static func _ring_of(part: FcGlbFile.FcPart) -> FcShipRecord.FcSlot:
	var ring := FcShipRecord.FcSlot.new()
	ring.part = StringName(part.name)
	ring.facing = part.extras.get("facing", 0.0)
	ring.arc = part.extras.get("arc", 180.0)
	ring.circles = part.extras.get("circles", 0.0)
	return ring


## Sets the slots and rings of a ship from its model. [param length] is that of the ship in units.
static func give_slots(ship: FcActorRecord, length: float) -> void:
	var marks := read(FcGlbFile.look_into(ship.model), _beside(ship.model), length)
	ship.slots = marks.slots
	ship.rings = marks.rings
	for slot in marks.slots:
		marks._bring_out(slot, ship.moves)


## Sets the outline of a ship from its model. If the JSON file beside the model has an outline that
## was made for the same version of the model, it is used, which is faster.
static func give_outline(ship: FcActorRecord, length: float) -> void:
	var said := _beside(ship.model)
	var shares: Array = said.get("outline", []) if said.get("outline_of", 0) == _size_on_disk(ship.model) else outline_of(ship.model)
	ship.outline_is_from_model = true
	for share: Array in shares:
		ship.outline.append(Vector2(share[0], share[1]) * length)


## Returns the outline of a model's shield. Each point is an array of right and forward, as shares
## of the length.
static func outline_of(path: String) -> Array:
	var file := FcModelChecks.open(path, [], true)
	if not file:
		return []
	const LONG := 100.0
	var said := _beside(path)
	return Array(_boundary(read(file, said, LONG), file, said).outline).map(func(at: Vector2) -> Array:
		return [snappedf(-at.x / LONG, 0.0001), snappedf(at.y / LONG, 0.0001)])


static func _boundary(marks: FcHullMarks, file: FcGlbFile, said: Dictionary) -> FcHullBoundary:
	return marks.bounds(said).call(marks.shape(file))


## Returns the triangles of a ship's hull with all its parts, three points for each. The hull is
## simplified as long as it differs by at most [param most] units. Returns an empty array if the
## file cannot be read. Takes up to a second, so call it on a worker thread.
static func solid(path: String, length: float, most: float) -> PackedVector3Array:
	var file := FcModelChecks.open(path, [], true)
	var all := PackedVector3Array()
	if not file:
		return all
	var marks := read(file, _beside(path), length)
	var scale := marks.place.basis.x.length()
	var verts := PackedVector3Array()
	var idxs := PackedInt32Array()
	var all_thinned := true
	for part: FcGlbFile.FcPart in marks.hull + marks.moving + marks.parts.values():
		for surface: Dictionary in file.surfaces(part.mesh):
			var pts := (marks.place * part.place) * file.points_of(surface)
			var base := verts.size()
			verts.append_array(pts)
			var order := file._whole_numbers(surface["indices"]) if surface.has("indices") else PackedInt32Array(range(pts.size()))
			var simpler := file.simpler_in(surface)
			if simpler.is_empty():
				all_thinned = false
			else:
				var best := 0.0
				for step_lod: Array in simpler:
					var sz := float(step_lod[0]) * scale
					if sz <= most and sz >= best:
						best = sz
						order = file._whole_numbers(step_lod[1])
			order.resize(order.size() / 3 * 3)
			order.reverse()
			if base == 0:
				idxs.append_array(order)
			else:
				var old := idxs.size()
				idxs.resize(old + order.size())
				for j in order.size():
					idxs[old + j] = order[j] + base
	if idxs.is_empty():
		return all
	if not all_thinned:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_INDEX] = idxs
		var tool := SurfaceTool.new()
		tool.create_from_arrays(arrays)
		tool.generate_normals()
		var made := ImporterMesh.new()
		made.add_surface(Mesh.PRIMITIVE_TRIANGLES, tool.commit_to_arrays())
		made.generate_lods(60.0, 25.0, [])
		verts = made.get_surface_arrays(0)[Mesh.ARRAY_VERTEX]
		idxs = made.get_surface_arrays(0)[Mesh.ARRAY_INDEX]
		for i in made.get_surface_lod_count(0):
			if made.get_surface_lod_size(0, i) <= most:
				idxs = made.get_surface_lod_indices(0, i)
	all.resize(idxs.size())
	for j in idxs.size():
		all[j] = verts[idxs[j]]
	return all


## Returns the settings in the JSON file beside a model, or an empty dictionary.
static func _beside(path: String) -> Dictionary:
	var beside := path.get_basename() + ".json"
	var said: Variant = JSON.parse_string(FileAccess.get_file_as_string(beside)) if FileAccess.file_exists(beside) else null
	return said if said is Dictionary and not FcMedia.settings_problem(said) else {}


static func _size_on_disk(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_length() if file else 0


## Returns the function that makes the [FcHullBoundary] of the shield from the arrays of
## [method shape]. It uses the outline [param drawn] if there is one, else the shield meshes of the
## model, else it wraps the hull and its guns. [code]shield_off[/code] in [param settings] is the
## distance from the hull as a share of the ship's length, or [code]"none"[/code] for a shield
## without a shape that only lights up the hull.
func bounds(settings: Dictionary, drawn := PackedVector2Array()) -> Callable:
	if drawn.size() > 2:
		return func(surfaces: Array) -> FcHullBoundary: return FcHullBoundary.around([_upright(drawn, surfaces)], 0.0, true)
	var off: Variant = settings.get("shield_off", -1.0)
	if off is String:
		return func(_surfaces: Array) -> FcHullBoundary: return FcHullBoundary.new()
	return FcHullBoundary.around.bind(float(off) * maxf(size.x, size.z), not shields.is_empty())


## Returns mesh arrays of the top and bottom faces of an outline, at the greatest and lowest height
## of the hull.
static func _upright(drawn: PackedVector2Array, surfaces: Array) -> Array:
	var low := INF
	var high := -INF
	for arrays: Array in surfaces:
		for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			low = minf(low, point.y)
			high = maxf(high, point.y)
	var points := PackedVector3Array()
	var order := PackedInt32Array()
	for y: float in [low, high]:
		for corner in Geometry2D.triangulate_polygon(drawn):
			order.append(points.size() + corner)
		for at in drawn:
			points.append(Vector3(-at.x, y, at.y))
	return bare([points, null, null, null, null, null, null, null, null, null, null, null, order])


## Returns the geometry as mesh arrays, with turrets and rings turned to eight directions. With
## [param in_a_fight], moving parts are where they are in a fight, by the fields of the campaign in
## [param said]. Needs a file that was opened with its geometry.
func shape(file: FcGlbFile, in_a_fight := false, said := {}) -> Array:
	var all := []
	for part in shields if shields else hull + moving:
		var stands := (_gone_in_a_fight(part.name, said) if in_a_fight and part in moving else Transform3D.IDENTITY) * place * part.place
		for surface: Dictionary in file.surfaces(part.mesh):
			all.append(bare(file.arrays_of(surface, stands)))
	for name in parts if shields.is_empty() else {}:
		var part: FcGlbFile.FcPart = parts[name]
		var stands := place * part.place.origin
		var turns := 1 if _kind_of(name) == "gun" or _kind_of(name) == "missile" else 8
		for surface: Dictionary in file.surfaces(part.mesh):
			var points: PackedVector3Array = file.arrays_of(surface, Transform3D(Basis.IDENTITY, -stands) * place * part.place)[Mesh.ARRAY_VERTEX]
			for turn in turns:
				all.append(bare([Transform3D(Basis(Vector3.UP, TAU * turn / turns), stands) * points]))
	return all


## Returns mesh arrays with only the points and indices.
static func bare(arrays: Array) -> Array:
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	made[Mesh.ARRAY_VERTEX] = arrays[Mesh.ARRAY_VERTEX]
	made[Mesh.ARRAY_INDEX] = arrays[Mesh.ARRAY_INDEX] if arrays.size() == Mesh.ARRAY_MAX else null
	return made


func _mark(name: String, part: FcGlbFile.FcPart, file: FcGlbFile, fit: float) -> void:
	var at := place * part.place.origin
	var kind := _kind_of(name)
	if kind == "engine":
		if part.extras.has("exhaust"):
			exhausts[engines.size()] = StringName(str(part.extras["exhaust"]))
		engines.append(Vector4(at.x, at.y, at.z,
				float(part.extras["radius"]) * part.place.basis.x.length() * fit if part.extras.has("radius") else size.x * 0.08))
	elif kind == "lamp":
		lamps[name] = at
	elif kind == "mouth":
		mouth = (place * part.place).orthonormalized()
		mouth_radius = float(part.extras.get("radius", 0.0)) * part.place.basis.x.length() * fit
	elif KINDS.has(kind):
		var slot := FcShipRecord.FcSlot.new()
		slot.kind = StringName(part.extras.get("kind", KINDS[kind]))
		slot.at = swap(at)
		slot.built_in = part.extras.get("built_in", part.mesh < 0)
		slot.made_for = StringName(part.extras.get("made_for", ""))
		slot.group = StringName(part.extras.get("group", ""))
		slot.spins = part.extras.get("spins", 0.0)
		slot.facing = part.extras.get("facing", 180.0 if kind == "turret" and at.z < -absf(at.x) * 0.5 else 0.0)
		slot.arc = part.extras.get("arc", 180.0)
		slot.size = _size_of(part.extras)
		if part.mesh >= 0:
			slot.part = StringName(name)
			for other in file.parts:
				if other.above == part and _kind_of(other.name) == "muzzle":
					slot.muzzles.append(swap(place * other.place.origin - at))
			if slot.muzzles.is_empty():
				var box := file.box_of(part.mesh, place * part.place)
				slot.muzzles.append(swap(Vector3(box.get_center().x, box.get_center().y, box.end.z) - at))
		slot.on = StringName(part.extras.get("on", carrier_of(part)))
		for ring in rings:
			if ring.part == (slot.on if slot.on else StringName(part.above.name if part.above else "")):
				slot.ring = ring
				slot.on = ring.part
				slot.at -= ring.at
				slot.facing = part.extras.get("facing", 0.0)
				slot.arc = part.extras.get("arc", 0.0)          # fixed to it, unless it says otherwise
		slots.append(slot)


## Returns [code]true[/code] if the shape changes in a fight, because firing moves a part. Always
## [code]false[/code] if the model has shield meshes.
func opens(said: Dictionary) -> bool:
	return shields.is_empty() and moving.any(func(part: FcGlbFile.FcPart) -> bool:
		return FcPartMove.of(part.name, part.extras, carrier_of(part), said, size.z).comes_out())


## Moves a slot on a moving part to where it is in a fight.
func _bring_out(slot: FcShipRecord.FcSlot, said: Dictionary) -> void:
	var gone := _gone_in_a_fight(slot.on, said)
	slot.at = swap(gone * swap(slot.at))
	slot.facing -= rad_to_deg(gone.basis.get_euler().y)


## Returns how a part has moved in a fight, together with the parts that carry it.
func _gone_in_a_fight(on: String, said: Dictionary) -> Transform3D:
	var gone := Transform3D.IDENTITY
	for step in 3:
		for part in moving:
			if part.name == on:
				var way := FcPartMove.of(part.name, part.extras, carrier_of(part), said, size.z)
				gone = way.carry((place * part.place).orthonormalized(), way.in_a_fight()) * gone
				on = way.on
				break
	return gone


## Returns the size that the extras set, or the one that suits the length of the ship.
func _size_of(extras: Dictionary) -> FcShipRecord.SlotSize:
	var said := "SML".find(String(extras.get("size", "")).left(1).to_upper()) if extras.get("size") else -1
	return said as FcShipRecord.SlotSize if said >= 0 else FcShipRecord.size_for(maxf(size.x, size.z))


## Converts a point between the axes of a model (left, up, forward) and those of a slot (right,
## forward, up), either way.
static func swap(point: Vector3) -> Vector3:
	return Vector3(-point.x, point.z, point.y)


## Returns the kind of a part from its name: [code]turret[/code] for [code]turret_12[/code].
static func _kind_of(name: String) -> String:
	return name.get_slice("_", 0).rstrip("0123456789.")


static func _is_on_part(part: FcGlbFile.FcPart) -> bool:
	return part.above and (part.above.mesh >= 0 and KINDS.has(_kind_of(part.above.name)) or _is_on_part(part.above))


## Returns a list of three numbers as a vector, or zero for anything else.
static func vector(value: Variant) -> Vector3:
	return Vector3(value[0], value[1], value[2]) if value is Array and value.size() == 3 else Vector3.ZERO
