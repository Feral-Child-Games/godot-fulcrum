class_name FcRockBodies
extends RefCounted
## The models for one kind of asteroid, and the pieces it breaks into.
##
## They come from one file: [code]models/asteroids/<id>.glb[/code], else the [code]model[/code] of
## the asteroid, else the file for its [code]made_of[/code] in the folder
## that the campaign rule [code]rock_models[/code] names. Without a file, the asteroid is a sphere.
##
## In the file, a mesh [code]part_<name>[/code] is an asteroid, 1 unit wide, and
## [code]part_<name>_1[/code], [code]part_<name>_2[/code] and so on are its pieces, in their places.
## Any other model is one asteroid without pieces.

## Width in units below which an asteroid is drawn as a piece of a larger one.
const WHOLE := 30.0
const FAR := 700                    ## Largest number of triangles in the distant rocks of [FcStones].
const FINEST := 160                 ## Largest number of triangles in a pebble.
## Parameters that the shader of a rock takes from the material of the model.
const KEYS: Array[StringName] = [&"base", &"picture", &"has_surface", &"finish", &"surface", &"normals", &"hollows", &"lights", &"lit"]


## An asteroid, or a piece of one, as read from the file.
class FcShape:
	var mesh: Mesh
	var place := Vector3.ZERO       ## Position of a piece on its asteroid.
	var wide := 1.0                 ## Length of the longest side of the mesh.
	var pieces: Array[FcShape] = []


var bodies: Array[FcShape] = []
var pieces: Array[FcShape] = []     ## The pieces of all asteroids in the file.
var stuff: StringName               ## The material, such as [code]ice[/code].

## The spheres that stand in for missing files, by material.
static var _plain: Dictionary[StringName, FcRockBodies] = {}

var _from: ShaderMaterial
var _paints: Dictionary[Shader, ShaderMaterial] = {}
var _simple: Dictionary[Array, Mesh] = {}


## Returns the models for an asteroid. Returns [code]null[/code] while the file is loading, and in a
## headless run.
static func of(rock: FcWorldRecords.FcAsteroid, shop: FcHullShop) -> FcRockBodies:
	return _from_files(files(rock, shop), rock.made_of, shop)


## Returns the files in which the models of an asteroid may be, best first.
static func files(rock: FcWorldRecords.FcAsteroid, shop: FcHullShop) -> Array[String]:
	return [rock.model, "models/asteroids/%s.glb" % rock.id, shop.rock_files % rock.made_of]


## Returns the models for a material, for rocks that are not an asteroid of the campaign. Returns
## [code]null[/code] while the file is loading.
static func usual(made_of: StringName, shop: FcHullShop) -> FcRockBodies:
	return _from_files(files_of(made_of, shop), made_of, shop)


## Returns the file with the models for a material.
static func files_of(made_of: StringName, shop: FcHullShop) -> Array[String]:
	return [shop.rock_files % made_of]


static func _from_files(paths: Array[String], made_of: StringName, shop: FcHullShop) -> FcRockBodies:
	var model := shop.model(paths, 0.0)
	if not model:
		return null if shop.has_model(paths) else _ball(made_of)
	if not model.has_meta(&"bodies"):
		model.set_meta(&"bodies", FcRockBodies.new(model, made_of))
	return model.get_meta(&"bodies")


static func _ball(made_of: StringName) -> FcRockBodies:
	if not _plain.has(made_of):
		var ball := SphereMesh.new()
		ball.radial_segments = 12
		ball.rings = 6
		var paint := FcViewMaterials.make(preload("shaders/rock.gdshader"))
		paint.set_shader_parameter(&"base", FcHullBuilder.BONE.darkened(0.5))
		ball.material = paint
		var model := FcHullModel.new()
		model.mesh = ball
		_plain[made_of] = FcRockBodies.new(model, made_of)
	return _plain[made_of]


func _init(model: FcHullModel, made_of: StringName) -> void:
	stuff = made_of
	var by_name: Dictionary[String, FcShape] = {}
	for part in model.moving:
		var body := FcShape.new()
		body.mesh = part.mesh
		body.place = part.place.origin
		body.wide = part.mesh.get_aabb().get_longest_axis_size()
		by_name[part.name] = body
	for name in by_name:
		var whole: FcShape = by_name.get(name.rsplit("_", true, 1)[0]) if name.get_slice("_", name.get_slice_count("_") - 1).is_valid_int() else null
		if whole:
			whole.pieces.append(by_name[name])
			pieces.append(by_name[name])
		else:
			bodies.append(by_name[name])
	if bodies.is_empty():
		var one := FcShape.new()
		one.mesh = model.mesh
		one.wide = maxf(model.mesh.get_aabb().get_longest_axis_size(), 0.001)
		bodies.append(one)
	_from = bodies[0].mesh.surface_get_material(0) as ShaderMaterial


