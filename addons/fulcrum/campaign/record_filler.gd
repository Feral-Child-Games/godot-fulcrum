class_name FcRecordFiller
extends RefCounted
## Checks the data of an entry against the fields of its kind and stores it in a record. Mistakes
## are reported and skipped, and the rest of the entry still counts. What can only be checked once
## all files are read is collected in [member pending], [member scripts] and [member words].


## A name in a file that refers to something else: an entry, a picture, a model or a sound.
class FcPending:
	var file: FcJsonFile            ## The file it is in.
	## Path of the field in the file, such as [code]mounts[2].weapon[/code].
	var path := ""
	var line: int:                  ## Line in the file. Slow to find, so only use it in messages.
		get: return file.line_of(path)
	var field := ""                 ## Name of the field.
	var type := FcField.Type.REF    ## What it refers to.
	var kinds: Array[StringName] = []  ## Kinds of entry it can name.
	var wanted := ""                ## The id or path it names.
	var record: FcRecord              ## The record that has the field.
	var holder: Variant             ## The object, list or dictionary that holds the value.
	## Property or key of the value in [member holder], or the item itself in a list.
	var slot: Variant


## A condition, a script, or a text for the player that can contain conditions and tags.
class FcWritten:
	var file: FcJsonFile            ## The file it is in.
	var path := ""                  ## Path of the field in the file.
	var line: int:                  ## Line in the file. Slow to find, so only use it in messages.
		get: return file.line_of(path)
	var field := ""                 ## Name of the field, or empty for a text file.
	var type := FcField.Type.CONDITION
	var text := ""                  ## What it says.


## A word that the author chooses, such as a class of factions.
class FcWord:
	var file: FcJsonFile            ## The file it is in.
	var path := ""                  ## Path of the field in the file.
	var line: int:                  ## Line in the file. Slow to find, so only use it in messages.
		get: return file.line_of(path)
	var field := ""                 ## Name of the field.
	var word := ""
	## The group of words it belongs to. See [member FcKindTables.pools].
	var pool: StringName
	## If [code]true[/code], this field gives the word its meaning. Otherwise it only uses it.
	var defines := false


## Words that a file can have besides the fields of its entry.
const EDIT_WORDS: Array[String] = ["edit", "add", "remove", "like", "abstract"]

var report: FcCampaignReport
var db: FcCampaignDb
## Names whose entries and files must be checked once everything is read.
var pending: Array[FcPending] = []
## Conditions, scripts and texts to check once everything is read.
var scripts: Array[FcWritten] = []
var words: Array[FcWord] = []       ## Chosen words to check once everything is read.

var _file: FcJsonFile
var _record: FcRecord
var _is_abstract := false       ## If [code]true[/code], required fields can be missing.


func _init(into: FcCampaignDb, reporting: FcCampaignReport) -> void:
	db = into
	report = reporting


## Fills a record from a file. Returns [code]false[/code] if something required is missing, so that
## the record cannot be used.
func fill(record: FcRecord, file: FcJsonFile, is_abstract := false) -> bool:
	_file = file
	_record = record
	_is_abstract = is_abstract
	return _fill(record, FcKindTables.of(record.kind).fields(), file.data, "", false,
			FcKindTables.of(record.kind).spoken)


