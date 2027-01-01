class_name FcGameReader
extends RefCounted
## Base class for importers that open the files of another game as a campaign.
##
## A reader is one script, [code]games/<game>/<name>_reader.gd[/code], found by its file name. The
## engine works without any.

const HOME := "res://games"         ## Folder whose subfolders are searched for readers.


## A plug-in of the other game. Readers can extend this class and [FcGameReader.FcFound].
class FcPlugIn:
	var name := ""
	var path := ""                      ## Pass it to [method FcGameReader.open] to load this plug-in.
	var files: Array[String] = []       ## Its files in loading order. The last one wins.
	var on := true                      ## [code]false[/code] for optional extras in deeper folders.


## What [method FcGameReader.describe] found at a path.
class FcFound:
	var reader: FcGameReader              ## The reader that recognized it, or [code]null[/code].
	var game: StringName                ## A key of [method FcGameReader.games], or empty if unknown.
	var is_campaign := false            ## [code]false[/code] for plug-ins that need a campaign.
	var is_original := false            ## [code]true[/code] for the game itself as it was sold, not another game made for its engine.
	var title := ""
	var plugins: Array[FcPlugIn] = []     ## In loading order. The last one wins.
	var missing: Array[String] = []     ## Sentences for the player about files that are missing.
	var problems: Array[String] = []
	var other_campaigns: Array[String] = []  ## Paths of further campaigns found here, to open on their own.
	var music: AudioStream              ## Title music found as a separate file, or [code]null[/code].


## Loads pictures and sounds from the player's files. Its methods must be thread-safe.
class FcOwnMedia:
	var prefix := ""                    ## Prefix of this media's names, as its records write them.
	var problems: Array[String] = []

	## Returns an [Image] or [AudioStream], or [code]null[/code]. [param _mask] names a second picture that
	## holds the outline.
	func fetch(_name: String, _mask := "") -> Resource:
		return null

	## Returns the game's own sound for an engine sound name such as [code]jump[/code], or
	## [code]null[/code].
	func named(_id: StringName) -> AudioStream:
		return null

	## Returns the names of the lines a voice set has for an occasion, to pass to [method fetch].
	func spoken(_voice: int, _occasion: String) -> Array[StringName]:
		return []


## A game that is ready to play. [member db] is [code]null[/code] if nothing could be read.
class FcOpened:
	var db: FcCampaignDb
	var media: Callable                 ## Creates the [FcGameReader.FcOwnMedia]. The caller owns the result.
	var problems: Array[String] = []
	var music: AudioStream              ## Menu music, if the campaign has none of its own.


static var _readers: Array[FcGameReader] = []
static var _has_looked := false
static var _lock := Mutex.new()


## Returns the games this reader supports, as id and display name. A campaign can use an id as the
## [code]profile[/code] of its rules.
func games() -> Dictionary[StringName, String]:
	return {}


## Returns what is at [param _path] without loading it.
func describe(_path: String) -> FcFound:
	return FcFound.new()


## Loads a game. This is slow and runs on another thread. [param _plugins] are paths in loading
## order. [param _say] takes a line of progress text.
func open(_path: String, _game: StringName, _plugins: Array[String], _say: Callable) -> FcOpened:
	return FcOpened.new()


## Returns all entries as id and name, such as [code]"ship/133"[/code]. With [param _of_plugins], only
## those of the plug-ins. Pictures use the kind [code]Pictures[/code], sounds [code]Sounds[/code].
func entries(_found: FcFound, _of_plugins: bool) -> Dictionary:
	return {}


## Returns a value that changes when the contents of the plug-ins change. Saved games store it.
func fingerprint(_found: FcFound) -> String:
	return ""


## Returns the rules of one of the games in [method games].
func rules(_game: StringName) -> FcCampaignRules:
	return FcCampaignRules.new()


## Returns every reader in the project.
static func all() -> Array[FcGameReader]:
	_lock.lock()
	if not _has_looked:
		_has_looked = true
		for game in DirAccess.get_directories_at(HOME) if DirAccess.dir_exists_absolute(HOME) else PackedStringArray():
			for file in ResourceLoader.list_directory(HOME.path_join(game)):
				if file.ends_with("_reader.gd"):
					_readers.append(load(HOME.path_join(game).path_join(file)).new())
	_lock.unlock()
	return _readers


## Returns the result of the first reader that recognizes [param path], else of the last one, with its
## problems.
static func look_at(path: String) -> FcFound:
	var found := FcFound.new()
	for reader in all():
		found = reader.describe(path)
		found.reader = reader
		if found.is_campaign or found.plugins:
			break
	return found


## Returns every game that some reader supports, as id and display name.
static func known() -> Dictionary[StringName, String]:
	var names: Dictionary[StringName, String] = {}
	for reader in all():
		names.merge(reader.games())
	return names


## Returns the rules of a game in [method known]. For an empty id, returns the engine's defaults
## without loading a reader.
static func rules_of(game: StringName) -> FcCampaignRules:
	if game:
		for reader in all():
			if reader.games().has(game):
				return reader.rules(game)
	return FcCampaignRules.new()
