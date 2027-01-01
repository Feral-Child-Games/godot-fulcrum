class_name FcEntryCopies
extends RefCounted
## Makes the entries that copy another with [code]like[/code], and the abstract ones, which exist
## only to be copied. The loader puts their files aside while it reads the others, because the
## original can be in a later file or be changed by a plug-in. Once all files are read, it calls
## [method make].

## Properties that are not copied.
const NOT_TAKEN: Array[StringName] = [&"kind", &"id", &"number", &"source", &"made_up_as"]

## Abstract entries by kind and id, such as [code]ship/hull[/code]. They are not part of the
## campaign.
var bases: Dictionary[String, FcRecord] = {}
## The original of each copy. An entry is always listed before its own copies.
var like: Dictionary[FcRecord, FcRecord] = {}

## The loader. Only a weak reference is kept, because the loader refers to this object.
var _loader: FcCampaignLoader:
	get: return _owner.get_ref()
var _owner: WeakRef
var _filler: FcRecordFiller
## Entries put aside, by kind and id: for each folder that has a complete one, its file and those
## that edit it.
var _aside: Dictionary[String, Array] = {}
var _read: Array[FcJsonFile] = []   ## Complete files in the order in which they were read.
var _files: Dictionary[FcRecord, Array] = {}      ## Files of each abstract entry.
var _lacks: Dictionary[FcRecord, Array] = {}  ## Required fields that an entry leaves to its copies.
## References of each record that still have to be checked.
var _waits: Dictionary[FcRecord, Array] = {}


func _init(loader: FcCampaignLoader) -> void:
	_owner = weakref(loader)
	_filler = loader.filler


## Returns the fields that make an entry a copy or abstract.
static func words() -> Array[FcField]:
	return [
		FcField.word("like", "Entry of this kind to copy. Write only what differs; `add` and `remove` change lists."),
		FcField.switch("abstract", "true for an entry that exists only to be copied. It is not in the game and may leave out needed fields."),
	]


## Returns [code]true[/code] if a file is a copy or abstract.
static func is_one(file: FcJsonFile) -> bool:
	return file.data.has("like") or file.data.has("abstract")


# While the files are read

## Puts an entry aside until all files are read.
func put_aside(key: String, file: FcJsonFile) -> void:
	_aside.get_or_add(key, []).append([file])
	_read.append(file)


## Drops an entry that was put aside, because a later file replaces it.
func replace(key: String, file: FcJsonFile) -> void:
	if key in _aside:
		_note_replaced(key, _aside[key].pop_back()[0], file)
		_aside.erase(key)


## Adds a file that edits an entry. Returns [code]false[/code] if no such entry was put aside.
func edit(key: String, file: FcJsonFile) -> bool:
	if key in _aside:
		_aside[key][-1].append(file)
	return key in _aside


func _note_replaced(key: String, was: FcJsonFile, by: FcJsonFile) -> void:
	_loader.db.replaced.append("%s '%s' from %s replaced by %s" % [key.get_slice("/", 0), key.get_slice("/", 1), was.name, by.name])


## Returns the ids of entries of a kind that are not part of the campaign, to suggest one in a
## message.
func ids(kind: StringName) -> Array:
	return (_aside.keys() + bases.keys()).filter(func(key: String) -> bool: return key.get_slice("/", 0) == kind) \
			.map(func(key: String) -> String: return key.get_slice("/", 1))


# Once all are read

## Makes all entries that were put aside, each after its original. An entry with a mistake is
## reported and dropped. If the remaining ones all wait for each other, their [code]like[/code]
## forms a circle, which is broken up and reported.
func make() -> void:
	if _aside.is_empty():
		return
	for waiting in _filler.pending:
		_waits.get_or_add(waiting.record, []).append(waiting)
	while _aside:
		var is_stuck := true
		for key: String in _aside.keys():
			if _base_key(key) not in _aside:
				_make(key)
				is_stuck = false
		if is_stuck:
			_break_circle()


## Returns the key of the entry that another one copies.
func _base_key(key: String) -> String:
	return "%s/%s" % [key.get_slice("/", 0), _aside[key][-1][0].data.get("like", "")]


