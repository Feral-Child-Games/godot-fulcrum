class_name FcModeRegistry
extends Object
## Finds the files of the current game and creates its [FcGameMode].

const USUAL := &"fulcrum/game"      ## Project setting that holds the folder of the default game.

static var _script := ""


## Returns the full path of a file in the current game's folder. That is the folder given with
## [code]--game[/code], else the project setting [code]fulcrum/game[/code]. Absolute paths are returned
## unchanged.
static func path(file: String) -> String:
	var words := OS.get_cmdline_user_args()
	var asked := words.find("--game") + 1
	var folder := words[asked] if asked > 0 and asked < words.size() else str(ProjectSettings.get_setting(USUAL, ""))
	return file if file.is_absolute_path() else folder.path_join(file)


## Sets the script of the game mode. [code]app/start.gd[/code] calls it with the one in
## [code]game.json[/code].
static func register(script: String) -> void:
	_script = script


## Creates the registered game mode.
static func make() -> FcGameMode:
	return load(_script).new()
