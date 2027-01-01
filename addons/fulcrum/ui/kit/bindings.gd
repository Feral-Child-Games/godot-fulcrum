class_name FcBindings
extends Object
## The keys and buttons of a game, which the player can change.
##
## [FcMain] loads the player's bindings. Add your actions with [method add], then ask
## [method starts] or [method begins] whether an input event starts one. Keys are bound by their
## position on the keyboard. Saved bindings refer to the ids of the actions, so do not change an id
## later.

## The actions that every game has. A row holds the id, title, group, context and type of an action,
## its keys in the layout [code]arrows[/code], its keys in the layout [code]wasd[/code], and its
## gamepad button.
##
## The type is [code]press[/code] to act once, [code]repeat[/code] to act again while the key is
## held, or [code]hold[/code] to last while it is held. There can be two keys, separated by a comma.
## An empty entry for [code]wasd[/code] is the same as for [code]arrows[/code]. The player cannot
## change a gamepad button that starts with [code]~[/code].
const TABLE: Array[Array] = [
	["fullscreen", "Full screen", "Window", "shell", "press", "Alt+Enter,F11", "", ""],
]

## Gamepad buttons of the menu actions. The player cannot change them, so a bad layout never locks
## anyone out.
const FIXED: Dictionary[StringName, String] = {
	&"ui_accept": "a", &"ui_cancel": "b", &"tab_next": "rb", &"tab_prev": "lb",
	&"menu_delete": "x", &"menu_move": "x", &"menu_remove": "", &"ui_end": "",
}
const FIXED_KEYS: Dictionary[StringName, String] = { ## Keys of the actions in [constant FIXED].
	&"tab_next": "Ctrl+PageDown", &"tab_prev": "Ctrl+PageUp",
	&"menu_delete": "Delete", &"menu_remove": "Delete", &"ui_end": "End",
}

const BUTTONS: Dictionary[String, int] = { ## Gamepad buttons by the names used in tables.
	"a": JOY_BUTTON_A, "b": JOY_BUTTON_B, "x": JOY_BUTTON_X, "y": JOY_BUTTON_Y,
	"lb": JOY_BUTTON_LEFT_SHOULDER, "rb": JOY_BUTTON_RIGHT_SHOULDER,
	"ls": JOY_BUTTON_LEFT_STICK, "rs": JOY_BUTTON_RIGHT_STICK,
	"view": JOY_BUTTON_BACK, "menu": JOY_BUTTON_START,
	"up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN,
	"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT,
}
const WHEEL_BUTTONS: Dictionary[String, int] = { ## Mouse wheel and mouse buttons by the names used in tables.
	"wheelup": MOUSE_BUTTON_WHEEL_UP, "wheeldown": MOUSE_BUTTON_WHEEL_DOWN,
	"mouse2": MOUSE_BUTTON_RIGHT, "mouse3": MOUSE_BUTTON_MIDDLE,
	"mouse4": MOUSE_BUTTON_XBUTTON1, "mouse5": MOUSE_BUTTON_XBUTTON2,
}


## When an action acts: once per press, again and again while its key is held, or for as long as it
## is held.
enum Type { PRESS, REPEAT, HOLD }


## Something the player can do with a key or button. [member FcBindings.actions] holds all of them.
class FcAction:
	## Its id, by which your code and the saved bindings refer to it.
	var id: StringName
	var title := ""                 ## Its name in the list of bindings.
	var group := ""                 ## The heading under which it is listed.
	## Where it applies, such as [code]flight[/code]. Two actions of a context cannot have the same
	## key.
	var context: StringName
	var type := Type.PRESS          ## When it acts.
	## Its two keys in each layout, [code]arrows[/code] and [code]wasd[/code].
	var default_keys: Dictionary[StringName, PackedStringArray] = {}
	var default_pad := ""           ## Its default gamepad button.
	## If [code]true[/code], the player cannot change its gamepad button.
	var pad_fixed := false
	var keys := PackedStringArray(["", ""])     ## The main and the spare key, such as [code]"Alt+W"[/code].
	## Its gamepad button, by a name such as in [constant FcBindings.BUTTONS], or empty.
	var pad := ""


