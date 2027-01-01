class_name FcPreferences
extends RefCounted
## The player's settings on this computer.
##
## Read them with [method number], [method on] and [method text], and change them with
## [method change]. To follow changes, connect to the signal [signal changed] of [member all]. A
## game can [method add] settings of its own.

## Emitted when a setting has changed.
signal changed(key: StringName)

## The default of each setting, by its name. The settings file uses the names, so do not change them
## later.[br]
## - [code]game_speed[/code]: 0.5 to 2.[br]
## - [code]window[/code]: [code]window[/code], [code]borderless[/code] or [code]full[/code].[br]
## - [code]frame_limit[/code]: frames per second. 0 for no limit.[br]
## - [code]usual_zoom[/code]: how much closer than usual the camera is, for every ship.[br]
## - [code]bindings[/code], [code]wheels[/code], [code]class_zooms[/code]: the player's keys and buttons, selection wheels of the gamepad, and zoom by class of ship, which [FcBindings] and [FcPlayerView] store here. Changing them has no effect until the next start.[br]
## - [code]effects[/code]: [code]auto[/code], [code]low[/code], [code]medium[/code] or [code]high[/code].[br]
## - [code]preset[/code]: the layout of [FcBindings], [code]arrows[/code] or [code]wasd[/code].[br]
## - [code]pad_symbols[/code]: [code]auto[/code], [code]xbox[/code], [code]playstation[/code] or [code]nintendo[/code].[br]
## - [code]color_set[/code]: [code]standard[/code], [code]red_green[/code] or [code]blue_yellow[/code].[br]
## - [code]shield_look[/code]: [code]campaign[/code], or a name from [enum FcShieldLook.Type] for every ship.[br]
## - [code]shield_colors[/code]: if [code]true[/code], shields have the colors that the campaign gives them.[br]
## - [code]frame_rate[/code], [code]flight_size[/code]: for your own display: whether to show the frame rate, and its size in flight.[br]
static var usual: Dictionary[StringName, Variant] = {
	# Game
	&"game_speed": 1.0,
	# Sound
	&"volume_master": 1.0, &"volume_music": 0.7, &"volume_effects": 1.0, &"volume_interface": 1.0, &"mute_unfocused": true,
	# Display
	&"window": "borderless", &"monitor": 0, &"vsync": true, &"frame_limit": 0, &"usual_zoom": 1.0,
	&"effects": "auto", &"shield_look": "campaign", &"shield_colors": false, &"frame_rate": false,
	# Controls
	&"preset": "arrows", &"bindings": {}, &"wheels": {}, &"pad_symbols": "auto",
	# Accessibility
	&"text_size": 1.0, &"flight_size": 1.0, &"high_contrast": false, &"color_set": "standard", &"less_flashing": false,
	# Remembered choices, not shown as settings
	&"class_zooms": {},
}
static var limits: Dictionary[StringName, Vector2] = { ## Lowest and highest value of settings that are numbers.
	&"game_speed": Vector2(0.5, 2.0), &"volume_master": Vector2(0, 1), &"volume_music": Vector2(0, 1),
	&"volume_effects": Vector2(0, 1), &"volume_interface": Vector2(0, 1), &"usual_zoom": Vector2(0.6, 1.6),
	&"text_size": Vector2(0.8, 2.0), &"flight_size": Vector2(0.8, 2.0),
}

static var all := FcPreferences.new() ## The settings of this computer. Connect to its signal [signal changed].

var problem := ""                   ## What was wrong with the settings file, or empty.
var saved := {}                     ## What the settings file holds, including settings that no game has added yet.

var _path := ""                     ## The settings file. If empty, nothing is written.
var _values: Dictionary[StringName, Variant] = {}
var _unsaved := false


## Adds settings with their defaults, and limits for those that are numbers. It can be called before
## or after the settings file is loaded.
static func add(more: Dictionary[StringName, Variant], their_limits: Dictionary[StringName, Vector2] = {}) -> void:
	usual.merge(more)
	limits.merge(their_limits)
	all._take(more.keys())


## Returns a setting of any type.
static func value(key: StringName) -> Variant:
	return all._values.get(key, usual[key])


## Returns a setting that is a number.
static func number(key: StringName) -> float:
	return value(key)


## Returns a setting that is [code]true[/code] or [code]false[/code].
static func on(key: StringName) -> bool:
	return value(key)


