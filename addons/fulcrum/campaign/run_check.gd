extends SceneTree
## Checks a campaign, or writes the schema and the field reference, from the command line.
## [codeblock lang=text]
## godot --headless --path . -s addons/fulcrum/campaign/run_check.gd -- --validate <folder> [--on <campaign>]
## godot --headless --path . -s addons/fulcrum/campaign/run_check.gd -- --export-schema [folder]
## [/codeblock]
## [code]--on[/code] sets the folder of the campaign that a plug-in is for, or of another game that
## an [FcGameReader] can open. [code]--game <folder>[/code] uses that game instead of the one in the
## project settings.


func _init() -> void:
	quit(3)                             # stands if something below breaks, so this never hangs
	var words := OS.get_cmdline_user_args()
	var game := words.find("--game")
	if game >= 0:
		words = words.slice(0, game) + words.slice(game + 2)
	if not FileAccess.file_exists(FcModeRegistry.path("game.json")):
		print("There is no %s, so only what the engine needs is looked for." % FcModeRegistry.path("game.json"))
	if words.size() == 2 and words[0] == "--validate":
		quit(FcCampaigns.validate(words[1]))
	elif words.size() == 4 and words[0] == "--validate" and words[2] == "--on":
		quit(FcCampaigns.validate(words[1], words[3]))
	elif words and words[0] == "--export-schema":
		FcCampaigns.ask_the_game()
		quit(FcSchemaExport.write(words[1] if words.size() > 1 else FcSchemaExport.folder))
	else:
		print("Use: -- --validate <folder> [--on <campaign>]   or   -- --export-schema [folder]")
		quit(2)
