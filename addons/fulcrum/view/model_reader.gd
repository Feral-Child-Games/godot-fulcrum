class_name FcModelReader
extends RefCounted
## Creates a [FcHullModel] from a [code].glb[/code] file, scaled to the length of the ship.
## [FcHullMarks] describes what the names in the file mean.
##
## Of a material, it uses the colors, normals, roughness, metal, occlusion and emission, and the
## extension [code]KHR_materials_sheen[/code] for light at the edges. A material with the alpha mode
## [code]BLEND[/code] is glass, but parts that move on their own are never transparent. The emission
## of a material whose name starts with [code]engine[/code] follows the thrust.
##
## It runs in a thread of [FcModelShelf].

const MERGE := 60.0                 ## First argument of [method ImporterMesh.generate_lods], in degrees.
const SPLIT := 25.0                 ## Its second argument.
## Textures of a material: their names in the shader and in the file.
const SLOTS: Dictionary[StringName, String] = {
	&"picture": "baseColorTexture", &"surface": "metallicRoughnessTexture", &"normals": "normalTexture", &"hollows": "occlusionTexture", &"lights": "emissiveTexture",
}
const MOST_WINDOWS := 24            ## Most groups of lit windows on a hull.

var _file: FcGlbFile
var _is_small := false              ## If [code]true[/code], large textures are halved.
var _images: Array[Image] = []      ## The pictures in the file, with mipmaps.
var _pictures: Array[Texture2D] = [] ## The same as textures, created when they are first used.
## The materials created so far, by the entry in the file.
var _materials: Dictionary[Dictionary, ShaderMaterial] = {}
## The same for parts that move on their own.
var _moving_materials: Dictionary[Dictionary, ShaderMaterial] = {}
var _finishes: Dictionary[StringName, FcFinishRecord] = {}
var _fit := 1.0                     ## Size of the model relative to the file.
var _gives_way := 0.0               ## See [member FcHullModel.gives_way].
var _painted := Vector2.ZERO        ## Light that the textures reflect, times area (x), and that area (y).
var _lacks := ""                    ## See [member FcHullModel.lacks].
## If [code]true[/code], the model is only stored, and its textures do not go to the graphics card.
var _is_for_file := false


## Returns the model in a file. [param length] is in units; 0 keeps the size in the file.
## [param settings] is the content of the [code].json[/code] file beside it, with the outline and
## moves of the campaign added, see [FcModelOrder]. [param finishes] are those of the campaign, by
## id. With [param is_for_file], its textures do not go to the graphics card.
static func read(file: FcGlbFile, length: float, settings: Dictionary, is_small: bool,
		finishes: Dictionary[StringName, FcFinishRecord] = {}, is_for_file := false) -> FcHullModel:
	var reader := FcModelReader.new()
	reader._file = file
	reader._is_small = is_small
	reader._finishes = finishes
	reader._is_for_file = is_for_file
	reader._open_pictures()
	return reader._build(length, settings)


## Returns a model that only has its size and [member FcHullModel.beneath], with all weapons and
## moving parts counted.
static func read_beneath(file: FcGlbFile, length: float, settings: Dictionary) -> FcHullModel:
	var marks := FcHullMarks.read(file, settings, length)
	var all := []
	for part: FcGlbFile.FcPart in marks.hull + marks.moving + marks.parts.values():
		for surface: Dictionary in file.surfaces(part.mesh):
			all.append(FcHullMarks.bare(file.arrays_of(surface, marks.place * part.place)))
	var made := FcHullModel.new()
	made.size = marks.size
	made.feel_beneath(all)
	return made


