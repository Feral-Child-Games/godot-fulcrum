class_name FcModelChecks
extends Object
## Checks 3D models, and the parts of a model that a campaign names. A model is left out if it would
## crash or block the game, or if nothing in it can be seen. [FcGlbFile], [FcHullMarks] and
## [FcModelReader] rely on this.
##
## [method passes] runs for each model while a campaign loads and does not read geometry, which
## would take seconds. [method open] checks the geometry when a model is needed.

## Form of a reference to a texture in [constant SHAPE].
const PICTURE := {"!": ["index"], "index": "textures", "scale": 0.0}
## Attributes of a surface that the game reads, in [constant SHAPE].
const IN_FILE := {"POSITION": "accessors", "NORMAL": "accessors", "TANGENT": "accessors", "TEXCOORD_0": "accessors", "COLOR_0": "accessors",
	"_FINISH": "accessors", "_FACING": "accessors"}
## Form of the JSON part of a model, as far as the game reads it. The name of a list stands for an
## index into it, a whole number for a list of that many numbers, [code]0.0[/code] for a number,
## [code]""[/code] for text, and a list for a list of the form inside. [code]"!"[/code] lists the
## required keys.
const SHAPE := {
	"!": ["nodes", "scenes"],
	"nodes": [{"name": "", "mesh": "meshes", "children": ["nodes"], "matrix": 16, "translation": 3, "rotation": 4, "scale": 3, "extras": {}}],
	"scenes": [{"nodes": ["nodes"]}],
	"scene": "scenes",
	"meshes": [{"!": ["primitives"], "primitives": [{"!": ["attributes"], "attributes": IN_FILE, "indices": "accessors", "material": "materials", "mode": 0.0}]}],
	"accessors": [{"!": ["componentType", "count", "type"], "componentType": 0.0, "count": 0.0, "type": "", "bufferView": "bufferViews", "byteOffset": 0.0}],
	"bufferViews": [{"!": ["byteLength"], "byteLength": 0.0, "byteOffset": 0.0, "byteStride": 0.0}],
	"materials": [{"name": "", "alphaMode": "", "emissiveFactor": 3, "emissiveTexture": PICTURE, "normalTexture": PICTURE, "occlusionTexture": PICTURE,
		"pbrMetallicRoughness": {"baseColorFactor": 4, "roughnessFactor": 0.0, "metallicFactor": 0.0, "baseColorTexture": PICTURE, "metallicRoughnessTexture": PICTURE},
		"extensions": {"KHR_materials_emissive_strength": {"emissiveStrength": 0.0}}}],
	"textures": [{"source": "images", "extensions": {"EXT_texture_webp": {"source": "images"}}}],
	"images": [{"bufferView": "bufferViews", "mimeType": ""}],
	"extensionsRequired": [""],
}
## Type of each attribute.
const TYPES := {"POSITION": "VEC3", "NORMAL": "VEC3", "TANGENT": "VEC4", "TEXCOORD_0": "VEC2", "COLOR_0": "VEC3 or VEC4", "_FINISH": "VEC4", "_FACING": "VEC4"}
const WHOLE := [5121, 5123, 5125]           ## Component types that indices can have.
## Kinds of compression that cannot be read.
const PACKED: Array[String] = ["KHR_draco_mesh_compression", "EXT_meshopt_compression"]
## Greatest distance of a point from the middle, in lengths of the model for a hull and in the units
## of the file for others.
const FARTHEST := 1.0e9

const LEFT_OUT := "this model %s. It was left out."
const LACKS := "this model is shown without a picture: %s cannot be read."

## Fields that the extras of a part can have, by the kind of part.
static var _words: Dictionary[String, Array] = {}