## Returns the model for an asteroid of this width in units. The same number always gives the same
## model.
func body_for(number: int, width: float) -> FcShape:
	var from := pieces if width < WHOLE and pieces else bodies
	return from[posmod(number * 7 + 3, from.size())]


## Returns the pieces for [FcWrecks] when that asteroid breaks. If it was drawn as a piece itself,
## they are a few random splinters.
func parts_of(number: int, width: float) -> Array[FcWrecks.FcPart]:
	const SPLINTERS := 5
	var body := body_for(number, width)
	var look := paint(preload("shaders/rock.gdshader"))
	var made: Array[FcWrecks.FcPart] = []
	var grown := width / body.wide
	for i in body.pieces.size() if body.pieces else mini(SPLINTERS, pieces.size()):
		var piece := body.pieces[i] if body.pieces else pieces[(number + i * 5) % pieces.size()]
		var share := grown if body.pieces else width / piece.wide * randf_range(0.28, 0.5)
		var at := piece.place * grown if body.pieces else Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.2), randf_range(-0.3, 0.3)) * width
		var part := FcWrecks.FcPart.make(piece.mesh, look, Transform3D(Basis.IDENTITY, at), piece.wide * share, {})
		part.crumbles = StringName("crumble_" + stuff)
		part.within = Transform3D(Basis.from_scale(Vector3.ONE * share), Vector3.ZERO)
		made.append(part)
	return made


## Returns a material with the textures of this kind of rock. It is shared by all users of the same
## shader.
func paint(shader: Shader) -> ShaderMaterial:
	if not _paints.has(shader):
		_paints[shader] = new_paint(shader)
	return _paints[shader]


## Like [method paint], but not shared.
func new_paint(shader: Shader) -> ShaderMaterial:
	var made := FcViewMaterials.make(shader)
	made.set_shader_parameter(&"noise", FcViewMaterials.noise())
	made.set_shader_parameter(&"clear", {&"ice": 1.0, &"crystal": 2.0}.get(stuff, 0.0))
	for key in KEYS:
		made.set_shader_parameter(key, _from.get_shader_parameter(key) if _from else null)
	return made


## Returns the models that drift around as pebbles.
func pebbles() -> Array[FcShape]:
	return pieces.slice(0, 3) if pieces else bodies


## Prepares the models that [FcStones] needs, one in each call, because each takes a while. Call it
## once per frame until it returns [code]true[/code].
static func prepare(paths: Array[String], made_of: StringName, shop: FcHullShop) -> bool:
	if not shop.are_there(paths, 0.0):
		return false
	var kind := _from_files(paths, made_of, shop)
	for wanted: Array in [[kind.bodies, FAR], [kind.pebbles(), FINEST]] if kind else []:
		for body: FcShape in wanted[0]:
			if not kind._simple.has([body, wanted[1]]):
				kind.simple(body, wanted[1])
				return false
	return true


## Returns the mesh of an asteroid with at most about [param most] triangles. Use it in a
## [MultiMesh], where Godot chooses no level of detail for single instances.
func simple(body: FcShape, most: int) -> Mesh:
	var key := [body, most]
	if not _simple.has(key):
		_simple[key] = _simplify(body.mesh, most)
	return _simple[key]


static func _simplify(mesh: Mesh, most: int) -> Mesh:
	var arrays := mesh.surface_get_arrays(0)
	var best: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var each_takes := 2 if arrays[Mesh.ARRAY_VERTEX].size() <= 65536 else 4
	var data := PackedByteArray()
	for version: Dictionary in RenderingServer.mesh_get_surface(mesh.get_rid(), 0).get("lods", []) if best.size() > most * 3 else []:
		data = version["index_data"]
		if data.size() <= most * 3 * each_takes:
			break
	if data:
		best = PackedInt32Array()
		best.resize(data.size() / each_takes)
		for i in best.size():
			best[i] = data.decode_u16(i * 2) if each_takes == 2 else data.decode_u32(i * 4)
	# Only the corners still in use.
	var new_of: Dictionary[int, int] = {}
	for corner in best:
		new_of.get_or_add(corner, new_of.size())
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for part: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV]:
		if arrays[part] == null:
			continue
		var each: int = 4 if part == Mesh.ARRAY_TANGENT else 1
		var kept: Variant = arrays[part].duplicate()
		kept.resize(new_of.size() * each)
		for old in new_of:
			for i in each:
				kept[new_of[old] * each + i] = arrays[part][old * each + i]
		out[part] = kept
	for i in best.size():
		best[i] = new_of[best[i]]
	out[Mesh.ARRAY_INDEX] = best
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return made
