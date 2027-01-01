class_name FcMain
extends Node
## The shell that every game runs in. It owns the window, the settings and the clock.
##
## The game itself is the [FcGameMode] named in [code]game.json[/code]. The view and the sound
## ([FcPlayerView], [FcSoundDesk]) are nodes that a mode adds if it needs them.

## Emitted 60 times a second, after the step if there is one, also while the game is paused. Not
## emitted while the mode is reading files.
signal ticked

const FAST := 2.0                   ## Factor by which [member is_fast] speeds up the game.
## Path of the script that runs play scripts. Loaded only when needed.
const STEP_PLAYER := "res://addons/fulcrum/app/step_player.gd"
## Path of the script that records play scripts. Loaded only when needed.
const STEP_RECORDER := "res://addons/fulcrum/app/step_recorder.gd"

var mode: FcGameMode                  ## The game mode. The shell creates it unless the game's first screen has set it.
var is_fast := false                ## If [code]true[/code], the game runs at twice its speed.
var owed := 0.0                     ## Steps that are due but not taken yet.
## The game's level, if it is a Godot scene. It pauses with the game and runs at the same speed.
var level: Node3D:
	set(to):
		if is_instance_valid(level) and level.tree_exiting.is_connected(_leave_level):
			level.tree_exiting.disconnect(_leave_level)
		level = to
		_ways.clear()
		if to:
			to.process_mode = PROCESS_MODE_PAUSABLE
			to.tree_exiting.connect(_leave_level, CONNECT_ONE_SHOT)
			for region: NavigationRegion3D in to.find_children("*", "NavigationRegion3D", true, false):
				if region.enabled and region.navigation_mesh and region.navigation_mesh.get_polygon_count():
					_ways.append(region)
					if _is_repeatable:      # otherwise a thread finishes them, at a different step each time
						NavigationServer3D.map_set_use_async_iterations(region.get_navigation_map(), false)
## Navigation regions that Godot has not processed yet. The game waits for them.
var _ways: Array[NavigationRegion3D] = []
var _is_repeatable := false         ## If [code]true[/code], a play script runs or is recorded.
var watch: FcRunWatch                 ## Records errors while a play script runs, else [code]null[/code].


## Starts the error log before anything else can fail.
func _init() -> void:
	if "--script" in OS.get_cmdline_user_args():
		watch = FcRunWatch.new()
		OS.add_logger(watch)
	_is_repeatable = watch or "--record" in OS.get_cmdline_user_args()
	if _is_repeatable:
		load(STEP_PLAYER).listen()


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	var is_recorded := "--record" in OS.get_cmdline_user_args()
	if watch or is_recorded:
		# A headless window is square, and a player's can have any shape. Asteroids fill the visible area, so the
		# same input gives the same game only if that area always has the same shape.
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE if watch else Window.CONTENT_SCALE_ASPECT_KEEP
	if not mode:                    # else the first screen has done all this
		FcPreferences.apply_look()
		if DisplayServer.get_name() != "headless":
			FcPreferences.apply_window()
		mode = FcModeRegistry.make()
	FcBindings.start()
	FcPreferences.apply_sound()
	FcPreferences.all.changed.connect(_on_preference)
	get_window().focus_exited.connect(_on_focus.bind(false))
	get_window().focus_entered.connect(_on_focus.bind(true))
	add_child(mode)
	mode.enter(self)
	if watch and not has_node("Autoplay"):      # the mode has not added a script player of its own
		add_child(load(STEP_PLAYER).new(self))
	if is_recorded:
		add_child(load(STEP_RECORDER).new(self))


# Time

func _physics_process(_delta: float) -> void:
	if watch and watch.first_error() and not has_node("Autoplay"):
		printerr("FAIL before the script began: %s" % watch.first_error())
		get_tree().quit(1)
	if _ways:
		_ways = _ways.filter(_is_awaited)
	var is_reading := mode.is_reading() or not _ways.is_empty()
	if level:
		get_tree().paused = is_reading or not mode.is_running()
		Engine.time_scale = speed()
	if is_reading:
		return
	if mode.is_running():
		owed += speed()
		while owed >= 1.0 and mode.may_step():
			owed -= 1.0
			mode.step()
	ticked.emit()


static func _is_awaited(region: NavigationRegion3D) -> bool:
	if not is_instance_valid(region) or not region.is_inside_tree():
		return false
	var map := region.get_navigation_map()
	var corner := region.global_transform * region.navigation_mesh.get_vertices()[0]
	return NavigationServer3D.map_get_iteration_id(map) == 0 or not NavigationServer3D.map_get_closest_point_owner(map, corner).is_valid()


func _leave_level() -> void:
	level = null
	get_tree().paused = false
	Engine.time_scale = 1.0


## Returns the game speed: the player's setting, doubled by [member is_fast].
func speed() -> float:
	return FcPreferences.number(&"game_speed") * (FAST if is_fast else 1.0)


## Returns how far the current frame lies between the last two steps, for interpolation. At double
## speed it spans two steps. At uneven speeds it runs slightly late, so that it never extrapolates.
func blend() -> float:
	var pace := speed()
	var grain := 1.0 if is_equal_approx(fposmod(pace, 1.0), 0.0) else 0.5 if is_equal_approx(fposmod(pace, 0.5), 0.0) else 0.25
	return owed + grain - pace * (1.0 - Engine.get_physics_interpolation_fraction())


# Window and settings

## Handled here so that a focused button or text field does not take the Enter of Alt+Enter.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.alt_pressed and FcBindings.starts(&"fullscreen", event):
		switch_window()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if FcBindings.starts(&"fullscreen", event):
		switch_window()


## Switches between window and borderless fullscreen, and saves the setting.
func switch_window() -> void:
	FcPreferences.change(&"window", "window" if FcPreferences.text(&"window") != "window" else "borderless")
	FcPreferences.save()


func _on_focus(is_here: bool) -> void:
	AudioServer.set_bus_mute(0, not is_here and FcPreferences.on(&"mute_unfocused"))
	FcBindings.key_names.clear()      # the keyboard's layout may be another now


func _on_preference(key: StringName) -> void:
	match key:
		&"volume_master", &"volume_effects", &"volume_interface", &"volume_music": FcPreferences.apply_sound()
		&"text_size", &"high_contrast", &"color_set": FcPreferences.apply_look()
		&"window", &"monitor": FcPreferences.apply_window()
		&"vsync", &"frame_limit": FcPreferences.apply_frames()
		&"preset": FcBindings.reset()