## Returns [code]true[/code] if a model can be used, and reports why if not. Does not read its
## geometry or pictures.
static func passes(path: String, shown: String, filler: FcRecordFiller) -> bool:
	var wrong := FcMedia.check(path)
	var json := JSON.new()
	if not wrong:
		var file := FileAccess.open(path, FileAccess.READ)
		var start := file.get_buffer(20)
		var size := file.get_length()
		var long := start.decode_u32(12) if start.size() == 20 else 0
		if start.size() < 20 or size < 20 + long or size < start.decode_u32(8):
			wrong = "is damaged: it ends too soon"
		elif start.decode_u32(0) != FcGlbFile.MAGIC or start.decode_u32(4) != 2 or start.decode_u32(16) != FcGlbFile.CHUNK_JSON:
			wrong = "is damaged: it is no glTF 2.0 file"
		elif json.parse(file.get_buffer(long).get_string_from_utf8()) != OK or json.data is not Dictionary:
			wrong = "is damaged: the list of what is in it cannot be read"
		else:
			var rest := file.get_buffer(8)      # how long its other half says it is
			var room := 0
			if rest.size() > 0:
				if rest.size() < 8 or 20 + long + 8 + rest.decode_u32(0) > size:
					wrong = "is damaged: it ends too soon"
				elif rest.decode_u32(4) != FcGlbFile.CHUNK_BIN:
					wrong = "is damaged: its binary half cannot be read"
				else:
					room = rest.decode_u32(0)
			if not wrong:
				wrong = _wrong_in(json.data, room)
				wrong = "cannot be used: " + wrong if wrong else ""
	if wrong:
		filler.report.error(shown, 0, LEFT_OUT % wrong)
		return false
	var before := filler.report.problems.size()
	var names: Array = json.data["nodes"].map(func(node: Dictionary) -> String: return node.get("name", "").to_lower())
	for node: Dictionary in json.data["nodes"]:
		if node.get("extras"):
			_check_words(node, names, shown, filler)
	if filler.report.problems.size() > before:
		filler.report.error(shown, 0, "this model was left out until that is fixed.")
	return filler.report.problems.size() == before


## Returns what is wrong with the JSON part of a model, or an empty string. [param room] is the size
## of its binary part in bytes.
static func _wrong_in(facts: Dictionary, room: int) -> String:
	var wrong := _misfit(facts, SHAPE, facts)
	if wrong:
		return wrong.substr(1) if wrong[0] == "." else "it" + wrong
	wrong = _knot(facts)
	if wrong:
		return wrong
	var file := FcGlbFile.new()
	file.facts = facts
	wrong = _missing(file.lay_out(), room)
	return wrong if wrong or file.parts.any(FcHullMarks.is_seen.bind(file)) else "nothing in it can be seen"


## Opens a model with its geometry. Returns [code]null[/code] if it cannot be used, and adds the
## reason to [param why]. Set [param is_hull] for a model that is scaled to a length, such as that of
## a ship.
static func open(path: String, why: Array[String], is_hull: bool) -> FcGlbFile:
	var file := FcGlbFile.open(FileAccess.get_file_as_bytes(path))
	var wrong := "it is no .glb file" if not file else _wrong_in(file.facts, file._bytes.size())
	if not wrong:
		wrong = _wrong_shape(file, FcHullMarks.read(file, {}, 1.0 if is_hull else 0.0).place)
	if wrong:
		why.append(wrong)
	return null if wrong else file


static func _wrong_shape(file: FcGlbFile, place: Transform3D) -> String:
	var shown: Dictionary[int, bool] = {}
	for part in file.parts:
		if part.mesh >= 0 and FcHullMarks.is_shown(part):
			shown[part.mesh] = true
	var seen: Dictionary[int, bool] = {}
	for part in file.parts:
		for surface: Dictionary in file.surfaces(part.mesh) if part.mesh >= 0 else []:
			var points := place * part.place * file.points_of(surface)
			for point in points:
				if not point.length_squared() < FARTHEST * FARTHEST:        # nor is what is no number
					return "a point of \"%s\" lies nowhere" % part.name
			if not seen.has(part.mesh):
				for name: String in surface["attributes"]:
					if name == "POSITION" or not TYPES.has(name) or name[0] == "_" and not shown.has(part.mesh):
						continue
					var index: float = surface["attributes"][name]
					if int(file.facts["accessors"][int(index)]["componentType"]) == FcGlbFile.FLOAT:
						for value in file._numbers(index):
							if not (absf(value) < FARTHEST):
								return "%s of meshes[%d] lies nowhere" % [name, part.mesh]
				for order: float in file.orders_of(surface):
					for point in file._whole_numbers(order):
						if point >= points.size() or point < 0:
							return "indices of meshes[%d] ask for point %d of %d, counted from 0" % [part.mesh, point, points.size()]
		seen[part.mesh] = true
	return ""


