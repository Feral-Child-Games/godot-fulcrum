class_name FcHullModel
extends RefCounted
## Everything that is needed to draw a ship, station, weapon or asteroid. All ships of a class share
## one.
##
## The nose points to +Z, up is +Y and starboard is -X. The middle of the model is at the origin,
## and all sizes are in units.
##
## A thread of [FcModelShelf] creates it. Call [method dress] in the main thread before it is drawn.

## Members that a [FcKeptFile] does not store, because they are only needed while the model is
## created or drawn.
const PASSING: Array[String] = ["pictures", "ether", "whirl", "aura", "is_lost", "bounds", "shape", "shape_out", "surfaces", "loose", "skeleton", "lights", "_wrecks", "_shields", "_is_whole", "_is_dressed", "_lock"]

## Number of cells across (x) and along (y) in which [member beneath] is measured.
const BENEATH := Vector2i(36, 56)

var mesh: Mesh                      ## The hull. [code]null[/code] for a ship that is drawn from [member pictures].
var pictures: FcSpriteSet           ## The pictures of a ship without a model, else [code]null[/code].
var ether: FcEtherModel             ## Set for a ship of glowing gas, see [FcEtherRecord].
var whirl: FcWhirlModel             ## Set for a ship of circling pods, see [FcWhirlRecord].
var is_made_up := false             ## If [code]true[/code], it is a placeholder from [FcHullBuilder].
## If [code]true[/code], the game draws the actor itself. The model only gives the shape of its
## shield.
var is_unseen := false
var lacks := ""                     ## A texture that the file names but that cannot be read, or empty.
var grown := 1.0                    ## Size of the ship relative to its [member pictures].
var size := Vector3.ONE             ## Width, height and length.
## Average share of light that the textures of the hull reflect, from 0 to 1. 0 without textures.
var paint := 0.0
var engines: Array[Vector4] = []    ## Position (x, y, z) and radius (w) of each engine.
## Names of the [FcExhaustRecord] of single engines, by index in [member engines].
var exhausts: Dictionary[int, StringName] = {}
## Meshes of the weapons in the model, by the name of the part. Each has its mount at the origin.
var parts: Dictionary[StringName, Mesh] = {}
## Muzzles of these weapons, relative to the mount.
var mouths: Dictionary[StringName, PackedVector3Array] = {}
var moving: Array[FcMovingParts.FcPart] = [] ## Parts that turn, swing or blink on their own.
## Size of the small parts that disappear when the ship is far away, or 0 if the file marks none.
var gives_way := 0.0
## If [code]true[/code], the file has simpler versions of the hull for a distance.
var has_simpler := false
var slots: Array[FcShipRecord.FcSlot] = [] ## Places for weapons that the file marks.
var windows: Array[Vector4] = []    ## Lit windows, a few in each group: position and width (w) of the light.
var window_tones: Array[Color] = [] ## Colors of these groups, in linear space.
var lights: ArrayMesh               ## The mesh of [FcHullLights], created when it is first needed.
var mouth := Transform3D.IDENTITY   ## Where ships go through a gate. They come out toward +Z.
var mouth_radius := 0.0             ## Radius of that opening, or 0 if the file marks none.
var lamp_port := Vector3.ZERO       ## Position of the lamp, or [constant Vector3.INF] for none.
var lamp_starboard := Vector3.ZERO  ## The same for starboard.
var lamp_stern := Vector3.ZERO      ## The same for the stern.
var surfaces: Array = []            ## Arrays of the hull. Empty once its pieces are made.
## Arrays of its large moving parts at rest, which break with the hull. Empty once its pieces are
## made.
var loose: Array = []
var aura: ShaderMaterial            ## The material of an [FcAura], shared by all ships with this model.
## If [code]true[/code], the hull peels off a metal frame when the ship is destroyed.
var is_shell := false
## The skeleton in the file: for each part a list of surfaces, each with its arrays and its
## material. Empty once the pieces are made.
var skeleton: Array[Array] = []
## The skeleton as meshes, or an [FcHullFrame] if [member is_shell] is [code]true[/code] and the
## file has none. Empty until the pieces are made.
var frame: Array[ArrayMesh] = []
## Set to [code]true[/code] when a ship with this model blows up, so that its pieces are made first.
var is_lost := false
var openings := PackedVector3Array() ## Places on the upper side where fire breaks out, far from each other.
var cracks := PackedVector3Array()  ## The same for light that breaks out, but only near the middle of the hull.
## Creates the boundary from a list of surfaces, see [method FcHullMarks.bounds].
var bounds: Callable = FcHullBoundary.around
## Lowest point of the model in each cell of [constant BENEATH], or [constant @GDScript.INF] where
## there is nothing. Row by row from the stern, each from starboard.
var beneath := PackedFloat32Array()
var _corners := PackedVector3Array() ## Some vertices of the model, see [method corners].
var gun_ends := PackedVector3Array() ## Corners of the boxes around the weapons of the model.
## Geometry of the whole model with its weapons. Empty once the boundary is made.
var shape: Array = []
## The same with the parts that come out for a fight, or empty if there are none.
var shape_out: Array = []


