extends SceneTree
## Loads every script, compiles every shader, and fails if any has an error. `--import` does
## not report them.
##   godot --headless --path . -s tools/check_scripts.gd

class Ear extends Logger:
	var heard := false

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		heard = heard or error_type == ERROR_TYPE_SHADER


const ENGINE := "res://addons/fulcrum/"       ## names no game: neither a file of one nor a class

var _ear := Ear.new()
var _game_ident := RegEx.new()


func _init() -> void:
	OS.add_logger(_ear)
	_game_ident.compile("\\bgames/[a-z]\\w*|\\bEv[A-Z]\\w*")
	var broken: Array[String] = []
	var total := _check("res://", broken)
	for path in broken:
		print("BROKEN ", path)
	print("scripts and shaders %d, broken %d" % [total, broken.size()])
	quit(1 if broken else 0)


func _check(folder: String, broken: Array[String]) -> int:
	var total := 0
	for name in DirAccess.get_directories_at(folder):
		if not name.begins_with("."):
			total += _check(folder.path_join(name), broken)
	for name in DirAccess.get_files_at(folder):
		var path := folder.path_join(name)
		if name.get_extension() in ["gdshader", "gdshaderinc"] and FileAccess.get_file_as_string(path).contains("\nuniform float fc_now"):
			broken.append(path + ", whose clock stands still: `fc_now` is a global uniform")
		if name.ends_with(".gd") and path != "res://tools/check_scripts.gd":
			total += 1
			var script: GDScript = load(path)
			if script == null or script.reload(true) != OK:
				broken.append(path)
			if path.begins_with(ENGINE):
				_check_game_names(path, broken)
		elif name.ends_with(".gdshader"):
			total += 1
			_ear.heard = false
			(load(path) as Shader).get_shader_uniform_list()        # this compiles it
			if _ear.heard:
				broken.append(path)
	return total


func _check_game_names(path: String, broken: Array[String]) -> void:
	var lines := FileAccess.get_file_as_string(path).split("\n")
	for i in lines.size():
		var code := _strip_comment(lines[i])
		if code.is_empty():
			continue
		var found := _game_ident.search(code)
		if found:
			broken.append("%s:%d references game-specific identifier '%s'" % [path, i + 1, found.get_string()])


static func _strip_comment(line: String) -> String:
	var quote := ""
	var escaped := false
	for i in line.length():
		var ch := line[i]
		if quote:
			if escaped:
				escaped = false
			elif ch == "\\":
				escaped = true
			elif ch == quote:
				quote = ""
		elif ch == "\"" or ch == "'":
			quote = ch
		elif ch == "#":
			return line.substr(0, i)
	return line
