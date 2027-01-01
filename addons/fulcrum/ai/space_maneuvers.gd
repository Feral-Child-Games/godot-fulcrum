class_name FcSpaceManeuvers
extends Object
## How AI pilots fly ships with [FcSpaceFlight]. To fight, keep formation or flee, they steer in 3D
## with [member FcInSpace.way], [member FcInSpace.stick] and [member FcInSpace.slide]. For
## everything else, [FcManeuvers] gives them headings, and the ship returns to the plane by itself.
## Ships that stay on the plane always use [FcManeuvers].

const M := FcBrain.Maneuver         ## Short for [enum FcBrain.Maneuver].
const STEP := FcCampaignRules.TICKS_PER_STEP ## Ticks per step.
## Ticks after a hit in which a pilot slides to avoid shots even if none of its weapons reaches the
## target.
const HURT := 5 * 30


## Fills in the [FcIntent] of all AI ships for one step.
static func steer(s: FcSituation) -> void:
	for id in s.world.ships:
		var ship: FcLiveShip = s.world.ships[id]
		if not ship.brain:
			continue
		var brain := ship.brain as FcBrain
		if ship.space:
			ship.space.let_go()
			if brain.maneuver != M.BREAK_AWAY:
				ship.space.breaks = Vector3.ZERO
			if brain.maneuver >= M.APPROACH and brain.maneuver <= M.STATION:
				_fly(ship, brain, s)
				continue
			if brain.maneuver == M.HEAD_OUT and brain.state == FcBrain.State.RETREAT \
					or brain.maneuver == M.BRAKE and brain.state in [FcBrain.State.LEAVE, FcBrain.State.RETREAT]:
				ship.space.home = ship.space.height     # a ship can jump from any height, so it stays where it is
		FcManeuvers.fly(ship, brain, s)


## Fills in the intent for the maneuvers that are flown in 3D: those of a fight and
## [constant FcBrain.STATION].
static func _fly(ship: FcLiveShip, brain: FcBrain, s: FcSituation) -> void:
	var intent := ship.intent
	FcManeuvers._clear(intent)
	if ship.disabled or ship.dying > 0.0:
		return
	intent.cloak = brain.hides
	intent.target = brain.attacker if brain.state == FcBrain.State.RETREAT else brain.target
	intent.attacks = s.fights(ship, brain)
	if ship.jump_time >= 0.0 or ship.passage or brain.hold > 0.0:
		return
	if brain.maneuver == M.STATION:
		_keep_station(ship, brain, s)
		FcManeuvers._escort_turret(ship, brain, s)
		return
	var target := s.world.actor(intent.target)
	if target:
		_fight(ship, brain, target, s)
	else:
		ship.space.breaks = Vector3.ZERO


static func _fight(ship: FcLiveShip, brain: FcBrain, target: FcActor, s: FcSituation) -> void:
	var intent := ship.intent
	var space := ship.space
	var rules := s.campaign.rules
	space.stays_up = true
	var there := FcInSpace.place_of(target) - FcInSpace.place_of(ship)
	intent.settle = brain.maneuver == M.STOP_AND_SHOOT and space.motion_of(ship).length() < FcManeuvers.STOPPED
	if _turn_side_to(ship, brain, target, there, s):
		return
	var turn := maxf(ship.turn_rate, 1.0)
	var gun := FcWeaponChoice.leads_with(ship, brain, s)
	var ahead := _aim(ship, gun, target, there, s)
	var off := off_nose(ship, ahead)
	var near := FcManeuvers.gap(ship, target, s)
	intent.board = brain.spares_victim
	if off <= 3.0 * turn or near > rules.close_fight:
		space.bore_at = s.clock
	if brain.maneuver in [M.APPROACH, M.PURSUE, M.BOOST] and _pass_great(ship, brain, target, there, ahead, s):
		return
	match brain.maneuver:
		M.APPROACH:
			space.way = ahead
			intent.thrust = 1.0 if off <= 4.0 * turn else 0.0
			FcManeuvers._shoot(ship, brain, s, off <= 3.0 * turn, off <= 4.0 * turn, off <= 3.0 * turn)
		M.PURSUE:
			space.way = ahead
			intent.thrust = 1.0 if off <= turn + 15.0 else 0.0
			FcManeuvers._shoot(ship, brain, s, off <= 3.0 * turn, false, true)
			if ship.record.mass < rules.dodge_mass and s.clock - space.bore_at > rules.breaks_after:
				_break_off(ship, brain, (there.normalized() * -3.0 + _any_side(there, s)).normalized(), s)
		M.BREAK_AWAY:
			_get_away(ship, brain, target, there, ahead, near, s)
		M.BOOST:
			space.way = there
			intent.thrust = 1.0
			intent.afterburner = off_nose(ship, there) <= rules.dodge_angle       # not while it still turns
			var is_near := near < rules.close_fight
			FcManeuvers._shoot(ship, brain, s, is_near and off <= 3.0 * turn, not is_near and off <= 3.0 * turn, is_near)
		M.BACK_AWAY:
			space.way = -there
			intent.thrust = 1.0 if off_nose(ship, -there) <= turn + 20.0 else 0.0
			FcManeuvers._shoot(ship, brain, s, false, false, true)
		M.STOP_AND_SHOOT:
			space.way = ahead
			intent.brake = not intent.settle
			FcManeuvers._shoot(ship, brain, s, off <= 3.0 * turn, off <= 3.0 * turn, true)
			return
		M.SWARM:
			var mate := s.alive(brain.mate)
			space.way = there if not mate else FcInSpace.place_of(mate) - FcInSpace.attitude_of(mate).z * ship.top_speed * 15.0 - FcInSpace.place_of(ship)
			intent.thrust = 1.0 if off_nose(ship, space.way) <= turn + 20.0 else 0.0
			FcManeuvers._shoot(ship, brain, s, false, true, false)
	if ship.record.mass < rules.dodge_mass and (brain.guns or brain.turrets or s.clock - brain.hurt_at < HURT):
		_slide(ship, s)
	_keep_clear(ship, target, there)