## Returns all meshes of the model.
func _meshes() -> Array:
	return ([mesh] if mesh else []) + parts.values() + moving.map(func(part: FcMovingParts.FcPart) -> Mesh: return part.mesh) + frame


## Prepares the shaders of the model, so that they do not stall the first frame that shows it. Call
## it in the thread that creates the model.
func know() -> void:
	for its: Mesh in _meshes():
		FcRehearsal.know_mesh(its)
	for part in skeleton:
		for surface: Array in part:
			FcRehearsal.know((surface[1] as ShaderMaterial).shader, FcRehearsal.RICH)


## Returns what an [FcCloseUp] of the model needs: pairs of a shader and the format of a surface,
## for [method FcRehearsal.know]. Empty while nothing shows close views.
func seen_close() -> Array[Array]:
	var made: Array[Array] = []
	if FcRehearsal.leaves_out(preload("shaders/hull_close.gdshader")):
		return made
	for its: Mesh in _meshes():
		var worn := FcViewMaterials.beside(its)
		for i in worn.size():
			if FcCloseUp.SHADERS.has(worn[i].shader):
				made.append([FcCloseUp.SHADERS[worn[i].shader], (its as ArrayMesh).surface_get_format(i)])
	return made


## Gives the materials the noise texture, which no file stores. Call it before another thread uses
## the model.
func give_noise() -> void:
	var all: Dictionary[Material, bool] = {}
	for its: Mesh in _meshes():
		for material: ShaderMaterial in FcViewMaterials.beside(its):
			all[material] = true
	for part in skeleton:
		for surface: Array in part:
			all[surface[1]] = true
	for material: ShaderMaterial in all:
		material.set_shader_parameter(&"noise", FcViewMaterials.noise())


## Puts the materials on the meshes. Call it in the main thread before the model is drawn. Further
## calls do nothing.
func dress() -> void:
	if not _is_dressed:
		_is_dressed = true
		_lock.lock()
		var all := _meshes()
		_lock.unlock()
		FcViewMaterials.put_on(all)


## Returns about [param most] vertices of the model and the corners of its weapons, to fit it into a
## picture.
func corners(most := 8000) -> PackedVector3Array:
	if _corners.is_empty():
		keep_corners([mesh.surface_get_arrays(0)])
	return every(_corners, maxi(1, _corners.size() / most)) + gun_ends


## Keeps up to about 8000 vertices for [method corners], because it is slow to read them back from
## the graphics card.
func keep_corners(from: Array) -> void:
	var all := PackedVector3Array()
	for arrays: Array in from:
		all.append_array(arrays[Mesh.ARRAY_VERTEX])
	_corners = every(all, maxi(1, all.size() / 8000))


## Returns every point whose index is a multiple of [param step].
static func every(all: PackedVector3Array, step: int) -> PackedVector3Array:
	if step == 1:
		return all
	var few := PackedVector3Array()
	for i in range(0, all.size(), step):
		few.append(all[i])
	return few


