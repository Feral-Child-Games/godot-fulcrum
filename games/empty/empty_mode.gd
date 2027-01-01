extends FcGameMode
## A small fight, the smallest game: a title, the player and two wingmen against three raiders, and
## a result.
##
## The player chooses between a fight on the plane and one in 3D. The ships and weapons are in
## [code]campaign/[/code].
## [codeblock lang=text]
## godot --path . -- --game res://games/empty
## [/codeblock]

## The controls for the fight on the plane, as rows for [method FcBindings.add].
const KEYS: Array[Array] = [
	["turn_left", "Turn left", "Ship", "flight", "hold", "Left", "A", "left"],
	["turn_right", "Turn right", "Ship", "flight", "hold", "Right", "D", "right"],
	["thrust", "Accelerate", "Ship", "flight", "hold", "Up", "W", "a"],
	["fire", "Fire", "Ship", "flight", "hold", "Space", "", "rt"],
]
const PLAYS := &"guard"             ## The ship of the player and the wingmen.
const PLAYS_3D := &"guard_3d"       ## The same ship for the fight in 3D.
const ENEMIES := &"raiders"

var main: FcMain
var campaign: FcCampaignDb
var view := FcPlayerView.new()
var words := Label.new()
var sim: FcSimulation               ## The fight, or [code]null[/code] while the title is shown.
var is_3d := false
var is_over := false
var held: Dictionary[StringName, bool] = {}
var helm := FcSpaceHelm.new()

var _pointer := Vector2.ZERO
var _target := -1


func enter(the_main: Node) -> void:
	main = the_main
	FcBindings.add(KEYS)
	FcBindings.add(FcSpaceHelm.TABLE)
	campaign = FcCampaigns.load(FcCampaigns.info(FcModeRegistry.path("campaign")))
	add_child(view)
	words.theme = FcKit.theme()
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.add_theme_font_size_override(&"font_size", FcKit.TITLE)
	add_child(FcKit.fill(words))
	show_title()


func show_title() -> void:
	sim = null
	is_3d = false
	held.clear()
	helm.let_go()
	_pointer = Vector2.ZERO
	_target = -1
	if view.camera is FcSpaceCamera:
		view.use_camera(null)
	FcBindings.leave_out(_actions_of(FcSpaceHelm.TABLE))
	view.is_hidden = true
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	words.text = "SMALL FIGHT\n\nYou and two wingmen against three raiders.\n" \
			+ "Flat: Arrows fly, Space fires.   3D: Mouse/Arrows steer, W/S speed, Q/E roll, A/D/R/F slide, Ctrl/Click fires.\n" \
			+ "Escape goes back.\n\nEnter begins flat fight   3 begins 3D space fight"


func begin(in_space := false) -> void:
	is_3d = in_space
	held.clear()
	helm.let_go()
	helm.throttle = 0.0
	helm.engines_off = false
	helm.follows_pointer = true
	_pointer = Vector2.ZERO
	_target = -1
	FcBindings.leave_out(_actions_of(KEYS if is_3d else FcSpaceHelm.TABLE))
	if is_3d and view.camera is not FcChaseCamera:
		view.use_camera(FcChaseCamera.new())
	elif not is_3d and view.camera is FcSpaceCamera:
		view.use_camera(null)
	var hull := PLAYS_3D if is_3d else PLAYS
	var host := FcSimpleSimHost.new(hull)
	for i in 2:
		var wingman := FcEscortState.new()
		wingman.ship = hull
		wingman.order = &"defend"
		host.escorts.append(wingman)
	sim = FcSimulation.new(campaign, host, FcNpcPilots.new(), randi())
	sim.enter_system(&"tarn_3d" if is_3d else &"tarn")
	is_over = false
	view.show(sim.world)
	view.is_hidden = false
	words.vertical_alignment = VERTICAL_ALIGNMENT_TOP


# Time, as the shell keeps it

func is_running() -> bool:
	return sim != null


func is_reading() -> bool:
	return view.is_reading()


func step() -> void:
	var me := sim.world.player_ship()
	if me:
		if is_3d:
			helm.fill(me, _pointer)
			_pick_target(me)
		else:
			me.intent.turn = FcIntent.Turn.LEFT if held.get(&"turn_left") else FcIntent.Turn.RIGHT if held.get(&"turn_right") else FcIntent.Turn.NONE
			me.intent.thrust = float(held.get(&"thrust", false))
			me.intent.fire_primary = held.get(&"fire", false)
			var nearest := FcBehaviours.nearest(me, raiders())
			me.intent.target = nearest.id if nearest else -1
	sim.step()
	view.take_events()
	tell()


func _process(_delta: float) -> void:
	if sim:
		view.draw(main.blend())


# The fight

func raiders() -> Array[FcShipState]:
	return sim.world.ships.values().filter(func(ship: FcShipState) -> bool: return ship.faction == ENEMIES and ship.dying <= 0.0)


func _pick_target(me: FcShipState) -> void:
	var foes := raiders()
	for action in helm.pressed:
		if action == &"target_nearest":
			var near := FcBehaviours.nearest(me, foes)
			_target = near.id if near else -1
		elif action == &"target_next" and foes:
			var at := foes.find_custom(func(s: FcShipState) -> bool: return s.id == _target)
			_target = foes[(at + 1) % foes.size()].id
	helm.pressed.clear()
	if not foes.any(func(s: FcShipState) -> bool: return s.id == _target):
		var near := FcBehaviours.nearest(me, foes)
		_target = near.id if near else -1
	me.intent.target = _target


func tell() -> void:
	if is_over:
		return
	var me := sim.world.player_ship()
	var left := raiders().size()
	is_over = not me or me.dying > 0.0 or left == 0
	if is_over:
		words.text = "%s\nEnter begins again   3 begins 3D" % ("The raiders are beaten." if left == 0 else "Your ship is lost.")
	else:
		words.text = "Shield %d   Armor %d   Wingmen %d   Raiders %d" % [me.shield, me.armor, sim.host.escorts.size(), left]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_accept") and (not sim or is_over):
		begin(false)
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_3 and (not sim or is_over):
		begin(true)
		return
	if event.is_action_pressed(&"ui_cancel"):
		if sim:
			show_title()
		else:
			get_tree().quit()
		return
	if not sim:
		return
	if is_3d:
		if event is InputEventMouseMotion:
			var rect := get_viewport().get_visible_rect().size
			if rect.y > 0.0:
				_pointer = (event.position - rect * 0.5) / (rect.y * 0.5)
		else:
			helm.hear(event)
		return
	var key := FcBindings.describe(event)
	for action in FcBindings.in_context(&"flight"):
		if key and (key in action.keys or key == action.pad):
			held[action.id] = event.is_pressed()


static func _actions_of(table: Array[Array]) -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry in table:
		ids.append(StringName(entry[0]))
	return ids
