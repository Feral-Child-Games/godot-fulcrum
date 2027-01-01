class_name FcViewLook
extends RefCounted
## Reads [code]look.json[/code], the file with the colors and strengths of the view.

const FILE := "res://addons/fulcrum/view/look.json"

static var _all := {}


## Returns a section of the file.
static func section(name: String) -> Dictionary:
	if _all.is_empty():
		_all = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _all[name]


## Returns a color from the section [code]colours[/code], in sRGB.
static func colour(name: String) -> Color:
	return Color(section("colours")[name])


static func colours(name: String) -> Array:
	return section("colours")[name]


static func light(name: String) -> float:
	return section("light")[name]
