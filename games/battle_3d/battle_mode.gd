extends FcGameMode
## A fleet battle in 3D.
##
## The player flies an interceptor from the cockpit, with a chase and an overview camera to switch
## to, and gives orders to a squad.
## [codeblock lang=text]
## godot --path . -- --game res://games/battle_3d
## [/codeblock]

const CockpitCam := preload("cockpit_camera.gd")
const TacticalCam := preload("tactical_camera.gd")
const BattleHud := preload("battle_hud.gd")

const PLAYER_SHIP := &"vanguard_interceptor"
const FRIGATE := &"vanguard_frigate"
const ALLY_GOV := &"vanguard"
const ENEMY_GOV := &"corsairs"
const SYSTEM := &"bastion"
const SECONDARY := &"homing_missile"

const CAM_NAMES: Array[String] = ["COCKPIT", "CHASE", "TACTICAL"]
const ORDER_NAMES: Dictionary[StringName, String] = {
	&"attack": "ATTACK",
	&"defend": "DEFEND",
	&"formation": "HOLD",
}
const OVERDRIVE_SOURCE := &"overdrive"
const OVERDRIVE_STEPS := 300
const OVERDRIVE_COOLDOWN := 720

const BATTLE_EFFECTS: Dictionary[StringName, Array] = {
	&"gun": ["laserSmall_000.ogg"],
	&"heavy_gun": ["laserLarge_002.ogg"],
	&"missile": ["laserLarge_002.ogg"],
	&"shield": ["forceField_001.ogg"],
	&"armor": ["impactMetal_000.ogg"],
	&"blast": ["explosionCrunch_000.ogg"],
	&"great_blast": ["lowFrequency_explosion_000.ogg"],
}

const BATTLE_KEYS: Array[Array] = [
	["camera_cycle", "Cycle camera", "View", "flight", "press", "C", "", ""],
	["overdrive", "Engine overdrive", "Flight", "flight", "press", "V", "", ""],
	["order_attack", "Squad attack target", "Squad", "flight", "press", "1", "", ""],
	["order_defend", "Squad defend me", "Squad", "flight", "press", "2", "", ""],
	["order_hold", "Squad hold formation", "Squad", "flight", "press", "3", "", ""],
]

var main: FcMain
var campaign: FcCampaignDb
var view := FcPlayerView.new()
var sound := FcSoundDesk.new()
var hud := BattleHud.new()
var sim: FcSimulation
var pilots: FcNpcPilots
var helm := FcSpaceHelm.new()

var _cam_index := 0
var _order := &"defend"
var _pointer := Vector2.ZERO
var _target := -1
var _outcome := ""
var _seed := 42
var _modifiers: FcTimedModifiersModule
var _squad: FcSquadOrdersModule
var _overdrive_ready_step := 0


func enter(the_main: Node) -> void:
	main = the_main
	FcBindings.add(FcSpaceHelm.TABLE)
	FcBindings.add(BATTLE_KEYS)
	campaign = FcCampaigns.load(FcCampaigns.info(FcModeRegistry.path("campaign")))
	sound.folder = "res://games/battle_3d/audio/"
	sound.effects = BATTLE_EFFECTS
	sound.media = FcCampaignMedia.new(campaign)
	add_child(view)
	add_child(sound)
	add_child(hud)
	show_title()


func show_title() -> void:
	sim = null
	pilots = null
	_modifiers = null
	_squad = null
	_overdrive_ready_step = 0
	_outcome = ""
	_target = -1
	_pointer = Vector2.ZERO
	helm.let_go()
	if view.camera is FcSpaceCamera:
		view.use_camera(null)
	view.is_hidden = true
	hud.show_title()


func begin() -> void:
	helm.let_go()
	helm.throttle = 0.55
	helm.engines_off = false
	helm.follows_pointer = true
	_pointer = Vector2.ZERO
	_target = -1
	_outcome = ""
	_order = &"defend"
	_cam_index = 0

	var host := FcSimpleSimHost.new(PLAYER_SHIP, 300.0)
	host.called = "Vanguard-1"
	host.colour = Color("#6ab8ff")
	for i in 3:
		var wing := FcEscortState.new()
		wing.ship = PLAYER_SHIP
		wing.name = "Vanguard-%d" % (i + 2)
		wing.order = _order
		host.escorts.append(wing)

	pilots = FcNpcPilots.new()
	sim = FcSimulation.new(campaign, host, pilots, _seed)
	_seed += 1
	_modifiers = sim.get_module(&"timed_modifiers") as FcTimedModifiersModule
	_squad = sim.get_module(&"squad_orders") as FcSquadOrdersModule
	_overdrive_ready_step = 0
	sim.enter_system(SYSTEM)
	sim.figures.afterburner = 1.0
	sim.figures.switches[&"iff"] = true
	_stage_fleets()
	sim.sensors.look()
	_pick_nearest(sim.world.player_ship())
	if _squad:
		_squad.issue(sim, sim.world.player, _order)

	_apply_camera()
	view.show(sim.world)
	view.is_hidden = false
	if not view.is_reading():
		_update_hud()


