class_name FcSchemaExport
extends Object
## Writes the documentation of the campaign format from the field tables: [code]fields.md[/code] and
## a JSON Schema for each kind of entry, with which an editor can complete and check a file.
## [code]run_check.gd[/code] calls it.


const OWN := "res://addons/fulcrum/campaign/schema"

## Text that [code]fields.md[/code] adds to a kind, by its folder, or to a rule, by its name.
const NOTES: Dictionary[String, Array] = {
	"ships": [
		"The faction in `behaves_as`, else in `fights_for`, supplies looks that the ship does not set: `exhaust`, `finish`, `shield_look`, `weapon_looks` and the look of `final_explosion`.",
		"Weapons fill the slots of their kind from the nose back, in pairs. Turrets fill the slots with the longest `muzzles` first. When slots run out, weapons share them.",
		"Ships with an `ether` or `whirl` have no exhaust unless they name one.",
	],
	"actors": [
		"A destroyed actor is back on the next visit. Nothing about actors is saved.",
		"Hitting or destroying one is no crime and earns no rating.",
		"Actors stay at height 0, and Godot's physics does not move them.",
		"When a shot could hit a ship and an actor in the same step, it hits the ship.",
		"Tractor beams damage actors but do not hold them. `deadly` stellars do not harm them.",
	],
	"classes": [
		"A ship that names no class gets one that fits by `least_length`, `most_length`, `least_mass` and `roles`. A class with none of these is only for ships that name it.",
	],
	"collisions": [
		"These never collide: ships with the same leader, and the leader; a carrier and its fighters; a ship and those that come to help, guard, scan or board it (for the player, a disabled target); ships in a gate or a jump.",
		"A ship that arrives, leaves its leader or finishes a scan passes through everything for four seconds, and until it is clear.",
		"AI ships do not steer around obstacles.",
	],
	"response": [
		"`bounce` deals damage once per contact. It deals it again half a second after the two have parted, or at once for a hit twice as hard.",
		"Without `drift`, a ship is thrown no faster than its top speed, or than what hit it was moving.",
	],
	"movement": [
		"`space_6dof`: Shots and beams hit the model itself, simplified by at most 4 units. Ships with another movement stay at height 0 and are hit as their outline.",
		"`space_6dof`: Gates, landing places, cargo, asteroids and gravity are at height 0. To land, enter a gate or pick up cargo, a ship must be as close in height as it must be from above. It can jump from any height.",
		"`space_6dof`: Ships level out in gates and jumps, and arrive at height 0. A ship steered only by headings returns to height 0, or to the height of its leader or destination.",
		"`space_6dof`: Turrets on the deck aim up to 88 degrees up and 10 down, turrets on the belly the reverse, turrets on the sides 85 both ways, and so do those of a `body` in a level. Fixed guns fire along the nose.",
		"`space_6dof`: Shots with a `movement` of their own stay at the height they were fired from.",
		"`space_6dof`: AI ships choose targets by distance on the plane. Radar and map show the view from above.",
		"`godot_rigid`: Two such ships bounce by their own `bounce` and `friction`. The entry in `collisions/` still sets the damage, but not `keeps`.",
		"`godot_rigid`: With a `turn_rate` of 0 a ship keeps spinning after a hit. Without `top_speed` and `thrust` it keeps moving as it was pushed.",
		"`godot_rigid`: The shape is the ship's outline, or a capsule without one. Bodies in your own Godot scenes never touch it.",
		"`godot_rigid`: This is the slowest type: a step takes about a third longer than with `drift`.",
		"`godot_rigid`: In fast headless runs Godot may print once that the Jolt job system exceeded its maximum number of jobs. It is harmless.",
	],
}
const MODELS := """
## Models

Models are glTF (`.glb`) with the nose toward +Z. Names inside a model mark its parts:

| Name | Marks |
|---|---|
| `gun_1`, `turret_1`, `missile_1`, `bay_1`, `mount_1` | A slot. An empty where the hull has the opening, or a separate mesh with an empty `muzzle_1` at each mouth, which is removed when another weapon is mounted. Its extras can hold the fields of a slot. A ship's `slots` replace all of these. |
| `ring_1` | A mesh that turns as one and carries the slots attached to it. |
| `engine_1` | An empty in an engine nozzle. Its extras can hold the nozzle's `radius` and an `exhaust`. |
| `lamp_port`, `lamp_star`, `lamp_stern` | Empties for the running lights. |
| `part_1` | A mesh that moves. Its extras can hold the fields of `moves`; an entry in `moves` wins. |
| `mouth` | An empty in the middle of a gate's opening, with +Z the way ships come out and its `radius` in the extras. |
| `shield` | A mesh that sets the shape of the shield. It is not drawn. |
| `skeleton`, or `skeleton_1`, `skeleton_2` | What is left when a ship is destroyed and its shell comes off. Several are limbs that let go in this order. Without one, the wreck shows a plain metal frame. |

- `models/ships/scout.glb` belongs to the ship `scout` without being named. The same goes for `actors`, `stellars` and `asteroids`. `models/looks/<look>.glb` serves everything with that look.
- `close-up/scout.glb` is an optional detailed version of `scout.glb`, shown in port and in the main menu. It needs the same names inside. A plug-in that replaces `scout.glb` drops the old close-up.
- The turrets of a station or gate fire its `weapon`. The nearest free one takes the shot.
- `scout.json` beside a model can correct it: `yaw` in degrees, `scale`, `offset` as `[x, y, z]` in model units, and `points`, which marks parts by name, such as `{"gun_1": [0, 0, 1]}`. `shield_off` is the distance between hull and shield as a share of the ship's length, or `"none"` for a shield that only lights up the hull.
- A material can name a surface finish in its extras: `{"finish": "satin"}`. `{"stone": true}` marks the rock a station stands on, which is scorched but stays when the station is destroyed.
- A model that cannot be shown is dropped and reported. A broken texture inside a model is only reported when the game first draws it.

### Level of detail and wrecks

Only needed if your own tools export models with this data.

- A surface can hold simpler versions of itself. `lods` in its extras is a list of `[size, accessor]`: the triangles to draw once parts of that size, in model units, are too small to see. All of them use the surface's vertices.
- A station can have a simpler second body for long distances. `gives_way` in the extras of a surface is the size of the parts that this body lacks, negative on its own surfaces and positive on those it replaces. Its first entry in `lods` has that size, and the detailed body ends with an empty entry at 1.35 times that.
- Vertices of a `skeleton` can hold: in `COLOR_0` the color, with exposure to the sky as alpha; in `TEXCOORD_0` how much light is left and how far it springs open, both 0 to 1; in `TEXCOORD_1` half the bone's thickness here and the largest in this limb, in model units; in `TANGENT` the direction away from the bone's middle. A limb without the last two crumbles.

## Sounds

A file in `sounds/` with one of these names replaces the game's own sound:

- Flight: `jump` (stretched to end as the ship leaves), `arrive`, `gate`, `cloak`, `uncloak`, `eject`, `board`, `dock`, `launch`, `scan`.
- Weapons, hits and wrecks that name no sound: `gun`, `heavy_gun`, `missile`, `shield`, `armor`, `blast`, `great_blast`.
- Interface: `alarm`, `press`, `open`, `close`, `refuse`.
- The player's escorts: `voice_0_order_1` to `voice_0_order_9` for orders, `voice_0_target_1` for targets, `voice_0_victory_1` for kills. The first number is the faction's `voice`. Odd and even last numbers are two speakers."""