## Reports a circle of entries that copy each other, and drops the one that was read last.
func _break_circle() -> void:
	var last: String = _aside.keys()[0]
	for i in _aside.size():                 # so many steps on it is in a circle, wherever it began
		last = _base_key(last)
	for key in _way_round(last):
		if _read.find(_aside[key][-1][0]) > _read.find(_aside[last][-1][0]):
			last = key
	var way := _way_round(last).map(func(key: String) -> String: return key.get_slice("/", 1))
	var file: FcJsonFile = _aside[last][-1][0]
	if way.size() == 1:
		var kind := FcKindTables.of(last.get_slice("/", 0))
		_loader.report.error(file.name, file.line_of("like"), "%s cannot be like itself." % FcRecordFiller.article(kind.spoken),
				"To change the one that is there, write \"edit\": true instead." if _aside[last].size() > 1 or _loader.db.find(kind.id, way[0]) else "Name another.")
	else:
		_loader.report.error(file.name, file.line_of("like"), "\"like\" goes round in a circle: %s, %s." % [", ".join(way), way[0]],
				"One of them must say everything itself.")
	_drop(last)


## Returns all keys of a circle, starting with [param key].
func _way_round(key: String) -> Array[String]:
	var way: Array[String] = [key]
	while _base_key(way[-1]) != key:
		way.append(_base_key(way[-1]))
	return way


## Makes one entry, whose original is ready.
func _make(key: String) -> void:
	var files: Array = _aside[key][-1]
	var file: FcJsonFile = files[0]
	var kind := FcKindTables.of(key.get_slice("/", 0))
	var record := kind.make(key.get_slice("/", 1))
	record.source = file.name
	var is_copy := "like" in file.data
	var is_abstract: bool = "abstract" in file.data and _filler.word_of(words()[1], file) == true
	var base := _base_of(file, kind) if is_copy else null
	var before := _filler.pending.size()
	var lacks: Array = kind.fields().filter(func(field: FcField) -> bool: return field.required) if not is_copy else _lacks.get(base, []) if base else []
	lacks = lacks.filter(func(field: FcField) -> bool: return field.name not in file.data)
	var is_sound := true
	if is_abstract and _loader.db.find(kind.id, record.id):
		is_sound = false
		_loader.report.error(file.name, file.line_of("abstract"), "the game has %s \"%s\" already, so this cannot be abstract."
				% [FcRecordFiller.article(kind.spoken), record.id], "Give the file another name.")
	elif is_copy and not base:
		is_sound = false                    # which was told
	elif is_copy:
		_take_over(record, base)
		if "name" in file.data:             # it goes by that everywhere
			for property in kind.named_after:
				record.set(property, "")
		is_sound = _filler.edit(record, file)
		for field: FcField in lacks if not is_abstract else []:
			is_sound = false
			_loader.report.error(file.name, file.line_of("like"), "%s needs \"%s\", which \"%s\" leaves to those that are like it."
					% [FcRecordFiller.article(kind.spoken), field.name, base.id], "Add it. (%s)" % field.help)
	else:
		is_sound = _filler.fill(record, file, is_abstract)
	if not is_sound:
		_drop(key)
		return
	for i in range(1, _aside[key].size()):
		_note_replaced(key, _aside[key][i - 1][0], _aside[key][i][0])
	_aside.erase(key)
	if base:
		like[record] = base
	if is_abstract:
		bases[key] = record
		_files[record] = files
	else:
		_loader.left_out.erase(key)
		_loader.read_from[record] = files
		_loader.db.put(record)
	for change: FcJsonFile in files.slice(1):
		if _filler.edit(record, change):
			lacks = lacks.filter(func(field: FcField) -> bool: return field.name not in change.data)
		record.source += ", changed by " + change.name
	_lacks[record] = lacks
	_waits[record] = _filler.pending.slice(before)


## Drops the last complete file of an entry. The entry of an earlier folder with the same id stays,
## if there is one, and gets the edits.
func _drop(key: String) -> void:
	var files: Array = _aside[key].pop_back()
	var kind := StringName(key.get_slice("/", 0))
	_loader.forget_clash(kind, key.get_slice("/", 1), files[0].plugin)
	if _aside[key].is_empty():
		_aside.erase(key)
		_loader._leave_out(kind, key.get_slice("/", 1), files[0])
	for change: FcJsonFile in files.slice(1):
		_loader._change(kind, key.get_slice("/", 1), change)


