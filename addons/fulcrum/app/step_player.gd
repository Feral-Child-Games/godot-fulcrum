class_name FcStepPlayer
extends Node
## Runs a play script in the game and prints what happens.
##
## A script is a JSON list of steps, such as key presses, clicks and waits:
## [codeblock lang=text]
## godot --path . --quit-after 100000 -- --script <file> [--out <folder for pictures>]
## [/codeblock]
## Add [code]--headless --fixed-fps 60[/code] to run it as fast as the machine allows.
##
## The step [code]{ "do": "press", "action": "fullscreen" }[/code] calls [code]_do_press()[/code].
## To add steps of your own, extend this class with methods named [code]_do_<step>()[/code], and add
## your player to [FcMain] as a child when your mode starts. Otherwise [FcMain] adds this one.
##
## Input arrives like the player's own, and waits are counted in steps, so a script plays the same
## way every time. The run ends with the exit code 1 at the first step that fails, at the first
## script error in the game, or if it is stopped early. It has passed only if the last line starts
## with [code]PASS[/code].
##
## If a picture shows black instead of the 3D view, the shaders were still being compiled. Run the
## script again.


## A module that reports every step of a simulation to the script player and the recorder.
class FcEar extends FcSimModule:
	static var asked := Callable()       ## Called with the world before each step.
	static var heard := Callable()       ## Called with the world after each step.
	static var stepped: Dictionary[int, WeakRef] = {}   ## The worlds that have advanced since the last [method sum].

	## Returns the state of these worlds as one number, or 0 if none has advanced.
	static func sum() -> int:
		var worlds := stepped.values().map(func(held: WeakRef) -> FcWorldState: return held.get_ref())
		stepped.clear()
		return hash(worlds.filter(is_instance_valid).map(FcStepPlayer.sum_of)) if worlds else 0

	static func create_sim_module() -> FcSimModule:
		return FcEar.new()

	func module_name() -> StringName:
		return &"step_player"

	func begin_step(sim: FcSimApi) -> void:
		if asked:
			asked.call(sim.world)

	func post_step(sim: FcSimApi) -> void:
		var world := sim.world
		stepped.get_or_add(world.get_instance_id(), weakref(world))
		if heard:
			heard.call(sim.world)


signal _is_set_up                   ## Emitted once the mode has finished setting up the game.

const LIMIT := 60.0                 ## Seconds of game time that a step can take, unless it sets a [code]limit[/code].
const KEPT_EVENTS := 20             ## Number of events printed when a step fails.
## What the player can ask for in [FcInSpace], besides the [FcIntent].
const SPACE_WISHES: Array[StringName] = [&"stick", &"way", &"slide", &"coasts", &"stays_up"]

var _main: FcMain
var _hand: FcStepHand
var _step := 0
var _now := ""
var _out := OS.get_temp_dir().path_join("fulcrum")
var _recent: Array[String] = []
var _failed := false
var _ended := false
var _wanted_pictures: Array[Dictionary] = []
var _notes: Dictionary = {}         ## Values stored by [code]note[/code], for a later [code]expect[/code].
var _ticks := 0
var _waited_out := -1               ## Tick at which the last [method _wait_frames] ended.
## If [code]true[/code], the physics frame of the last [signal FcMain.ticked] is not over yet.
var _is_in_step := false
var _taken := 0                     ## Number of steps that all simulations have taken.
var _player_shots := 0                     ## Number of shots that the player has fired.
var _closing_check := {}                     ## The last check of a recording, with the number of its step.
## Recorded commands that are still to come, with the step from which they apply.
var _to_come: Array[Dictionary] = []
## Recorded commands that apply now, by the names of their variables.
var _wants: Dictionary[String, Variant] = {}


func _init(main: FcMain, hand: FcStepHand = null) -> void:
	name = "Autoplay"
	_main = main
	_hand = hand if hand else FcStepHand.new(main)
	FcEar.heard = _hear
	FcEar.asked = _command
	main.ticked.connect(_on_ticked)


func _on_ticked() -> void:
	_ticks += 1
	_is_in_step = true


## Prepares a run or a recording before any simulation exists. It enables [FcStepPlayer.FcEar], sets the random
## seed and applies the settings of a recording. [FcMain] calls it.
static func listen() -> void:
	FcModuleRegistry.add(&"step_player", FcEar)
	seed(0)
	var words := OS.get_cmdline_user_args()
	var steps: Variant = JSON.parse_string(FileAccess.get_file_as_string(words[words.find("--script") + 1])) if "--script" in words else null
	if _is_recording(steps):
		FcPreferences.use(steps[0]["are"])


