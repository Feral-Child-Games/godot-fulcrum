class_name FcSaveText
extends Object
## Turns values into plain JSON and back without losing their types. JSON alone has no integers,
## names, vectors or colors.
##
## [method of] and [method fill] save and load a whole object. [method write] and [method read]
## convert one value whose type is known. [method pack] and [method unpack] convert values of any
## type, and mark the types that JSON does not have with [code]@[/code].

const LARGEST_EXACT := 9007199254740992 ## Integers beyond this are written as text, because JSON cannot hold them.


## Returns every script variable of an object as JSON values. A variable that holds an object is
## reported as an error and left out. Save that object with a call of its own.
static func of(object: Object) -> Dictionary:
	var saved := {}
	var untyped := _untyped(object)
	for field in fields(object):
		var value: Variant = object.get(field)
		if value is Object or value is Array and value.get_typed_builtin() == TYPE_OBJECT:
			push_error("%s is not saved: it holds objects." % field)
		else:
			saved[field] = pack(value) if field in untyped else write(value)
	return saved


## Puts saved values back into an object of the same class. A variable that is missing in the save,
## or has a different type now, keeps its value.
static func fill(object: Object, saved: Dictionary) -> void:
	var untyped := _untyped(object)
	for field in fields(object):
		if saved.has(field):
			object.set(field, unpack(saved[field]) if field in untyped else read(saved[field], object.get(field)))


## Returns the names of the script variables of an object.
static func fields(object: Object) -> Array[StringName]:
	var found: Array[StringName] = []
	for property in object.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			found.append(property.name)
	return found


## Returns the variables declared without a type. They can hold anything, so their type is saved
## too.
static func _untyped(object: Object) -> Array[StringName]:
	var found: Array[StringName] = []
	for property in object.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and property.type == TYPE_NIL:
			found.append(property.name)
	return found


## Returns a value as JSON values, without its type. To get it back, [method read] needs a value of
## the same type.
static func write(value: Variant) -> Variant:
	match typeof(value):
		TYPE_STRING_NAME: return str(value)
		TYPE_VECTOR2I: return [value.x, value.y]
		TYPE_VECTOR3I: return [value.x, value.y, value.z]
		TYPE_COLOR: return [value.r, value.g, value.b, value.a]
		TYPE_ARRAY when value.is_typed(): return value.map(write)
		TYPE_DICTIONARY when _has_plain_form(value):
			var table := {}
			for key: Variant in value:
				table[str(key)] = write(value[key])
			return table
	return pack(value)


## Returns [code]true[/code] if all keys are strings or names and all values have one declared type.
static func _has_plain_form(table: Dictionary) -> bool:
	return table.get_typed_key_builtin() in [TYPE_STRING, TYPE_STRING_NAME] and table.is_typed_value()


## Returns a saved value with the type of [param like], or [param like] itself if it does not fit.
static func read(saved: Variant, like: Variant) -> Variant:
	var type := typeof(like)
	if type == TYPE_ARRAY and like.is_typed() and saved is Array:
		var list: Array = like.duplicate()
		list.clear()                    # it keeps its type
		for item: Variant in saved:
			var value: Variant = _read_as(item, like.get_typed_builtin())
			if value != null:
				list.append(value)
		return list
	if type == TYPE_DICTIONARY and _has_plain_form(like) and saved is Dictionary:
		var table: Dictionary = like.duplicate()
		table.clear()
		for key: String in saved:
			var value: Variant = _read_as(saved[key], like.get_typed_value_builtin())
			if value != null:
				table[StringName(key)] = value
		return table
	var value: Variant = _read_as(saved, type)
	return like if value == null else value


## Returns [code]null[/code] if the saved value is not of this type.
static func _read_as(saved: Variant, type: int) -> Variant:
	var is_number := saved is float or saved is int
	match type:
		TYPE_INT when is_number: return int(saved)
		TYPE_FLOAT when is_number: return float(saved)
		TYPE_STRING_NAME when saved is String: return StringName(saved)
		TYPE_VECTOR2I when _is_numbers(saved, 2): return Vector2i(saved[0], saved[1])
		TYPE_VECTOR3I when _is_numbers(saved, 3): return Vector3i(saved[0], saved[1], saved[2])
		TYPE_COLOR when _is_numbers(saved, 4): return Color(saved[0], saved[1], saved[2], saved[3])
	var value: Variant = unpack(saved)
	return value if typeof(value) == type else null


static func _is_numbers(saved: Variant, count: int) -> bool:
	return saved is Array and saved.size() == count \
			and saved.all(func(n: Variant) -> bool: return n is float or n is int)


## Returns a value of any type as JSON values. Types that JSON does not have are marked.
static func pack(value: Variant) -> Variant:
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_STRING: return value
		TYPE_INT: return value if value > -LARGEST_EXACT and value < LARGEST_EXACT else {"@int": str(value)}
		TYPE_STRING_NAME: return {"@name": str(value)}
		TYPE_FLOAT:
			if value == floorf(value) and absf(value) < LARGEST_EXACT:
				return {"@float": value}
			# One number in ten comes back from text a hair different, so check.
			if JSON.parse_string(JSON.stringify(value, "", false, true)) == value:
				return value
			return {"@bytes": PackedFloat64Array([value]).to_byte_array().hex_encode()}
		TYPE_PACKED_FLOAT64_ARRAY: return {"@floats": value.to_byte_array().hex_encode()}
		TYPE_ARRAY:
			var items: Array = []
			items.assign(value.map(pack))
			return {"@list": value.get_typed_builtin(), "items": items} if value.is_typed() else items
		TYPE_DICTIONARY:
			if value.is_typed() or not value.keys().all(_is_plain_key):
				return {"@table": [value.get_typed_key_builtin(), value.get_typed_value_builtin()],
						"keys": value.keys().map(pack), "values": value.values().map(pack)}
			var table := {}
			for key: Variant in value:
				table[str(key)] = pack(value[key])
			return table
	return {"@value": JSON.from_native(value)}


static func _is_plain_key(key: Variant) -> bool:
	return (key is String or key is StringName) and not str(key).begins_with("@")


## Returns the value that was given to [method pack].
static func unpack(saved: Variant) -> Variant:
	if saved is float and saved == floorf(saved) and absf(saved) < LARGEST_EXACT:
		return int(saved)
	if saved is Array:
		return saved.map(unpack)
	if saved is not Dictionary:
		return saved
	if saved.has("@int"):
		return int(str(saved["@int"]))
	if saved.has("@name"):
		return StringName(str(saved["@name"]))
	if saved.has("@float"):
		return float(saved["@float"])
	if saved.has("@bytes"):
		return str(saved["@bytes"]).hex_decode().to_float64_array()[0]
	if saved.has("@floats"):
		return str(saved["@floats"]).hex_decode().to_float64_array()
	if saved.has("@value"):
		return JSON.to_native(saved["@value"])
	if saved.has("@list"):
		return Array(saved["items"].map(unpack), int(saved["@list"]), &"", null)
	if saved.has("@table"):
		var keys: Array = saved["keys"].map(unpack)
		var values: Array = saved["values"].map(unpack)
		var mapped := {}
		for i in keys.size():
			mapped[keys[i]] = values[i]
		return Dictionary(mapped, int(saved["@table"][0]), &"", null, int(saved["@table"][1]), &"", null)
	var table := {}
	for key: String in saved:
		table[key] = unpack(saved[key])
	return table