func _build(length: float, settings: Dictionary) -> FcHullModel:
	var marks := FcHullMarks.read(_file, settings, length)
	_fit = marks.place.basis.x.length()
	var made := FcHullModel.new()
	made.size = marks.size
	made.mesh = _melt(marks.hull, marks.place, made.surfaces)
	made.paint = _painted.x / maxf(_painted.y, 0.001)
	_find_windows(made, marks.hull, marks.place)
	if made.surfaces:
		made.find_openings()
	var said: Dictionary = settings.get("moves", {})
	made.shape = marks.shape(_file)
	made.keep_corners(made.surfaces if made.surfaces else made.shape)       # a model can consist of a ring and weapons only
	if marks.opens(said) and not settings.get("drawn_outline"):
		made.shape_out = marks.shape(_file, true, said)
	made.bounds = marks.bounds(settings, settings.get("drawn_outline", PackedVector2Array()))
	made.moving = _moving(marks.moving, marks.place)
	for part in marks.skeleton:
		made.skeleton.append(_bones(part, marks.place * part.place))
	for i in made.moving.size():
		var part := marks.moving[i]
		made.moving[i].is_large = made.moving[i].mesh.get_aabb().get_longest_axis_size() > made.size.z * 0.8
		for surface: Dictionary in _file.surfaces(part.mesh) if made.moving[i].is_large else [] as Array[Dictionary]:
			made.loose.append(_arrays_of(surface, _file.material_of(surface), marks.place * part.place))
	for name in marks.parts:
		var part := marks.parts[name]
		made.parts[name] = _melt([part], Transform3D(Basis.IDENTITY, -(marks.place * part.place.origin)) * marks.place)
		for i in 8:
			made.gun_ends.append(marks.place * part.place.origin + made.parts[name].get_aabb().get_endpoint(i))
	for slot in marks.slots:
		if slot.part:
			made.mouths[slot.part] = PackedVector3Array(Array(slot.muzzles).map(FcHullMarks.swap))
	made.lacks = _lacks
	made.engines = marks.engines
	made.slots = marks.slots
	made.has_simpler = marks.hull.any(func(part: FcGlbFile.FcPart) -> bool:
		return _file.surfaces(part.mesh).any(func(its: Dictionary) -> bool: return not _file.simpler_in(its).is_empty()))
	made.gives_way = _gives_way
	made.exhausts = marks.exhausts
	made.mouth = marks.mouth
	made.mouth_radius = marks.mouth_radius
	var half := made.size * 0.5
	if made.engines.is_empty():
		made.engines.append(Vector4(0.0, 0.0, -half.z, made.size.x * 0.12))
	made.lamp_port = marks.lamps.get("lamp_port", Vector3.INF)        # no lamp where the model marks none
	made.lamp_starboard = marks.lamps.get("lamp_star", Vector3.INF)
	made.lamp_stern = marks.lamps.get("lamp_stern", Vector3.INF)
	return made


## Returns the surfaces of a part of the skeleton, each with its arrays and its material.
func _bones(part: FcGlbFile.FcPart, place: Transform3D) -> Array[Array]:
	var made: Array[Array] = []
	for surface: Dictionary in _file.surfaces(part.mesh):
		var from := _file.material_of(surface)
		var arrays := _arrays_of(surface, {}, place, true)
		if arrays[Mesh.ARRAY_TANGENT] == null:
			arrays[Mesh.ARRAY_TEX_UV2] = null
		elif arrays[Mesh.ARRAY_TEX_UV2] != null:
			arrays[Mesh.ARRAY_TEX_UV2] = Transform2D(0.0, Vector2.ONE * place.basis.x.length(), 0.0, Vector2.ZERO) * (arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array)
		for left_out: Array in [[Mesh.ARRAY_COLOR, PackedColorArray(), Color.WHITE], [Mesh.ARRAY_TEX_UV, PackedVector2Array(), Vector2.ZERO], [Mesh.ARRAY_TEX_UV2, PackedVector2Array(), Vector2.ZERO]]:
			if arrays[left_out[0]] == null:
				left_out[1].resize(arrays[Mesh.ARRAY_VERTEX].size())
				left_out[1].fill(left_out[2])
				arrays[left_out[0]] = left_out[1]
		var paint: Dictionary = from.get("pbrMetallicRoughness", {})
		var base: Array = paint.get("baseColorFactor", [1.0, 1.0, 1.0, 1.0])
		var material := FcViewMaterials.make(preload("shaders/skeleton.gdshader"))
		material.set_shader_parameter(&"base", Color(base[0], base[1], base[2]).linear_to_srgb())
		material.set_shader_parameter(&"finish", Vector4(paint.get("roughnessFactor", 1.0), paint.get("metallicFactor", 1.0), 1.0, 1.0))
		_set_sheen(material, from)
		made.append([arrays, material])
	return made


## Returns the parts that move on their own. Parts with the same shape and size share a mesh.
func _moving(parts: Array[FcGlbFile.FcPart], place: Transform3D) -> Array[FcMovingParts.FcPart]:
	var made: Array[FcMovingParts.FcPart] = []
	var shapes: Dictionary[Array, Mesh] = {}
	for part in parts:
		var where := place * part.place
		var size := where.basis.get_scale()
		var shape := [part.mesh, size.snappedf(0.001)]
		if not shapes.has(shape):
			shapes[shape] = _melt([part], Transform3D(Basis.from_scale(size), Vector3.ZERO) * part.place.affine_inverse(), [], true)
		var own := FcMovingParts.FcPart.new()
		own.name = part.name
		own.mesh = shapes[shape]
		own.place = where.orthonormalized()
		own.extras = part.extras
		own.on = FcHullMarks.carrier_of(part)
		made.append(own)
	return made


