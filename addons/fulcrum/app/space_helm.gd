class_name FcSpaceHelm
extends RefCounted
## Ready-made player controls for ships that fly in 3D, with keyboard, mouse and gamepad.
##
## Add [constant TABLE] to [FcBindings], pass input events to [method hear] and call [method fill]
## before each step. A table of your own can use the same action names. The left mouse button always
## fires.
##
## It also flies ships with other movement types, without pitch, roll and height.

const FLIGHT := &"flight"           ## The context of its actions in [FcBindings].
## Default key, mouse and gamepad bindings, for [method FcBindings.add].
const TABLE: Array[Array] = [
	["pointer_flight", "Follow the pointer", "Steering", "flight", "press", "Space", "", ""],
	["nose_down", "Nose down", "Steering", "flight", "hold", "Up", "", "~axis1-"],
	["nose_up", "Nose up", "Steering", "flight", "hold", "Down", "", "~axis1+"],
	["nose_left", "Nose left", "Steering", "flight", "hold", "Left", "", "~axis0-"],
	["nose_right", "Nose right", "Steering", "flight", "hold", "Right", "", "~axis0+"],
	["roll_left", "Roll left", "Steering", "flight", "hold", "Q", "", "left"],
	["roll_right", "Roll right", "Steering", "flight", "hold", "E", "", "right"],
	["faster", "Faster", "Speed", "flight", "hold", "W", "", "rb"],
	["slower", "Slower", "Speed", "flight", "hold", "S", "", "lb"],
	["faster_step", "A little faster", "Speed", "flight", "press", "wheelup", "", "up"],
	["slower_step", "A little slower", "Speed", "flight", "press", "wheeldown", "", "down"],
	["slide_left", "Slide left", "Speed", "flight", "hold", "A", "", "~axis2-"],
	["slide_right", "Slide right", "Speed", "flight", "hold", "D", "", "~axis2+"],
	["slide_up", "Slide up", "Speed", "flight", "hold", "R", "", "~axis3-"],
	["slide_down", "Slide down", "Speed", "flight", "hold", "F", "", "~axis3+"],
	["boost", "Boost", "Speed", "flight", "hold", "Tab,Shift", "", "a"],
	["brake", "Brake", "Speed", "flight", "hold", "X", "", "b"],
	["engines_off", "Engines off or on", "Speed", "flight", "press", "Z", "", "ls"],
	["fire_primary", "Fire", "Weapons", "flight", "hold", "Ctrl", "", "rt"],
	["fire_secondary", "Fire the second weapon", "Weapons", "flight", "hold", "mouse2", "", "lt"],
	["target_next", "Next target", "Targets", "flight", "press", "T", "", "x"],
	["target_nearest", "Nearest enemy", "Targets", "flight", "press", "G", "", "y"],
]
## Radius of the dead zone of the pointer around the middle of the screen, in halves of the screen
## height.
const STILL := 0.06
## Distance of the pointer from the middle of the screen at which the ship turns at its full rate,
## in halves of the screen height.
const FULL := 0.7
const GATHERS := 1.0                ## Seconds to move the throttle from zero to full.
const STEP_BY := 0.1                ## Change of the throttle per notch of the mouse wheel.
const DEAD := 0.18                  ## Dead zone of a gamepad stick.
## How far to the side a stick or the pointer must be to turn a ship that is not flown in 3D.
const TURNS := 0.35

var throttle := 0.0                 ## Speed to fly at, as a share of the top speed.
var follows_pointer := true         ## If [code]true[/code], the ship steers toward the mouse pointer.
var engines_off := false            ## If [code]true[/code], the engines are off and the ship drifts.
## Actions pressed since the game last cleared this list, such as choosing a target. The ones that
## switch something in the helm are left out.
var pressed: Array[StringName] = []

var _down: Dictionary[String, StringName] = {}      ## Key or button held, and the action it started.


## Processes an input event. Call it for every event.
func hear(event: InputEvent) -> void:
	var what := _source(event)
	if not what or event.is_echo():
		return
	if not (event.axis_value > 0.5 if event is InputEventJoypadMotion else event.is_pressed()):
		_down.erase(what)
		return
	var action := &"fire_primary" if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT else FcBindings.begins(event, FLIGHT)
	if not action or _down.has(what):
		return
	_down[what] = action
	match action:
		&"pointer_flight": follows_pointer = not follows_pointer
		&"engines_off": engines_off = not engines_off
		&"faster_step": throttle = minf(throttle + STEP_BY, 1.0)
		&"slower_step": throttle = maxf(throttle - STEP_BY, 0.0)
		_: pressed.append(action)