static var actions: Dictionary[StringName, FcAction] = {} ## Every action by its id.
static var wheels: Dictionary = {}  ## Selection wheels of the gamepad by their id.
static var _shipped_wheels: Dictionary = {}
static var _off: Array[StringName] = []         ## Actions turned off by [method leave_out].
static var _starts: Dictionary[StringName, Dictionary] = {}  ## By context: the action that each key or button starts.


## Loads the player's bindings and sets up the menu keys. [FcMain] calls it.
static func start() -> void:
	add(TABLE)
	for id in FIXED:
		if not InputMap.has_action(id):
			InputMap.add_action(id)
		if FIXED[id]:
			_add_once(id, _pad_event(FIXED[id]))
		if FIXED_KEYS.has(id):
			_add_once(id, _key_event(FIXED_KEYS[id]))


## Adds the actions of a game, in rows like those of [constant TABLE], with the changes the player
## has made. An action that exists is replaced. [param shipped_wheels] holds the selection wheels of
## the gamepad by id, each a dictionary with [code]title[/code], [code]button[/code] and
## [code]slots[/code].
static func add(table: Array[Array], shipped_wheels: Dictionary = {}) -> void:
	for entry in table:
		var action := FcAction.new()
		action.id = entry[0]
		action.title = entry[1]
		action.group = entry[2]
		action.context = entry[3]
		action.type = {"press": FcBindings.Type.PRESS, "repeat": FcBindings.Type.REPEAT, "hold": FcBindings.Type.HOLD}[entry[4]]
		action.default_keys[&"arrows"] = _pair(entry[5])
		action.default_keys[&"wasd"] = _pair(entry[6] if entry[6] else entry[5])
		action.default_pad = entry[7].trim_prefix("~")
		action.pad_fixed = entry[7].begins_with("~")
		actions.erase(action.id)
		actions[action.id] = action
	_shipped_wheels.merge(shipped_wheels, true)
	_restore()
	_index()


## Turns these actions off, for example because the campaign does not use them, and all others on.
## An action that is off has no key and is not listed by [method in_context].
static func leave_out(ids: Array[StringName]) -> void:
	_off = ids
	_index()


## Returns [code]true[/code] if the action is turned off.
static func is_off(id: StringName) -> bool:
	return id in _off


## Returns the layout the player has chosen: [code]arrows[/code] or [code]wasd[/code].
static func preset() -> StringName:
	return StringName(FcPreferences.text(&"preset"))


## Returns [code]true[/code] if the layout is [code]arrows[/code] and the player used the keyboard
## or mouse last.
static func is_classic() -> bool:
	return preset() == &"arrows" and not _pad_last


## Returns [code]true[/code] if the player changed this action.
static func is_changed(action: FcAction) -> bool:
	return action.keys != action.default_keys[preset()] or action.pad != action.default_pad


## Returns [code]true[/code] if the player changed any action.
static func any_changed() -> bool:
	return actions.values().any(is_changed)


## Restores the default bindings of one context, or of all if [param context] is empty.
static func reset(context := &"") -> void:
	for action: FcAction in actions.values():
		if not context or action.context == context:
			action.keys = action.default_keys[preset()].duplicate()
			action.pad = action.default_pad
	if not context:
		wheels = _shipped_wheels.duplicate_deep()
	store()


## Binds a key or button, as returned by [method describe]. [param slot] is 0 or 1 for the keys and
## 2 for the gamepad button.
##
## If another action of the same context had it, the two trade places, and that action is returned.
## Otherwise returns [code]null[/code].
static func bind(action: FcAction, slot: int, what: String) -> FcAction:
	var before := pad_or_key(action, slot)
	var loser: FcAction = null
	for other: FcAction in actions.values():
		if other.context != action.context or other.pad_fixed and slot == 2:
			continue
		for i in [2] if slot == 2 else [0, 1]:
			if what and pad_or_key(other, i) == what and not (other == action and i == slot):
				_put(other, i, before)
				loser = other if other != action else null
	_put(action, slot, what)
	store()
	return loser