## Changes the fields of a record that a file with [code]"edit": true[/code] lists. Returns
## [code]false[/code] if the value of a required field was wrong. That field keeps its old value.
func edit(record: FcRecord, file: FcJsonFile) -> bool:
	_file = file
	_record = record
	var data := file.data
	var fields := FcKindTables.of(record.kind).fields()
	var is_sound := _fill(record, fields, data, "", true, FcKindTables.of(record.kind).spoken)
	for action: String in ["add", "remove"]:
		if action not in data:
			continue
		if data[action] is not Dictionary:
			_wrong(action, "\"%s\" must be a group of fields." % action,
					"For example \"%s\": { \"links\": [\"some_system\"] }." % action)
			continue
		for name: String in data[action]:
			if name.begins_with("_"):
				continue
			var path := "%s.%s" % [action, name]
			var field := _find(fields, name)
			if not field:
				_unknown(name, fields, path, FcKindTables.of(record.kind).spoken)
			elif field.type != FcField.Type.LIST and field.type != FcField.Type.MAP:
				_wrong(path, "\"%s\" works only on lists, and \"%s\" is not one." % [action, name],
						"Write \"%s\" beside \"edit\" to change it." % name)
			elif action == "add":
				_add(_read_container(record, field), field, data[action][name], path)
			else:
				_remove(_read_container(record, field), data[action][name], path, field.fewest)
	return is_sound


## Returns the value of a field that does not belong to a record, such as [code]like[/code]. Returns
## [code]null[/code] after reporting what is wrong with it.
func word_of(field: FcField, file: FcJsonFile) -> Variant:
	_file = file
	return convert_value(field, file.data[field.name], field.name)


## Returns the value of a rule in [code]campaign.json[/code] that is of a type registered in
## [FcRuleTypes], or [code]null[/code] after reporting what is wrong with it.
func rule_of(name: String, value: Variant, file: FcJsonFile) -> Variant:
	_file = file
	return convert_value(FcRuleTypes.field(name), value, "rules." + name)


## Checks fields that are not in a campaign file, such as the extras of a model. Unknown fields are
## ignored. [param shown] is the file name for messages.
func check_words(fields: Array, data: Dictionary, shown: String) -> void:
	_file = FcJsonFile.new()
	_file.name = shown
	for field: FcField in fields:
		if field.name in data:
			convert_value(field, data[field.name], field.name)


# Filling

## Fills [param target] from [param data]. [param at] is the path of the data in the file. Returns
## [code]false[/code] if a required field is missing or wrong.
func _fill(target: Variant, fields: Array, data: Dictionary, at: String, editing: bool,
		spoken: String, skip_type := false) -> bool:
	var complete := true
	var known := {}
	for field: FcField in fields:
		known[field.name] = true
	for name: String in data:
		if name not in known and not name.begins_with("_") and not name.begins_with("$") \
				and (at != "" or name not in EDIT_WORDS):
			_unknown(name, fields, _join(at, name), spoken)
	for field: FcField in fields:
		if field.name not in data:
			if field.required and not editing and (at or not _is_abstract):
				_wrong(at, "%s needs \"%s\"." % [article(spoken), field.name], "Add it. (%s)" % field.help)
				complete = false
			elif field.fallback != null and not editing:
				_store(target, field, field.fallback)
			continue
		var path := _join(at, field.name)
		var before := pending.size()
		if field.type == FcField.Type.OBJECT and not field.rule_type and field.make.is_null() and not field.turn and _read(target, field) != null:
			# A part the record has already, such as a weapon's trail.
			if data[field.name] is Dictionary:
				_fill(_read(target, field), field.fields, data[field.name], path, editing, field.name)
			else:
				_wrong(path, "\"%s\" must be a group of fields in { }." % field.name)
			continue
		if (field.variants or field.rule_type) and _add_to(_read(target, field), field, data[field.name], path):
			continue
		var value: Variant = convert_value(field, data[field.name], path)
		if value == null:
			complete = complete and not field.required
			continue
		if skip_type and field.name == "type":
			continue
		_store(target, field, value)
		var kept: Variant = _read(target, field)
		for waiting: FcPending in pending.slice(before):
			if waiting.holder == null:
				var whole := field.type == FcField.Type.LIST or field.type == FcField.Type.MAP
				if whole:
					waiting.holder = kept
				elif target is FcRecord and not (field.into in target):
					waiting.holder = target.extra
					waiting.slot = StringName(field.into)
				else:
					waiting.holder = target
					waiting.slot = field.into
	for field: FcField in fields:
		if field.above and (field.name in data or field.above in data):
			_put_in_order(target, _find(fields, field.above), field, _join(at, field.name if field.name in data else field.above))
	return complete


