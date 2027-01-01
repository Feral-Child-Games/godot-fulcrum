extends Node
## The first scene of the project. It opens the game folder given with [code]--game[/code], else the
## one in the project setting [code]fulcrum/game[/code]:
## [codeblock lang=text]
## godot --path . -- --game res://games/empty
## [/codeblock]
## The folder's [code]game.json[/code] holds the following. File paths are relative to the folder, or
## absolute.[br]
## - [code]name[/code]: the window title. Required.[br]
## - [code]first_screen[/code]: the scene to open, usually [code]res://addons/fulcrum/app/main.tscn[/code] or a title screen that leads there. Required.[br]
## - [code]mode[/code]: the script that extends [FcGameMode]. Required.[br]
## - [code]modules[/code]: names of modules to enable; see [FcModuleRegistry].[br]
## - [code]data[/code]: a script that registers types, fields and rules of the game's own.[br]
## - [code]settings[/code]: where to save the player's settings. Defaults to [code]user://<game folder>/preferences.json[/code].[br]
## - [code]shapes_kept_files[/code]: scripts that precompute data for a build; see [code]view/kept_file.gd[/code].[br]


func _ready() -> void:
	var file := FcModeRegistry.path("game.json")
	var game: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	for field: String in ["name", "first_screen", "mode"]:
		if game is not Dictionary or game.get(field) is not String:
			_stop("%s: there is no \"%s\" in it." % [file, field])
			return
	if game.has("modules"):
		if game["modules"] is not Array:
			_stop("%s: \"modules\" must be an array." % file)
			return
		var problem := FcModuleRegistry.enable(game["modules"])
		if not problem.is_empty():
			_stop("%s: %s" % [file, problem])
			return
	var screen := load(FcModeRegistry.path(game["first_screen"])) as PackedScene
	if not screen:
		_stop("%s: \"first_screen\" is no scene." % file)
		return
	FcPreferences.load_file(game.get("settings", "user://%s/preferences.json" % file.get_base_dir().get_file()))
	get_window().title = game["name"]
	FcModeRegistry.register(FcModeRegistry.path(game["mode"]))
	get_tree().change_scene_to_packed.call_deferred(screen)


func _stop(why: String) -> void:
	printerr(why)
	get_tree().quit(1)
