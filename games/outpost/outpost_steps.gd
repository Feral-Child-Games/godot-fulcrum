extends FcStepPlayer
## Adds steps to the play script of this game: [code]go[/code] walks or drives to a point, and
## [code]fight[/code] aims at the nearest enemy and fires. It also counts the shots and hits, which
## a script can check.

const AIMS := 20                    ## Steps of aiming before the soldier fires.

var _mode: Node
var _count: Dictionary[String, int] = {}
var _heard := 0


func _init(main: FcMain, mode: Node) -> void:
	super(main)
	_mode = mode
	main.ticked.connect(_listen)


func _listen() -> void:
	if _mode.sim.world.step == _heard:
		return
	_heard = _mode.sim.world.step
	var me: FcActor = _mode.sim.world.player_actor()
	for event: FcSimEvent in _mode.sim.world.events:
		var whose := "my" if me and event.actor == me.id else "their"
		match event.kind:
			FcSimEvent.Kind.SHOT_FIRED:
				_add(whose + "_shots")
				if me and whose == "their" and not _mode.sim.solids.sees(_mode.sim.world.actor(event.actor), me):
					_add("fired_blind")
			FcSimEvent.Kind.WALL_HIT: _add(whose + "_walls")
			FcSimEvent.Kind.SHIELD_HIT, FcSimEvent.Kind.ARMOR_HIT: _add(whose + "_hits")


func _add(what: String) -> void:
	_count[what] = _count.get(what, 0) + 1


func _where() -> String:
	var me: FcActor = _mode.sim.world.player_actor()
	return "%s at %.0f %.0f  armor %.0f  enemies %d  %s" % [me.name, me.position.x, me.position.y, me.armor, _mode.enemies().size(), _count] if me else "lost"


func _value(what: String) -> Variant:
	return _mode.sim.world.actors.size() if what == "in_the_fight" else _count.get(what, 0)


## Goes to the point [code]to[/code] along the navigation mesh of the level, with the keys of a
## player.
func _do_go(step: Dictionary) -> void:
	var to := Vector3(step["to"][0], 0.0, step["to"][1])
	var map: RID = _mode.yard.get_world_3d().navigation_map
	await _until(func() -> bool: return _steer(map, to, step.get("near", 2.0)), _seconds(step), "Getting there")
	for key: String in ["forward", "back", "left", "right"]:
		_hold(key, false)


func _steer(map: RID, to: Vector3, near: float) -> bool:
	var me: FcActor = _mode.sim.world.player_actor()
	if not me:
		_fail("The player is lost.")
		return true
	var at := FcInSpace.place_of(me)
	if Vector2(at.x - to.x, at.z - to.z).length() < near:
		return true
	var path := NavigationServer3D.map_get_path(map, at, to, true)
	var next := to
	for point in path:
		if Vector2(point.x - at.x, point.z - at.z).length() > 1.5:
			next = point
			break
	var way := Vector2(next.x - at.x, next.z - at.z).normalized()
	if me.record.id == &"tank":
		var off := FcFlight.turn_between(me.heading, FcFlight.bearing(way))
		way = Vector2(signf(off) if absf(off) > 4.0 else 0.0, -1.0 if absf(off) < 35.0 else 0.0)
	for pair: Array in [["left", way.x < -0.35], ["right", way.x > 0.35], ["forward", way.y < -0.35], ["back", way.y > 0.35]]:
		_hold(pair[0], pair[1])
	return false


func _hold(action: String, on: bool) -> void:
	if _mode.held.get(StringName(action), false) != on:
		_key(action, on)


## Keeps the mouse on the nearest enemy and fires, until only [code]left[/code] enemies remain or
## [code]seconds[/code] have passed.
func _do_fight(step: Dictionary) -> void:
	for i in int(step.get("seconds", _seconds(step)) * FcCampaignRules.STEPS_PER_SECOND):
		var me: FcActor = _mode.sim.world.player_actor()
		var foes: Array[FcActor] = _mode.enemies()
		if not me or foes.size() <= int(step.get("left", 0)):
			break
		foes.sort_custom(func(a: FcActor, b: FcActor) -> bool: return a.position.distance_squared_to(me.position) < b.position.distance_squared_to(me.position))
		if i == AIMS:
			_key("fire", true)
		await _hand.point(_mode.view.camera.on_screen(FcInSpace.place_of(foes[0])))
	_key("fire", false)
	await _main.ticked
	if step.has("left") and _mode.enemies().size() > int(step["left"]):
		_fail("%d enemies are left." % _mode.enemies().size())