## Changes the object that a field already has, if the new value has the same type. Fields it leaves
## out keep their values. Returns [code]false[/code] if there is no such object.
func _add_to(there: Variant, field: FcField, value: Variant, path: String) -> bool:
	if there is not Object or value is not Dictionary:
		return false
	if field.rule_type:
		var type := FcRuleTypes.type_of(field.rule_type, there)
		if not type or value.get("type", type) != type:
			return false
		var variants := FcRuleTypes.variants_of(field.rule_type, field.base_fields)
		var fields: Array = [FcRuleTypes.type_field(field.rule_type)] + variants[StringName(type)]
		_fill(there, fields, value, path, true, "\"%s\" %s" % [type, field.name], true)
		return true
	var type: Variant = field.fields[0].choices.find_key(there.get_script())
	if type == null or value.get("type", type) != type:
		return false
	_fill(there, field.fields + field.variants[StringName(type)], value, path, true, "\"%s\" %s" % [type, field.name])
	return true


## Swaps the values of two fields if the lower limit is above the upper one, and reports it.
func _put_in_order(target: Variant, lower: FcField, upper: FcField, path: String) -> void:
	var least: Variant = target.get(lower.into)
	var most: Variant = target.get(upper.into)
	if least == null or most == null or least <= most or most == 0 and upper.zero_is_none:
		return
	_wrong(path, "\"%s\" is above \"%s\", so they were taken the other way round." % [lower.name, upper.name])
	target.set(lower.into, most)
	target.set(upper.into, least)


## Checks a value and converts it to the form that the record uses. Returns [code]null[/code] after
## reporting what is wrong with it.
func convert_value(field: FcField, value: Variant, path: String) -> Variant:
	var result: Variant = null
	match field.type:
		FcField.Type.TEXT, FcField.Type.CONDITION, FcField.Type.SCRIPT:
			result = _text(value, path)
			if result != null:
				_note_script(field.type, result, path)
		FcField.Type.PROSE:
			result = _prose(value, path)
		FcField.Type.WHOLE, FcField.Type.NUMBER:
			result = _number(field, value, path)
		FcField.Type.SWITCH:
			if value is bool:
				result = value
			else:
				_wrong(path, "%s must be true or false." % _named(path))
		FcField.Type.CHOICE:
			result = _text(value, path)
			if result != null and result not in field.choices:
				_wrong(path, "%s cannot be \"%s\"." % [_named(path), result],
						suggest(result, field.choices.keys(), true))
				result = null
			elif result != null:
				result = field.choices[result]
		FcField.Type.WORD:
			result = _id(value, path)
			if result != null and field.pool:
				var word := FcWord.new()
				word.file = _file
				word.path = path
				word.field = _last_name(path)
				word.word = result
				word.pool = field.pool
				word.defines = field.defines
				words.append(word)
		FcField.Type.REF:
			result = _id(value, path)
			if result != null and result not in field.also:
				_wait(field.type, field.kinds, result, path)
		FcField.Type.SOUND:
			result = _id(value, path)
			if result != null:
				_wait(field.type, [], result, path)
		FcField.Type.PICTURE, FcField.Type.MODEL:
			result = _text(value, path)
			if result != null:
				_wait(field.type, [], result, path)
		FcField.Type.POINT:
			result = _point(field, value, path)
		FcField.Type.COLOR:
			result = _text(value, path)
			if result != null:
				if result.begins_with("#") and result.length() == 7 and result.is_valid_html_color():
					result = Color.html(result)
				else:
					_wrong(path, "%s is \"%s\", which is not a color." % [_named(path), result],
							"Write it as \"#rrggbb\", such as \"#ff8800\".")
					result = null
		FcField.Type.DATE:
			result = _date(value, path)
		FcField.Type.PLACE:
			result = _place(field, value, path)
		FcField.Type.OBJECT:
			result = _object(field, value, path)
		FcField.Type.LIST:
			result = _list(field, value, path)
		FcField.Type.MAP:
			result = _map(field, value, path)
	if result != null and field.turn:
		result = field.turn.call(result)
	return result