## Returns [code]true[/code] if the script is a recording. Those start with the settings of the
## player.
static func _is_recording(steps: Variant) -> bool:
	return steps is Array and steps and steps[0] is Dictionary and steps[0].get("do") == "settings"


func _ready() -> void:
	var words := OS.get_cmdline_user_args()
	if "--out" in words:
		_out = words[words.find("--out") + 1]
	DirAccess.make_dir_recursive_absolute(_out)
	var parser := JSON.new()
	var file := words[words.find("--script") + 1]
	if not FileAccess.file_exists(file):
		_fail("There is no script at %s." % file)
	elif parser.parse(FileAccess.get_file_as_string(file)) != OK:
		_fail("%s line %d: %s" % [file, parser.get_error_line() + 1, parser.get_error_message()])
	elif parser.data is not Array:
		_fail("%s must hold a list of steps." % file)
	else:
		if _is_recording(parser.data):          # its first input can come before the first step
			if parser.data[-1].has("sum"):
				_closing_check = parser.data[-1].merged({"step": parser.data.size()})
			_is_set_up.emit.call_deferred()
			await _is_set_up
		else:
			await _main.ticked
		await _play(parser.data)
	_finish()


# What a game may answer

## Returns why this step cannot be done now, or an empty string. Override it for conditions of your
## game.
func _why_not(_step_data: Dictionary) -> String:
	return ""


## Returns what to print after each step, such as the position of the player. Override it for your
## game.
func _where() -> String:
	return ""


## Returns the node whose buttons a step can press. Override it if only one page of your game is
## active.
func _page() -> Node:
	return _main


## Returns [code]true[/code] while the screen shows nothing, such as during a fade. Pictures wait
## until it is over. Override it for your game.
func _is_dark() -> bool:
	return false


## Returns the objects that may still exist at the end of the run although their game is over. See
## [FcRunWatch].
func _what_is_open() -> Array[RefCounted]:
	return []


# The run

## Ends the run after an error that leaves a step waiting forever.
func _physics_process(_delta: float) -> void:
	if not _ended and _main.watch.first_error():
		_fail("Script error: %s" % _main.watch.first_error())
		_finish()


## Called when the run is stopped from outside, by [code]--quit-after[/code] or a closed window. A
## recording that ended this way makes its last check. Any other script fails.
func _exit_tree() -> void:
	if _ended:
		return
	if _closing_check and _step >= _closing_check["step"] - 1:
		_check(_closing_check)
	else:
		_fail("The run was ended before its last step.")
	_finish()


func _play(steps: Array) -> void:
	if steps.is_empty():
		_fail("The script has no steps.")
	for step: Variant in steps:
		_step += 1
		if step is not Dictionary:
			_fail("Step %d is not a step." % _step)
			return
		var name := "_do_" + str(step.get("do", ""))
		_now = "%d %s" % [_step, " ".join(step.values().map(func(v: Variant) -> String: return str(v)))]
		if not has_method(name):
			_fail("There is no step called \"%s\"." % step.get("do", ""))
			return
		var refusal := _why_not(step)
		if refusal:
			_fail(refusal)
			return
		if step["do"] != "input":
			seed(_step)                 # so that randi() in the game gives the same numbers each time
		await call(name, step)
		if _main.watch.first_error():
			_fail("Script error: %s" % _main.watch.first_error())
		if _failed or _ended:
			return
		var where := _where()
		print("ok   %s%s" % [_now, "   | " + where if where else ""])
	_now = "after the last step"
	if _wanted_pictures:
		_fail("There was no %s to take a picture of." % _wanted_pictures[0]["when"])
	var held := await _main.watch.waits_out(_main.ticked, _what_is_open)
	if held:
		_fail("Games that are over are still held: %s" % held)


func _finish() -> void:
	if _ended:
		return
	_ended = true
	var where := _where()
	print("%s  steps %d  %s  engine errors %d" % ["FAIL" if _failed else "PASS", _step,
			where if where else "no pilot", _main.watch.engine_errors()])
	_main.get_tree().quit(1 if _failed else 0)


func _fail(why: String) -> void:
	if _failed:
		return
	_failed = true
	printerr("FAIL %s: %s" % [_now, why])
	for line in _recent:
		printerr("     ", line)
	if _page() != _main:
		printerr("     open page: %s" % _name_of(_page()))


func _name_of(page: Node) -> String:
	var script: Script = page.get_script()
	return script.get_global_name() if script else StringName(page.name)


