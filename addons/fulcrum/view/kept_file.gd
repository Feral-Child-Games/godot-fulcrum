class_name FcKeptFile
extends Object
## Stores finished models as Godot resources, which load in a tenth of the time of a
## [code].glb[/code]. A game can create them when it is packed, with [method FcModelOrder.keep].
## They are never created during play.
##
## Such a file can contain code, so none is ever loaded from the folder of a campaign. Call the
## methods in another thread than the main thread.

const FOLDER := "res://ready/"      ## Folder of the files in a packed game.
## File with the [method edition] of a packed game, in which the [constant SOURCES] do not exist.
const EDITION := FOLDER + "edition.txt"
## Files that affect a stored model. If one of them changes, all models are created again. A game
## can add its own in [code]shapes_kept_files[/code] in its [code]game.json[/code].
const SOURCES: Array[String] = [
	"res://addons/fulcrum/campaign/glb_file.gd", "res://addons/fulcrum/campaign/hull_marks.gd", "res://addons/fulcrum/core/hull_boundary.gd", "res://addons/fulcrum/core/records/finish_record.gd",
	"res://addons/fulcrum/view/breakage.gd", "res://addons/fulcrum/view/hull_finish.gd", "res://addons/fulcrum/view/hull_frame.gd", "res://addons/fulcrum/view/hull_model.gd", "res://addons/fulcrum/view/kept_file.gd",
	"res://addons/fulcrum/view/model_order.gd", "res://addons/fulcrum/view/model_reader.gd", "res://addons/fulcrum/view/moving_parts.gd", "res://addons/fulcrum/view/picture_press.gd",
	"res://addons/fulcrum/view/shell_plates.gd", "res://addons/fulcrum/view/view_materials.gd",
	"res://addons/fulcrum/view/shaders/picture_press.glsl",
]

static var _edition := ""           ## The result of [method edition].


## Returns [code]true[/code] if stored models can be used: not in a headless run, and only if the
## graphics card supports BPTC compression.
static func can_keep() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.has_os_feature("bptc")


## Returns the name of the file for a model. It changes with the content of [param files], with
## [param how], which holds everything else that affects the model, and with the [method edition].
static func name_for(files: Array[String], how: Array) -> String:
	var what := [edition(), how]
	for path in files:
		what.append(_mark_of(path))
	return "%s-%s-%s.res" % [edition(), files[0].get_file().get_basename().validate_filename(), var_to_str(what).md5_text().left(16)]


## Returns a text that changes with the content of a file. For a [code].glb[/code] file, its size
## and its JSON part are enough.
static func _mark_of(path: String) -> String:
	if path.get_extension() != "glb":
		return FileAccess.get_md5(path)
	var file := FileAccess.open(path, FileAccess.READ)
	if file is not FileAccess:
		return ""
	var head := file.get_buffer(20)
	return "%d %s" % [file.get_length(), file.get_buffer(head.decode_u32(12)).get_string_from_utf8().md5_text() if head.size() == 20 else ""]


## Returns the path of a stored file, or an empty string if it does not exist.
static func find(name: String) -> String:
	return FOLDER + name if FileAccess.file_exists(FOLDER + name) else ""


## Returns the content of a stored file, or [code]null[/code].
static func open(name: String) -> Variant:
	var path := find(name) if can_keep() else ""
	var box := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) if path else null
	return box.get_meta(&"kept") if box and box.has_meta(&"kept") else null


## Stores a value in a file. [param folder] must end with a slash.
static func write(name: String, what: Variant, folder: String) -> void:
	var box := Resource.new()
	box.set_meta(&"kept", what)
	DirAccess.make_dir_recursive_absolute(folder)
	ResourceSaver.save(box, folder + name, ResourceSaver.FLAG_COMPRESS)


## Returns a checksum of the [constant SOURCES].
static func edition() -> String:
	if not _edition or Engine.is_editor_hint():         # scripts change while the editor is open
		_edition = _sum_of_sources() if FileAccess.file_exists(SOURCES[0]) else FileAccess.get_file_as_string(EDITION).strip_edges()
	return _edition


## Works out the checksum. A file that does not exist causes an error message.
static func _sum_of_sources() -> String:
	var file := FcModeRegistry.path("game.json")
	var game: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	var sums := ""
	for source: String in SOURCES + (game.get("shapes_kept_files", []).map(FcModeRegistry.path) if game is Dictionary else []):
		if not FileAccess.file_exists(source):
			push_error("%s is not there, so nobody sees when it changes. It is listed in view/kept_file.gd or in %s." % [source, file])
		sums += FileAccess.get_md5(source)
	return sums.md5_text().left(8)