static func _read(target: Variant, field: FcField) -> Variant:
	if target is Dictionary:
		return target.get(field.into)
	if field.into in target:
		return target.get(field.into)
	if target is FcRecord:
		return target.extra.get(StringName(field.into))
	return null


static func _read_container(target: Variant, field: FcField) -> Variant:
	if target is Dictionary:
		return target[field.into]
	if field.into in target:
		return target.get(field.into)
	if target is FcRecord:
		var key := StringName(field.into)
		if not target.extra.has(key):
			target.extra[key] = {} if field.type == FcField.Type.MAP else []
		return target.extra[key]
	return null


## Stores a value in a record, object or dictionary. Fields that the record does not have go to
## [member FcRecord.extra].
static func _store(target: Variant, field: FcField, value: Variant) -> void:
	if target is Dictionary:
		target[field.into] = value
		return
	if not (field.into in target) and target is FcRecord:
		var key := StringName(field.into)
		if field.type == FcField.Type.MAP and target.extra.get(key) is Dictionary:
			var existing: Dictionary = target.extra[key]
			existing.clear()
			_merge(existing, value)
		else:
			target.extra[key] = value
		return
	var now: Variant = target.get(field.into)
	match typeof(now):
		TYPE_DICTIONARY:
			now.clear()
			_merge(now, value)
		TYPE_ARRAY:
			now.assign(value)
		TYPE_PACKED_VECTOR2_ARRAY:
			target.set(field.into, PackedVector2Array(value))
		TYPE_PACKED_INT32_ARRAY:
			target.set(field.into, PackedInt32Array(value))
		TYPE_VECTOR2I:
			target.set(field.into, Vector2i(value))
		TYPE_STRING_NAME:
			target.set(field.into, StringName(value))
		_:
			target.set(field.into, value)


## Adds a value to a list or dictionary. A list of words sets each of them to [code]true[/code] in a
## dictionary.
static func _merge(into: Variant, value: Variant) -> void:
	if value is Dictionary:
		for key: Variant in value:
			into[key] = value[key]
	elif into is Dictionary:
		for word: Variant in value:
			into[StringName(word)] = true
	else:
		for item: Variant in value:
			if item is Object or item not in into:
				into.append(item)


func _add(holder: Variant, field: FcField, value: Variant, path: String) -> void:
	var before := pending.size()
	var more: Variant = convert_value(field, value, path)
	if more == null:
		return
	_merge(holder, more)
	for waiting: FcPending in pending.slice(before):
		if waiting.holder == null:
			waiting.holder = holder


func _remove(holder: Variant, value: Variant, path: String, fewest: int) -> void:
	if value is not Array:
		_wrong(path, "%s must be a list in [ ]." % _named(path))
		return
	for i: int in value.size():
		var word := StringName(str(value[i]))
		var found := false
		if holder is Dictionary:
			found = holder.erase(word)
		else:
			for item: Variant in holder.duplicate():
				if _is_called(item, word):
					found = true
					if holder.size() > fewest:
						holder.erase(item)
					else:
						_wrong("%s[%d]" % [path, i], "\"%s\" cannot be removed, for %s must keep %d." % [word, _named(path), fewest])
		if not found:
			_wrong("%s[%d]" % [path, i], "\"%s\" is not in %s, so it cannot be removed."
					% [word, _named(path)], suggest(word, _names_in(holder)))