## Fills [member beneath], so that a ship can be set down on something without sinking into it.
## [param all] are the arrays of the whole model. Slow; call it in the thread that creates the
## model.
func feel_beneath(all: Array) -> void:
	const LINES := 3                # per cell and direction
	var faces := PackedVector3Array()
	for arrays: Array in all:
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if arrays[Mesh.ARRAY_INDEX]:
			for i: int in arrays[Mesh.ARRAY_INDEX]:
				faces.append(points[i])
		else:
			faces.append_array(points)
	var skin := TriangleMesh.new()
	skin.create_from_faces(faces)
	beneath.resize(BENEATH.x * BENEATH.y)
	beneath.fill(INF)
	var step := Vector2(size.x, size.z) / Vector2(BENEATH * LINES)
	for z in BENEATH.y * LINES:
		for x in BENEATH.x * LINES:
			var hit := skin.intersect_ray(Vector3((x + 0.5) * step.x - size.x * 0.5, -size.y * 2.0, (z + 0.5) * step.y - size.z * 0.5), Vector3.UP)
			if hit:
				var cell := z / LINES * BENEATH.x + x / LINES
				beneath[cell] = minf(beneath[cell], hit["position"].y)


## Fills [member openings] and [member cracks]. Call it before another thread uses the model.
func find_openings() -> void:
	const TRIED := 420
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var found := PackedVector3Array()
	for i in TRIED:
		var arrays: Array = surfaces[dice.randi() % surfaces.size()]
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var order: Variant = arrays[Mesh.ARRAY_INDEX]
		var t: int = (dice.randi() % (order.size() if order else points.size())) / 3 * 3
		var a := points[order[t] if order else t]
		var b := points[order[t + 1] if order else t + 1]
		var c := points[order[t + 2] if order else t + 2]
		var middle := (a + b + c) / 3.0
		if absf((b - a).cross(c - a).normalized().y) > 0.6:
			found.append(middle)
	# Keep only places that are visible from above.
	var near := size.z * 0.05
	found = PackedVector3Array(Array(found).filter(func(place: Vector3) -> bool:
		if absf(place.z) > size.z * 0.40:
			return false
		for other in found:
			if other.y > place.y + size.y * 0.06 and absf(other.x - place.x) < near and absf(other.z - place.z) < near:
				return false
		return true))
	openings = _far_apart(found)
	cracks = _far_apart(PackedVector3Array(Array(found).filter(func(place: Vector3) -> bool:
		return Vector2(place.x / size.x, place.z / size.z).length() < 0.27)))


## Returns up to 8 of the places, as far from each other as possible.
static func _far_apart(found: PackedVector3Array) -> PackedVector3Array:
	const KEPT := 8
	var chosen := PackedVector3Array()
	while found and chosen.size() < KEPT:
		var best := found[0]
		var farthest := -1.0
		for place in found if chosen else PackedVector3Array():
			var away := INF
			for other in chosen:
				away = minf(away, place.distance_squared_to(other))
			if away > farthest:
				farthest = away
				best = place
		chosen.append(best)
	return chosen


## Returns the place from which the light of the ship comes: the part [code]part_heart[/code] of its
## model, or else its middle.
func eye() -> Vector3:
	for part in moving:
		if part.name == "part_heart":
			return part.place.origin
	return Vector3.ZERO


## Returns the distance from a point to the farthest end of the model.
func reach_from(place: Vector3) -> float:
	var boxes: Array[AABB] = [mesh.get_aabb() if mesh else AABB(size * -0.5, size)]
	for part in moving:
		boxes.append(part.place * part.mesh.get_aabb())
	var far := 0.0
	for box in boxes:
		for i in 8:
			far = maxf(far, box.get_endpoint(i).distance_to(place))
	return far


## Returns a place on the hull. The same number always gives the same place.
func socket(number: int) -> Vector3:
	if openings:
		return openings[number % openings.size()]
	if pictures and not pictures.solid.is_empty():
		var place := pictures.solid[(number * 37 + 11) % pictures.solid.size()]
		return Vector3(place.x * grown, 1.0, place.y * grown)
	var a := fposmod(number * 0.618034 + 0.31, 1.0) - 0.5
	var b := fposmod(number * 0.414214 + 0.77, 1.0) - 0.5
	return Vector3(b * size.x * 0.55, size.y * 0.3, a * size.z * 0.8)


## Creates the boundary. Slow; call it in another thread.
func work_out_boundary() -> void:
	var close: FcHullBoundary = bounds.call(shape if shape else surfaces)
	var wide: FcHullBoundary = bounds.call(shape_out) if shape_out else null
	shape = []
	shape_out = []
	_lock.lock()
	_boundary = close
	_boundary_out = wide
	_lock.unlock()