## Returns why a button cannot be bound to this action, or an empty string. A button that opens a
## wheel cannot be used for an action that is held.
static func can_bind(action: FcAction, slot: int, what: String) -> String:
	if slot == 2 and action.type == Type.HOLD and wheels.values().any(
			func(wheel: Dictionary) -> bool: return wheel.button == what):
		return "%s opens a wheel, so it cannot be a button you hold." % pad_name(what)
	return ""


## Returns the binding in a slot: 0 and 1 are the keys, 2 is the gamepad button.
static func pad_or_key(action: FcAction, slot: int) -> String:
	return action.pad if slot == 2 else action.keys[slot]


## Returns [code]true[/code] if this slot may be left empty.
static func can_clear(action: FcAction, slot: int) -> bool:
	if action.id != &"pause":
		return true
	return range(3).any(func(i: int) -> bool: return i != slot and pad_or_key(action, i) != "")


# What to call a key or button


## Names of the keys as printed on the keyboard, stored because looking them up is slow. [FcMain]
## clears them when the window gets or loses the focus.
static var key_names: Dictionary[String, String] = {}


## Returns the name of a key or mouse button for the player, as printed on the keyboard.
## [param what] is a binding such as [code]"Alt+W"[/code].
static func key_name(what: String) -> String:
	if not key_names.has(what):
		key_names[what] = _printed(what)
	return key_names[what]


static func _printed(what: String) -> String:
	if not what:
		return ""
	if WHEEL_BUTTONS.has(what):
		return {"wheelup": "Wheel up", "wheeldown": "Wheel down", "mouse2": "Right button",
				"mouse3": "Middle button", "mouse4": "Mouse 4", "mouse5": "Mouse 5"}[what]
	var parts := what.split("+")
	var code := OS.find_keycode_from_string(parts[-1])
	if code < KEY_SPECIAL and DisplayServer.get_name() != "headless":
		var printed := DisplayServer.keyboard_get_label_from_physical(code)
		if printed:
			code = printed
	const SHORT: Dictionary[int, String] = {
		KEY_QUOTELEFT: "`", KEY_BACKSLASH: "\\", KEY_MINUS: "−", KEY_EQUAL: "=", KEY_BRACKETLEFT: "[",
		KEY_BRACKETRIGHT: "]", KEY_ESCAPE: "Esc", KEY_CAPSLOCK: "Caps Lock", KEY_PAGEUP: "Page Up",
		KEY_PAGEDOWN: "Page Down", KEY_COMMA: ",", KEY_PERIOD: ".", KEY_SLASH: "/",
		KEY_SEMICOLON: ";", KEY_APOSTROPHE: "'",
	}
	parts[-1] = SHORT.get(code, OS.get_keycode_string(code))
	return "+".join(parts)


## Returns the family of the gamepad, which decides how its buttons are named: [code]xbox[/code],
## [code]playstation[/code] or [code]nintendo[/code].
static func pad_family() -> StringName:
	var chosen := FcPreferences.text(&"pad_symbols")
	if chosen != "auto":
		return StringName(chosen)
	var pads := Input.get_connected_joypads()
	var name := Input.get_joy_name(pads[0]).to_lower() if pads else ""
	if name.contains("sony") or name.contains("ps4") or name.contains("ps5") or name.contains("dualsense"):
		return &"playstation"
	return &"nintendo" if name.contains("nintendo") or name.contains("switch") else &"xbox"


