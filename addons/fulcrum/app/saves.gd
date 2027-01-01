class_name FcSaves
extends RefCounted
## Saved games on disk. Each slot is a folder of numbered JSON files.
##
## A save is written completely or not at all, and never replaces an older one. The first save of a
## slot and the newest few are kept.

var folder: String                  ## Folder that holds the slots.
var kept: int                       ## How many of the newest saves of a slot are kept, besides the first.


func _init(saves_folder: String, how_many := 8) -> void:
	folder = saves_folder
	kept = how_many


## Adds a save to a slot. Returns why it failed, or an empty string.
func write(slot: String, data: Dictionary) -> String:
	if not _is_name(slot):
		return "A save cannot be called \"%s\"." % slot
	var at := folder.path_join(slot)
	var names := _names(slot)
	if DirAccess.make_dir_recursive_absolute(at) != OK:
		return "The folder %s cannot be made." % at
	var path := at.path_join("%06d.json" % (int(names[-1]) + 1 if names else 1))
	var text := JSON.stringify(data, "\t", false, true)
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		return "%s cannot be written: %s." % [path, error_string(FileAccess.get_open_error())]
	var written := file.store_string(text)
	file.close()
	if not written or FileAccess.get_file_as_string(path + ".tmp") != text:
		return "%s was not written completely. The disk may be full." % path
	var moved := DirAccess.rename_absolute(path + ".tmp", path)
	if moved != OK:
		return "%s cannot be put in place: %s." % [path, error_string(moved)]
	for old in names.slice(1, maxi(1, names.size() + 1 - kept)):
		DirAccess.remove_absolute(at.path_join(old))
	return ""


## Returns the data of one file. If it cannot be read, the dictionary holds only
## [code]problem[/code], the reason as text.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"problem": "%s is missing." % path}
	var data: Variant = _parse(path)
	return data if data is Dictionary else {"problem": "%s is damaged." % path}


static func _parse(path: String) -> Variant:
	var parser := JSON.new()
	return parser.data if parser.parse(FileAccess.get_file_as_string(path)) == OK else null


## Returns the newest save of a slot that can be read, or an empty dictionary if there is none.
func newest(slot: String) -> Dictionary:
	for path in files(slot):
		var data: Variant = _parse(path)
		if data is Dictionary:
			return data
	return {}


## Returns the names of all slots.
func slots() -> PackedStringArray:
	return DirAccess.get_directories_at(folder) if DirAccess.dir_exists_absolute(folder) else PackedStringArray()


## Returns the paths of the saves of a slot, newest first.
func files(slot: String) -> PackedStringArray:
	var paths := PackedStringArray()
	for name in _names(slot):
		paths.append(folder.path_join(slot).path_join(name))
	paths.reverse()
	return paths


## Deletes a slot with all its saves. Returns why it failed, or an empty string.
func delete(slot: String) -> String:
	var at := folder.path_join(slot)
	if not _is_name(slot) or not DirAccess.dir_exists_absolute(at):
		return "There is no save called %s." % slot
	for name in DirAccess.get_files_at(at):
		if DirAccess.remove_absolute(at.path_join(name)) != OK:
			return "%s cannot be deleted." % at.path_join(name)
	return "" if DirAccess.remove_absolute(at) == OK else "%s cannot be deleted." % at


## Returns [code]true[/code] if this is a valid folder name on every system.
static func _is_name(slot: String) -> bool:
	var first := slot.get_slice(".", 0).to_lower()
	var is_device := first in ["con", "prn", "aux", "nul"] \
			or first.length() == 4 and first.left(3) in ["com", "lpt"] and first[3].is_valid_int()
	return slot.is_valid_filename() and not slot.begins_with(".") and not slot.ends_with(".") and not is_device


## Returns the file names of the saves in a slot, oldest first. Other files are ignored.
func _names(slot: String) -> Array[String]:
	var names: Array[String] = []
	var at := folder.path_join(slot)
	if DirAccess.dir_exists_absolute(at):
		for name in DirAccess.get_files_at(at):
			if name.ends_with(".json") and name.get_basename().is_valid_int():
				names.append(name)
	names.sort()
	return names