## Returns the angle between the nose and a direction, from 0 to 180 degrees.
static func off_nose(ship: FcShipState, way: Vector3) -> float:
	return rad_to_deg(ship.space.nose().angle_to(way))


## Returns the direction in which this weapon hits the target, or the direction to the target if
## [param gun] is [code]null[/code].
static func _aim(ship: FcShipState, gun: FcWeaponRecord, target: FcActor, there: Vector3, s: FcSituation) -> Vector3:
	if not gun:
		return there
	return ((s.sim as FcSimulation).gunnery as FcSpaceGunnery).aim(FcInSpace.place_of(ship), FcInSpace.moving(ship), gun, target)


# Avoiding shots and collisions

## Slides a ship to a random side, up or down so that it is harder to hit. It keeps the direction
## until it has reached full speed and for [member FcCampaignRules.slide_time] more, then chooses
## again. [member FcCampaignRules.slides] is the chance that it slides at all.
static func _slide(ship: FcLiveShip, s: FcSituation) -> void:
	var space := ship.space
	if s.clock >= space.slides_until:
		var rules := s.campaign.rules
		space.slides = Vector2.from_angle(s.random.below(360) * PI / 180.0) if s.random.percent(rules.slides * 100.0) else Vector2.ZERO
		space.slides_until = s.clock + ceili(ship.top_speed / FcManeuvers.push_of(ship) + rules.slide_time * (0.5 + 0.01 * s.random.below(100)))
	space.slide.x = space.slides.x
	space.slide.y = space.slides.y


## Slides a ship past another one that it would run into, toward the side on which it will pass
## anyway.
static func _keep_clear(ship: FcLiveShip, other: FcActor, there: Vector3) -> void:
	var space := ship.space
	var room := ship.reach + other.reach
	var closing := space.motion_of(ship) - FcInSpace.moving(other)
	var speed := closing.length_squared()
	if speed < 0.01:
		return
	var when := there.dot(closing) / speed
	if when <= 0.0 or when * when > 4.0 * room / FcManeuvers.push_of(ship):      # it has the time to slide out of the way later
		return
	var by := there - closing * when                       # where the other passes, from here
	if by.length_squared() > room * room:
		return
	var aside := -by * space.attitude
	aside.z = 0.0
	aside = aside.normalized() if aside.length_squared() > 1.0 else Vector3.UP
	space.slide.x = aside.x
	space.slide.y = aside.y


# Breaking off

## Returns a random direction at a right angle to [param line].
static func _any_side(line: Vector3, s: FcSituation) -> Vector3:
	var axis := line.normalized() if line else Vector3.FORWARD
	return axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized().rotated(axis, s.random.below(360) * PI / 180.0)


## Lets a ship break off its attack in the direction [param way] until it has turned and left the
## close fight.
static func _break_off(ship: FcLiveShip, brain: FcBrain, way: Vector3, s: FcSituation) -> void:
	brain.maneuver = M.BREAK_AWAY
	ship.space.breaks = way
	ship.space.breaks_until = s.clock + ceili(FcManeuvers.coming_about(ship) * off_nose(ship, way) / 180.0 \
			+ s.campaign.rules.close_fight * (1.0 + 0.01 * s.random.below(100)) / maxf(ship.top_speed, 0.1))