## Returns the arrays of a surface. Normals are added if the file has none, and tangents if the
## material needs them.
func _arrays_of(surface: Dictionary, from: Dictionary, place: Transform3D, is_whole := false) -> Array:
	var arrays := _file.arrays_of(surface, place, is_whole)
	var needs_ways: bool = from.has("normalTexture") and arrays[Mesh.ARRAY_TANGENT] == null and arrays[Mesh.ARRAY_TEX_UV] != null
	if arrays[Mesh.ARRAY_NORMAL] != null and not needs_ways:
		return arrays
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	if arrays[Mesh.ARRAY_NORMAL] == null:
		tool.generate_normals()
	if needs_ways:
		tool.generate_tangents()
	return tool.commit_to_arrays()


## Joins parts into one mesh, in which each surface has a material of its own. The arrays are also
## added to [param keep], except those of glass and rifts.
func _melt(parts: Array[FcGlbFile.FcPart], place: Transform3D, keep: Array = [], is_moving := false) -> ArrayMesh:
	var plain := ImporterMesh.new()             # what can be simplified
	var worn: Array[ShaderMaterial] = []
	var as_is: Array[Array] = []                # what cannot: lamps and windows, and surfaces that bring simpler versions
	for part in parts:
		for surface: Dictionary in _file.surfaces(part.mesh):
			var from := _file.material_of(surface)
			var scale := (place * part.place).basis.get_scale().x
			var gives_way := _file.gives_way(surface, scale)
			if gives_way:
				_gives_way = maxf(_gives_way, gives_way)
				from = from.merged({"gives_way": gives_way})
			var arrays := _arrays_of(surface, from, place * part.place)
			if _is_rift(from):              # no piece of it is left when the hull breaks
				as_is.append([arrays, _rift(from, arrays), {}])
				continue
			if from.get("alphaMode") != "BLEND":
				keep.append(arrays)
			_measure(_material(from, is_moving), from, arrays)
			var simpler := _file.simpler_of(surface, scale)
			if simpler or (from.has("emissiveFactor") and not from.has("emissiveTexture")):
				as_is.append([arrays, _material(from, is_moving), simpler])
			else:
				plain.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
				worn.append(_material(from, is_moving))
	# The engine draws the simpler versions as the ship gets smaller on the screen. Otherwise parts
	# smaller than a pixel would flicker.
	if plain.get_surface_count():
		plain.generate_lods(MERGE, SPLIT, [])
	var mesh := plain.get_mesh() if plain.get_surface_count() else ArrayMesh.new()
	for surface in as_is:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface[0], [], surface[2])
		worn.append(surface[1])
	FcViewMaterials.lay_beside(mesh, worn)
	return mesh


## Tells a material how large a pixel of its texture is on the hull, so that the shader knows when
## the camera is too close for the texture. Also adds to [member _painted].
func _measure(material: ShaderMaterial, from: Dictionary, arrays: Array) -> void:
	var paint: Dictionary = from.get("pbrMetallicRoughness", {})
	var number := _file.picture_number(paint.get("baseColorTexture"))
	if number < 0 or _images.is_empty() or not _images[number] or arrays[Mesh.ARRAY_TEX_UV] == null:
		return
	var image := _images[number]
	var base: Array = paint.get("baseColorFactor", [1.0, 1.0, 1.0, 1.0])
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var places: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var hull := 0.0
	var flat := 0.0
	for t in range(0, order.size() - 2, 3 * maxi(1, order.size() / 3 / 2000)):
		var a := order[t]
		var b := order[t + 1]
		var c := order[t + 2]
		var area := (points[b] - points[a]).cross(points[c] - points[a]).length()
		hull += area
		flat += absf((places[b] - places[a]).cross(places[c] - places[a]))
		var at := ((places[a] + places[b] + places[c]) / 3.0).posmod(1.0)
		var seen := image.get_pixel(mini(int(at.x * image.get_width()), image.get_width() - 1), mini(int(at.y * image.get_height()), image.get_height() - 1)).srgb_to_linear()
		_painted += Vector2(Color(seen.r * base[0], seen.g * base[1], seen.b * base[2]).get_luminance(), 1.0) * area
	if flat > 0.0 and not material.get_shader_parameter(&"texel"):
		material.set_shader_parameter(&"texel", sqrt(hull / flat) / image.get_width())


