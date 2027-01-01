class_name FcModelOrder
extends RefCounted
## Describes a model that is to be loaded: its file, its length and how to read it. [FcHullShop]
## creates it and [FcModelShelf] loads it, from a [FcKeptFile] if there is one, else from the
## [code].glb[/code] with [FcModelReader].

const KIND := "kind of object"      ## Key that marks an object in a [FcKeptFile].

## The classes that a stored model consists of, by their name in the [FcKeptFile].
static var KINDS: Dictionary[String, Script] = {
	"model": FcHullModel, "part": FcMovingParts.FcPart, "piece": FcBreakage.FcPiece, "boundary": FcHullBoundary, "slot": FcShipRecord.FcSlot,
}

var path := ""
var length := 0.0                   ## Length of the model in units. 0 keeps the size in the file.
var outline: PackedVector2Array     ## Outline of the shield if the campaign gives one, else empty.
var moves := {}                     ## How the campaign moves parts of the model when the ship fires, else empty.
var is_shell := false               ## See [member FcHullModel.is_shell].
var is_small := false               ## If [code]true[/code], large textures are loaded at half size.
## If [code]true[/code], it is the model that shows a ship from a few meters away.
var is_close_up := false
var is_beneath := false             ## If [code]true[/code], only [member FcHullModel.beneath] is worked out.
var finishes: Dictionary[StringName, FcFinishRecord] = {} ## The finishes of the campaign, by id.

var wrong := ""                     ## What is wrong with the file, after [method bring]. Empty if nothing is.

var _said := {}                     ## Content of the [code].json[/code] file with the same name.
var _name := ""                     ## Name of the [FcKeptFile].


## Returns the key of the model in [FcModelShelf]. Variants of a ship that share a model have the
## same key.
func key() -> String:
	return "%s %.2f %d %d%s" % [path, length, hash(outline) if outline else 0, hash(moves) if moves else 0, " beneath" if is_beneath else ""]


## Returns the model, or [code]null[/code] if the file cannot be read. Call it in another thread
## than the main thread.
func bring() -> FcHullModel:
	_look_beside()
	if is_beneath:                  # a stored model already has it
		return FcHullModel.new() if FcKeptFile.can_keep() and FcKeptFile.find(_name) else _beneath()
	var kept: Variant = FcKeptFile.open(_name) if _name and FcKeptFile.can_keep() else null
	var made: FcHullModel = _unpacked(kept) if kept is Dictionary else null
	if not made:
		made = _read(false)
		if not made:
			push_warning("%s: %s" % [path, wrong])
			return null
		if not is_close_up:         # such a ship is never destroyed
			made.keep_whole()
	wrong = made.lacks
	made.know()
	made.give_noise()
	return made


## Creates the model with its pieces and stores it as a [FcKeptFile] in [param folder], which must
## end with a slash. For packing a game.
func keep(folder: String) -> void:
	_look_beside()
	var made := _read(true) if not FcKeptFile.find(_name) else null
	if made:
		made.beneath = _beneath().beneath
		made.work_out_pieces(made.surfaces.size())
		FcKeptFile.write(_name, _packed(made), folder)


## Reads the [code].json[/code] file with the same name, and works out the name of the [FcKeptFile].
func _look_beside() -> void:
	_said = FcHullMarks._beside(path)
	if is_close_up:                 # never stored: with those of all hulls, a game would become too large
		return
	var words := {}
	var file := FcGlbFile.look_into(path)
	var facts := JSON.stringify(file.facts.get("materials", [])) if file else ""
	for id in finishes:
		if facts.contains("\"%s\"" % id):
			words[id] = [finishes[id].nature, FcFinishRecord.NOTHING.keys().map(func(field: String) -> Variant: return finishes[id].value(field))]
	# Rounded, because another processor can give other last digits, and then the file would not be
	# found.
	_name = FcKeptFile.name_for([path, path.get_basename() + ".json"], ["%.2f" % length,
			Array(outline).map(func(at: Vector2) -> String: return "%.1f %.1f" % [at.x, at.y]), is_shell, is_small, words, moves])


## Reads the model from its file. With [param is_for_file], its textures do not go to the graphics
## card.
func _read(is_for_file: bool) -> FcHullModel:
	var settings := _said.duplicate()
	settings["drawn_outline"] = outline
	settings["moves"] = moves
	var file := _open()
	if not file:
		return null
	var made := FcModelReader.read(file, length, settings, is_small, finishes, is_for_file)
	made.is_shell = is_shell
	return made


## Returns a model that only has [member FcHullModel.beneath].
func _beneath() -> FcHullModel:
	var file := _open()
	return FcModelReader.read_beneath(file, length, _said) if file else null


## Opens the file, or sets [member wrong] and returns [code]null[/code].
func _open() -> FcGlbFile:
	var why: Array[String] = []
	var file := FcModelChecks.open(path, why, length > 0.0)
	wrong = "" if file else why[0]
	return file


## Returns a value in a form that Godot can store. Objects of [constant KINDS] become dictionaries.
static func _packed(value: Variant) -> Variant:
	if value is Array:
		return (value as Array).map(_packed)
	if value is Dictionary:
		var made := {}
		for each: Variant in value:
			made[each] = _packed(value[each])
		return made
	if value is not Object or value is Resource:
		return value
	var fields := {}
	for field: Dictionary in value.get_property_list():
		if field["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and field["name"] not in FcHullModel.PASSING:
			fields[field["name"]] = _packed(value.get(field["name"]))
	return {KIND: KINDS.find_key(value.get_script()), "fields": fields}


## Reverses [method _packed].
static func _unpacked(value: Variant) -> Variant:
	if value is Array:
		return (value as Array).map(_unpacked)
	if value is not Dictionary:
		return value
	if not value.has(KIND):
		var made := {}
		for each: Variant in value:
			made[each] = _unpacked(value[each])
		return made
	var one: Object = KINDS[value[KIND]].new()
	for field: String in value["fields"]:
		var its: Variant = _unpacked(value["fields"][field])
		var here: Variant = one.get(field)
		if here is Array or here is Dictionary:
			here.assign(its)                # the members are typed, but what the file holds is not
		else:
			one.set(field, its)
	return one