## Returns [code]true[/code] if an item of a list has this name: that of its slot, if it has one, or
## else that of an entry it refers to.
static func _is_called(item: Variant, word: StringName) -> bool:
	if item is Object:
		if "slot" in item:
			var slot_name: Variant = item.get("slot")
			if slot_name is StringName and slot_name != &"":
				return slot_name == word
			if slot_name is String and slot_name != "":
				return StringName(slot_name) == word
		for property: Dictionary in item.get_property_list():
			if property.type == TYPE_STRING_NAME and item.get(property.name) == word:
				return true
		return false
	if item is Dictionary:
		if "slot" in item and str(item["slot"]) != "":
			return StringName(str(item["slot"])) == word
		return word in item.values()
	return str(item) == word


static func _names_in(holder: Variant) -> Array:
	var names := []
	for item: Variant in holder:
		if item is Object and "slot" in item and str(item.get("slot")) != "":
			names.append(str(item.get("slot")))
		elif item is not Object and item is not Dictionary:
			names.append(str(item))
	return names


# One value at a time

func _text(value: Variant, path: String) -> Variant:
	if value is String:
		return value
	_wrong(path, "%s must be text in double quotes." % _named(path))
	return null


func _id(value: Variant, path: String) -> Variant:
	if value is not String:
		_wrong(path, "%s must be a name in double quotes." % _named(path))
		return null
	if not is_id(value):
		_wrong(path, "%s is \"%s\". Names use only a-z, 0-9, _ and -." % [_named(path), value],
				"Did you mean \"%s\"?" % as_id(value) if as_id(value) else "")
		return null
	return value


## Returns [code]true[/code] if a text is a valid id: only a-z, 0-9, _ and -.
static func is_id(word: String) -> bool:
	return word != "" and word == as_id(word)


## Returns a text as a valid id: in lower case, with _ for spaces and without other characters. Can
## be empty.
static func as_id(word: String) -> String:
	var clean := ""
	for letter in word.strip_edges().to_lower().replace(" ", "_"):
		if letter in "abcdefghijklmnopqrstuvwxyz0123456789_-":
			clean += letter
	return clean


## Returns the id of a text entry. A text in the field itself becomes a new entry;
## [code]"@text/file.txt"[/code] names an existing one.
func _prose(value: Variant, path: String) -> Variant:
	if value is not String:
		_wrong(path, "%s must be text in double quotes." % _named(path))
		return null
	if value.begins_with("@"):
		if not value.begins_with("@text/"):
			_wrong(path, "%s names \"%s\", but long text must be in the text folder." % [_named(path), value],
					"Move it there and write \"@text/%s\"." % value.substr(1).get_file())
			return null
		var id: String = value.trim_prefix("@text/").get_basename()
		_wait(FcField.Type.REF, [FcRecord.TEXT], id, path)
		return id
	if is_id(value) and db.find(FcRecord.TEXT, value):
		report.warn(_file.name, _file.line_of(path), "%s is the single word \"%s\"." % [_named(path), value],
				"To use that file, write \"@text/%s.txt\"." % value)
	var words_here := FcKindTables.of(FcRecord.TEXT).make("%s.%s.%s" % [_record.kind, _record.id, path]) as FcWorldRecords.FcText
	words_here.source = _record.source
	words_here.body = value
	_note_script(FcField.Type.PROSE, value, path)
	db.put(words_here)
	return String(words_here.id)


func _number(field: FcField, value: Variant, path: String) -> Variant:
	if value is not float and value is not int:
		_wrong(path, "%s must be a number, without quotes." % _named(path))
		return null
	if field.type == FcField.Type.WHOLE and value != floorf(value):
		_wrong(path, "%s is %s. It must be a whole number." % [_named(path), value])
		return null
	if value < field.low or value > field.high:
		_wrong(path, "%s is %s. It must be %s." % [_named(path), _plain(value), limits(field)])
		return null
	if field.type == FcField.Type.WHOLE:
		return int(value) - field.counts_from
	return value * field.scale()


## Returns the limits of a number field as text for messages.
static func limits(field: FcField) -> String:
	if field.high >= 1.0e9:
		return "%s or more" % _plain(field.low)
	return "between %s and %s" % [_plain(field.low), _plain(field.high)]


