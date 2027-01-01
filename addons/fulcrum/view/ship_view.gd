class_name FcShipView
extends FcActorView
## Draws a ship. To an [FcActorView] it adds the engines, the cloak, ion charge, the way the ship
## leans, and how it arrives and leaves.

const JUMP_TIME := 0.12             ## Seconds in which it disappears when it jumps.
## Seconds in which it moves from the bay that launched it to its true position.
const BAY_TIME := 0.9
const FULL_SPIN_UP := 135.0         ## Ticks in which a normal ship prepares a jump.
## Speed from which it leaves streaks of light during a jump, in units per second.
const STREAKS_FROM := 260.0
const COLD := Color(0.35, 0.58, 1.0)
const JUST := 0.35                  ## Seconds after it arrives in which its parts begin to unfold.
const STEADY := 0.14                ## Seconds of turning after which it leans.

## Color that its owner painted it with. It multiplies the color of the faction.
var painted := Color.WHITE
var is_jumping := false             ## If [code]true[/code], it was preparing a jump in the last frame.
var veil := 0.0                     ## Share of it that is hidden, for a body that a gate cannot cut.
var drive: FcDrive

## Moves it slightly in a formation. [code]null[/code] for the player's ship.
var _wingman: FcWingman
var _was_velocity := Vector3.ZERO
var _last_at := Vector3.ZERO
var _push := 0.0
var _lean := 0.0                    ## How hard it turns, smoothed.
## Speed (x), turn (y) and braking (z) for its moving parts, as shares of what it can do.
var _flight := Vector3.ZERO
var _was_cloak := 0.0
var _is_hiding := false
var _enter_at := -10.0
var _enter_by_jump := false
var _charge := 0.0                  ## Ion charge as shown, from 0 to 1.
var _bay: FcMuzzle                  ## The bay it is coming out of, or [code]null[/code].
var _bay_at := 0.0
var _crossing: FcCrossing           ## Its passage through a gate, or [code]null[/code].


func _init(ship: FcShipState, campaign: FcCampaignDb, shop: FcHullShop) -> void:
	painted = ship.paint
	super(ship, campaign, shop, painted)


func _fit_out(ship: FcActor, campaign: FcCampaignDb) -> void:
	drive = FcDrive.new(ship as FcShipState, body, campaign)
	if not ship.is_player:
		_wingman = FcWingman.new(id, length, weight)


func _alarm(now: float) -> void:
	if _wingman:
		_wingman.alarm(now)


func draw(any: FcActor, stage: FcStage) -> void:
	var ship := any as FcShipState
	var now := stage.now
	var is_dying := ship.dying > 0.0
	var jumps := ship.jump_time >= 0.0
	place(ship, stage.blend)
	if not is_same(ship.mounts, _mounts):
		_arm_anew(ship, stage)
	if _bay:
		_come_out(stage)
	is_jumping = jumps
	had_shield = ship.shield > 0.0
	_fly(ship, stage)
	var is_here := true
	if ship.passage or _crossing:
		_crossing = _crossing if _crossing else FcCrossing.new(self)
		is_here = _crossing.pose(ship, stage)
		body.visible = is_here
		if _crossing.is_over:
			_crossing = null
	body.move_parts(_doing(ship, now), _flight, ship.disabled or is_dying, now)
	drive.run(ship, body, _push, _wingman.burn if _wingman else 0.0, stage)
	if body.is_built() and is_here:
		var veiled := ship.cloak > 0.3
		_light_lamps(ship, stage, veiled)
		_wear(ship, stage, veiled)
		if is_dying:
			_burn_down(ship, stage)
	if jumps:
		_wind_up(ship, stage)
		_leave_streaks(stage)
	else:
		_last_at = position
	_enter(stage)
	_finish(ship, stage)