## Waits until [param done] returns [code]true[/code]. After [param seconds] the run fails and this
## returns [code]false[/code].
func _until(done: Callable, seconds: float, what: String) -> bool:
	var left := int(seconds * FcCampaignRules.STEPS_PER_SECOND)
	while not done.call():
		left -= 1
		if left < 0:
			_fail("%s did not happen within %d seconds." % [what, seconds])
			return false
		await _main.ticked
	return true


func _seconds(step: Dictionary) -> float:
	return step.get("limit", LIMIT)


func _tell(line: String) -> void:
	print("     . ", line)
	_keep(line)


func _keep(line: String) -> void:
	_recent.append(line)
	if _recent.size() > KEPT_EVENTS:
		_recent.pop_front()


## Handles the events of a simulation step.
func _hear(world: FcWorldState) -> void:
	for event in world.events:
		_look_for_pictures(event)
		_player_shots += int(event.actor == world.player and event.kind in [FcSimEvent.Kind.SHOT_FIRED, FcSimEvent.Kind.BEAM_FIRED])
		var line := "step %d %s actor %d subject %d %s %s" % [event.step, FcSimEvent.Kind.keys()[event.kind],
				event.actor, event.subject, event.record, event.text]
		match event.kind:
			FcSimEvent.Kind.SHOT_FIRED, FcSimEvent.Kind.BEAM_FIRED, FcSimEvent.Kind.SHIELD_HIT, \
			FcSimEvent.Kind.ARMOR_HIT, FcSimEvent.Kind.SHOT_BURST, FcSimEvent.Kind.INCOMING, \
			FcSimEvent.Kind.ROCK_HIT, FcSimEvent.Kind.ROCK_BROKEN, FcSimEvent.Kind.WALL_HIT:
				pass
			FcSimEvent.Kind.SHIP_ARRIVED, FcSimEvent.Kind.SHIP_LEFT, FcSimEvent.Kind.LAUNCHED:
				_keep(line)
			FcSimEvent.Kind.MESSAGE:
				_tell("message: " + event.text)
			_:
				_tell(line)


# Recordings, see FcStepRecorder

## Does nothing, because [method listen] has applied the settings already.
func _do_settings(_step_data: Dictionary) -> void:
	pass


## Sends a recorded input in the step in which it came, or compares the state of the game with the
## recorded one.
func _do_input(step: Dictionary) -> void:
	while _ticks < step["at_step"]:
		await _main.ticked
	if step.has("wants"):
		_to_come.append(step)
		return
	if step.has("sum"):
		_check(step)
		return
	if _is_in_step:                 # real input also arrives after the bodies of a level have moved
		await get_tree().physics_frame
		_is_in_step = false
	seed(_step)
	if step.has("event") and ClassDB.is_parent_class(step["event"], &"InputEvent"):
		var event: InputEvent = ClassDB.instantiate(step["event"])
		for what: String in step["with"]:
			event.set(what, FcSaveText.unpack(step["with"][what]))
		Input.parse_input_event(event.xformed_by(_main.get_window().get_final_transform()))
		Input.flush_buffered_events()


func _check(step: Dictionary) -> void:
	if FcEar.sum() != int(step["sum"]):
		_fail("The game no longer plays out as it was recorded.")


## Writes the recorded commands into the intent of the player's actor. A game can work these out
## from the picture, for example from the position of the mouse, and a replay does not draw it at
## the same moments.
func _command(world: FcWorldState) -> void:
	_taken += 1
	while _to_come and _to_come[0]["before"] <= _taken:
		var news: Dictionary = _to_come.pop_front()["wants"]
		for what: String in news:
			_wants[what] = FcSaveText.unpack(news[what])
	var me := world.player_actor()
	for what: String in _wants if me else {}:
		if not what.begins_with("space."):
			me.intent.set(what, _wants[what])
		elif me.space:
			me.space.set(what.trim_prefix("space."), _wants[what])


## Returns what the player's actor is asked to do, by the names of the variables in [FcIntent].
## Those in [FcInSpace] start with [code]space.[/code].
static func wants_of(world: FcWorldState) -> Dictionary[String, Variant]:
	var wants: Dictionary[String, Variant] = {}
	var me := world.player_actor()
	if me:
		for what in FcSaveText.fields(me.intent):
			if typeof(me.intent.get(what)) not in [TYPE_ARRAY, TYPE_OBJECT]:        # the list of weapons, which only the AI sets
				wants[what] = me.intent.get(what)
		for what in SPACE_WISHES if me.space else [] as Array[StringName]:
			wants["space." + what] = me.space.get(what)
	return wants


## Returns the state of a simulation as one number, to compare two runs.
static func sum_of(world: FcWorldState) -> int:
	return hash([world.step, world.random.save_state(), world.shots.size()] + (world.ships.values() + world.actors).map(func(one: FcActor) -> Array:
		return [one.id, one.position, one.velocity, one.heading, one.shield, one.armor]))


