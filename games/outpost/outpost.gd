extends FcGameMode
## A fight on the ground, on foot and in a tank.
##
## The soldier walks to a tank, gets in, fights two tanks and a gun tower behind walls, and can get
## out again. The level, its bodies and their movement are made with Godot's own nodes in
## [code]yard.tscn[/code]. The weapons and armor are in [code]campaign/[/code].
## [codeblock lang=text]
## godot --path . -- --game res://games/outpost
## [/codeblock]

const YARD := preload("yard.tscn")
const YardCamera := preload("yard_camera.gd")
const NEAR := 6.0                   ## Distance in meters from which the soldier can get in.
const KEYS: Array[Array] = [
	["forward", "Forward", "Move", "flight", "hold", "W,Up", "", "up"],
	["back", "Back", "Move", "flight", "hold", "S,Down", "", "down"],
	["left", "Left", "Move", "flight", "hold", "A,Left", "", "left"],
	["right", "Right", "Move", "flight", "hold", "D,Right", "", "right"],
	["fire", "Fire", "Fight", "flight", "hold", "Space", "", "rt"],
	["use", "Get in or out", "Fight", "flight", "press", "E", "", "x"],
]

var main: FcMain
var campaign: FcCampaignDb
var view := FcPlayerView.new()
var words := Label.new()
var sim: FcSimulation
var yard: Node3D
var soldier: CharacterBody3D
var tank: CharacterBody3D
var held: Dictionary[StringName, bool] = {}
var pointer := Vector2.ZERO


func enter(the_main: Node) -> void:
	main = the_main
	FcBindings.add(KEYS)
	campaign = FcCampaigns.load(FcCampaigns.info(FcModeRegistry.path("campaign")))
	add_child(view)
	view.use_camera(YardCamera.new())
	words.theme = FcKit.theme()
	words.position = Vector2(24.0, 18.0)
	words.add_theme_constant_override(&"outline_size", 6)
	add_child(words)
	if "--script" in OS.get_cmdline_user_args():
		main.add_child(load(FcModeRegistry.path("outpost_steps.gd")).new(main, self))
	begin()


func begin() -> void:
	yard = YARD.instantiate()
	add_child(yard)
	soldier = yard.get_node("Soldier")
	tank = yard.get_node("Tank")
	main.level = yard
	sim = FcSimulation.new(campaign, FcSimpleSimHost.new(&""), FcNpcPilots.new(), 1)
	sim.enter_system(&"yard")
	sim.enter_level(yard)
	sim.drive(soldier.actor.actor.id)
	view.show(sim.world)


func is_running() -> bool:
	return true


func is_reading() -> bool:
	return view.is_reading()


func step() -> void:
	var me := sim.world.player_actor()
	if me:
		var stick := Vector2(_way(&"left", &"right"), _way(&"forward", &"back"))
		me.intent.go(stick)
		if me.record.id == &"tank":
			me.intent.thrust = -stick.y
			me.intent.turn = [FcIntent.Turn.LEFT, FcIntent.Turn.NONE, FcIntent.Turn.RIGHT][int(stick.x) + 1]
		me.intent.aim = pointed_at()
		me.intent.fire_primary = held.get(&"fire", false)
	sim.step()
	view.take_events()
	words.text = "%s   Armor %d   Enemies %d%s" % [me.name, me.armor, enemies().size(), "   E gets in" if _can_get_in() else ""] if me \
			else "Lost. Enter begins again"


func _process(_delta: float) -> void:
	view.draw(main.blend())


func _exit_tree() -> void:
	if not soldier.get_parent():
		soldier.free()              # still in the tank, which holds no node


## Returns the point in the level under the mouse, or [constant Vector3.INF] if there is none.
func pointed_at() -> Vector3:
	var from := view.camera.project_ray_origin(pointer)
	var ray := PhysicsRayQueryParameters3D.create(from, from + view.camera.project_ray_normal(pointer) * 300.0)
	ray.exclude = [soldier.get_rid(), tank.get_rid()] if is_instance_valid(tank) else [soldier.get_rid()]
	return yard.get_world_3d().direct_space_state.intersect_ray(ray).get("position", Vector3.INF)


func enemies() -> Array[FcActor]:
	return sim.world.actors.filter(func(one: FcActor) -> bool: return one.faction == &"raiders" and one.dying <= 0.0)


func _can_get_in() -> bool:
	return soldier.is_inside_tree() and is_instance_valid(tank) and soldier.position.distance_to(tank.position) < NEAR


func use() -> void:
	if _can_get_in():
		sim.drive(tank.actor.actor.id)
		yard.remove_child(soldier)
	elif not soldier.is_inside_tree() and is_instance_valid(tank):
		var out := tank.basis.x * 3.5
		soldier.position = tank.position + (-out if tank.test_move(tank.transform, out) else out)
		yard.add_child(soldier)
		sim.drive(soldier.actor.actor.id)


func _way(less: StringName, more: StringName) -> float:
	return float(held.get(more, false)) - float(held.get(less, false))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		pointer = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		held[&"fire"] = event.pressed
	elif event.is_action_pressed(&"ui_cancel"):
		get_tree().quit()
	elif event.is_action_pressed(&"ui_accept") and not sim.world.player_actor():
		if not soldier.is_inside_tree():
			soldier.free()
		yard.free()
		begin()
	elif FcBindings.starts(&"use", event):
		use()
	else:
		var key := FcBindings.describe(event)
		for action in FcBindings.in_context(&"flight"):
			if key and (key in action.keys or key == action.pad):
				held[action.id] = event.is_pressed()
