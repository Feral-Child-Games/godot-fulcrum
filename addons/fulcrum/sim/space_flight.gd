class_name FcSpaceFlight
extends FcFlight
## The movement [code]space_6dof[/code]: flight in 3D. A ship pitches, yaws, rolls, climbs and
## slides along its own three axes, whichever way it lies.
##
## Its position and velocity on the plane are those of every ship. Its height, climb and attitude
## are in [member FcActor.space]. Gates, jumps, gravity and tractor beams work on the plane as
## usual, and a pilot that gives only headings brings its ship back to the plane.
##
## For the player, [FcSpaceHelm] provides controls and [FcChaseCamera] a camera.

const RIGHT_ANGLE := 90.0           ## Value of [member climbs] without a limit.
## Ticks at top speed in which a ship that flies by headings returns to the plane.
const COMES_BACK := 60.0
const STEEPEST := 0.6               ## Steepest slope on its way back, as height per unit ahead.
## How far the back of a ship must point up for it to level itself. Below that it points almost
## straight up or down.
const UPRIGHT := 0.1

var roll := 1.6                     ## Roll rate, as a multiple of the turn rate.
## Share of its thrust and top speed available sideways, up and backward.
var slide := 0.5
## How fast it loses motion across its nose, as a multiple of its thrust. With 0 it drifts on.
var grip := 1.0
## How fast it levels itself while the player does not roll it, as a multiple of the turn rate. 0
## for never.
var level := 0.0
## Steepest angle in degrees at which its nose can point up or down. 0 keeps it on the plane.
var climbs := RIGHT_ANGLE

## If [code]true[/code], [method thrust] or [method brake] has set the motion in this step.
var _is_done := false


## Also gives the ship an [FcInSpace].
func fit(ship: FcLiveShip) -> void:
	super(ship)
	if not ship.space:
		ship.space = FcInSpace.new()
		ship.space.lie(ship.heading)


## Moves ships by one step, on the plane and in height.
func move(sim: FcSimulation, ships: Array[FcLiveShip]) -> void:
	for ship in ships:
		ship.space.remember()
	super(sim, ships)
	for ship in ships:
		_go_along(sim, ship)


## Moves a ship in height, and turns its attitude along with its heading.
func _go_along(sim: FcSimulation, ship: FcLiveShip) -> void:
	var space := ship.space
	var turned := turn_between(space.heading, ship.heading)
	if turned != 0.0:
		space.attitude = Basis(Vector3.UP, -deg_to_rad(turned)) * space.attitude
		space.heading = ship.heading
	if ship.dying > 0.0:
		ship.spin = 0.0             # it tumbles on about all three axes instead
		_turn(ship, space.turning)
	elif ship.passage or ship.jump_time >= 0.0:
		var most := deg_to_rad(ship.turn_rate)
		_turn(ship, _toward(ship, _ahead(ship.heading), most) + _righting(ship, most))
		space.climb = move_toward(space.climb, 0.0, ship.thrust * STEP)
		if ship.passage:
			space.height = move_toward(space.height, 0.0, ship.top_speed * STEP)
	if climbs <= 0.0:
		space.climb = 0.0
	space.home = 0.0
	space.height += space.climb * STEP
	var edge := sim.rules.world_edge
	if edge > 0.0 and absf(space.height) > edge:
		space.height = clampf(space.height, -edge, edge)
		space.climb = 0.0


## Lets a disabled ship drift, slower and slower.
func _hang(sim: FcSimulation, ship: FcLiveShip) -> void:
	if ship.intent.turn != FcIntent.Turn.FACE_TARGET:
		ship.spin = 0.0
		_turn(ship, Vector3.ZERO)
	super(sim, ship)
	ship.space.climb *= ship.rules.crippled_glide if ship.is_player and ship.inertialess else ship.rules.crippled_drift


# Turning

## Turns a ship about its own axes as its [FcInSpace] or, without orders there, its
## [member FcIntent.turn] asks. [param most] is in degrees per tick.
func steer(sim: FcSimulation, ship: FcLiveShip, most: float) -> void:
	_turn(ship, _wanted(sim, ship, deg_to_rad(most)))
	ship.spin = -rad_to_deg(ship.space.turning.y)