# Keys, buttons and pictures

func _do_press(step: Dictionary) -> void:
	_key(step["action"], true)
	await _main.ticked
	await _main.ticked
	_key(step["action"], false)
	await _main.ticked


func _do_hold(step: Dictionary) -> void:
	_key(step["action"], true)
	await _wait(step.get("seconds", 1.0))
	_key(step["action"], false)
	await _main.ticked


## Presses or releases the key of an action, or a plain key such as [code]Enter[/code].
func _key(action: String, pressed: bool) -> void:
	var known: FcBindings.FcAction = FcBindings.actions.get(StringName(action))
	var code := OS.find_keycode_from_string(known.keys[0] if known else action)
	var event := InputEventKey.new()
	event.physical_keycode = (code & KEY_CODE_MASK) as Key
	event.keycode = event.physical_keycode
	event.alt_pressed = code & KEY_MASK_ALT
	event.shift_pressed = code & KEY_MASK_SHIFT
	event.ctrl_pressed = code & KEY_MASK_CTRL
	event.pressed = pressed
	if action.length() == 1:          # a plain letter, which a text field takes as typed
		event.unicode = action.to_lower().unicode_at(0)
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## Clicks the button with this text, or the point that [method FcStepHand.spot] returns.
func _do_click(step: Dictionary) -> void:
	if not step.has("button"):
		var at := _hand.spot(step)
		if at.is_finite():
			await _hand.click(at, step)
		else:
			_fail("That is not there to click on.")
		return
	var page := _page()
	var button := _button(page, step["button"], true)
	if not button:
		button = _button(page, step["button"], false)
	if not button:
		_fail("There is no button \"%s\" on %s." % [step["button"], _name_of(page) if page != _main else "screen"])
		return
	if button.get(&"reason"):
		_fail("\"%s\" cannot be used: %s" % [step["button"], button.get(&"reason")])
		return
	await _hand.click(button.get_global_rect().get_center(), {})


func _do_point(step: Dictionary) -> void:
	await _hand.point(_hand.spot(step))


func _do_drag(step: Dictionary) -> void:
	await _hand.drag(_hand.spot({"at": step["from"]}), _hand.spot({"at": step["to"]}), step)


## Holds a mouse button, or a plain key such as [code]Alt[/code], while other steps run. With
## [code]up[/code] it is released.
func _do_keep(step: Dictionary) -> void:
	if step.has("key"):
		_key(step["key"], not step.has("up"))
	else:
		await _hand.press(_hand.spot(step), MOUSE_BUTTON_RIGHT if step.get("mouse") == "right" else MOUSE_BUTTON_LEFT,
				not step.has("up"), step.has("double"))


func _do_hold_pad(step: Dictionary) -> void:
	await _hand.hold_button(step["button"], true)
	await _wait(step.get("seconds", 0.5))
	await _wait_frames(2)
	if step.has("picture"):
		await _take_picture(step["picture"])
	await _hand.hold_button(step["button"], false)


## Moves the focus to a button with the keyboard and presses it.
func _do_choose(step: Dictionary) -> void:
	if not await _choose(step["button"]):
		_fail("No key leads to \"%s\"." % step["button"])


## Moves the focus to a button with the keyboard and presses it. Returns [code]false[/code] if there
## is no such button or it cannot be used now.
func _choose(title: String) -> bool:
	for i in 12:
		var button := _main.get_viewport().gui_get_focus_owner() as BaseButton
		if button and _words(button).containsn(title):
			var reason := str(button.get(&"reason")) if button.get(&"reason") else ""       # why it cannot be used now
			_tell("button: %s %s" % [_words(button).strip_edges(), reason])
			if reason:
				return false
			await _do_press({"action": "Enter"})
			return true
		await _do_press({"action": "Tab"})
	return false


## Changes a setting, as on a settings page.
func _do_prefer(step: Dictionary) -> void:
	FcPreferences.change(step["key"], step["to"])
	await _wait_frames(3)


## Sends a trackpad gesture: [code]scroll[/code] by points across and down, or [code]pinch[/code] by
## a factor, at the point [code]at[/code].
func _do_gesture(step: Dictionary) -> void:
	var event: InputEventGesture
	if step.has("pinch"):
		event = InputEventMagnifyGesture.new()
		event.factor = step["pinch"]
	else:
		event = InputEventPanGesture.new()
		event.delta = Vector2(step["scroll"][0], step["scroll"][1])
	event.position = _hand.spot(step.merged({"at": [0.5, 0.5]}))
	_main.get_viewport().push_input(event, true)
	await _main.ticked