static func _plain(value: float) -> String:
	return str(int(value)) if value == floorf(value) else str(value)


func _point(field: FcField, value: Variant, path: String) -> Variant:
	var least := mini(field.size, 2) if field.size == 3 else field.size
	var right: bool = value is Array and value.size() >= least and value.size() <= field.size
	if right:
		for part: Variant in value:
			right = right and (part is float or part is int)
	if not right:
		_wrong(path, "%s must be %d numbers." % [_named(path), least],
				"For example [%s]." % ", ".join(range(10, 10 + least * 10, 10)))
		return null
	match field.size:
		2: return Vector2(value[0], value[1])
		3: return Vector3(value[0], value[1], value[2] if value.size() > 2 else 0.0)
		_: return Rect2(value[0], value[1], value[2], value[3])


func _date(value: Variant, path: String) -> Variant:
	if value is not Dictionary:
		_wrong(path, "%s must be a date." % _named(path),
				"For example { \"day\": 4, \"month\": 11, \"year\": 310 }.")
		return null
	var parts := Vector3i.ZERO
	var names := ["day", "month", "year"]
	var most := [31, 12, 32767]
	for name: String in value:
		var i := names.find(name)
		if i < 0:
			_wrong(_join(path, name), "a date has day, month and year, not \"%s\"." % name)
		else:
			var part: Variant = _number(FcField.whole(name, "", 1, most[i]), value[name], _join(path, name))
			parts[i] = part if part != null else 0
	return parts


func _place(field: FcField, value: Variant, path: String) -> Variant:
	var place := FcWorldRecords.FcPlace.new()
	var wanted: Variant = null
	var rule_path := path
	if value is String:
		place.rule = FcWorldRecords.FcPlace.Rule.EXACT
		wanted = value
	elif value is Dictionary:
		for name: String in value:
			if name != "rule" and name != "id":
				_wrong(_join(path, name), "a place has only \"rule\" and \"id\", not \"%s\"." % name)
		var allowed := {}
		for rule: int in field.rules:
			allowed[FcWorldRecords.FcPlace.Rule.find_key(rule).to_lower()] = rule
		var word: Variant = value.get("rule", "")
		if word not in allowed:
			_wrong(_join(path, "rule"), "%s has the rule \"%s\", which it cannot use." % [_named(path), word],
					suggest(str(word), allowed.keys(), true))
			return null
		place.rule = allowed[word]
		wanted = value.get("id")
		rule_path = _join(path, "id")
	else:
		_wrong(path, "%s must be the name of a place, or a rule for choosing one." % _named(path),
				"For example { \"rule\": \"owned_by\", \"id\": \"some_faction\" }.")
		return null
	var kinds: Array[StringName] = []
	match place.rule:
		FcWorldRecords.FcPlace.Rule.EXACT:
			kinds = field.kinds
		FcWorldRecords.FcPlace.Rule.NEXT_TO:
			kinds = [FcRecord.SYSTEM]
		FcWorldRecords.FcPlace.Rule.OWNED_BY, FcWorldRecords.FcPlace.Rule.ALLY_OF, \
		FcWorldRecords.FcPlace.Rule.NOT_OWNED_BY, FcWorldRecords.FcPlace.Rule.ENEMY_OF, \
		FcWorldRecords.FcPlace.Rule.CLASS_OF, FcWorldRecords.FcPlace.Rule.NOT_CLASS_OF:
			kinds = [FcRecord.FACTION]
	if kinds.is_empty():
		return place
	if wanted == null:
		_wrong(path, "%s needs an \"id\" naming %s." % [_named(path), article(FcKindTables.of(kinds[0]).spoken)])
		return null
	var id: Variant = _id(wanted, rule_path)
	if id == null:
		return null
	place.id = id
	_wait(FcField.Type.REF, kinds, id, rule_path)
	return place