func _stage_fleets() -> void:
	var me := sim.world.player_ship() as FcLiveShip
	if me and me.space:
		me.space.stand(me, Vector3.ZERO, Basis.IDENTITY)
		me.space.set_motion(me, Vector3(0.0, 0.0, -me.top_speed * 0.45))
	# Place player wingmen in a 3D chevron flanking behind the player
	var ally_spots: Array[Vector3] = [
		Vector3(-72.0, 14.0, 38.0),
		Vector3(72.0, 14.0, 38.0),
		Vector3(0.0, 28.0, 66.0),
	]
	var aidx := 0
	for ship: FcShipState in sim.world.ships.values():
		var live := ship as FcLiveShip
		if live and not live.is_player and live.leader == sim.world.player and live.space:
			live.space.stand(live, ally_spots[aidx % ally_spots.size()], Basis.IDENTITY)
			live.space.set_motion(live, Vector3(0.0, 0.0, -live.top_speed * 0.45))
			aidx += 1
	# Allied Vanguard Frigate flanking ahead-left in 3D space
	var frig := sim.spawn(FRIGATE, ALLY_GOV, Vector2(-135.0, -175.0), 0.0) as FcLiveShip
	if frig and frig.space:
		frig.space.stand(frig, Vector3(-135.0, 26.0, -175.0), Basis.IDENTITY)
		frig.space.set_motion(frig, Vector3(0.0, 0.0, -frig.top_speed * 0.5))
	# Reposition Corsair strike group into a 3D battle formation directly ahead of the Vanguard fleet
	var foes: Array[FcLiveShip] = []
	for ship: FcShipState in sim.world.ships.values():
		if ship.faction == ENEMY_GOV:
			foes.append(ship as FcLiveShip)
	var wing_spots: Array[Vector3] = [
		Vector3(-125.0, 38.0, -390.0),
		Vector3(125.0, 38.0, -390.0),
		Vector3(-85.0, -34.0, -430.0),
		Vector3(85.0, -34.0, -430.0),
		Vector3(-185.0, 10.0, -470.0),
		Vector3(185.0, 10.0, -470.0),
	]
	var face_south := Basis(Vector3.UP, PI)
	var idx := 0
	for foe in foes:
		if not foe.space:
			continue
		var at := Vector3(18.0, 32.0, -520.0) if foe.record.id == &"corsair_cruiser" else wing_spots[idx % wing_spots.size()]
		if foe.record.id != &"corsair_cruiser":
			idx += 1
		foe.space.stand(foe, at, face_south)
		foe.space.set_motion(foe, Vector3(0.0, 0.0, foe.top_speed * 0.55))
		foe.slows = false


func is_running() -> bool:
	return sim != null


func is_reading() -> bool:
	return view.is_reading()


func step() -> void:
	var me := sim.world.player_ship()
	if me and me.dying <= 0.0:
		helm.fill(me, _pointer)
		me.intent.secondary_weapon = SECONDARY
		_handle_actions(me)
		me.intent.target = _target
	sim.step()
	view.take_events()
	sound.hear(sim.world)
	_check_outcome()


func _process(delta: float) -> void:
	sound.fade(delta, sim == null)
	if sim:
		view.draw(main.blend())
		if not view.is_reading():
			_update_hud()


