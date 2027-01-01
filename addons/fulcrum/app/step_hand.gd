class_name FcStepHand
extends RefCounted
## Sends the mouse and gamepad input of a play script, for steps of [FcStepPlayer] such as
## [code]click[/code] and [code]drag[/code]. The game receives it like input from a real device, except
## that mouse motion always has the same [member InputEventMouseMotion.relative] and no buttons.
##
## Positions are in pixels of the viewport. All methods except [method spot] take time, so call them
## with [code]await[/code].
##
## To let steps point at things in your game, extend this class, override [method spot] and pass
## your object to the constructor of [FcStepPlayer].

var main: FcMain


func _init(the_main: FcMain) -> void:
	main = the_main


## Returns the position that a step points at. [code]at[/code] in the step gives it as shares of the
## screen, so [code][0.5, 0.5][/code] is the middle. Returns [constant Vector2.INF] if there is
## nothing to point at.
func spot(step: Dictionary) -> Vector2:
	if step.has("at"):
		return Vector2(step["at"][0], step["at"][1]) * main.get_viewport().get_visible_rect().size
	return Vector2(INF, INF)


## Moves the mouse to a position.
func point(at: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	move.relative = Vector2(5, 5)
	main.get_viewport().push_input(move, true)
	await main.ticked


## Presses or releases a mouse button at a position.
func press(at: Vector2, button: MouseButton, pressed: bool, is_double := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = at
	event.global_position = at
	event.pressed = pressed
	event.double_click = is_double
	main.get_viewport().push_input(event, true)
	await main.ticked


## Clicks at a position. [param step] can hold [code]mouse[/code] ([code]left[/code],
## [code]right[/code] or [code]middle[/code]), [code]times[/code] (2 for a double click) and
## [code]seconds[/code], how long the button is held.
func click(at: Vector2, step: Dictionary) -> void:
	var button: MouseButton = {"middle": MOUSE_BUTTON_MIDDLE, "right": MOUSE_BUTTON_RIGHT}.get(step.get("mouse", ""), MOUSE_BUTTON_LEFT)
	await point(at)
	for time in int(step.get("times", 1)):
		await press(at, button, true, time > 0)
		await wait(step.get("seconds", 0.0))
		await press(at, button, false)


## Drags with the left mouse button. [code]seconds[/code] in [param step] is how long it stays at
## the end before the button is released.
func drag(from: Vector2, to: Vector2, step: Dictionary) -> void:
	await point(from)
	await press(from, MOUSE_BUTTON_LEFT, true)
	for i in range(1, 11):
		await point(from.lerp(to, i / 10.0))
	await wait(step.get("seconds", 0.0))
	await press(to, MOUSE_BUTTON_LEFT, false)


## Presses or releases a gamepad button. [param name] is a key of [constant FcBindings.BUTTONS].
func hold_button(name: String, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = FcBindings.BUTTONS[name] as JoyButton
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await main.ticked


## Waits for this many seconds of game time.
func wait(seconds: float) -> void:
	for i in int(seconds * FcCampaignRules.STEPS_PER_SECOND):
		await main.ticked