## Flies away from the target, then attacks again. Two ships that meet head-on turn away to a random
## side.
static func _get_away(ship: FcLiveShip, brain: FcBrain, target: FcActor, there: Vector3, ahead: Vector3, near: float, s: FcSituation) -> void:
	var space := ship.space
	var rules := s.campaign.rules
	if not space.breaks:            # chosen by FcStates, which only looks at the plane
		if off_nose(ship, there) >= rules.dodge_angle or rad_to_deg((-FcInSpace.attitude_of(target).z).angle_to(-there)) >= rules.dodge_angle:
			brain.maneuver = M.PURSUE
			var turn := maxf(ship.turn_rate, 1.0)
			var off := off_nose(ship, ahead)
			space.way = ahead
			ship.intent.thrust = 1.0 if off <= turn + 15.0 else 0.0
			FcManeuvers._shoot(ship, brain, s, off <= 3.0 * turn, false, true)
			return
		_break_off(ship, brain, space.nose().rotated(_any_side(space.nose(), s), deg_to_rad(rules.dodge_turn)), s)
	space.way = space.breaks
	ship.intent.thrust = 1.5
	ship.intent.afterburner = brain.burner and off_nose(ship, space.breaks) <= rules.dodge_angle
	if near < rules.close_fight:
		FcManeuvers._shoot(ship, brain, s, false, false, true)
	if s.clock >= space.breaks_until:
		space.breaks = Vector3.ZERO
		space.bore_at = s.clock
		brain.maneuver = M.PURSUE


# Large ships

## Flies past a hull that is much longer than the ship, as [FcHullPasses] does on the plane, but
## over, under or beside it. Returns [code]false[/code] if the ship can fly as usual.
static func _pass_great(ship: FcLiveShip, brain: FcBrain, target: FcActor, there: Vector3, ahead: Vector3, s: FcSituation) -> bool:
	var size := s.sim.hull_size(target)
	var own := s.sim.hull_size(ship)
	if size <= FcHullPasses.LARGE or size < own * FcHullPasses.TIMES:
		return false
	var space := ship.space
	var spine := -FcInSpace.attitude_of(target).z * target.spine
	var way := Geometry3D.get_closest_point_to_segment(Vector3.ZERO, there - spine, there + spine)
	var gap := way.length() - target.girth - own * 0.45
	var inward := way.normalized() if way.length_squared() > 0.01 else there.normalized()
	var drift := space.motion_of(ship) - FcInSpace.moving(target)
	var closing := maxf(drift.dot(inward), 0.0)
	var room := closing * FcHullPasses.TURNING / maxf(ship.turn_rate, 0.5) + closing * closing / (2.0 * FcManeuvers.push_of(ship)) + FcHullPasses.SKIM
	if gap > maxf(room, FcHullPasses.SKIM * FcHullPasses.GLIDE):
		return false
	var is_on := off_nose(ship, ahead) <= 3.0 * maxf(ship.turn_rate, 1.0)
	if gap > room and drift.length() > FcHullPasses.PACE * ship.top_speed:
		space.way = ahead
		FcManeuvers._shoot(ship, brain, s, is_on, is_on, true)
		return true
	var along := drift - inward * drift.dot(inward)
	along = along.normalized() if along.length_squared() > 0.01 else spine.normalized()
	var out := clampf(1.0 - gap / FcHullPasses.SKIM, 0.0, 1.0) + 0.25
	_go(ship, FcInSpace.moving(target) + (along - inward * out).normalized() * ship.top_speed)
	FcManeuvers._shoot(ship, brain, s, is_on, false, true)
	return true


## Turns the side that [FcBroadside] has chosen to the target. Returns [code]false[/code] if the
## ship should point its nose at it.
static func _turn_side_to(ship: FcLiveShip, brain: FcBrain, target: FcActor, there: Vector3, s: FcSituation) -> bool:
	var backs := brain.maneuver == M.BACK_AWAY
	if not brain.is_held or not (brain.maneuver in [M.APPROACH, M.PURSUE] or backs or ship.intent.settle):
		return false
	var own := there * ship.space.attitude
	if (s.clock + ship.id) % FcBroadside.EACH == 0 or brain.side_backs != backs or not brain.side_for:
		FcBroadside._look_again(ship, brain, target, s, backs, rad_to_deg(atan2(own.x, -own.z)), there.length())
	if brain.side == 0.0 or backs and absf(brain.side) == 180.0 or there.length() > brain.side_for.reach:
		return false
	var side := Vector3(sin(deg_to_rad(brain.side)), 0.0, -cos(deg_to_rad(brain.side)))
	var off := rad_to_deg(side.angle_to(own))
	var turn := maxf(ship.turn_rate, 1.0)
	_turn(ship, side, own)
	ship.intent.board = brain.spares_victim
	if backs:
		ship.intent.thrust = 1.0
	elif brain.maneuver != M.STOP_AND_SHOOT:
		ship.intent.thrust = _push(ship, brain, target, there)
	FcManeuvers._shoot(ship, brain, s, off_nose(ship, there) <= 3.0 * turn, absf(brain.side) <= 90.0 and off <= 4.0 * turn, true)
	return true