## Creates the pieces of the hull for when it is destroyed, and the boundary. Slow; call it in
## another thread.
func work_out_pieces(seed_value: int) -> void:
	var is_urgent := is_lost        # then the pieces are needed before the shield
	if not is_urgent:
		work_out_boundary()
	var made := FcShellPlates.pieces_of(surfaces + loose, size, seed_value) if is_shell else FcBreakage.pieces_of(surfaces + loose, size, seed_value)
	var inner: Array[ArrayMesh] = []
	for part in skeleton:
		var bones := ImporterMesh.new()
		var worn: Array[ShaderMaterial] = []
		for surface: Array in part:
			bones.add_surface(Mesh.PRIMITIVE_TRIANGLES, surface[0])
			worn.append(surface[1])
		bones.generate_lods(FcModelReader.MERGE, FcModelReader.SPLIT, [])
		inner.append(bones.get_mesh())
		FcViewMaterials.lay_beside(inner[-1], worn)
	if is_shell and not inner:
		inner = FcHullFrame.of(surfaces, size, seed_value)
	_lock.lock()
	frame = inner
	_pieces = made
	_is_whole = false
	_lock.unlock()
	if is_urgent:
		work_out_boundary()
	surfaces = []
	loose = []
	skeleton = []


## Returns [code]true[/code] while the pieces still have to be made.
func is_whole() -> bool:
	_lock.lock()
	var found := _is_whole
	_lock.unlock()
	return found


## Marks the model as one whose pieces still have to be made. Call it before another thread uses the
## model.
func keep_whole() -> void:
	_is_whole = true


## Returns the pieces of the hull, or an empty array until they are made. Also puts the materials on
## [member frame], so call it in the main thread.
func pieces() -> Array[FcBreakage.FcPiece]:
	_lock.lock()
	var made := _pieces
	var inner := frame
	_lock.unlock()
	FcViewMaterials.put_on(inner)
	return made


## Returns the surface on which the shield lies, or [code]null[/code] until it is made. With
## [param is_out], it includes the parts that come out for a fight.
func boundary(is_out := false) -> FcHullBoundary:
	_lock.lock()
	var made := _boundary_out if is_out and _boundary_out else _boundary
	_lock.unlock()
	return made


## Returns the [method boundary] as a mesh, or [code]null[/code] until it is made.
func shield(is_out := false) -> ArrayMesh:
	var from := boundary(is_out)
	if not _shields.has(from) and from and not from.points.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = from.points
		arrays[Mesh.ARRAY_NORMAL] = from.normals
		arrays[Mesh.ARRAY_TEX_UV] = from.marks
		arrays[Mesh.ARRAY_INDEX] = from.order
		_shields[from] = ArrayMesh.new()
		_shields[from].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _shields.get(from)


## Materials for wrecks, by the material of the ship.
var _wrecks: Dictionary[ShaderMaterial, ShaderMaterial] = {}
var _boundary: FcHullBoundary
var _boundary_out: FcHullBoundary   ## With the parts that come out for a fight, or [code]null[/code].
## Mesh for each boundary, see [method shield].
var _shields: Dictionary[FcHullBoundary, ArrayMesh] = {}
var _pieces: Array[FcBreakage.FcPiece] = []
var _is_whole := false              ## See [method is_whole].
var _is_dressed := false            ## If [code]true[/code], [method dress] has been called.
var _lock := Mutex.new()            ## Guards what one thread creates and another reads.


## Returns the material for the pieces of a wreck. [param worn] is the material that the ship had
## instead of that of the model, or [code]null[/code].
func wreck_material(worn: ShaderMaterial = null) -> ShaderMaterial:
	var own := worn if worn or not mesh.get_surface_count() else mesh.surface_get_material(0) as ShaderMaterial
	if not _wrecks.has(own):
		var has_finish := FcHullFinish.is_on(own)
		var made := FcViewMaterials.make(preload("shaders/wreck_finish.gdshader") if has_finish else preload("shaders/wreck.gdshader"))
		made.set_shader_parameter(&"noise", FcViewMaterials.noise())
		if own:
			for key: StringName in [&"has_picture", &"picture", &"base", &"has_surface", &"normals", &"surface", &"hollows", &"lights", &"finish", &"sheen"]:
				made.set_shader_parameter(key, own.get_shader_parameter(key))
			for key in FcHullFinish.SAID if has_finish else []:
				made.set_shader_parameter(key, own.get_shader_parameter(key))
		_wrecks[own] = made
	return _wrecks[own]
