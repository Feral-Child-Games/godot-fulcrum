class_name FcGlbFile
extends RefCounted
## Reads [code].glb[/code] models: their nodes, geometry, materials and pictures, each only when
## asked for. It never opens another file. Skins and compressed geometry (Draco, meshopt) are not
## supported.

## Numbers in one element of each accessor type.
const SIZES := {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
## Bytes of each component type.
const WIDTHS := {5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}
const MAGIC := 0x46546C67
const CHUNK_JSON := 0x4E4F534A
const CHUNK_BIN := 0x004E4942
const FLOAT := 5126
## Value that stands for 1 in each normalized component type.
const FULL := {5120: 127.0, 5121: 255.0, 5122: 32767.0, 5123: 65535.0}
## Image formats used to convert normalized numbers, by component type and numbers per element.
const SHARES := {5121: {4: Image.FORMAT_RGBA8}, 5123: {2: Image.FORMAT_RG16, 4: Image.FORMAT_RGBA16}}
## Image formats of the converted numbers, by numbers per element.
const PLAIN := {2: Image.FORMAT_RGF, 3: Image.FORMAT_RGBF, 4: Image.FORMAT_RGBAF}
## Attribute that stores normals as bytes, with 127 for 0 and 254 for 1.
const FACING := "_FACING"
const WHOLE := 5125
const LARGEST_PICTURE := 16384      ## Largest width and height of a picture in pixels.


## A node of the model.
class FcPart:
	var name := ""                  ## Its name in lower case.
	var place: Transform3D          ## Its position and orientation in the model.
	var mesh := -1                  ## Index of its mesh, or -1 for an empty node.
	var above: FcPart                 ## Its parent, or [code]null[/code].
	var extras := {}                ## The extras that the model stores with it.


var parts: Array[FcPart] = []       ## All nodes of the model.
var facts: Dictionary                       ## The JSON part of the file.

var _bytes: PackedByteArray


## Reads only the JSON part of a file: names, positions and sizes, but no geometry or pictures.
## Returns [code]null[/code] if the file cannot be read.
static func look_into(path: String) -> FcGlbFile:
	var file := FileAccess.open(path, FileAccess.READ)
	if file is not FileAccess:          # several threads read files; see the game's media reader
		return null
	var start := file.get_buffer(20)
	var long := start.decode_u32(12) if start.size() == 20 else 0
	return open(start + file.get_buffer(long)) if start.size() == 20 and 20 + long <= file.get_length() else null


## Reads a model from the bytes of a file. Returns [code]null[/code] if it is not a valid
## [code].glb[/code] file.
static func open(data: PackedByteArray) -> FcGlbFile:
	if data.size() < 20 or data.decode_u32(0) != MAGIC or data.decode_u32(4) != 2 or data.decode_u32(16) != CHUNK_JSON:
		return null
	var made := FcGlbFile.new()
	var at := 12
	while at + 8 <= data.size():
		var long := data.decode_u32(at)
		var kind := data.decode_u32(at + 4)
		if at + 8 + long > data.size():
			return null
		var chunk := data.slice(at + 8, at + 8 + long)
		if kind == CHUNK_JSON and made.facts.is_empty():
			var read: Variant = JSON.parse_string(chunk.get_string_from_utf8())
			if read is not Dictionary:
				return null
			made.facts = read
		elif kind == CHUNK_BIN and made._bytes.is_empty():
			made._bytes = chunk
		at += 8 + long
	if at != data.size():
		return null
	return null if made.facts.get("scenes", []).is_empty() else made.lay_out()


## Fills [member parts] from the JSON part and returns this object.
func lay_out() -> FcGlbFile:
	for root: float in facts["scenes"][int(facts.get("scene", 0))].get("nodes", []):
		_walk(int(root), Transform3D.IDENTITY, null)
	return self


func _walk(number: int, above: Transform3D, parent: FcPart) -> void:
	var node: Dictionary = facts["nodes"][number]
	var part := FcPart.new()
	part.name = String(node.get("name", "")).to_lower()
	part.place = above * _place_of(node)
	part.mesh = int(node.get("mesh", -1))
	part.above = parent
	part.extras = node.get("extras", {})
	parts.append(part)
	for child: float in node.get("children", []):
		_walk(int(child), part.place, part)


static func _place_of(node: Dictionary) -> Transform3D:
	if node.has("matrix"):
		var m: Array = node["matrix"]
		return Transform3D(Vector3(m[0], m[1], m[2]), Vector3(m[4], m[5], m[6]), Vector3(m[8], m[9], m[10]), Vector3(m[12], m[13], m[14]))
	var t: Array = node.get("translation", [0.0, 0.0, 0.0])
	var r: Array = node.get("rotation", [0.0, 0.0, 0.0, 1.0])
	var s: Array = node.get("scale", [1.0, 1.0, 1.0])
	return Transform3D(Basis(Quaternion(r[0], r[1], r[2], r[3]).normalized()).scaled_local(Vector3(s[0], s[1], s[2])), Vector3(t[0], t[1], t[2]))


## Returns the surfaces of a mesh that have triangles.
func surfaces(mesh: int) -> Array:
	return facts["meshes"][mesh]["primitives"].filter(func(surface: Dictionary) -> bool:
		return int(surface.get("mode", 4)) == 4 and surface["attributes"].has("POSITION") \
				and facts["accessors"][int(surface.get("indices", surface["attributes"]["POSITION"]))]["count"] >= 3.0)


## Returns the material of a surface, or an empty dictionary.
func material_of(surface: Dictionary) -> Dictionary:
	return facts["materials"][int(surface["material"])] if surface.has("material") else {}


## Returns the bounds of a mesh at a place, from the limits in the JSON part.
func box_of(mesh: int, place: Transform3D) -> AABB:
	var box := AABB()
	for surface: Dictionary in surfaces(mesh):
		var about: Dictionary = facts["accessors"][int(surface["attributes"]["POSITION"])]
		var low: Array = about["min"]
		var high: Array = about["max"]
		var own := AABB(Vector3(low[0], low[1], low[2]), Vector3(high[0] - low[0], high[1] - low[1], high[2] - low[2]))
		own = place.scaled_local(Vector3.ONE / _full(about, true)) * own
		box = box.merge(own) if box.has_surface() else own      # it may be flat
	return box


## Returns a surface as mesh arrays, moved to a place. With [param is_whole], also returns vertex
## colors and the second UV coordinates.
func arrays_of(surface: Dictionary, place: Transform3D, is_whole := false) -> Array:
	var from: Dictionary = surface["attributes"]
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	var points := points_of(surface)
	made[Mesh.ARRAY_VERTEX] = place * points
	var turn := place.basis.orthonormalized()
	if from.has("NORMAL"):
		made[Mesh.ARRAY_NORMAL] = Transform3D(turn, Vector3.ZERO) * _numbers(from["NORMAL"]).to_byte_array().to_vector3_array()
	elif from.has(FACING):
		var about: Dictionary = facts["accessors"][int(from[FACING])]
		var at := _view(about, 4).x
		made[Mesh.ARRAY_NORMAL] = Transform3D(turn * Basis.from_scale(Vector3.ONE * 255.0 / 127.0), turn * -Vector3.ONE) \
				* _turned(_bytes.slice(at, at + points.size() * 4), Image.FORMAT_RGBA8, points.size(), Image.FORMAT_RGBF, 12).to_vector3_array()
	if from.has("TEXCOORD_0"):
		made[Mesh.ARRAY_TEX_UV] = _numbers(from["TEXCOORD_0"]).to_byte_array().to_vector2_array()
	if from.has("_FINISH"):         # see view/shaders/finish.gdshaderinc
		made[Mesh.ARRAY_COLOR] = _numbers(from["_FINISH"]).to_byte_array().to_color_array()
	if is_whole and from.has("TEXCOORD_1"):
		made[Mesh.ARRAY_TEX_UV2] = _numbers(from["TEXCOORD_1"]).to_byte_array().to_vector2_array()
	if is_whole and from.has("COLOR_0"):
		var shares := _numbers(from["COLOR_0"])
		if facts["accessors"][int(from["COLOR_0"])]["type"] == "VEC4":
			made[Mesh.ARRAY_COLOR] = shares.to_byte_array().to_color_array()
		else:
			made[Mesh.ARRAY_COLOR] = PackedColorArray(range(points.size()).map(func(i: int) -> Color:
				return Color(shares[i * 3], shares[i * 3 + 1], shares[i * 3 + 2])))
	if from.has("TANGENT"):
		var ways := _numbers(from["TANGENT"])
		if not turn.is_equal_approx(Basis.IDENTITY):
			for i in range(0, ways.size(), 4):
				var way := turn * Vector3(ways[i], ways[i + 1], ways[i + 2])
				ways[i] = way.x
				ways[i + 1] = way.y
				ways[i + 2] = way.z
		made[Mesh.ARRAY_TANGENT] = ways
	var order := PackedInt32Array()
	if surface.has("indices"):
		order = _whole_numbers(surface["indices"])
	else:
		order = PackedInt32Array(range(points.size()))
	order.resize(order.size() / 3 * 3)
	order.reverse()                 # its triangles run the other way round
	made[Mesh.ARRAY_INDEX] = order
	return made


## Returns the points of a surface in the units of the file.
func points_of(surface: Dictionary) -> PackedVector3Array:
	var full := _full(facts["accessors"][int(surface["attributes"]["POSITION"])], false)
	var points := attribute_of(surface, "POSITION").to_byte_array().to_vector3_array()
	return points if full == 1.0 else Transform3D(Basis.from_scale(Vector3.ONE * full), Vector3.ZERO) * points


## Returns the factor between numbers stored as shares and as whole numbers, or 1 if none is needed.
static func _full(about: Dictionary, of_shares: bool) -> float:
	return FULL.get(int(about["componentType"]), 1.0) if is_same(about.get("normalized", false), of_shares) else 1.0


## Returns the numbers of an attribute as stored in the file, or an empty array if the surface does
## not have it.
func attribute_of(surface: Dictionary, name: String) -> PackedFloat32Array:
	return _numbers(surface["attributes"][name]) if surface["attributes"].has(name) else PackedFloat32Array()


## Returns the simpler versions of a surface that the file has for drawing it from far away:
## triangle indices, by the size of the details that are left out. [param scale] multiplies the
## sizes. All versions use the points of the full surface.
func simpler_of(surface: Dictionary, scale: float) -> Dictionary[float, PackedInt32Array]:
	var found: Dictionary[float, PackedInt32Array] = {}
	var limit := int(facts["accessors"][int(surface.get("indices", surface["attributes"]["POSITION"]))]["count"]) / 3 * 3
	for step: Array in simpler_in(surface):
		var far := float(step[0]) * scale
		if not (far > 0.0 and is_finite(far)):
			continue
		var order := _whole_numbers(step[1])
		order.resize(order.size() / 3 * 3)
		if order.size() < 3 or order.size() >= limit:
			continue
		order.reverse()
		found[far] = order
	return found


## Returns the size of the details of a surface that is replaced by a simple body from far away,
## multiplied by [param scale]. Negative for that body, 0 if the file says nothing.
func gives_way(surface: Dictionary, scale: float) -> float:
	var said: Variant = said_of(surface).get("gives_way")
	return said * scale if said is float else 0.0


## Returns the extras of a surface, or an empty dictionary.
static func said_of(surface: Dictionary) -> Dictionary:
	return surface["extras"] if surface.get("extras") is Dictionary else {}


## Returns the simpler versions of a surface, each as an array of the size of the details left out
## and an accessor.
func simpler_in(surface: Dictionary) -> Array:
	var said: Variant = said_of(surface).get("lods")
	return said.filter(func(step: Variant) -> bool: return step is Array and step.size() == 2 and step[0] is float and step[1] is float \
			and step[1] >= 0.0 and step[1] < facts["accessors"].size()) if said is Array else []


## Returns the accessors of the triangle indices of a surface and of its simpler versions.
func orders_of(surface: Dictionary) -> Array:
	return ([surface["indices"]] if surface.has("indices") else []) + simpler_in(surface).map(func(step: Array) -> float: return step[1])


## Returns the offset of an accessor in the binary part (x) and the distance between two elements
## (y), in bytes. [param each] is the size of an element.
func _view(accessor: Dictionary, each: int) -> Vector2i:
	var view: Dictionary = facts["bufferViews"][int(accessor["bufferView"])]
	return Vector2i(int(view.get("byteOffset", 0)) + int(accessor.get("byteOffset", 0)), int(view.get("byteStride", each)))


func _numbers(index: float) -> PackedFloat32Array:
	var about: Dictionary = facts["accessors"][int(index)]
	var kind := int(about["componentType"])
	var many: int = SIZES[about["type"]]
	var each: int = many * WIDTHS[kind]
	var count := int(about["count"])
	var at := _view(about, each)
	if kind == FLOAT and at.y == each:
		return _bytes.slice(at.x, at.x + count * each).to_float32_array()
	if at.y == each and many in SHARES.get(kind, {}):
		return _turned(_bytes.slice(at.x, at.x + count * each), SHARES[kind][many], count, PLAIN[many], many * 4).to_float32_array()
	var out := PackedFloat32Array()
	out.resize(count * many)
	for i in count:
		for j in many:
			var spot := at.x + i * at.y + j * int(WIDTHS[kind])
			match kind:
				FLOAT: out[i * many + j] = _bytes.decode_float(spot)
				5121: out[i * many + j] = _bytes.decode_u8(spot) / FULL[kind]
				5123: out[i * many + j] = _bytes.decode_u16(spot) / FULL[kind]
				5120: out[i * many + j] = maxf(_bytes.decode_s8(spot) / FULL[kind], -1.0)
				5122: out[i * many + j] = maxf(_bytes.decode_s16(spot) / FULL[kind], -1.0)
				WHOLE: out[i * many + j] = _bytes.decode_u32(spot)
	return out


## Converts numbers by treating them as an image, which is much faster than a loop. [param each] is
## the size of a converted element in bytes.
static func _turned(bytes: PackedByteArray, kind: Image.Format, count: int, wanted: Image.Format, each: int) -> PackedByteArray:
	const WIDE := 1024
	var high := ceili(count / float(WIDE))
	bytes.resize(WIDE * high * bytes.size() / maxi(count, 1))
	var row := Image.create_from_data(WIDE, high, false, kind, bytes)
	row.convert(wanted)
	return row.get_data().slice(0, count * each)


func _whole_numbers(index: float) -> PackedInt32Array:
	var about: Dictionary = facts["accessors"][int(index)]
	var kind := int(about["componentType"])
	var each: int = WIDTHS[kind]
	var count := int(about["count"])
	var at := _view(about, each)
	if kind == WHOLE and at.y == each:
		return _bytes.slice(at.x, at.x + count * 4).to_int32_array()
	if each == 2 and at.y == 2 and count:         # as the red of a picture that then gets a green
		return _turned(_bytes.slice(at.x, at.x + count * 2), Image.FORMAT_R16, count, Image.FORMAT_RG16, 4).to_int32_array()
	var out := PackedInt32Array()
	out.resize(count)
	for i in count:
		out[i] = _bytes.decode_u16(at.x + i * at.y) if each == 2 else _bytes.decode_u8(at.x + i * at.y)
	return out


## Returns the index of the picture that a texture of a material uses, or -1.
func picture_number(slot: Variant) -> int:
	if slot is not Dictionary:
		return -1
	var entry: Dictionary = facts["textures"][int(slot["index"])]
	return int(entry.get("extensions", {}).get("EXT_texture_webp", {}).get("source", entry.get("source", -1)))


## Returns a picture of the file, or [code]null[/code] if there is none or it cannot be decoded.
func picture(number: int) -> Image:
	var entry: Dictionary = facts["images"][number] if number >= 0 else {}
	if not entry.has("bufferView"):
		return null
	var view: Dictionary = facts["bufferViews"][int(entry["bufferView"])]
	var from := int(view.get("byteOffset", 0))
	var data := _bytes.slice(from, from + int(view["byteLength"]))
	var image := Image.new()
	var error := ERR_FILE_UNRECOGNIZED
	var size := FcMedia.picture_size(data)
	match FcMedia._format(data) if size.x > 0 and size.y > 0 and maxi(size.x, size.y) <= LARGEST_PICTURE else "":      # many a tool writes a wrong mimeType
		"webp": error = image.load_webp_from_buffer(data)
		"png": error = image.load_png_from_buffer(data)
		"jpg": error = image.load_jpg_from_buffer(data)
	return image if error == OK else null