## Releases all held keys. Call it when a menu opens or the ship is gone.
func let_go() -> void:
	_down.clear()
	pressed.clear()


## Returns [code]true[/code] while a key for this action is held.
func is_held(action: StringName) -> bool:
	return _down.values().has(action)


## Writes the controls into the ship's intent. Call it before every step. [param pointer] is the
## position of the mouse from the middle of the screen, right and down, in halves of the screen height.
func fill(ship: FcShipState, pointer: Vector2) -> void:
	var intent := ship.intent
	throttle = clampf(throttle + _way(&"slower", &"faster") * GATHERS / FcCampaignRules.STEPS_PER_SECOND, 0.0, 1.0)
	var stick := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y) * Vector2(1.0, -1.0)      # pulled back it lifts the nose
	var turned := (Vector2(_way(&"nose_left", &"nose_right"), _way(&"nose_up", &"nose_down")) + stick).limit_length()
	if not turned and follows_pointer and pointer.length() > STILL:
		turned = pointer.normalized() * minf((pointer.length() - STILL) / (FULL - STILL), 1.0)
	intent.turn = FcIntent.Turn.NONE
	intent.way = Vector2.ZERO
	intent.pace = throttle
	intent.afterburner = is_held(&"boost")
	intent.brake = is_held(&"brake")
	intent.fire_primary = is_held(&"fire_primary")
	intent.fire_secondary = is_held(&"fire_secondary")
	var too_fast := (ship.space.motion_of(ship).dot(ship.space.nose()) if ship.space else ship.velocity.length()) - throttle * ship.top_speed
	intent.thrust = 0.0 if engines_off or throttle <= 0.0 or too_fast > 0.01 else 1.0       # at the chosen speed its engines stay on
	var aside := (Vector2(_way(&"slide_left", &"slide_right"), _way(&"slide_up", &"slide_down")) + _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)).limit_length()
	if not ship.space:
		if absf(turned.x) > TURNS:
			intent.turn = FcIntent.Turn.RIGHT if turned.x > 0.0 else FcIntent.Turn.LEFT
		if (ship as FcLiveShip).is_direct and not (ship as FcLiveShip).inertialess:      # it can fly in any direction, whatever its heading
			var ahead := 1.0 if intent.afterburner and ship.fuel > 0.0 else 0.0 if engines_off else throttle
			intent.pace = 1.0
			intent.go(Vector2(aside.x, -ahead).rotated(deg_to_rad(ship.heading)))
			if intent.turn == FcIntent.Turn.NONE:
				intent.turn = FcIntent.Turn.HEADING
				intent.heading = ship.heading
		return
	var space := ship.space
	space.stick = Vector3(-turned.y, turned.x, _way(&"roll_left", &"roll_right"))
	space.coasts = engines_off
	space.stays_up = true
	# In a tractor beam it does not brake by itself, or the beam could not pull it.
	var back := 0.0 if engines_off or intent.afterburner or (ship as FcLiveShip).held_for > 0.0 else clampf(too_fast / maxf(ship.thrust * FcCampaignRules.TICKS_PER_STEP, 0.001), 0.0, 1.0)
	space.slide = Vector3(aside.x, -aside.y, back)
	if back > 0.0 and (ship as FcLiveShip).inertialess:
		intent.turn = FcIntent.Turn.REVERSE       # which slows such a ship


func _way(less: StringName, more: StringName) -> float:
	return float(is_held(more)) - float(is_held(less))


static func _stick(x: JoyAxis, y: JoyAxis) -> Vector2:
	for pad in Input.get_connected_joypads():
		var at := Vector2(Input.get_joy_axis(pad, x), Input.get_joy_axis(pad, y))
		if at.length() > DEAD:
			return at.normalized() * minf((at.length() - DEAD) / (1.0 - DEAD), 1.0)
	return Vector2.ZERO


static func _source(event: InputEvent) -> String:
	if event is InputEventKey:
		return "key %d" % event.physical_keycode
	if event is InputEventMouseButton:
		return "mouse %d" % event.button_index
	if event is InputEventJoypadButton:
		return "pad %d" % event.button_index
	return "axis %d" % event.axis if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] else ""