## Returns a setting that is text.
static func text(key: StringName) -> String:
	return value(key)


## Changes a setting. Call [method save] to write it to disk.
##
## While [FcMain] runs, it takes effect at once, except for the three that are only stored here; see
## [member usual]. Changing [code]preset[/code] also restores the default keys, buttons and wheels.
static func change(key: StringName, to: Variant) -> void:
	if value(key) == to:
		return
	all._values[key] = to
	all._unsaved = true
	all.changed.emit(key)


## Sets these settings back to their defaults. For the player's keys, call [method FcBindings.reset]
## instead.
static func reset(keys: Array[StringName]) -> void:
	for key in keys:
		change(key, usual[key])


## Returns the settings the player has set, without those that are still at their defaults.
static func chosen() -> Dictionary:
	return all._values.duplicate(true)


## Uses these settings instead of those in the file. From then on, nothing is written to disk.
static func use(values: Dictionary) -> void:
	all._path = ""
	all._values.clear()
	all.saved = values
	all._take(usual.keys())


## Loads the settings from a file, which [method save] then writes to. If the file is damaged, the
## defaults are used and [member problem] says so.
static func load_file(path: String) -> void:
	all._path = path
	all._values.clear()
	all.saved = {}
	all.problem = ""
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is not Dictionary:
		all.problem = "The settings file was damaged. Default settings are in use."
		return
	all.saved = parsed
	all._take(usual.keys())


func _take(keys: Array[StringName]) -> void:
	for key in keys:
		if not saved.has(String(key)):
			continue
		var its: Variant = saved[String(key)]
		if usual[key] is int and its is float:
			its = int(its)
		if typeof(its) != typeof(usual[key]):
			problem = "Some settings were damaged and are back to their defaults."
			continue
		if limits.has(key):
			its = clampf(its, limits[key].x, limits[key].y)
		_values[key] = its


## Writes the settings to disk if any has changed. Returns an error message, or an empty string.
static func save() -> String:
	if not all._unsaved or not all._path:
		return ""
	DirAccess.make_dir_recursive_absolute(all._path.get_base_dir())
	var file := FileAccess.open(all._path + ".new", FileAccess.WRITE)
	if not file:
		return "Settings could not be saved: %s." % error_string(FileAccess.get_open_error()).to_lower()
	file.store_string(JSON.stringify(all._values, "\t"))
	file.close()
	if DirAccess.rename_absolute(all._path + ".new", all._path) != OK:
		return "Settings could not be saved to %s." % ProjectSettings.globalize_path(all._path)
	all._unsaved = false
	return ""


# Settings that belong to the window and the sound system. FcMain calls these at the start and after
# a change.


## Applies text size and colors to [FcKit].
static func apply_look() -> void:
	FcKit.text_scale = number(&"text_size")
	FcKit.high_contrast = on(&"high_contrast")
	FcKit.color_set = StringName(text(&"color_set"))
	FcKit.restyle()


## Applies the window mode and screen.
static func apply_window() -> void:
	const MODES: Dictionary[String, int] = {
		"window": DisplayServer.WINDOW_MODE_WINDOWED,
		"borderless": DisplayServer.WINDOW_MODE_FULLSCREEN,
		"full": DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
	}
	var screen := int(number(&"monitor"))
	if screen < DisplayServer.get_screen_count() and screen != DisplayServer.window_get_current_screen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_current_screen(screen)
	var mode: int = MODES.get(text(&"window"), DisplayServer.WINDOW_MODE_WINDOWED)
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	apply_frames()


## Applies vsync and the frame limit.
static func apply_frames() -> void:
	DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if on(&"vsync") else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(number(&"frame_limit"))


## Applies the volumes. Creates the audio buses Music, Effects and Interface if they are missing.
static func apply_sound() -> void:
	for key: StringName in [&"volume_master", &"volume_music", &"volume_effects", &"volume_interface"]:
		var bus := String(key).trim_prefix("volume_").capitalize()
		var index := AudioServer.get_bus_index(bus)
		if index < 0:
			AudioServer.add_bus()
			index = AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, &"Master")
		AudioServer.set_bus_volume_db(index, linear_to_db(number(key)))
		AudioServer.set_bus_mute(index, is_zero_approx(number(key)))