## Returns the rotation that a pilot asks for, in radians per tick about the axes of the ship.
func _wanted(sim: FcSimulation, ship: FcLiveShip, most: float) -> Vector3:
	var space := ship.space
	var stick := space.stick
	if stick:
		var by_hand := Vector3(stick.x, -stick.y, -stick.z * roll) * most
		return by_hand if stick.z else by_hand + _righting(ship, most) * level
	if space.way:
		return _toward(ship, space.way, most) + _righting(ship, most) * level
	var way := Vector3.ZERO
	match ship.intent.turn:
		FcIntent.Turn.NONE:
			if space.stays_up:
				return _righting(ship, most) * level
			way = _homeward(ship, ship.heading)
		FcIntent.Turn.LEFT, FcIntent.Turn.RIGHT:
			var about := Vector3.UP * (most if ship.intent.turn == FcIntent.Turn.LEFT else -most)
			return about * space.attitude + _toward(ship, _ahead(ship.heading), most) + _righting(ship, most)
		FcIntent.Turn.HEADING:
			way = _homeward(ship, ship.intent.heading)
		FcIntent.Turn.REVERSE:
			if ship.inertialess:        # there is nothing to turn against, it slows down as it lies
				return _righting(ship, most) * level
			way = -space.motion_of(ship)
		FcIntent.Turn.FACE_TARGET:
			var target := sim.world.actor(ship.target)
			way = FcInSpace.place_of(target) - FcInSpace.place_of(ship) if target else Vector3.ZERO
	return (_toward(ship, way, most) if way.length_squared() > 0.01 else Vector3.ZERO) + _righting(ship, most)


static func _ahead(facing: float) -> Vector3:
	var way := FcBody.direction(facing)
	return Vector3(way.x, 0.0, way.y)


static func _homeward(ship: FcLiveShip, facing: float) -> Vector3:
	var way := _ahead(facing)
	way.y = clampf((ship.space.home - ship.space.height) / maxf(ship.top_speed * COMES_BACK, 1.0), -STEEPEST, STEEPEST)
	return way


## Returns the rotation that points the nose along [param way] by the shortest way, in radians per
## tick.
static func _toward(ship: FcLiveShip, way: Vector3, most: float) -> Vector3:
	var to := way * ship.space.attitude             # as the ship has it
	var about := Vector3.FORWARD.cross(to)
	if about.length_squared() < 1.0e-10 * way.length_squared():     # straight behind it, or there already
		about = Vector3.UP
	return about.normalized() * _rate_to(ship, Vector3.FORWARD.angle_to(to), most)


## Returns the roll that levels a ship, or zero while its nose points almost straight up or down.
func _righting(ship: FcLiveShip, most: float) -> Vector3:
	var up := Vector3.UP * ship.space.attitude
	if up.x * up.x + up.y * up.y < UPRIGHT * UPRIGHT:
		return Vector3.ZERO
	var off := -atan2(up.x, up.y)
	return Vector3(0.0, 0.0, signf(off) * _rate_to(ship, absf(off), most * roll))


## Returns the fastest rate at which a turn of [param off] radians can still stop in time.
static func _rate_to(ship: FcLiveShip, off: float, most: float) -> float:
	if ship.turn_time <= 0.0:
		return minf(most, off / STEP)
	var gain := deg_to_rad(ship.turn_rate) / ship.turn_time
	return minf(minf(most, gain * (sqrt(STEP * STEP * 0.25 + 2.0 * off / gain) - STEP * 0.5)), off / STEP)


## Brings the rotation of a ship closer to [param wanted], as fast as its turn time allows, and
## turns it.
func _turn(ship: FcLiveShip, wanted: Vector3) -> void:
	var space := ship.space
	space.turning = wanted if ship.turn_time <= 0.0 else space.turning.move_toward(wanted, deg_to_rad(ship.turn_rate) / ship.turn_time * STEP)
	var rate := space.turning.length()
	if rate < 1.0e-7:
		return
	space.attitude = (space.attitude * Basis(space.turning / rate, rate * STEP)).orthonormalized()
	var nose := space.nose()
	if climbs < RIGHT_ANGLE and absf(nose.y) > sin(deg_to_rad(climbs)):
		var steep := asin(clampf(nose.y, -1.0, 1.0)) - signf(nose.y) * deg_to_rad(climbs)
		space.attitude = Basis(nose.cross(Vector3.UP).normalized(), -steep) * space.attitude
		nose = space.nose()
	if nose.x * nose.x + nose.z * nose.z > UPRIGHT * UPRIGHT:
		ship.heading = bearing(Vector2(nose.x, nose.z))
	space.heading = ship.heading


# Speed

## Applies to the climb of a ship what [FcFlight] applies to its velocity on the plane. After a
## jump, both slow down in the same proportion.
func drive(sim: FcSimulation, ship: FcLiveShip) -> void:
	var was := ship.velocity.length() if ship.slows else 0.0
	_is_done = false
	super(sim, ship)
	if not _is_done:
		_follow(sim, ship)
	if was > 0.0:
		var now := ship.velocity.length()
		ship.space.climb *= minf(now / was, 1.0)
		if now < ship.cap * 1.001:
			ship.space.set_motion(ship, ship.space.motion_of(ship).limit_length(ship.cap))