## Returns the thrust, 0 or 1, by the same rules as in [FcBroadside].
static func _push(ship: FcShipState, brain: FcBrain, target: FcActor, there: Vector3) -> float:
	var far := there.length()
	var line := there / maxf(far, 0.001)
	var wanted := remap(clampf(far / FcBroadside._room(brain), FcBroadside.NEAR, FcBroadside.FAR), FcBroadside.NEAR, FcBroadside.FAR, -FcBroadside.PACE, FcBroadside.PACE) * ship.top_speed
	var short := wanted - (ship.space.motion_of(ship) - FcInSpace.moving(target)).dot(line)
	var along := ship.space.nose().dot(line)
	return 1.0 if absf(along) > FcBroadside.ACROSS and short * along > 0.1 * ship.top_speed * absf(along) else 0.0


## Turns the ship by the shortest way until its side [param side] points to [param to]. Both are
## directions in the ship's own axes.
static func _turn(ship: FcLiveShip, side: Vector3, to: Vector3) -> void:
	var about := side.cross(to)
	if about.length_squared() < 1.0e-10 * to.length_squared():
		about = Vector3.UP
	_stick(ship, about.normalized(), side.angle_to(to))


## Sets [member FcInSpace.stick] to turn around an axis of the ship. [param off] is the angle that
## is left, in radians.
static func _stick(ship: FcLiveShip, about: Vector3, off: float) -> void:
	var most := deg_to_rad(ship.turn_rate)
	var rate := about * (FcSpaceFlight._rate_to(ship, off, most) / maxf(most, 0.0001))
	var roll := (ship.rules.movement as FcSpaceFlight).roll
	ship.space.stick = Vector3(rate.x, -rate.y, -rate.z / maxf(roll, 0.01))


# Flying with others

## Brings a ship to the velocity [param wanted]: its nose turns that way, and its thrusters correct
## the rest.
static func _go(ship: FcLiveShip, wanted: Vector3) -> void:
	var space := ship.space
	var push := FcManeuvers.push_of(ship) * STEP
	var lacks := wanted - space.motion_of(ship)
	space.way = wanted if wanted.length_squared() > 0.01 else space.nose()
	var own := lacks * space.attitude / push
	if off_nose(ship, space.way) <= maxf(ship.turn_rate, 1.0) + 15.0:
		ship.intent.thrust = clampf(-own.z, 0.0, 1.0)
	space.slide = Vector3(own.x, own.y, maxf(own.z, 0.0)).limit_length()


## Keeps a ship at its place in the formation. The place turns and climbs with the leader, and the
## ship takes on the leader's attitude.
static func _keep_station(ship: FcLiveShip, brain: FcBrain, s: FcSituation) -> void:
	var leader := s.world.actor(brain.task_ship if brain.task == &"defend" else ship.leader)
	if not leader:
		return
	var lies := FcInSpace.attitude_of(leader)
	var place := FcInSpace.place_of(leader) + lies * Vector3(brain.spot.x, 0.0, brain.spot.y)
	var offset := place - FcInSpace.place_of(ship)
	var distance := offset.length()
	var motion := FcInSpace.moving(leader)
	ship.space.home = place.y
	ship.space.stays_up = true
	if distance > FcManeuvers.CLOSE:
		var pace := ship.top_speed if distance > FcManeuvers.CHASE else FcManeuvers._approach_speed(ship, distance - FcManeuvers.CLOSE * 0.5)
		_go(ship, (motion + offset.normalized() * pace).limit_length(maxf(ship.top_speed, motion.length())))
		return
	ship.intent.in_formation = leader.id == ship.leader
	var lag := motion - ship.space.motion_of(ship)
	if maxf(absf(lag.x), absf(lag.z)) > FcManeuvers.MATCHED:
		_go(ship, motion)
		return
	ship.intent.station = leader.id
	ship.intent.station_at = Vector2(place.x, place.z)
	var turned := (ship.space.attitude.inverse() * lies).get_rotation_quaternion()
	if turned.w < 0.0:
		turned = -turned
	var angle := turned.get_angle()
	if angle > 0.001:
		_stick(ship, turned.get_axis(), angle)