func _object(field: FcField, value: Variant, path: String) -> Variant:
	if value is not Dictionary:
		_wrong(path, "%s must be a group of fields in { }." % _named(path))
		return null
	var made: Variant
	var fields: Array = field.fields
	var spoken := _spoken(path)
	var skip_type := false
	if field.rule_type:
		skip_type = true
		var type_f := FcRuleTypes.type_field(field.rule_type)
		var variants := FcRuleTypes.variants_of(field.rule_type, field.base_fields)
		var type: Variant = value.get("type")
		if type is String and StringName(type) in variants:
			var script: GDScript = FcRuleTypes.types_of(field.rule_type)[type].its_script
			made = script.new()
			fields = [type_f] + variants[StringName(type)]
			spoken = "\"%s\" %s" % [type, field.name if field.name else String(field.rule_type)]
		else:
			made = {}
			fields = [type_f]
			value = {"type": type} if type != null else {}
	else:
		made = {} if field.make.is_null() else field.make.call()
		if field.variants:
			var type: Variant = value.get("type")
			if type is String and StringName(type) in field.variants:
				fields = fields + field.variants[StringName(type)]
				spoken = "\"%s\" %s" % [type, field.name if field.name else "effect"]
			else:
				# Without a type there is no telling which other fields belong.
				value = {"type": type} if type != null else {}
	var before := pending.size()
	if not _fill(made, fields, value, path, false, spoken, skip_type):
		return null
	if field.one_of and not field.one_of.any(func(name: String) -> bool: return name in value):
		_wrong(path, "%s needs %s." % [article(spoken), " or ".join(field.one_of.map(func(name: String) -> String: return "\"%s\"" % name))])
		return null
	# A line whose main entry turns out not to exist is no use, so the whole line goes.
	for waiting: FcPending in pending.slice(before):
		var part := _find(fields, waiting.field)
		if is_same(waiting.holder, made) and part and part.required:
			waiting.holder = null
			waiting.slot = made
	return made


func _list(field: FcField, value: Variant, path: String) -> Variant:
	if value is not Array:
		_wrong(path, "%s must be a list in [ ]." % _named(path))
		return null
	if field.size and value.size() != field.size:
		_wrong(path, "%s has %d values. It must have exactly %d." % [_named(path), value.size(), field.size])
		return null
	if value.size() < field.fewest or field.most and value.size() > field.most:
		_wrong(path, "%s has %d values. It takes %d to %d." % [_named(path), value.size(), field.fewest, field.most])
		return null
	var made := []
	for i: int in value.size():
		var before := pending.size()
		var item: Variant = convert_value(field.item, value[i], "%s[%d]" % [path, i])
		if item == null:
			continue
		made.append(item)
		for waiting: FcPending in pending.slice(before):
			if waiting.holder == null and waiting.slot == null:
				waiting.slot = item
	if field.size and made.size() != field.size:
		return null                 # one of them was wrong, and the rest would move up into its place
	if field.order:
		var right := made.duplicate()
		right.sort()
		if field.order < 0:
			right.reverse()
		if made != right and not (field.zero_is_none and made[-1] == 0):
			_wrong(path, "%s must go from the %s number, so it was put in that order."
					% [_named(path), "smallest to the largest" if field.order > 0 else "largest to the smallest"])
			made = right
	return PackedVector3Array(made) if field.item.type == FcField.Type.POINT and field.item.size == 3 else made


func _map(field: FcField, value: Variant, path: String) -> Variant:
	if value is not Dictionary:
		_wrong(path, "%s must be a group in { }." % _named(path))
		return null
	var made := {}
	for name: String in value:
		if name.begins_with("_"):
			continue
		var before := pending.size()
		var key: Variant = convert_value(field.key, name, _join(path, name))
		var item: Variant = convert_value(field.item, value[name], _join(path, name))
		if key == null or item == null:
			continue
		made[StringName(key)] = item
		for waiting: FcPending in pending.slice(before):
			if waiting.holder == null:
				waiting.slot = StringName(key)
	return made