## Returns the original of a copy, or [code]null[/code] after reporting that there is none.
func _base_of(file: FcJsonFile, kind: FcRecordKind) -> FcRecord:
	var said: Variant = _filler.word_of(words()[0], file)
	if said == null:
		return null
	var key := "%s/%s" % [kind.id, said]
	var found: FcRecord = bases[key] if key in bases else _loader.db.find(kind.id, said)
	if not found and key in _loader.left_out:
		_loader.report.error(file.name, file.line_of("like"), "the %s it is like, \"%s\", was left out because of a problem in %s."
				% [kind.spoken, said, _loader.left_out[key].name])
	elif not found:
		_loader.report.error(file.name, file.line_of("like"), "there is no %s \"%s\" to be like." % [kind.spoken, said],
				FcRecordFiller.suggest(said, _loader._ids(kind.id) + ids(kind.id)))
	return found


# What a copy has of its base

## Copies all fields of the original to a new record. Lists, dictionaries and objects are
## duplicated, so that a change to one record does not affect the other. References that are not
## checked yet are copied too.
func _take_over(record: FcRecord, base: FcRecord) -> void:
	var waits: Array[FcRecordFiller.FcPending] = []
	for theirs: FcRecordFiller.FcPending in _waits.get(base, []):
		var same := FcRecordFiller.FcPending.new()
		for field: String in ["file", "path", "field", "type", "kinds", "wanted", "slot"]:
			same.set(field, theirs.get(field))
		same.record = record
		waits.append(same)
	_take_fields(record, base, {}, _waits.get(base, []), waits)
	record.made_up_as = base.face()
	_filler.pending.append_array(waits.filter(func(waiting: FcRecordFiller.FcPending) -> bool: return waiting.holder != null))


func _take_fields(into: Object, from: Object, made: Dictionary[Object, Object], theirs: Array, waits: Array[FcRecordFiller.FcPending]) -> void:
	made[from] = into
	_wait_here(into, from, theirs, waits)
	for property in from.get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and (into is not FcRecord or StringName(property["name"]) not in NOT_TAKEN):
			into.set(property["name"], _own(from.get(property["name"]), made, theirs, waits))


## Returns a deep copy of a value. Records and resources are not duplicated.
func _own(value: Variant, made: Dictionary[Object, Object], theirs: Array, waits: Array[FcRecordFiller.FcPending]) -> Variant:
	if value is Object:
		if value is FcRecord or value is Resource:
			return value
		if not made.has(value):
			_take_fields(value.get_script().new(), value, made, theirs, waits)
		return made[value]
	if value is not Array and value is not Dictionary:
		return value.duplicate() if typeof(value) >= TYPE_PACKED_BYTE_ARRAY else value
	var its: Variant = value.duplicate()
	for key: Variant in value.size() if value is Array else value:
		its[key] = _own(value[key], made, theirs, waits)
	_wait_here(its, value, theirs, waits)
	return its


## Points the references of the copy to its own objects instead of those of the original.
func _wait_here(into: Variant, from: Variant, theirs: Array, waits: Array[FcRecordFiller.FcPending]) -> void:
	for i in waits.size():
		if is_same(theirs[i].holder, from):
			waits[i].holder = into
		if is_same(theirs[i].slot, from):
			waits[i].slot = into


# After that

## Returns the files of a record, also of an abstract one.
func files_of(record: FcRecord) -> Array:
	return _loader.read_from.get(record, _files.get(record, []))


## Gives a copy the model of its original, unless it has one of its own.
func find_models(files: Dictionary[String, String]) -> void:
	for key in bases:
		if bases[key].kind in FcCampaignChecks.WITH_MODEL:
			FcCampaignChecks.find_model(bases[key], files)
	for record in like:
		if record.kind not in FcCampaignChecks.WITH_MODEL:
			continue
		var base := like[record]
		if FcCampaignChecks.model_by_name(record) not in files \
				and (record.look == base.look or FcCampaignChecks.model_by_look(record) not in files) \
				and not files_of(record).any(func(file: FcJsonFile) -> bool: return "model" in file.data):
			record.model = base.model