## Returns the name of a gamepad button for the player, as printed on the gamepad. [param what] is a
## name such as in [constant BUTTONS].
static func pad_name(what: String) -> String:
	const NAMES: Dictionary[StringName, Dictionary] = {
		&"xbox": {"a": "A", "b": "B", "x": "X", "y": "Y", "view": "View", "menu": "Menu",
			"ls": "LS", "rs": "RS", "lb": "LB", "rb": "RB", "lt": "LT", "rt": "RT"},
		&"playstation": {"a": "Cross", "b": "Circle", "x": "Square", "y": "Triangle", "view": "Create",
			"menu": "Options", "ls": "L3", "rs": "R3", "lb": "L1", "rb": "R1", "lt": "L2", "rt": "R2"},
		&"nintendo": {"a": "B", "b": "A", "x": "Y", "y": "X", "view": "−", "menu": "+",
			"ls": "LS", "rs": "RS", "lb": "L", "rb": "R", "lt": "ZL", "rt": "ZR"},
	}
	const SAME: Dictionary[String, String] = {
		"up": "D-pad up", "down": "D-pad down", "left": "D-pad left", "right": "D-pad right",
		"axis0-": "Left stick", "axis0+": "Left stick", "axis1-": "Left stick", "axis1+": "Left stick",
	}
	return SAME.get(what, NAMES[pad_family()].get(what, ""))


## Returns the name of the key or button for this action, on the device that the player used last.
static func hint(id: StringName) -> String:
	var pad := pad_in_use()
	if FIXED.has(id):
		return pad_name(FIXED[id]) if pad else {&"ui_accept": "Enter", &"ui_cancel": "Esc"}.get(
				id, key_name(FIXED_KEYS.get(id, "")))
	var action: FcAction = actions.get(id)
	if not action:
		return ""
	if pad:
		return pad_name(action.pad)
	return key_name(action.keys[0] if action.keys[0] else action.keys[1])


static var _pad_last := false


## Returns [code]true[/code] if the player used the gamepad last, not the keyboard or mouse.
static func pad_in_use() -> bool:
	return _pad_last


## Call it for every input event. Returns [code]true[/code] if the player has changed between
## gamepad and keyboard or mouse, so that hints on the screen need an update.
static func notice(event: InputEvent) -> bool:
	var pad := _pad_last
	if event is InputEventJoypadButton or event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		pad = true
	elif event is InputEventKey or event is InputEventMouseButton \
			or event is InputEventMouseMotion and event.relative.length() > 2.0:
		pad = false
	if pad == _pad_last:
		return false
	_pad_last = pad
	return true


# Events


## Returns an input event as text for [method bind], such as [code]"Alt+W"[/code], or an empty
## string if it cannot be bound.
static func describe(event: InputEvent) -> String:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.physical_keycode in [KEY_ALT, KEY_SHIFT, KEY_CTRL, KEY_META]:
			return OS.get_keycode_string(key.physical_keycode)
		var prefix := "Alt+" if key.alt_pressed else "Shift+" if key.shift_pressed \
				else "Ctrl+" if key.ctrl_pressed else ""
		return prefix + OS.get_keycode_string(key.physical_keycode)
	if event is InputEventMouseButton:
		var found: Variant = WHEEL_BUTTONS.find_key(event.button_index)
		return found if found else ""
	if event is InputEventJoypadButton:
		var found: Variant = BUTTONS.find_key(event.button_index)
		return found if found else ""
	if event is InputEventJoypadMotion and event.axis_value > 0.5:
		return {JOY_AXIS_TRIGGER_LEFT: "lt", JOY_AXIS_TRIGGER_RIGHT: "rt"}.get(event.axis, "")
	return ""


## Returns the action that this event starts in a context, or an empty name. A combination such as
## Alt+W comes before the key alone. A modifier that is not part of a binding is ignored.
static func begins(event: InputEvent, context: StringName) -> StringName:
	if not event.is_pressed() and event is not InputEventJoypadMotion:
		return &""
	var what := describe(event)
	var table: Dictionary = _starts[context]
	var found: StringName = table.get(what, table.get(what.get_slice("+", what.count("+")), &""))
	return found if not event.is_echo() or found and actions[found].type == Type.REPEAT else &""