func _handle_actions(me: FcShipState) -> void:
	for action in helm.pressed:
		match action:
			&"camera_cycle":
				_cam_index = (_cam_index + 1) % CAM_NAMES.size()
				_apply_camera()
			&"overdrive":
				if _modifiers and sim.world.step >= _overdrive_ready_step:
					_modifiers.apply(sim, me.id, OVERDRIVE_SOURCE, &"thrust", 1.45, OVERDRIVE_STEPS)
					_modifiers.apply(sim, me.id, OVERDRIVE_SOURCE, &"top_speed", 1.35, OVERDRIVE_STEPS)
					_overdrive_ready_step = sim.world.step + OVERDRIVE_COOLDOWN
			&"order_attack":
				if not _is_valid_hostile(_target):
					_pick_nearest(me)
				me.target = _target
				me.intent.target = _target
				_order = &"attack"
				if _squad:
					_squad.issue(sim, me.id, _order, _target)
			&"order_defend":
				_order = &"defend"
				if _squad:
					_squad.issue(sim, me.id, _order)
			&"order_hold":
				_order = &"formation"
				if _squad:
					_squad.issue(sim, me.id, _order)
			&"target_nearest":
				_pick_nearest(me)
			&"target_next":
				_pick_next()
	helm.pressed.clear()
	if not _is_valid_hostile(_target):
		_pick_nearest(me)


func _apply_camera() -> void:
	match _cam_index:
		0: view.use_camera(CockpitCam.new())
		1: view.use_camera(FcChaseCamera.new())
		_: view.use_camera(TacticalCam.new())


func _hostiles() -> Array[FcActor]:
	var found: Array[FcActor] = []
	for sighting in sim.sensors.list:
		if sighting.kind in [FcSighting.Kind.SHIP, FcSighting.Kind.ACTOR] and sighting.side == FcSighting.Side.HOSTILE:
			var one := sighting.body as FcActor
			if one and one.dying <= 0.0:
				found.append(one)
	return found


func _is_valid_hostile(id: int) -> bool:
	if id < 0:
		return false
	var one := sim.world.actor(id)
	return one != null and one.dying <= 0.0 and one.faction == ENEMY_GOV


func _pick_nearest(me: FcShipState) -> void:
	var foes := _hostiles()
	if not me or foes.is_empty():
		_target = -1
		return
	var origin := FcInSpace.place_of(me)
	var best := foes[0]
	var least := origin.distance_squared_to(FcInSpace.place_of(best))
	for foe in foes:
		var dist := origin.distance_squared_to(FcInSpace.place_of(foe))
		if dist < least:
			least = dist
			best = foe
	_target = best.id
	me.target = _target
	me.intent.target = _target


func _pick_next() -> void:
	var foes := _hostiles()
	if foes.is_empty():
		_target = -1
		return
	var at := foes.find_custom(func(one: FcActor) -> bool: return one.id == _target)
	_target = foes[(at + 1) % foes.size()].id


func _counts() -> Vector2i:
	var allies := 0
	var foes := 0
	for one in sim.world.everybody():
		if one.dying > 0.0:
			continue
		if one.faction == ENEMY_GOV:
			foes += 1
		elif one.player_side or one.faction == ALLY_GOV:
			allies += 1
	return Vector2i(allies, foes)


func _check_outcome() -> void:
	if _outcome:
		return
	var me := sim.world.player_ship()
	var counts := _counts()
	if not me or me.dying > 0.0:
		_outcome = "DEFEAT\nYour ship was destroyed.\n\nEnter restarts   Escape title"
	elif counts.y == 0:
		_outcome = "VICTORY\nAll Corsair ships and turrets destroyed.\n\nEnter restarts   Escape title"


func _update_hud() -> void:
	var counts := _counts()
	var me := sim.world.player_ship()
	var boosting := me != null and (me as FcLiveShip).burning
	var od_left := _modifiers.remaining_seconds(sim, me.id, OVERDRIVE_SOURCE) if _modifiers and me else 0.0
	var od_cd := maxf(float(_overdrive_ready_step - sim.world.step) / FcCampaignRules.STEPS_PER_SECOND, 0.0)
	hud.refresh(sim, view.camera as FcSpaceCamera, main.blend(), _pointer,
			CAM_NAMES[_cam_index], ORDER_NAMES.get(_order, "DEFEND"),
			counts.x, counts.y, helm.throttle, boosting, helm.engines_off, od_left, od_cd, _outcome)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_accept") and (not sim or _outcome):
		begin()
		return
	if event.is_action_pressed(&"ui_cancel"):
		if sim:
			show_title()
		else:
			get_tree().quit()
		return
	if not sim:
		return
	if event is InputEventMouseMotion:
		var rect := get_viewport().get_visible_rect().size
		if rect.y > 0.0:
			_pointer = (event.position - rect * 0.5) / (rect.y * 0.5)
	else:
		helm.hear(event)