## Returns where and how a value differs from its form in [constant SHAPE], or an empty string.
static func _misfit(value: Variant, wanted: Variant, facts: Dictionary) -> String:
	match typeof(wanted):
		TYPE_FLOAT:
			return "" if value is float and is_finite(value) else " must be a number"
		TYPE_INT:
			return "" if value is Array and value.size() == wanted and value.all(func(one: Variant) -> bool: return one is float and is_finite(one)) \
					else " must be %d numbers" % wanted
		TYPE_STRING:
			if wanted == "":
				return "" if value is String else " must be text"
			var there: Variant = facts.get(wanted)
			var many: int = there.size() if there is Array else 0
			return "" if value is float and value >= 0 and value < many and value == floorf(value) \
					else " asks for number %s of %d %s, counted from 0" % [str(value).trim_suffix(".0"), many, wanted]
		TYPE_ARRAY:
			if value is not Array:
				return " must be a list"
			for i: int in value.size():
				var wrong := _misfit(value[i], wanted[0], facts)
				if wrong:
					return "[%d]%s" % [i, wrong]
		TYPE_DICTIONARY:
			if value is not Dictionary:
				return " must be a group"
			for name: String in wanted:
				if value.has(name):
					var wrong := _misfit(value[name], wanted[name], facts)
					if wrong:
						return ".%s%s" % [name, wrong]
				elif name == "!":
					for needed: String in wanted[name]:
						if not value.has(needed):
							return " has no \"%s\"" % needed
	return ""


## Returns an error if there is no scene or if a node has two parents or is inside itself, or an
## empty string.
static func _knot(facts: Dictionary) -> String:
	if facts["scenes"].is_empty():
		return "it has no scene"
	var hung: Dictionary[float, bool] = {}
	for node: Dictionary in facts["nodes"]:
		for child: float in node.get("children", []):
			if hung.has(child):
				return "nodes[%d] hangs from two others" % child
			hung[child] = true
	for root: float in facts["scenes"][int(facts.get("scene", 0))].get("nodes", []):
		if hung.has(root):
			return "nodes[%d] hangs from itself" % root
	return ""


## Returns an error if geometry or pictures are compressed, incomplete or outside the file, or an
## empty string. [param room] is the size of the binary part in bytes.
static func _missing(file: FcGlbFile, room: int) -> String:
	var facts := file.facts
	for packing in PACKED:
		if packing in facts.get("extensionsRequired", []):
			return "its shapes are packed with %s. Save it again without compression" % packing
	var views: Array = facts.get("bufferViews", [])
	for i in views.size():
		var from: float = views[i].get("byteOffset", 0.0)
		if not _is_count(from) or not _is_count(views[i]["byteLength"]) or from + views[i]["byteLength"] > room:
			return "bufferViews[%d] lies outside the file" % i
	var shown := file.parts.filter(FcHullMarks.is_shown).map(func(part: FcGlbFile.FcPart) -> int: return part.mesh)     # these would vanish for want of a single number
	for i: int in facts.get("meshes", []).size():
		for surface: Dictionary in file.surfaces(i):
			var parts: Dictionary = surface["attributes"]
			var points: Dictionary = facts["accessors"][int(parts["POSITION"])]
			for name: String in parts:
				if not TYPES.has(name) or name[0] == "_" and i not in shown:      # our own ones mean nothing on bones
					continue
				var about: Dictionary = facts["accessors"][int(parts[name])]
				var wrong := _short(facts, about, TYPES[name])
				if not wrong and i in shown and name != "COLOR_0" and about["count"] != points["count"]:
					wrong = "has %d entries for %d points" % [about["count"], points["count"]]
				if not wrong and name == "POSITION" and not _has_box(about):
					wrong = "does not say how large it is"
				if wrong:
					return "%s of meshes[%d] %s" % [name, i, wrong]
			for order: float in file.orders_of(surface):
				var about: Dictionary = facts["accessors"][int(order)]
				var wrong := _short(facts, about, "SCALAR")
				if wrong or int(about["componentType"]) not in WHOLE:
					return "indices of meshes[%d] %s" % [i, wrong if wrong else "must be whole numbers"]
	return ""


static func _has_box(about: Dictionary) -> bool:
	return not _misfit(about.get("min"), 3, {}) and not _misfit(about.get("max"), 3, {}) \
			and range(3).all(func(i: int) -> bool: return about["min"][i] <= about["max"][i])


## Returns [code]true[/code] for a whole number that is not negative.
static func _is_count(value: float) -> bool:
	return value >= 0.0 and value == floorf(value)


