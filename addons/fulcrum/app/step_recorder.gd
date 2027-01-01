class_name FcStepRecorder
extends Node
## Records the player's input as a play script:
## [codeblock lang=text]
## godot --path . -- --game <folder> --record <file>
## [/codeblock]
## [FcStepPlayer] replays the file with [code]--script[/code]. It applies the same settings, sends
## the same input at the same steps and gives the player's ship the same commands ([FcIntent]).
##
## The recorder also stores a checksum of the simulation every 60 steps. The replay fails if its own
## differs. The file is complete after every entry, so it can be replayed even if the game crashed.

const CHECK_EVERY := 60             ## Steps between two checksums.
## Settings that belong to the computer and are not recorded.
const OWN_SCREEN: Array[StringName] = [&"window", &"monitor", &"vsync", &"frame_limit"]

var _main: FcMain
var _file: FileAccess
var _end := 2                       ## Position in the file at which the next entry is written.
var _lines := 0
var _steps := 0                     ## Number of times that [signal FcMain.ticked] was emitted.
var _taken := 0                     ## Number of steps that all simulations have taken.
var _wants: Dictionary[String, Variant] = {} ## The commands of the player's ship in the last step.


func _init(main: FcMain) -> void:
	_main = main


func _ready() -> void:
	var words := OS.get_cmdline_user_args()
	var path := words[words.find("--record") + 1]
	_file = FileAccess.open(path, FileAccess.WRITE)
	if not _file:
		printerr("%s cannot be written: %s." % [path, error_string(FileAccess.get_open_error())])
		get_tree().quit(1)
		return
	_file.store_string("[\n")
	FcStepPlayer.FcEar.asked = _on_asked
	_main.ticked.connect(_on_ticked)
	var settings := FcPreferences.chosen()
	for key in OWN_SCREEN:
		settings.erase(key)
	_write({"do": "settings", "are": settings})
	seed(_lines)


func _exit_tree() -> void:
	if _file:
		_check()
		FcStepPlayer.FcEar.asked = Callable()


func _on_ticked() -> void:
	_steps += 1
	if _steps % CHECK_EVERY == 0:
		_check()


func _check() -> void:
	_write({"do": "input", "at_step": _steps, "sum": FcStepPlayer.FcEar.sum()})


func _on_asked(world: FcWorldState) -> void:
	_taken += 1
	var now := FcStepPlayer.wants_of(world)
	var news := {}
	for what in now:
		if now[what] != _wants.get(what):
			news[what] = FcSaveText.pack(now[what])
	if news:
		_wants = now
		_write({"do": "input", "at_step": _steps, "before": _taken, "wants": news})


## Records an input event. This node is the last child of [FcMain], so it receives events before the
## game does. It skips events that Godot emulates or the game sends itself, because they occur again
## in the replay.
func _input(event: InputEvent) -> void:
	if not _file or event.device == InputEvent.DEVICE_ID_EMULATION or event is InputEventAction or event is InputEventShortcut:
		return
	var usual: InputEvent = ClassDB.instantiate(event.get_class())
	var said := {}
	for property in ClassDB.class_get_property_list(event.get_class()):
		var what: String = property.name
		if property.usage & PROPERTY_USAGE_STORAGE and not what.begins_with("resource_") and event.get(what) != usual.get(what):
			said[what] = FcSaveText.pack(event.get(what))
	_write({"do": "input", "at_step": _steps, "event": event.get_class(), "with": said})
	seed(_lines)                    # as FcStepPlayer does for each input, so that randi() in the game gives the same numbers


func _write(step: Dictionary) -> void:
	_file.seek(_end)
	_file.store_string((",\n" if _lines else "") + JSON.stringify(step, "", false, true))
	_end = _file.get_position()
	_file.store_string("\n]\n")
	_file.flush()
	_lines += 1