# Notes for later

func _wait(type: FcField.Type, kinds: Array[StringName], wanted: String, path: String) -> void:
	var waiting := FcPending.new()
	waiting.file = _file
	waiting.path = path
	waiting.field = _last_name(path)
	waiting.type = type
	waiting.kinds = kinds
	waiting.wanted = wanted
	waiting.record = _record
	pending.append(waiting)


func _note_script(type: FcField.Type, text: String, path: String) -> void:
	if text.strip_edges() == "":
		return
	if type != FcField.Type.CONDITION and type != FcField.Type.SCRIPT and "{" not in text and "<" not in text:
		return
	var note := FcWritten.new()
	note.file = _file
	note.path = path
	note.field = _last_name(path)
	note.type = type
	note.text = text
	scripts.append(note)


# Words for messages

func _wrong(path: String, what: String, fix := "") -> void:
	report.error(_file.name, _file.line_of(path), what, fix)


func _unknown(name: String, fields: Array, path: String, spoken: String) -> void:
	var names := fields.map(func(f: FcField) -> String: return f.name)
	if spoken == "rules":
		if name in FcManifest.class_rules:
			_wrong(path, "\"%s\" is a rule for ships, so an actor cannot say it." % name, "Take it out.")
			return
		var is_one := name in FcManifest.rule_values()
		_wrong(path, ("\"%s\" holds for the whole game, so no class or ship can say it." if is_one else "\"%s\" is not a rule.") % name,
				"Move it to \"rules\" in campaign.json." if is_one else suggest(name, names))
		return
	_wrong(path, "%s has no field \"%s\"." % [article(spoken), name], suggest(name, names))


static func _find(fields: Array, name: String) -> FcField:
	for field: FcField in fields:
		if field.name == name:
			return field
	return null


## Returns the valid word that is most similar, as a sentence for messages. If none is similar,
## returns an empty string or, with [param list_all], a list of all valid words.
static func suggest(word: String, valid: Array, list_all := false) -> String:
	var best := ""
	var score := 0.6
	for other: Variant in valid:
		var near := _likeness(word.to_lower(), str(other).to_lower())
		if near > score:
			score = near
			best = str(other)
	if best:
		return "Did you mean \"%s\"?" % best
	return "It can be %s." % ", ".join(valid) if list_all and valid.size() <= 24 else ""


## Returns a word with "a" or "an" before it.
static func article(spoken: String) -> String:
	return ("an " if spoken[0] in "aeiou" else "a ") + spoken


## Returns how similar two words are, from 0 to 1. Each letter that is added, missing, changed or
## swapped lowers it.
static func _likeness(a: String, b: String) -> float:
	var longest := maxi(a.length(), b.length())
	if absi(a.length() - b.length()) * 2 > longest or longest > 40:
		return a.similarity(b)
	var row := range(b.length() + 1)
	var above := []
	for i in a.length():
		var two_above := above
		above = row
		row = [i + 1]
		for j in b.length():
			var steps := mini(mini(above[j + 1], row[j]) + 1, above[j] + int(a[i] != b[j]))
			if i > 0 and j > 0 and a[i] == b[j - 1] and a[i - 1] == b[j]:
				steps = mini(steps, two_above[j - 1] + 1)
			row.append(steps)
	return maxf(a.similarity(b), 1.0 - float(row[-1]) / longest)


static func _join(at: String, name: String) -> String:
	return "%s.%s" % [at, name] if at else name


## Returns the last name in a path: [code]weapon[/code] for [code]mounts[2].weapon[/code],
## [code]links[/code] for [code]links[3][/code].
static func _last_name(path: String) -> String:
	return path.get_slice(".", path.get_slice_count(".") - 1).get_slice("[", 0)


static func _named(path: String) -> String:
	return "\"%s\"" % _last_name(path)


static func _spoken(path: String) -> String:
	return "line of \"%s\"" % _last_name(path)
