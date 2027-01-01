extends Control
## The display in flight: an aiming reticle, a marker where to aim ahead of the target, a frame
## around the target or an arrow at the edge of the screen toward it, and the state of the ship.

const EDGE := 34.0
const DIAMOND := 14.0
const PIP := 7.0
const RETICLE := 13.0

var _sim: FcSimulation
var _cam: FcSpaceCamera
var _blend := 0.0
var _pointer := Vector2.ZERO
var _target_id := -1
var _in_battle := false
var _show_reticle := true

var _top_left: Label
var _top_right: Label
var _bot_left: Label
var _bot_right: Label
var _center: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = FcKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_top_left = _corner(PRESET_TOP_LEFT, HORIZONTAL_ALIGNMENT_LEFT, Vector2(20, 16))
	_top_right = _corner(PRESET_TOP_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT, Vector2(-20, 16))
	_bot_left = _corner(PRESET_BOTTOM_LEFT, HORIZONTAL_ALIGNMENT_LEFT, Vector2(20, -18))
	_bot_right = _corner(PRESET_BOTTOM_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT, Vector2(-20, -18))
	_center = FcKit.label("", &"Title")
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(FcKit.fill(_center))


func _corner(preset: LayoutPreset, align: HorizontalAlignment, pad: Vector2) -> Label:
	var lbl := FcKit.label("", &"Command")
	lbl.horizontal_alignment = align
	lbl.set_anchors_and_offsets_preset(preset)
	if pad.x >= 0:
		lbl.offset_left = pad.x
		lbl.offset_right = pad.x + 560.0
	else:
		lbl.offset_right = pad.x
		lbl.offset_left = pad.x - 560.0
	if pad.y >= 0:
		lbl.offset_top = pad.y
		lbl.offset_bottom = pad.y + 72.0
	else:
		lbl.offset_bottom = pad.y
		lbl.offset_top = pad.y - 72.0
	add_child(lbl)
	return lbl


func show_title() -> void:
	_in_battle = false
	_sim = null
	_cam = null
	_target_id = -1
	for lbl in [_top_left, _top_right, _bot_left, _bot_right]:
		lbl.text = ""
	_center.text = "3D FLEET BATTLE\n\n" \
			+ "Mouse/Arrows steer   W/S throttle   Q/E roll   A/D/R/F strafe   Tab boost   V overdrive   X brake   Z drift\n" \
			+ "Click/Ctrl pulse   Right-click missile   G/T target   C camera   1/2/3 squad\n\n" \
			+ "Enter begins   Escape quits"
	queue_redraw()


func refresh(sim: FcSimulation, cam: FcSpaceCamera, blend: float, pointer: Vector2,
		cam_name: String, order_name: String, allies: int, foes: int,
		throttle: float, boosting: bool, coasting: bool,
		overdrive_left: float, overdrive_cd: float, outcome: String) -> void:
	_in_battle = sim != null
	_show_reticle = cam_name != "TACTICAL"
	_sim = sim
	_cam = cam
	_blend = blend
	_pointer = pointer
	var me := sim.world.player_ship() if sim else null
	_target_id = me.target if me else -1
	var od_tag := "   OVERDRIVE %.1fs" % overdrive_left if overdrive_left > 0.0 \
			else "   OVR CD %ds" % ceili(overdrive_cd) if overdrive_cd > 0.0 else "   OVR RDY"
	_top_left.text = "CAM %s   SQUAD %s%s" % [cam_name, order_name, od_tag]
	_top_right.text = "VANGUARD %d   VS   CORSAIRS %d" % [allies, foes]
	if me and me.dying <= 0.0:
		var spd := roundi(FcInSpace.moving(me).length() * FcCampaignRules.TICKS_PER_SECOND)
		var msl := _rounds(me, &"homing_missile")
		var mode := "  BOOST" if boosting else "  DRIFT" if coasting else ""
		_bot_left.text = "SHD %d/%d   ARM %d/%d\nSPD %d   THR %d%%   MSL %d%s" % [
				roundi(maxf(me.shield, 0.0)), roundi(me.max_shield),
				roundi(maxf(me.armor, 0.0)), roundi(me.max_armor),
				spd, roundi(throttle * 100.0), msl, mode]
	else:
		_bot_left.text = "HULL LOST"
	var tgt := sim.world.actor(_target_id) if sim and _target_id >= 0 else null
	if me and tgt and tgt.dying <= 0.0:
		var dist := roundi(FcInSpace.place_of(me).distance_to(FcInSpace.place_of(tgt)))
		var cls := _class_label(sim, tgt)
		var shd := roundi(100.0 * maxf(tgt.shield, 0.0) / maxf(tgt.max_shield, 1.0))
		var arm := roundi(100.0 * maxf(tgt.armor, 0.0) / maxf(tgt.max_armor, 1.0))
		_bot_right.text = "%s  [%s]\n%dm   SHD %d%%   ARM %d%%" % [tgt.name.to_upper(), cls, dist, shd, arm]
	else:
		_bot_right.text = "NO TARGET"
	_center.text = outcome
	queue_redraw()