## Gathers the lamps and windows of a hull into a few lights, so that they can still be seen when
## each is smaller than a pixel.
func _find_windows(made: FcHullModel, parts: Array[FcGlbFile.FcPart], place: Transform3D) -> void:
	var room := maxf(made.size.z * 0.045, 1.0)
	var found: Dictionary[Vector3i, Vector4] = {}       # position times area, and area
	var tones: Dictionary[Vector3i, Color] = {}
	for part in parts:
		for surface: Dictionary in _file.surfaces(part.mesh):
			var from := _file.material_of(surface)
			if not from.has("emissiveFactor") or _is_rift(from) or from.has("emissiveTexture") or String(from.get("name", "")).to_lower().begins_with("engine"):
				continue
			var glow: Array = from["emissiveFactor"]
			var arrays := _file.arrays_of(surface, place * part.place)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for t in range(0, order.size(), 3):
				var a := points[order[t]]
				var b := points[order[t + 1]]
				var c := points[order[t + 2]]
				var out := (c - a).cross(b - a)
				if out.y <= 0.0:                        # it faces down or to the side
					continue
				var area := out.length() * 0.5
				var middle := (a + b + c) / 3.0
				var key := Vector3i((middle / room).floor())
				var sum: Vector4 = found.get(key, Vector4.ZERO)
				found[key] = sum + Vector4(middle.x * area, middle.y * area, middle.z * area, area)
				tones[key] = Color(glow[0], glow[1], glow[2])
	var keys := found.keys()
	keys.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return found[a].w > found[b].w)
	for key: Vector3i in keys.slice(0, MOST_WINDOWS):
		var sum := found[key]
		made.windows.append(Vector4(sum.x / sum.w, sum.y / sum.w, sum.z / sum.w, sqrt(sum.w)))
		made.window_tones.append(tones[key])


## Returns the finish that a material names, or [code]null[/code].
func _finish_of(from: Dictionary) -> FcFinishRecord:
	return _finishes.get(FcHullFinish.word_of(from))


## Returns [code]true[/code] if a material is a rift, into which the player looks.
func _is_rift(from: Dictionary) -> bool:
	var finish := _finish_of(from)
	return finish and finish.is_opening()


## Returns the material of a rift. The width of the rift comes from its texture coordinates, in
## which u runs across it.
func _rift(from: Dictionary, arrays: Array) -> ShaderMaterial:
	var made := FcViewMaterials.make(FcHullFinish.shader_of(_finish_of(from), false))
	FcHullFinish.fill_in(made, _finish_of(from), true)
	made.set_shader_parameter(&"grown", _fit)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var across: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var widest := 0.0
	for t in range(0, order.size(), 3):
		for i in 3:
			var a := order[t + i]
			var b := order[t + (i + 1) % 3]
			var share := absf(across[a].x - across[b].x)
			if share > 0.01 and is_equal_approx(across[a].y, across[b].y):
				widest = maxf(widest, points[a].distance_to(points[b]) / share)
	made.set_shader_parameter(&"half_wide", widest * 0.5 / _fit)
	return made


## Returns the material for an entry in the file. All surfaces with that entry share it.
func _material(from: Dictionary, is_moving := false) -> ShaderMaterial:
	var known := _moving_materials if is_moving else _materials
	if known.has(from):
		return known[from]
	var finish := _finish_of(from)
	var is_glass: bool = from.get("alphaMode") == "BLEND" and not is_moving
	var made := FcViewMaterials.make(preload("shaders/glass.gdshader") if is_glass else FcHullFinish.shader_of(finish, is_moving))
	known[from] = made
	made.resource_name = String(from.get("name", ""))
	if finish:
		FcHullFinish.fill_in(made, finish, _says_by_part(from))
		made.set_meta(FcHullFinish.NAMED, true)
	made.set_shader_parameter(&"has_picture", true)
	if from.is_empty():
		return made
	var paint: Dictionary = from.get("pbrMetallicRoughness", {})
	var base: Array = paint.get("baseColorFactor", [1.0, 1.0, 1.0, 1.0])
	made.set_shader_parameter(&"base", Color(base[0], base[1], base[2]).linear_to_srgb())
	made.set_shader_parameter(&"cover", base[3])
	var pictures := _pictures_of(from)
	for slot in pictures:
		made.set_shader_parameter(slot, pictures[slot])
	made.set_shader_parameter(&"has_surface", true)
	made.set_shader_parameter(&"is_stone", from.get("extras") is Dictionary and from["extras"].get("stone", false))
	made.set_shader_parameter(&"finish", Vector4(paint.get("roughnessFactor", 1.0), paint.get("metallicFactor", 1.0),
			from.get("normalTexture", {}).get("scale", 1.0), 1.0))
	var glow: Array = from.get("emissiveFactor", [0.0, 0.0, 0.0])
	var strength: float = from.get("extensions", {}).get("KHR_materials_emissive_strength", {}).get("emissiveStrength", 1.0)
	made.set_shader_parameter(&"lit", Vector3(glow[0], glow[1], glow[2]) * strength)
	_set_sheen(made, from)
	made.set_shader_parameter(&"lit_by_engine", String(from.get("name", "")).to_lower().begins_with("engine"))
	if from.has("gives_way"):
		made.set_meta(FcHullShop.GIVES_WAY, from["gives_way"])
	return made


