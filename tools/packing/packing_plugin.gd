@tool
extends EditorPlugin

var _packing := Packing.new()


func _enter_tree() -> void:
	add_export_plugin(_packing)


func _exit_tree() -> void:
	remove_export_plugin(_packing)


class Packing extends EditorExportPlugin:
	## Only our own folders go into a build, so nothing a player owns can slip in through a stray copy.
	## The campaigns are packed by Fulcrum's own plugin.
	const OURS: Array[String] = ["addons", "games"]
	const READY := "res://ready"            ## what the game's own packing has worked out, see KeptFile
	const TOGETHER := "res://together"      ## what it puts in beside that, file by file, in pack.sh's clean copy


	func _get_name() -> String:
		return "Packing"


	func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
		_add_folder(TOGETHER)
		_add_folder(READY)
		add_file(FcKeptFile.EDITION, FcKeptFile.edition().to_utf8_buffer(), false)


	func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
		var inside := path.trim_prefix("res://")
		if inside.contains("/") and inside.get_slice("/", 0) not in OURS:
			skip()


	func _add_folder(folder: String) -> void:
		var here := DirAccess.open(folder)
		if not here or here.file_exists("campaign.json"):        # Fulcrum's own plugin packs those
			return
		for name in here.get_files():
			var file := folder.path_join(name)
			if file != FcKeptFile.EDITION and not here.is_link(name):        # its own number is written above, whatever lies there
				add_file(file, FileAccess.get_file_as_bytes(file), false)
		for name in here.get_directories():
			if not name.begins_with(".") and not here.is_link(name):
				_add_folder(folder.path_join(name))