static func _short(facts: Dictionary, about: Dictionary, type: String) -> String:
	if about["type"] not in type.split(" or ") or not FcGlbFile.WIDTHS.has(int(about["componentType"])):
		return "must be %s" % type
	if not about.has("bufferView"):
		return "is not in the file"
	var view: Dictionary = facts["bufferViews"][int(about["bufferView"])]
	var each: int = FcGlbFile.SIZES[about["type"]] * FcGlbFile.WIDTHS[int(about["componentType"])]
	var step: float = view.get("byteStride", each)
	var from: float = about.get("byteOffset", 0.0)
	if not _is_count(about["count"]) or not _is_count(from) or not _is_count(step) or step < each:
		return "lies nowhere"
	return "ends too soon" if about["count"] < 1 or from + step * (about["count"] - 1) + each > view["byteLength"] else ""


## Checks the extras of a part with the same field tables as the campaign files.
static func _check_words(node: Dictionary, names: Array, shown: String, filler: FcRecordFiller) -> void:
	var said: Dictionary = node["extras"].duplicate()
	var name: String = node.get("name", "").to_lower()
	var kind := FcHullMarks._kind_of(name)
	if not _words:
		# Names are free in a model, for the campaign never has to write them.
		_words = {"slot": FcThingTables._slot().map(func(field: FcField) -> FcField:
				return FcField.text(field.name, "") if field.type == FcField.Type.WORD else field), "ring": FcThingTables._ring(), "engine": [FcField.number("radius", ""), FcField.ref("exhaust", "", FcRecord.EXHAUST)],
				"part": FcThingTables.moves().item.fields}
	var fields: Array = _words.get("slot" if FcHullMarks.KINDS.has(kind) else kind, _words["part"] if node.has("mesh") else [])
	for word: String in ["small", "medium", "large"]:       # a letter will do in a model
		if said.get("size") is String and said["size"] and word.begins_with(said["size"].to_lower()):
			said["size"] = word
	if said.has("when") and said["when"] is not Array:
		said["when"] = [said["when"]]
	filler.check_words(fields, said, "%s, %s" % [shown, name])
	if fields and said.get("on") is String and said["on"] not in names:
		filler.report.error("%s, %s" % [shown, name], 0, "\"on\" is \"%s\", which is not in this model." % said["on"], FcRecordFiller.suggest(said["on"], names))


## Reports parts that a ship or station names but that its model does not have.
static func check_parts(record: FcRecord, loader: FcCampaignLoader) -> void:
	var named: Array[Array] = []        # where, the name, what holds it, whether it moves by itself
	if record is FcActorRecord:
		for i: int in record.slots.size():
			var on: StringName = record.slots[i].on
			if not record.rings.any(func(ring: FcShipRecord.FcSlot) -> bool: return ring.part == on):
				named.append(["slots[%d].on" % i, on, null, true])
			named.append(["slots[%d].part" % i, record.slots[i].part, record.slots[i], false])
		for i: int in record.rings.size():
			named.append(["rings[%d].part" % i, record.rings[i].part, null, false])
		for i: int in record.weapon_looks.size():
			named.append(["weapon_looks[%d].part" % i, record.weapon_looks[i].part, record.weapon_looks[i], false])
	for name: StringName in record.moves:
		named.append(["moves." + name, name if name != &"*" else &"", null, true])
		named.append(["moves.%s.on" % name, record.moves[name].get("on", ""), null, true])
	named = named.filter(func(each: Array) -> bool: return each[1] != "")
	if named.is_empty() or record.model == "" and loader.damaged:       # whose file has been reported
		return
	var marks := FcHullMarks.read(FcGlbFile.look_into(record.model), {}, 0.0) if record.model else null
	for each in named:
		var known: Array = [] if not marks else marks.moving.map(func(part: FcGlbFile.FcPart) -> String: return part.name) if each[3] \
				else marks.parts.keys().map(func(part: StringName) -> String: return part)
		if String(each[1]) not in known:
			var place := loader.place_of(record, each[0], ["model"])
			var wrong := "there is no 3D model to have a part \"%s\"." if not marks \
					else "its model has no part \"%s\" that moves." if each[3] else "its model has no part \"%s\"."
			if each[0].ends_with("].on"):
				wrong = "this has no ring \"%s\", nor has its model a part of that name that moves."
			loader.report.error(place[0], place[1], wrong % each[1], FcRecordFiller.suggest(each[1], known, not known.is_empty()))
			if each[2]:
				each[2].part = &""