## Sets the light at the edges of a material.
static func _set_sheen(made: ShaderMaterial, from: Dictionary) -> void:
	var sheen: Dictionary = from.get("extensions", {}).get("KHR_materials_sheen", {})
	var tone: Variant = sheen.get("sheenColorFactor")
	if tone is Array and tone.size() == 3 and tone.max() > 0.0:
		made.set_shader_parameter(&"sheen", Vector4(tone[0], tone[1], tone[2], lerpf(6.0, 1.0, sheen.get("sheenRoughnessFactor", 0.0))))


## Returns [code]true[/code] if a surface with this material says for each part how it is brushed.
func _says_by_part(material: Dictionary) -> bool:
	for mesh: Dictionary in _file.facts["meshes"]:
		for surface: Dictionary in mesh["primitives"]:
			if _file.material_of(surface) == material and surface["attributes"].has("_FINISH"):
				return true
	return false


## Reads all pictures in the file at once, in several threads. In a headless run, none.
func _open_pictures() -> void:
	var many: int = _file.facts.get("images", []).size()
	if many == 0 or DisplayServer.get_name() == "headless":
		return
	_images.resize(many)
	_pictures.resize(many)
	var lights: Dictionary[int, bool] = {}
	for material: Dictionary in _file.facts.get("materials", []):
		lights[_file.picture_number(material.get("emissiveTexture"))] = true
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(func(number: int) -> void:
		var image := _file.picture(number)
		if image and _is_small and image.get_width() >= 1024:
			image.shrink_x2()
		# A ship is often a tenth of the size of its texture on the screen, and would flicker
		# without mipmaps.
		if image and lights.has(number):
			image = _average_light(image)
		elif image:
			image.generate_mipmaps()
		if image:
			image.convert(Image.FORMAT_RGBA8)
		_images[number] = image, many))


## Returns the textures of a material by their name in the shader. Missing ones are left out.
func _pictures_of(from: Dictionary) -> Dictionary[StringName, Texture2D]:
	var paint: Dictionary = from.get("pbrMetallicRoughness", {})
	var found: Dictionary[StringName, Texture2D] = {}
	for slot: StringName in SLOTS:
		var asked: Variant = from.get(SLOTS[slot], paint.get(SLOTS[slot]))
		var picture := _picture(asked)
		if picture:
			found[slot] = picture
		elif asked and _images and not _lacks:
			_lacks = "%s of material \"%s\"" % [SLOTS[slot], from.get("name", "")]
	return found


## Returns the texture for an entry in a material, compressed for the graphics card, or
## [code]null[/code].
func _picture(slot: Variant) -> Texture2D:
	var number := _file.picture_number(slot)
	if number < 0 or _images.is_empty() or not _images[number]:
		return null
	if not _pictures[number]:
		var packed := FcPicturePress.pack(_images[number])
		_pictures[number] = FcPackedPicture.of(packed) if _is_for_file else ImageTexture.create_from_image(packed)
	return _pictures[number]


## Adds mipmaps to an emission texture, averaged in linear space. Otherwise windows that are smaller
## than a pixel would lose most of their light.
static func _average_light(image: Image) -> Image:
	image.convert(Image.FORMAT_RGB8)
	var sharp := image.get_data()
	image.srgb_to_linear()
	image.generate_mipmaps()
	image.linear_to_srgb()
	# The full size keeps its data, because 8 bits in linear space are too coarse for faint light.
	return Image.create_from_data(image.get_width(), image.get_height(), true, Image.FORMAT_RGB8,
			sharp + image.get_data().slice(sharp.size()))