## Folder for the files, unless another is given. A game that adds kinds or rules sets its own.
static var folder := OWN
## Where the inner fields and words of a field are described already in [code]fields.md[/code], by that
## description.
static var _told: Dictionary[String, String] = {}
static var more := ""               ## Text that a game adds to [code]fields.md[/code].


## Writes all files to the folder [param to] and returns a process exit code, 0 for success.
static func write(to: String) -> int:
	DirAccess.make_dir_recursive_absolute(to)
	_told.clear()
	var page := PackedStringArray([_opening()])
	for kind in FcKindTables.all:
		if not _save(to.path_join(kind.folder + ".schema.json"), JSON.stringify(_schema(kind), "  ", false) + "\n"):
			return 1
		page.append(_section(kind))
	page.append(MODELS)
	page.append(_effects())
	page.append(_places())
	page.append(_letters())
	if more:
		page.append(more)
	page.append(_rules())
	page.append(_closing())
	if not _save(to.path_join("campaign.schema.json"), JSON.stringify(_manifest_schema(), "  ", false) + "\n") \
			or not _save(to.path_join("fields.md"), "\n".join(page)):
		return 1
	print("Wrote %d schema files and fields.md to %s" % [FcKindTables.all.size() + 1, to])
	return 0


static func _save(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file or not file.store_string(text):
		printerr("Could not write ", path)
		return false
	return true


# JSON Schema

static func _schema(kind: FcRecordKind) -> Dictionary:
	var fields := kind.fields()
	var fresh := kind.make(&"")
	var properties := {
		"edit": {"type": "boolean", "description": "true changes only the fields listed here in an existing entry."},
	}
	for word in FcEntryCopies.words():
		properties[word.name] = _shape(word, null)
	var lists := {}
	for field in fields:
		properties[field.name] = _shape(field, fresh)
		if field.type == FcField.Type.LIST or field.type == FcField.Type.MAP:
			lists[field.name] = _shape(field, null)
			lists[field.name].erase("minItems")
	properties["add"] = {"type": "object", "description": "With `edit` or `like`: adds these to lists.",
			"properties": lists, "additionalProperties": false}
	var removals := {}
	for name: String in lists:
		removals[name] = {"type": "array", "items": {"type": "string"}}
	properties["remove"] = {"type": "object", "description": "With `edit` or `like`: removes these from lists.",
			"properties": removals, "additionalProperties": false}
	var schema := {
		"$schema": "http://json-schema.org/draft-07/schema#",
		"title": kind.spoken,
		"description": kind.about,
		"type": "object",
		"properties": properties,
		"patternProperties": {"^[_$]": {"description": "A note, ignored by the game."}},
		"additionalProperties": false,
	}
	var needed := fields.filter(func(f: FcField) -> bool: return f.required).map(func(f: FcField) -> String: return f.name)
	if needed:
		schema["if"] = {"not": {"anyOf": [{"required": ["edit"]}, {"required": ["like"]}, {"required": ["abstract"]}]}}
		schema["then"] = {"required": needed}
	return schema


static func _shape(field: FcField, owner: Variant, in_list := false, seen_rules: Array[StringName] = []) -> Dictionary:
	var shape := {}
	match field.type:
		FcField.Type.WHOLE, FcField.Type.NUMBER:
			shape["type"] = "integer" if field.type == FcField.Type.WHOLE else "number"
			shape["minimum"] = field.low
			if field.high < 1.0e9:
				shape["maximum"] = field.high
		FcField.Type.SWITCH:
			shape["type"] = "boolean"
		FcField.Type.CHOICE:
			shape["enum"] = field.choices.keys()
			if field.choice_help:
				shape["enumDescriptions"] = field.choices.keys().map(
						func(word: String) -> String: return field.choice_help.get(word, ""))
		FcField.Type.WORD, FcField.Type.REF, FcField.Type.SOUND:
			shape = {"type": "string", "pattern": "^[a-z0-9_-]+$"}
		FcField.Type.COLOR:
			shape = {"type": "string", "pattern": "^#[0-9a-fA-F]{6}$"}
		FcField.Type.POINT:
			shape = {"type": "array", "items": {"type": "number"},
					"minItems": 2 if field.size == 3 else field.size, "maxItems": field.size}
		FcField.Type.DATE:
			shape = {"type": "object", "additionalProperties": false, "properties": {
				"day": {"type": "integer", "minimum": 1, "maximum": 31},
				"month": {"type": "integer", "minimum": 1, "maximum": 12},
				"year": {"type": "integer", "minimum": 1}}}
		FcField.Type.PLACE:
			shape = {"anyOf": [{"type": "string"}, {"type": "object", "additionalProperties": false,
				"required": ["rule"], "properties": {
				"rule": {"enum": field.rules.map(_rule_name)}, "id": {"type": "string"}}}]}
		FcField.Type.OBJECT:
			if field.rule_type:
				if field.rule_type in seen_rules:
					shape = {"type": "object"}
				else:
					var next_seen := seen_rules.duplicate()
					next_seen.append(field.rule_type)
					var variants := FcRuleTypes.variants_of(field.rule_type, field.base_fields)
					var type_f := FcRuleTypes.type_field(field.rule_type)
					var forms := []
					for type in variants:
						var form := _object_shape([type_f] + variants[type], next_seen)
						form.properties["type"] = {"const": String(type), "description": type_f.choice_help[String(type)]}
						if not in_list:
							form.erase("required")          # what is like another or edits it may say one figure alone
						forms.append(form)
					shape = {"anyOf": forms} if forms else {"type": "object"}
			else:
				shape = _object_shape(field.fields, seen_rules)
				if field.variants:
					var forms := []
					for type in field.variants:
						var form := _object_shape(field.fields + field.variants[type], seen_rules)
						form.properties["type"] = {"const": String(type), "description": field.fields[0].choice_help[String(type)]}
						if field.turn and not in_list:
							form.erase("required")          # a rule's: what is like another or edits it may say one figure alone
						forms.append(form)
					shape = {"anyOf": forms}
		FcField.Type.LIST:
			shape = {"type": "array", "items": _shape(field.item, null, true, seen_rules)}
			if field.size:
				shape["minItems"] = field.size
				shape["maxItems"] = field.size
			elif field.most:
				shape["minItems"] = field.fewest
				shape["maxItems"] = field.most
		FcField.Type.MAP:
			shape = {"type": "object"}
			if field.key.type == FcField.Type.CHOICE:
				shape["additionalProperties"] = false
				var each := {}
				for word: String in field.key.choices:
					each[word] = _shape(field.item, null, false, seen_rules)
					if word in field.key.choice_help:
						each[word]["description"] = field.key.choice_help[word]
				shape["properties"] = each
			else:
				shape["additionalProperties"] = _shape(field.item, null, false, seen_rules)
		_:
			shape["type"] = "string"
	var about := _about(field, owner)
	if about:
		shape["description"] = about
	return shape


static func _object_shape(fields: Array, seen_rules: Array[StringName] = []) -> Dictionary:
	var properties := {}
	var needed := []
	for field: FcField in fields:
		properties[field.name] = _shape(field, null, false, seen_rules)
		if field.required:
			needed.append(field.name)
	var shape := {"type": "object", "properties": properties, "additionalProperties": false}
	if needed:
		shape["required"] = needed
	return shape


static func _manifest_schema() -> Dictionary:
	var properties := {}
	for name in FcManifest.HELP:
		var type := "string"
		if name in ["for", "requires", "conflicts", "after"]:
			type = "array"
		elif name == "rules":
			type = "object"
		elif name == "format":
			type = "integer"
		properties[name] = {"type": type, "description": FcManifest.HELP[name]}
		if type == "array":
			properties[name]["items"] = {"type": "string"}
	properties["kind"]["enum"] = ["campaign", "plugin"]
	var rules := {"profile": {"enum": _profiles()}}
	for name in FcManifest.rule_values():
		var usual: Variant = FcManifest.rules_class.new().get(name)
		if FcRuleTypes.all.has(name):
			rules[name] = _shape(FcRuleTypes.field(name), null)
			continue
		rules[name] = {"type": "boolean" if usual is bool else "integer" if usual is int
				else "number" if usual is float else "array" if usual is Array else "string",
				"description": FcManifest.rule_help.get(name, "")}
		if usual is float or usual is int:
			var limits := FcManifest.limits_of(name)
			rules[name]["minimum"] = limits.x
			if limits.y != INF:
				rules[name]["maximum"] = limits.y
		if usual is Array and name not in FcManifest.rule_words:
			rules[name]["items"] = {"type": "number"}
		elif usual is Array:
			rules[name]["items"] = {"enum": FcManifest.rule_words[name]}
		elif name in FcManifest.rule_words:
			rules[name]["enum"] = FcManifest.rule_words[name]
	properties["rules"]["properties"] = rules
	properties["rules"]["additionalProperties"] = false
	return {"$schema": "http://json-schema.org/draft-07/schema#", "title": "campaign.json", "type": "object",
			"required": ["format", "id", "name", "version", "kind"], "properties": properties,
			"patternProperties": {"^[_$]": {"description": "A note, ignored by the game."}},
			"additionalProperties": false}


# The written reference

static func _opening() -> String:
	return """# Field reference

Every kind of entry in a campaign, and every field it can have.

- Each entry is one JSON file: `ships/scout.json` is the ship with the id `scout`. Ids use a-z, 0-9, `_` and `-`.
- Fields marked **Needed** are required. All others have the default shown, or none.
- Distances are in units, times in seconds and angles in degrees. Angles run clockwise from up, or from a ship's nose.
- Positions are [right, down] on the map, and [right, forward] or [right, forward, up] on a ship.
- Fields whose name starts with `_` are notes and are ignored.
- Pictures go in `art/`, sounds in `sounds/`, music in `music/`, models in `models/`. Long texts can go in `text/`.
- `"like": "scout"` copies another entry of the same kind. List only what differs. The copy also uses the model of the original until it has its own.
- A plug-in's file replaces the entry with the same id. With `"edit": true` it changes only the fields it lists.
- With `like` or `edit`, `add` and `remove` change lists: `"add": { "links": ["my_system"] }`.
- Fields with a `type` also take the fields of that type. With `like` or `edit`, these can change without repeating the type.
- `"abstract": true` marks an entry that exists only to be copied.
- A reference to something that does not exist is reported and dropped.

[Models](#models) and [Sounds](#sounds) list the names that the game looks for in those files."""


static func _closing() -> String:
	return """## Updating this page

This page is generated. After changing a field, run:

```bash
godot --headless --path . -s addons/fulcrum/campaign/run_check.gd -- --game res://games/<your game> --export-schema
```
"""


static func _section(kind: FcRecordKind) -> String:
	var fresh := kind.make(&"")
	var lines := PackedStringArray(["\n## %s/\n" % kind.folder, kind.about + _notes(kind.folder), "",
			"| Field | Write | Meaning |", "|---|---|---|"])
	var after := PackedStringArray()
	for field in kind.fields():
		lines.append(_row(field, fresh))
		var details := "\n".join(_details(field))
		var alike := details.replace("`%s`" % field.name, "")
		if alike in _told:
			after.append("\n`%s` is the same as %s." % [field.name, _told[alike].trim_suffix(" in [%s/](#%s)" % [kind.folder, kind.folder])])
		elif details:
			_told[alike] = "`%s` in [%s/](#%s)" % [field.name, kind.folder, kind.folder]
			after.append(details)
	return "\n".join(lines + after)


static func _notes(about: String) -> String:
	return "\n\n" + "\n".join(NOTES[about].map(func(note: String) -> String: return "- " + note)) if about in NOTES else ""


static func _row(field: FcField, owner: Variant) -> String:
	return "| `%s` | %s | %s |" % [field.name, _write_as(field), _about(field, owner).replace("|", "\\|")]


static func _about(field: FcField, owner: Variant) -> String:
	var words := field.help
	if field.unit:                  # after what it is, before any second sentence
		var stop := words.find(". ")
		stop = stop if stop >= 0 else words.length() - 1
		words = "%s (%s)%s" % [words.left(stop), field.unit, words.substr(stop)]
	if field.required:
		words += " **Needed.**"
	elif owner is Object and "Defaults to" not in words:
		var usual := _default(field, owner)
		if usual:
			words += " Default %s." % usual
	return words.strip_edges()


## Returns the default value of a field as an author would write it, or an empty string if there is
## none.
static func _default(field: FcField, owner: Object) -> String:
	var value: Variant = owner.get(field.into)
	if value == null:
		return ""
	if value is Color and value.a == 0.0 or value is float and value / field.scale() < field.low:
		return ""
	match field.type:
		FcField.Type.WHOLE, FcField.Type.NUMBER:
			return _short(value / field.scale() + field.counts_from)
		FcField.Type.SWITCH:
			return str(value)
		FcField.Type.CHOICE:
			var word: Variant = field.choices.find_key(value)
			return "`%s`" % word if word else ""
		FcField.Type.COLOR:
			return "`#%s`" % value.to_html(false)
	return ""


## Returns a number with up to four digits after the decimal point, or with more if it is very
## small.
static func _short(number: float) -> String:
	return String.num(number, 4 if absf(number) >= 0.001 else 12).trim_suffix(".0")


static func _write_as(field: FcField) -> String:
	match field.type:
		FcField.Type.TEXT: return "text"
		FcField.Type.PROSE: return "text, or `@text/file.txt`"
		FcField.Type.WHOLE, FcField.Type.NUMBER:
			var kind := "whole number" if field.type == FcField.Type.WHOLE else "number"
			var open := field.low <= -1.0e6 and field.high >= 1.0e6
			return kind if open else "%s, %s" % [kind, FcRecordFiller.limits(field)]
		FcField.Type.SWITCH: return "true or false"
		FcField.Type.CHOICE: return "one word, below"
		FcField.Type.WORD:
			if field.defines or not field.pool:
				return "a word you choose"
			return FcKindTables.pools[field.pool][0]
		FcField.Type.REF:
			var names := field.kinds.map(func(kind: StringName) -> String: return FcKindTables.of(kind).spoken)
			return "id of %s" % FcRecordFiller.article(" or ".join(names))
		FcField.Type.CONDITION: return "condition"
		FcField.Type.SCRIPT: return "script"
		FcField.Type.POINT: return "[%s]" % ", ".join(range(field.size).map(func(_i: int) -> String: return "number"))
		FcField.Type.COLOR: return "`\"#rrggbb\"`"
		FcField.Type.DATE: return "`{ \"day\": 1, \"month\": 1, \"year\": 1 }`"
		FcField.Type.PLACE: return "id of %s, or a rule" % FcRecordFiller.article(FcKindTables.of(field.kinds[0]).spoken)
		FcField.Type.PICTURE: return "`art/file.png`"
		FcField.Type.MODEL: return "`models/file.glb`"
		FcField.Type.SOUND: return "name of a file in sounds/"
		FcField.Type.OBJECT: return "{ } with the fields below"
		FcField.Type.LIST:
			return "[ %s, ... ]" % _write_as(field.item).trim_suffix(", below") + (", below" if _is_choice(field.item) else "")
		_:
			return "{ %s: %s, ... }" % [_write_as(field.key).trim_suffix(", below"), _write_as(field.item)] \
					+ (", below" if _is_choice(field.key) else "")


static func _is_choice(field: FcField) -> bool:
	return field.type == FcField.Type.CHOICE


## Returns the words and inner fields of a field, which are printed below its table.
static func _details(field: FcField, seen_rules: Array[StringName] = []) -> PackedStringArray:
	var lines := PackedStringArray()
	var inner := field
	while inner.type == FcField.Type.LIST or inner.type == FcField.Type.MAP and inner.item.type == FcField.Type.OBJECT:
		inner = inner.item
	var words := inner.key if inner.type == FcField.Type.MAP else inner
	if words.type == FcField.Type.CHOICE and words.choice_help.is_empty():
		lines.append("\n`%s` words: %s." % [field.name, ", ".join(words.choices.keys().map(func(word: String) -> String: return "`%s`" % word))])
	elif words.type == FcField.Type.CHOICE:
		lines.append("\n`%s` words:\n" % field.name)
		for word: String in words.choices:
			var meaning: String = words.choice_help.get(word, "")
			lines.append("- `%s`%s" % [word, ": " + meaning if meaning else ""])
	elif words.type == FcField.Type.PLACE:
		lines.append("\n`%s` rules: %s. See [Places](#places)." % [field.name,
				", ".join(words.rules.map(func(rule: int) -> String: return "`%s`" % _rule_name(rule)))])
	elif inner.rule_type:
		if inner.rule_type not in seen_rules:
			var next_seen: Array[StringName] = seen_rules.duplicate()
			next_seen.append(inner.rule_type)
			lines.append(_way(field, inner, next_seen))
	elif inner.type == FcField.Type.OBJECT and inner.variants:
		lines.append("\nSee [Outfit effects](#outfit-effects) for the types of `%s`." % field.name)
	elif field.name == "rules":
		lines.append("\n`rules` can hold these [Rules](#rules): %s." % ", ".join(field.fields.map(func(one: FcField) -> String: return "`%s`" % one.name)))
	elif inner.type == FcField.Type.OBJECT:
		lines.append_array(["\nInside `%s`:\n" % field.name, "| Field | Write | Meaning |", "|---|---|---|"])
		var after := PackedStringArray()
		for part in inner.fields:
			lines.append(_row(part, null))
			after.append_array(_details(part, seen_rules))
		lines.append_array(after)
	return lines


static func _effects() -> String:
	return "\n## Outfit effects\n\nEach entry of `effects` has a `type` and the fields of that type, such as `{ \"type\": \"cargo\", \"amount\": 10 }`. Amounts count for each outfit owned.\n\n" \
			+ _types(FcKindTables.of(FcRecord.OUTFIT).fields().filter(func(field: FcField) -> bool: return field.name == "effects")[0].item)


static func _way(field: FcField, inner: FcField, seen_rules: Array[StringName]) -> String:
	var types := FcRuleTypes.variants_of(inner.rule_type, inner.base_fields)
	if types.is_empty():
		return "\n`%s` takes a `type` that a module or a game adds under `%s`.\n" % [field.name, inner.rule_type]
	var example := "{ \"type\": \"%s\" }" % types.keys()[0]
	return "\n`%s` types, such as `%s`:\n\n" % [field.name, example if field.type == FcField.Type.LIST else "\"%s\": %s" % [field.name, example]] \
			+ _types(inner, seen_rules)


## Returns a table of the types that a field can have, with the fields of each.
static func _types(item: FcField, seen_rules: Array[StringName] = []) -> String:
	var variants := FcRuleTypes.variants_of(item.rule_type, item.base_fields) if item.rule_type else item.variants
	var type_f := FcRuleTypes.type_field(item.rule_type) if item.rule_type else item.fields[0]
	var lines := PackedStringArray(["| Type | What it does | Fields |", "|---|---|---|"])
	var after := PackedStringArray()
	for type in variants:
		var parts := PackedStringArray()
		var its_script: Variant = type_f.choices[String(type)]
		var fresh: Variant = its_script.new() if its_script is GDScript else null
		for part: FcField in variants[type]:
			parts.append("`%s`: %s, %s" % [part.name, _write_as(part), _about(part, fresh)])
			for line in _details(part, seen_rules):
				after.append(line.replace("`%s` words" % part.name, "`%s` words for `%s`" % [part.name, type]))
		lines.append("| `%s` | %s | %s |" % [type, type_f.choice_help[String(type)], "<br>".join(parts) if parts else "none"])
	return "\n".join(lines + after)


static func _places() -> String:
	var lines := PackedStringArray(["\n## Places\n",
			"Fields that take a place accept an id or a rule, such as `{ \"rule\": \"owned_by\", \"id\": \"some_faction\" }`.\n",
			"| Rule | Meaning | Needs an `id` |", "|---|---|---|"])
	for rule in FcKindTables.place_help:
		var needs := "no"
		if rule == FcWorldRecords.FcPlace.Rule.EXACT:
			needs = "port or system"
		elif rule == FcWorldRecords.FcPlace.Rule.NEXT_TO:
			needs = "system"
		elif rule in FcKindTables.BY_FACTION and rule != FcWorldRecords.FcPlace.Rule.INDEPENDENT:
			needs = "faction"
		lines.append("| `%s` | %s | %s |" % [_rule_name(rule), FcKindTables.place_help[rule], needs])
	return "\n".join(lines)


static func _letters() -> String:
	if FcScriptText.conditions.is_empty():
		return "\n## Conditions and tags\n\nA game defines what conditions can test and which tags texts can contain. Without a game's own, every condition is true."
	var lines := PackedStringArray(["\n## Conditions\n",
			"A condition tests the state of the player, in fields such as `available_if`. Without one, it is true.\n",
			"- Write a letter, a colon and a name.",
			"- `!` is not, `&` is and, `|` is or, `( )` groups. `&` binds before `|`.",
			"- `[b:one b:two b:three] = 2` counts how many are true. `<` and `>` work too.\n",
			"Example: `b:met_the_smith & !(o:cargo_pod | e:far_harbor)`\n",
			"| Letter | True when | Example |", "|---|---|---|"])
	for letter in FcScriptText.conditions:
		var entry := FcScriptText.conditions[letter]
		lines.append("| `%s` | %s | `%s` |" % [letter, entry.means, entry.example])
	lines.append_array(["\n## Scripts\n",
			"A script is a list of commands, in fields such as `on_success`. They are separated by spaces and run in order.\n",
			"Example: `b:met_the_smith !b:owes_money G:cargo_pod S:the_long_way_home`\n",
			"| Letter | What it does | Example |", "|---|---|---|"])
	for letter in FcScriptText.commands:
		var entry := FcScriptText.commands[letter]
		lines.append("| `%s` | %s | `%s` |" % [entry.example[0], entry.means, entry.example])
	lines.append_array(["\n## Tags in text\n",
			"`{b:met_the_smith \"Welcome back.\" \"Who are you?\"}` shows the first text when the condition is true, else the second. The second is optional.\n",
			"| Tag | Becomes |", "|---|---|"])
	for tag in FcScriptText.tags:
		lines.append("| `<%s>` | %s |" % [tag, FcScriptText.tags[tag]])
	return "\n".join(lines)


static func _rules() -> String:
	var lines := PackedStringArray(["\n## campaign.json\n", "| Field | Meaning |", "|---|---|"])
	for name in FcManifest.HELP:
		lines.append("| `%s` | %s |" % [name, FcManifest.HELP[name]])
	lines.append_array(["\n### Rules\n",
			"Set them in `campaign.json`, such as `\"rules\": { \"ship_limit\": 40 }`. Unlike in other files, times are in ticks of 1/30 second. A step is half a tick. Shares and chances run from 0 to 1.%s\n"
					% (" `\"profile\"` starts from the rules of an older game, in its own column." if _profiles() else ""),
			"| Rule | Meaning | " + " | ".join(["Default"] + _profiles()) + " |", "|---|---|---" + "|---".repeat(_profiles().size()) + "|"])
	var sets: Dictionary[StringName, FcCampaignRules] = {&"": FcManifest.rules_class.new()}
	for game: StringName in _profiles():
		sets[game] = FcGameReader.rules_of(game)
	for name in FcManifest.rule_values():
		if name not in FcManifest.rule_help:
			printerr("Manifest.rule_help says nothing about ", name)
		var values := sets.keys().map(func(game: StringName) -> String:
			var value: Variant = sets[game].get(name)
			var told := "none" if name in FcManifest.rule_entries or value == null else ", ".join(value) if value is Array \
					else _short(value) if value is float else FcRuleTypes.type_of(name, value) if value is Object else str(value)
			return told.trim_suffix(".0"))
		lines.append("| `%s` | %s | %s |" % [name, FcManifest.rule_help.get(name, ""), " | ".join(values)])
	for name in FcManifest.rule_values():
		if FcRuleTypes.all.has(name):
			var field := FcRuleTypes.field(name)
			lines.append(_way(field, field, []) + _notes(name))
	return "\n".join(lines) + "\n"


## Returns the profiles that a campaign can start its rules from. Empty for the reference of the
## framework itself.
static func _profiles() -> Array[StringName]:
	return FcGameReader.known().keys() if folder != OWN else [] as Array[StringName]


static func _rule_name(rule: int) -> String:
	return FcWorldRecords.FcPlace.Rule.find_key(rule).to_lower()