## Sets the climb of a ship that did not use its engines in this step, such as one that flies in
## formation.
func _follow(sim: FcSimulation, ship: FcLiveShip) -> void:
	var space := ship.space
	if ship.intent.drift.is_finite():
		space.climb = move_toward(space.climb, _back(ship, 0.0), ship.thrust * STEP)
		return
	var leader := sim.world.ship(ship.intent.station) if ship.intent.station >= 0 else null
	var most := ship.top_speed + absf(FcInSpace.moving(leader).y) if leader else 0.0
	space.climb = clampf((space.home - space.height) / STEP, -most, most) if leader else 0.0


## Returns the climb that brings a ship to the height [param home].
static func _back(ship: FcLiveShip, home: float) -> float:
	return clampf((home - ship.space.height) / COMES_BACK, -ship.top_speed, ship.top_speed)


## Accelerates a ship along its nose and lets it slide as [member FcInSpace.slide] asks.
func thrust(sim: FcSimulation, ship: FcLiveShip, push: float, top: float) -> void:
	var rules := ship.rules
	var intent := ship.intent
	var space := ship.space
	var nose := space.nose()
	var motion := space.motion_of(ship)
	super(sim, ship, push, top)
	_is_done = true
	var works := rules.burner_push if ship.burning else clampf(intent.thrust, 0.0, 1.5)
	ship.engines = minf(maxf(works, space.slide.length()), 1.0)
	var along := motion.dot(nose)
	var across := motion - nose * along
	# Another pilot who lets go glides on, as on the sheet, and so does the player in a tractor beam, which takes its grip as well.
	var flies := works > 0.0 or space.slide or ship.is_player and ship.held_for <= 0.0
	var holds := grip if flies else 0.0
	if ship.held_for > 0.0:
		holds = minf(holds, 1.0)
	elif ship.inertialess:
		holds = maxf(grip, 4.0)
	if ship.inertialess:            # its way follows its nose, as fast as Flight has it go
		along = move_toward(along, ship.glide, push * holds * STEP) if not space.coasts else along
	else:
		along += clampf((ship.cap if ship.burning else top * intent.pace) - along, 0.0, push * works * STEP)
		if space.slide.z > 0.0:
			along = move_toward(along, -top * slide, push * slide * space.slide.z * STEP)
	var aside := space.attitude.x * space.slide.x + space.attitude.y * space.slide.y
	var way := aside.normalized()
	var most := aside.length() * top * slide
	if not space.coasts:            # what it does not slide by hand goes, so that it slides into a turn as well as out of one
		across = across.move_toward(way * clampf(across.dot(way), 0.0, most), push * holds * STEP)
	across += way * clampf(most - across.dot(way), 0.0, push * slide * STEP)
	space.set_motion(ship, nose * along + across)
	if flies and intent.turn != FcIntent.Turn.FACE_TARGET and not space.is_flown_in_space():       # with or without grip
		space.climb = move_toward(space.climb, _back(ship, space.home), push * maxf(holds, 1.0) * STEP)


## Does nothing: [method thrust] applies the afterburner.
func burn(_rules: FcCampaignRules, _ship: FcLiveShip, _push: float, _top: float) -> void:
	pass


## Stops a ship without turning it round. One that flies by headings also returns to the plane and
## levels itself.
func brake(rules: FcCampaignRules, ship: FcLiveShip, push: float, _top: float, turn: float) -> void:
	var space := ship.space
	_is_done = true
	var most := deg_to_rad(turn)
	var back := 0.0
	if space.stick or space.way:
		_turn(ship, _wanted(null, ship, most))
	elif space.stays_up:
		_turn(ship, Vector3.ZERO)
	else:
		_turn(ship, _toward(ship, _ahead(ship.heading), most) + _righting(ship, most))
		back = _back(ship, space.home)
	var motion := space.motion_of(ship)
	ship.engines = 0.5 if motion else 0.0
	space.set_motion(ship, motion.move_toward(Vector3(0.0, back, 0.0), push * STEP))
	if ship.intent.calls:
		space.climb *= rules.call_keeps


## Limits the speed of a ship in any direction, climbing included.
func cap_speed(rules: FcCampaignRules, ship: FcLiveShip) -> void:
	var space := ship.space
	if not _is_done:
		super(rules, ship)
		return
	if ship.intent.settle:
		space.climb *= rules.stand_keeps
	if ship.ion > 0.0:
		var slow := (1.0 - ion_share(ship)) * ship.top_speed
		space.climb = move_toward(space.climb, clampf(space.climb, -slow, slow), rules.ion_slows * STEP)
	var motion := space.motion_of(ship)
	var speed := motion.length()
	if speed > ship.cap and (ship.is_player or not rules.each_axis):
		motion *= (ship.cap if ship.is_player else maxf(speed - rules.arrival_slows * STEP, ship.cap)) / speed
		space.set_motion(ship, motion)