func _fly(ship: FcShipState, stage: FcStage) -> void:
	var turning := wrapf(ship.heading - ship.was_heading, -180.0, 180.0) / FcCampaignRules.TICKS_PER_STEP
	if stage.seconds > 0.0:
		# Acceleration along the nose, as a share of what its engines can do.
		var gained := (velocity - _was_velocity).dot(global_basis.z) / stage.seconds
		_push = lerpf(_push, clampf(gained / maxf(ship.thrust * FcStage.TICKS * FcStage.TICKS, 1.0), -1.0, 1.0),
				1.0 - exp(-12.0 * stage.seconds))
		var lost := (_was_velocity.length() - velocity.length()) / stage.seconds
		_flight.z = lerpf(_flight.z, clampf(lost / maxf(ship.thrust * FcStage.TICKS * FcStage.TICKS, 1.0), 0.0, 1.0), 1.0 - exp(-8.0 * stage.seconds))
	_was_velocity = velocity
	var up := rad_to_deg(atan2(climb, maxf(velocity.length(), 60.0))) * 0.7
	var turn := clampf(turning / maxf(ship.turn_rate, 0.5), -1.0, 1.0)
	# It leans by how hard it turns and how fast it flies. A slow ship stays level.
	var pace := minf(velocity.length() / maxf(ship.top_speed * FcStage.TICKS, 1.0), 1.0)
	var push := _push
	if _wingman:
		_wingman.fly(ship, turn, _push, stage)
		turn = _wingman.turn
		push = _wingman.push
		if _wingman.is_following:
			body.heading += _wingman.swing * pace
			transform = Transform3D(Basis(Vector3.UP, PI - deg_to_rad(body.heading)),
					position + Vector3(_wingman.aside.x, 0.0, _wingman.aside.y))
	_lean = lerpf(_lean, turn, 1.0 - exp(-stage.seconds / STEADY))
	_flight.x = pace
	_flight.y = _lean
	body.fly(ship, _lean * pace, push * pace, up * pace, stage)


## Returns what the ship is doing, as bits of [constant FcMovingParts.DOING].
func _doing(ship: FcShipState, now: float) -> int:
	var just_came := now - _enter_at < JUST
	var doing := 0
	if ship.intent.land_at or just_came and not _enter_by_jump:
		doing |= 1
	if ship.jump_time >= 0.0 or just_came and _enter_by_jump:
		doing |= 2
	if ship.engines > 0.05:
		doing |= 4
	if ship.guns_out > 0.0:
		doing |= 8
	# Set while it cloaks and is cloaked, until it starts to reappear.
	var cloak := ship.cloak
	_is_hiding = cloak >= 1.0 or cloak > _was_cloak or cloak > 0.0 and cloak == _was_cloak and _is_hiding
	_was_cloak = cloak
	if _is_hiding:
		doing |= 32
	return doing | 64 if ship.dying > 0.0 and ending.clenches else doing


## Draws the light at the bow while the ship prepares a jump.
func _wind_up(ship: FcShipState, stage: FcStage) -> void:
	var ready := clampf(ship.jump_time / FULL_SPIN_UP, 0.0, 1.0)
	var ahead := global_basis.z
	var bow := position + ahead * length * 0.52
	var thread := ahead * length * (0.15 + 2.2 * ready * ready)
	stage.strokes.add(FcStrokes.Shape.BOLT, bow + thread, thread, 0.8 + 1.8 * ready, COLD, 1.0 + 2.6 * ready, 0.0, 1.0)
	if stage.seconds > 0.0 and randf() < stage.seconds * 90.0 * ready * stage.effects.share:
		var from := Vector3(randf_range(-1.0, 1.0), randf_range(-0.5, 0.8), randf_range(-0.9, 0.5)).normalized() * length * randf_range(0.4, 0.9)
		stage.effects.fire.add(FcMotes.Fire.SPARK, stage.now, 0.28, bow + global_basis * from, velocity - global_basis * from / 0.28,
				Vector2(0.22, 0.30), COLD, 3.4, 0.0, 0.05)
	stage.lights.glow(bow, 50.0 + length * 0.8, 0.2 * ready, COLD)