## Returns [code]true[/code] if a key or button starts an action in this context. [param what] is a
## text returned by [method describe].
static func is_bound(what: String, context: StringName) -> bool:
	return _starts.has(context) and _starts[context].has(what)


## Returns [code]true[/code] if this event starts the action.
static func starts(id: StringName, event: InputEvent) -> bool:
	return begins(event, actions[id].context) == id


## Returns the actions of a context, such as [code]flight[/code], in the order they were added.
static func in_context(context: StringName) -> Array[FcAction]:
	var found: Array[FcAction] = []
	for action: FcAction in actions.values():
		if action.context == context and not is_off(action.id):
			found.append(action)
	return found


static func _index() -> void:
	_starts.clear()
	for action: FcAction in actions.values():
		_starts.get_or_add(action.context, {})
		for what in [action.keys[0], action.keys[1], action.pad] if not is_off(action.id) else []:
			if what:
				_starts[action.context][what] = action.id
	if actions.has(&"pause"):
		_starts[actions[&"pause"].context].get_or_add("Escape", &"pause")   # Escape always pauses too


static func _key_event(what: String) -> InputEvent:
	var event := InputEventKey.new()
	var parts := what.split("+")
	event.physical_keycode = OS.find_keycode_from_string(parts[-1])
	event.ctrl_pressed = parts.has("Ctrl")
	return event


static func _pad_event(what: String) -> InputEvent:
	var press := InputEventJoypadButton.new()
	press.button_index = BUTTONS[what] as JoyButton
	return press


static func _add_once(id: StringName, event: InputEvent) -> void:
	if not InputMap.action_has_event(id, event):
		InputMap.action_add_event(id, event)


static func _pair(keys: String) -> PackedStringArray:
	var pair := keys.split(",")
	pair.resize(2)
	return pair


static func _put(action: FcAction, slot: int, what: String) -> void:
	if slot == 2:
		action.pad = what
	else:
		action.keys[slot] = what


# Saved per computer: only what differs from the shipped layout


## Stores the bindings in [FcPreferences]. Call [method FcPreferences.save] to write them to disk.
static func store() -> void:
	_index()
	var changed := {}
	for action: FcAction in actions.values():
		if is_changed(action):
			changed[String(action.id)] = {"keys": Array(action.keys), "pad": action.pad}
	FcPreferences.change(&"bindings", changed)
	FcPreferences.change(&"wheels", wheels if wheels != _shipped_wheels else {})


static func _restore() -> void:
	var changed: Dictionary = FcPreferences.value(&"bindings")
	var used: Dictionary[String, bool] = {}
	for action: FcAction in actions.values():
		var saved: Dictionary = changed.get(String(action.id), {})
		if saved:
			action.keys = PackedStringArray([str(saved.keys[0]), str(saved.keys[1])])
			action.pad = saved.pad
			for what in [action.keys[0], action.keys[1], action.pad]:
				used["%s %s" % [action.context, what]] = true
	# A default is used only where the player has not put something else there.
	for action: FcAction in actions.values():
		if changed.has(String(action.id)):
			continue
		action.keys = action.default_keys[preset()].duplicate()
		action.pad = action.default_pad
		for i in 2:
			if used.has("%s %s" % [action.context, action.keys[i]]):
				action.keys[i] = ""
		if used.has("%s %s" % [action.context, action.pad]):
			action.pad = ""
	var saved_wheels: Dictionary = FcPreferences.value(&"wheels")
	wheels = saved_wheels.duplicate_deep() if saved_wheels else _shipped_wheels.duplicate_deep()
	for id: String in _shipped_wheels:  # wheels that were added after the player saved theirs
		if not wheels.has(id) and not wheels.values().any(func(w: Dictionary) -> bool: return w.button == _shipped_wheels[id].button) \
				and not actions.values().any(func(a: FcAction) -> bool: return a.pad == _shipped_wheels[id].button and a.type == Type.HOLD):
			wheels[id] = _shipped_wheels[id].duplicate_deep()
