class_name FcCampaigns
extends Object
## Finds, loads and validates campaigns and plug-ins.

## The campaign that [method load] returned last. [FcWorldView] prepares the shaders it needs.
static var loaded: FcLoadedCampaign

static var _has_asked := false
static var _problem := ""             ## What is wrong with the modules or the data script of the game.


## Prepares what the current game adds to campaigns: enables the [code]modules[/code] in its
## [code]game.json[/code] and calls [code]say()[/code] of its [code]data[/code] script. This happens
## once. The other functions here that read campaigns call it first. Returns an error message, or an
## empty string.
static func ask_the_game() -> String:
	if _has_asked:
		return _problem
	_has_asked = true
	var file := FcModeRegistry.path("game.json")
	var game: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	if game is Dictionary:
		var mods: Variant = game.get("modules", [])
		if mods is Array:
			_problem = FcModuleRegistry.enable(mods)
		else:
			_problem = "\"modules\" must be an array."
		if game.has("data"):
			var script: GDScript = load(FcModeRegistry.path(game["data"]))
			if script and script.can_instantiate():
				script.say()
			else:
				_problem = "\"data\" names %s, which failed to load." % game["data"]
	if _problem:
		push_error("%s: %s" % [file, _problem])
	return _problem


## Returns the folders in which campaigns are looked for: [code]res://campaigns[/code], those of
## [method beside], and [code]user://campaigns[/code].
static func folders() -> PackedStringArray:
	return PackedStringArray(["res://campaigns"] + Array(beside()) + [ProjectSettings.globalize_path("user://campaigns")])


## Returns the [code]campaigns[/code] folders beside the exported program. On macOS they lie inside
## the app bundle.
static func beside() -> PackedStringArray:
	var program := OS.get_executable_path().get_base_dir()
	return PackedStringArray([program.path_join("campaigns"), program.path_join("../Resources/campaigns").simplify_path()])


## Returns every campaign and plug-in in these folders. Each folder can be one itself or hold
## several. Broken ones are listed too, with their problems in [member FcCampaignInfo.findings].
static func scan(folders: PackedStringArray) -> Array[FcCampaignInfo]:
	ask_the_game()
	return FcManifest.scan(folders)


## Returns what the [code]campaign.json[/code] in a folder says.
static func info(folder: String) -> FcCampaignInfo:
	ask_the_game()
	return FcManifest.read(folder)


## Returns the plug-ins in the order in which they load by default: after the ones they require or
## name in [code]after[/code], then by name.
static func default_order(plugins: Array[FcCampaignInfo]) -> Array[FcCampaignInfo]:
	return FcManifest.default_order(plugins)


## Loads a campaign and applies the plug-ins in this order. Later ones win. Always returns a
## campaign. Check [method FcCampaignDb.can_play] before you use it, and
## [member FcLoadedCampaign.findings] for errors.
##
## [param share], from 0 to 1, sets how far ships are resized to the [code]play_lengths[/code] of
## their class, and stations by the rule [member FcCampaignRules.built_scale]. 0 keeps the sizes in
## the files.
static func load(campaign: FcCampaignInfo, plugins: Array[FcCampaignInfo] = [], share := 1.0) -> FcLoadedCampaign:
	loaded = FcCampaignLoader.new().load_layers(campaign, plugins, share)
	return loaded


## Applies plug-ins to a campaign that did not come from [method load]. Returns what was found
## wrong.
static func add_plugins(db: FcCampaignDb, plugins: Array[FcCampaignInfo], share := 1.0) -> FcCampaignReport:
	return FcCampaignLoader.new().add_layers(db, plugins, share)


## Returns [code]true[/code] if a file of the campaign has changed since it was loaded.
static func is_stale(db: FcLoadedCampaign) -> bool:
	return FcCampaignLoader.stamp_of(db.info, db.plugins) != db.stamp


## Unpacks a zipped campaign or plug-in into a new folder inside [param into]. If the zip is
## refused, nothing is written, and the [code]findings[/code] of the result say why.
static func install(zip_file: String, into: String) -> FcCampaignInfo:
	ask_the_game()
	return FcUnzip.install(zip_file, into)


## Checks a campaign or plug-in and prints every problem. Returns the exit code for the process: 0
## if there is no error, 1 if there is one, 3 if the check itself failed.
##
## A plug-in is checked together with the campaign it is made for, which is looked for beside it and
## in [method folders]. [param on] names another campaign to use instead, or the files of a game
## that an [FcGameReader] can open.
static func validate(folder: String, on := "") -> int:
	return FcCampaignCheck.run(folder, folders(), on)