## Draws streaks of light behind the engines and sides of a ship that jumps.
func _leave_streaks(stage: FcStage) -> void:
	var went := position - _last_at
	_last_at = position
	var speed := went.length() / maxf(stage.seconds, 0.001)
	if stage.seconds <= 0.0 or speed < STREAKS_FROM or went.length() > 400.0:
		return
	var strength := clampf(speed / STREAKS_FROM - 1.0, 0.0, 1.0)
	var points: Array[Vector3] = [Vector3(model.size.x * 0.42, 0.0, -model.size.z * 0.2), Vector3(model.size.x * -0.42, 0.0, -model.size.z * 0.2)]
	for engine in model.engines.slice(0, 6):
		points.append(Vector3(engine.x, engine.y, engine.z))
	for i in points.size():
		stage.effects.fire.add(FcMotes.Fire.STREAK, stage.now, randf_range(0.35, 0.7), body.global_transform * points[i] - went * 0.5,
				went.normalized() * 10.0, Vector2(0.45, 0.15) if i < 2 else Vector2(0.9, 0.25), COLD, 3.2 * strength, 0.0, went.length() / -10.0)


func _enter(stage: FcStage) -> void:
	var t := minf((stage.now - _enter_at) / (JUMP_TIME * 1.5), 1.0) if _enter_by_jump else 1.0
	body.scale = Vector3(lerpf(0.06, 1.0, t), 1.0, lerpf(2.6, 1.0, t))


func _finish(ship: FcShipState, stage: FcStage) -> void:
	var most: float = ship.record.ion_capacity
	var charge := clampf(ship.ion / most, 0.0, 1.0) if most > 0.0 else 0.0
	_charge = lerpf(_charge, charge, 1.0 - exp(-6.0 * stage.seconds)) if absf(_charge - charge) > 0.002 else charge
	_show_state(ship, Vector4(drive.power, _lamps, _charge, maxf(ship.cloak, veil)), stage)


## Lets it come out of the bay on [param mount] of another ship.
func launch(carrier: FcShipView, mount: int, stage: FcStage) -> void:
	var off := ground - carrier.ground
	_bay = carrier.body.muzzle_of(mount, 0, Vector2(off.x, off.z), body.heading, stage.now)
	_bay_at = stage.now
	var scene := carrier.scene_at(_bay.tip(), 30.0)
	scene.along = global_basis.z
	stage.effects.play(&"launch", scene)
	body.form(false)


func _come_out(stage: FcStage) -> void:
	var done := (stage.now - _bay_at) / BAY_TIME
	if done >= 1.0 or not is_instance_valid(_bay.body):
		_bay = null
		return
	done = smoothstep(0.0, 1.0, done)
	var mouth := FcStage.grounded(_bay.tip())
	lift = lerpf(mouth.y, maxf(lift, mouth.y), done)
	position = FcStage.raised(Vector2(mouth.x, mouth.z).lerp(Vector2(ground.x, ground.z), done), lift)
	drive.power = maxf(drive.power, 1.0 - done * 0.4)


## Shows how it arrives, by a jump or by taking off.
func arrive(by_jump: bool, stage: FcStage) -> void:
	_enter_at = stage.now
	_enter_by_jump = by_jump
	body.form(by_jump)
	if by_jump:
		stage.effects.play(&"arrive", scene_at(position, length))
		var way := global_basis.z
		for side: float in [-0.35, 0.0, 0.35]:
			stage.effects.fire.add(FcMotes.Fire.STREAK, stage.now, 0.6 - absf(side) * 0.5, position + global_basis.x * model.size.x * side - way * length * 5.0,
					way * 10.0, Vector2(1.1 - absf(side), 0.2), COLD, 4.0, 0.0, length * -1.0)


func leave(how: FcActorView.Exit, stage: FcStage) -> void:
	if how == Exit.JUMP and exit == Exit.NONE:
		var scene := scene_at(position, length)
		scene.along = global_basis.z
		stage.effects.play(&"leave", scene)
	super(how, stage)


func draw_exit(stage: FcStage) -> bool:
	if exit != Exit.JUMP:
		return super(stage)
	var t := (stage.now - _exit_at) / JUMP_TIME
	body.scale = Vector3(lerpf(1.0, 0.04, t), 1.0, lerpf(1.0, 3.4, t))
	position += global_basis.z * 1500.0 * stage.seconds
	_leave_streaks(stage)
	return t >= 1.0