## Returns the visible button with this text or, if [param exactly] is [code]false[/code], one that
## contains it.
func _button(from: Node, title: String, exactly: bool) -> BaseButton:
	if not from:
		return null
	for child in from.get_children():
		if child is Button and child.is_visible_in_tree() and (_words(child).strip_edges().nocasecmp_to(title) == 0
				if exactly else _words(child).containsn(title)):
			return child
		var found := _button(child, title, exactly)
		if found:
			return found
	return null


## Returns the text of a control and of the labels in it.
func _words(control: Node) -> String:
	var words: String = control.text if control is Button or control is Label else ""
	for child in control.get_children():
		words += " " + _words(child)
	return words


## Returns [code]true[/code] if a visible label or button contains these words.
func _shows(from: Node, words: String) -> bool:
	if from is CanvasItem and not from.visible:
		return false
	return (from is Label or from is Button) and words in from.text \
			or from.get_children().any(func(child: Node) -> bool: return _shows(child, words))


## Waits for this many frames. The current one is the first, unless another wait has just ended with
## it.
func _wait_frames(count: int) -> void:
	for i in count if _waited_out == _ticks else count - 1:
		await _main.ticked
	_waited_out = _ticks


## Takes a picture now, or with [code]when[/code] the next time that event happens.
## [code]after[/code] adds a delay in seconds.
func _do_picture(step: Dictionary) -> void:
	if step.has("when"):
		if step["when"] not in FcSimEvent.Kind:
			_fail("There is no event called \"%s\"." % step["when"])
		_wanted_pictures.append(step)
	else:
		await _take_picture(step["file"])


## Saves the screen to a file. Without a screen it saves nothing, but takes one step all the same.
func _take_picture(file: String) -> void:
	while _is_dark():
		await _main.ticked
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var saved := _main.get_viewport().get_texture().get_image().save_png(_out.path_join(file))
		if saved != OK:
			_fail("%s could not be saved: %s." % [_out.path_join(file), error_string(saved)])
	else:
		print("     no %s: nothing is drawn without --show" % file)
	await _main.ticked


func _look_for_pictures(event: FcSimEvent) -> void:
	for step: Dictionary in _wanted_pictures.duplicate():
		if step["when"] == FcSimEvent.Kind.keys()[event.kind]:
			_wanted_pictures.erase(step)
			await _wait(step.get("after", 0.0))
			await _take_picture(step["file"])


# Waiting and checking

func _wait(seconds: float) -> void:
	for i in int(seconds * FcCampaignRules.STEPS_PER_SECOND):
		await _main.ticked


func _do_wait(step: Dictionary) -> void:
	if step.has("until"):
		var wanted: String = step["until"]
		await _until(func() -> bool: return _is(wanted), _seconds(step), wanted)
	else:
		await _wait(step.get("seconds", 1.0))


## Returns [code]true[/code] if the game is in this state, for [code]wait[/code] with
## [code]until[/code]. [code]says[/code] and some words mean that the words are on screen. Override
## it to add states of your own.
func _is(state: String) -> bool:
	if state.begins_with("says "):
		return _shows(_main, state.trim_prefix("says "))
	_fail("Nothing can be \"%s\"." % state)
	return true


## Stores a value for a later [code]expect[/code], such as [code]"above": "that name"[/code].
func _do_note(step: Dictionary) -> void:
	_notes[step["as"]] = _value(step["what"])


func _do_expect(step: Dictionary) -> void:
	var what: String = step["what"]
	var now: Variant = _value(what)
	var ok := true
	if step.has("is"):
		ok = str(now) == str(_known(step["is"])) or now is float and is_equal_approx(now, float(_known(step["is"])))
	if step.has("above"):
		ok = ok and float(now) > float(_known(step["above"]))
	if step.has("below"):
		ok = ok and float(now) < float(_known(step["below"]))
	print("     %s = %s" % [what, now])
	if not ok:
		_fail("%s is %s." % [what, now])


func _known(value: Variant) -> Variant:
	return _notes.get(value, value) if value is String else int(value) if value is float and value == floorf(value) else value


## Returns a value for [code]expect[/code] and [code]note[/code] by its name, or [code]null[/code].
## [code]shots[/code] is the number of shots the player has fired. Override it to add values of your
## own.
func _value(what: String) -> Variant:
	var name := StringName(what.get_slice(":", 1))
	match what.get_slice(":", 0):
		"shots": return _player_shots
		"key": return FcBindings.actions[name].keys[0]
		"wheels": return ", ".join(FcBindings.wheels.keys())
	return null