func _draw() -> void:
	if not _in_battle or not _sim or not _cam:
		return
	var view_size := get_viewport_rect().size
	var mid := view_size * 0.5
	# Center aiming reticle + pointer offset cue (hidden in tactical overview)
	if _show_reticle:
		var ret := Color(FcKit.bone, 0.85)
		for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(mid + dir * 5.0, mid + dir * RETICLE, ret, 1.5, true)
		draw_circle(mid, 1.5, ret)
		if _pointer.length() > FcSpaceHelm.STILL:
			var p := mid + _pointer * (view_size.y * 0.5)
			draw_line(mid + _pointer.normalized() * (RETICLE + 3.0), p, Color(FcKit.ours, 0.4), 1.0, true)
			draw_arc(p, 4.0, 0.0, TAU, 12, Color(FcKit.ours, 0.75), 1.2, true)

	var me := _sim.world.player_ship()
	if not me or me.dying > 0.0:
		return
	# Subtle 3D contact ticks from sensors
	for sighting in _sim.sensors.list:
		if sighting.kind not in [FcSighting.Kind.SHIP, FcSighting.Kind.ACTOR]:
			continue
		var one := sighting.body as FcActor
		if not one or one.id == _target_id or one.dying > 0.0:
			continue
		var pos := FcInSpace.drawn(one, _blend).origin
		if _cam.is_position_behind(pos):
			continue
		var pt := _cam.on_screen(pos)
		if Rect2(Vector2.ZERO, view_size).has_point(pt):
			var col := Color(FcKit.bad if sighting.side == FcSighting.Side.HOSTILE else FcKit.good, 0.55)
			_diamond(pt, 5.0, col, 1.2)

	# Selected target diamond / off-screen edge arrow + 3D lead pip
	var tgt := _sim.world.actor(_target_id)
	if not tgt or tgt.dying > 0.0:
		return
	var tpos := FcInSpace.drawn(tgt, _blend).origin
	var tcol := FcKit.bad if _is_hostile(tgt) else FcKit.good
	var screen := _cam.on_screen(tpos)
	var bounds := Rect2(Vector2.ONE * EDGE, view_size - Vector2.ONE * (EDGE * 2.0))
	if not _cam.is_position_behind(tpos) and bounds.has_point(screen):
		_diamond(screen, DIAMOND, tcol, 2.0)
		var bar_w := 32.0
		var bar_y := screen.y + DIAMOND + 6.0
		var shd := clampf(tgt.shield / maxf(tgt.max_shield, 1.0), 0.0, 1.0)
		var arm := clampf(tgt.armor / maxf(tgt.max_armor, 1.0), 0.0, 1.0)
		draw_line(Vector2(screen.x - bar_w * 0.5, bar_y), Vector2(screen.x - bar_w * 0.5 + bar_w * shd, bar_y), FcKit.ours, 2.0)
		draw_line(Vector2(screen.x - bar_w * 0.5, bar_y + 3.0), Vector2(screen.x - bar_w * 0.5 + bar_w * arm, bar_y + 3.0), tcol, 2.0)
		# 3D lead pip for primary pulse cannon
		var gun := _primary_weapon(me)
		if gun and gun.speed > 0.0:
			var from := FcInSpace.drawn(me, _blend).origin
			var t := FcGunnery.time_to(gun, from.distance_to(tpos), tgt)
			var lead_pos := tpos + (FcInSpace.moving(tgt) - FcInSpace.moving(me)) * t
			if not _cam.is_position_behind(lead_pos):
				var lpt := _cam.on_screen(lead_pos)
				draw_line(screen, lpt, Color(FcKit.mark, 0.35), 1.0, true)
				draw_arc(lpt, PIP, 0.0, TAU, 16, FcKit.mark, 1.8, true)
	else:
		var dir := (screen - mid).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.UP
		var half := view_size * 0.5 - Vector2.ONE * EDGE
		var scale := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
		var tip := mid + dir * scale
		var side := dir.orthogonal() * 7.0
		draw_colored_polygon(PackedVector2Array([tip, tip - dir * 14.0 + side, tip - dir * 14.0 - side]), tcol)


func _diamond(at: Vector2, r: float, col: Color, width: float) -> void:
	draw_polyline(PackedVector2Array([
		at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0), at + Vector2(0, -r),
	]), col, width, true)


func _is_hostile(one: FcActor) -> bool:
	var found := _sim.sensors.find(one.id)
	return found == null or found.side == FcSighting.Side.HOSTILE


static func _primary_weapon(ship: FcActor) -> FcWeaponRecord:
	for bank in ship.banks:
		if not bank.weapon.has(&"secondary") and not FcGunnery.is_defense(bank.weapon):
			return bank.weapon
	return null


static func _rounds(ship: FcActor, id: StringName) -> int:
	for bank in ship.banks:
		if bank.weapon.id == id:
			return bank.rounds
	return 0


static func _class_label(sim: FcSimulation, one: FcActor) -> String:
	if one is not FcShipState:
		return "TURRET"
	var cls := FcShipClasses.of(sim.world.campaign, one.record)
	return cls.name.to_upper() if cls else "SHIP"
