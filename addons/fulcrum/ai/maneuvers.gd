class_name FcManeuvers
extends Object
## Flies the AI ships: fills in the [FcIntent] of a ship from the [enum FcBrain.Maneuver] that its
## pilot has chosen. It changes nothing else about the ship. Ships that fight in 3D use
## [FcSpaceManeuvers].

const M := FcBrain.Maneuver         ## Short for [enum FcBrain.Maneuver].
const STEP := FcCampaignRules.TICKS_PER_STEP ## Ticks per step.
const STOPPED := 0.35               ## Speed in units per tick below which a ship counts as stopped.
## Difference in velocity along each axis, in units per tick, up to which two ships move together.
const MATCHED := 0.525
const COAST_SPEED := 0.7
## Distance from its place in the formation, in units, beyond which a ship flies there at top speed.
const CHASE := 600.0
## Distance from its place, in units, beyond which a ship flies there by itself. Nearer, it keeps
## formation.
const CLOSE := 300.0
## Distance from its place, in units, beyond which a ship without inertia flies there by itself
## while its leader is slow.
const NEAR := 25.0
## Distance to its target, in units, within which a ship without drift adapts its speed to that of
## the target.
const BESIDE := 100.0
const DOCKING := 75.0               ## Distance to its carrier's hull, in units, within which a fighter can dock.
## Distance to its destination, in units, within which [constant PORT_PACE] applies.
const PORT := 500.0
const PORT_PACE := 0.25             ## Share of its top speed up to which a ship accelerates near its destination.


## Fills in the intent of a ship for one step.
static func fly(ship: FcLiveShip, brain: FcBrain, s: FcSituation) -> void:
	var intent := ship.intent
	_clear(intent)
	if ship.disabled or ship.dying > 0.0:
		return
	intent.cloak = brain.hides
	var foe := brain.attacker if brain.state == FcBrain.State.RETREAT else brain.target
	intent.target = foe
	intent.attacks = s.fights(ship, brain)
	if ship.jump_time >= 0.0 or ship.passage or brain.hold > 0.0:
		return
	var target := s.world.actor(foe)
	match brain.maneuver:
		M.CALL_AT:                  # straight at it; a ship that is too fast to stop there turns back
			var course := bearing(brain.goal - ship.position)
			_turn(ship, course)
			intent.thrust = 1.0 if off_nose(ship, course) < maxf(ship.turn_rate, 1.0) + 5.0 else 0.0
			intent.pace = PORT_PACE if _box(ship, brain.goal) < PORT else 1.0
		M.BRAKE:
			_brake(ship)
			intent.calls = brain.state == FcBrain.State.TRAVEL
			_escort_turret(ship, brain, s)
		M.FLY_TO:
			fly_to(ship, brain, brain.goal)
		M.HEAD_OUT:
			_seek(ship, FcBody.direction(brain.heading) * ship.top_speed, 0.05 * ship.top_speed)
		M.STATION:
			_keep_station(ship, brain, s)
			_escort_turret(ship, brain, s)
		M.CLOSE_IN:
			var mark := s.world.ship(brain.other)
			if ship.space and mark:
				ship.space.home = FcInSpace.height_of(mark)
			if mark and brain.state == FcBrain.State.ASSIST:
				_come_alongside(ship, mark, s)
			elif mark and brain.state == FcBrain.State.BOARD:
				_come_alongside(ship, mark, s)
				intent.target = brain.other
				intent.board = brain.berthed and brain.timer <= 0.0 and FcNpcBoarding.alongside(ship, mark)
			elif mark and brain.state == FcBrain.State.SCAN:      # it passes, and does not stop
				_seek(ship, (mark.position - ship.position).normalized() * ship.top_speed, 0.05 * ship.top_speed)
			elif mark:
				var docks := brain.state == FcBrain.State.DOCK
				var where := s.sim.berth(ship, mark) if docks else mark.position
				# The bay moves as its carrier turns.
				_close_in(ship, where, mark.velocity + (where - mark.position).rotated(PI * 0.5) * deg_to_rad(mark.spin))
				if docks and _box(ship, mark.position) < s.sim.hull_size(mark) * 0.5 + DOCKING:
					intent.target = brain.other
					intent.board = true
		M.WORK_ROCK:
			_work_rock(ship, brain, s)
		M.BOMBARD:
			_bombard(ship, brain)
		M.ENTER_GATE:
			_brake(ship)
			intent.land_at = brain.place.id
		M.DRIFT:
			pass
		_:
			if target:
				_fight(ship, brain, target, s)


## Returns the heading of a direction, in degrees clockwise from up, from -180 to 180.
static func bearing(offset: Vector2) -> float:
	return rad_to_deg(atan2(offset.x, -offset.y))


## Returns the angle between the nose and a heading, from 0 to 180 degrees.
static func off_nose(ship: FcShipState, heading: float) -> float:
	return absf(wrapf(heading - ship.heading, -180.0, 180.0))


## Returns the ticks a ship needs to turn by 180 degrees and stop turning.
static func coming_about(ship: FcLiveShip) -> float:
	return 180.0 / maxf(ship.turn_rate * FcFlight.left_of(ship).y, 0.1) + ship.turn_time


## Returns the thrust that ionization and tractor beams leave a ship, in units per tick, per tick.
static func push_of(ship: FcLiveShip) -> float:
	return maxf(ship.thrust * FcFlight.left_of(ship).x, 0.001)


## Returns the distance a ship needs to turn around and stop, in units.
static func stopping_distance(ship: FcLiveShip) -> float:
	var speed := ship.velocity.length()
	return speed * coming_about(ship) + speed * speed / (2.0 * push_of(ship))


## Flies to a point and stops there.
static func fly_to(ship: FcLiveShip, brain: FcBrain, goal: Vector2) -> void:
	var offset := goal - ship.position
	if brain.braking:
		brain.braking = ship.velocity.length() > STOPPED
	elif offset.length() <= stopping_distance(ship) + 8.0:
		brain.braking = true
	if brain.braking:
		_brake(ship)
	else:
		_seek(ship, offset.normalized() * ship.top_speed, 0.05 * ship.top_speed)


static func _fight(ship: FcLiveShip, brain: FcBrain, target: FcActor, s: FcSituation) -> void:
	ship.intent.settle = brain.maneuver == M.STOP_AND_SHOOT and maxf(absf(ship.velocity.x), absf(ship.velocity.y)) < STOPPED
	if FcBroadside.fly(ship, brain, target, s):
		return
	var intent := ship.intent
	var turn := maxf(ship.turn_rate, 1.0)
	var line := bearing(target.position - ship.position)
	var gun := FcWeaponChoice.leads_with(ship, brain, s)
	var aim := s.sim.aim(ship, gun, target) if gun else line
	var off := off_nose(ship, aim)
	intent.board = brain.spares_victim
	if s.campaign.rules.hull_to_hull and brain.maneuver in [M.APPROACH, M.PURSUE, M.BOOST] and FcHullPasses.fly(ship, brain, target, aim, s):
		return
	match brain.maneuver:
		M.APPROACH:
			_turn(ship, aim)
			intent.thrust = 1.0 if off <= 4.0 * turn else 0.0
			_shoot(ship, brain, s, off <= 3.0 * turn, off <= 4.0 * turn, off <= 3.0 * turn)
		M.PURSUE:
			_turn(ship, aim)
			intent.thrust = 1.0 if off <= turn + 15.0 else 0.0
			if off <= 3.0 * turn and ship.is_direct and gap(ship, target, s) < BESIDE:
				if not ship.inertialess:      # it can fly in any direction, so it keeps a distance
					intent.drift = (target.velocity - FcBody.direction(line) * ship.top_speed * (1.0 - gap(ship, target, s) / BESIDE)).limit_length(ship.top_speed)
					intent.thrust = 1.0
				elif target.velocity.length() < ship.velocity.length():
					FcHandFlight.glide(intent, ship, FcBody.direction(aim) * target.velocity.length())
			_shoot(ship, brain, s, off <= 3.0 * turn, false, true)
		M.BREAK_AWAY:
			_turn(ship, brain.heading)
			intent.thrust = 1.5
			var is_near := gap(ship, target, s) < s.campaign.rules.close_fight
			if is_near:
				_shoot(ship, brain, s, false, false, true)
			if off_nose(ship, brain.heading) < 3.0 * turn if not ship.is_direct else not is_near:
				brain.maneuver = M.PURSUE
		M.BOOST:                    # a ship without drift flies past its target instead of staying over it
			_turn(ship, ship.heading if ship.is_direct and not ship.inertialess and gap(ship, target, s) < BESIDE else line)
			intent.thrust = 1.0
			intent.afterburner = true
			var near := gap(ship, target, s) < s.campaign.rules.close_fight
			_shoot(ship, brain, s, near and off <= 3.0 * turn, not near and off <= 3.0 * turn, near)
		M.BACK_AWAY:
			_turn(ship, line + 180.0)
			intent.thrust = 1.0 if off_nose(ship, line + 180.0) <= turn + 20.0 else 0.0
			_shoot(ship, brain, s, false, false, true)
		M.STOP_AND_SHOOT:
			if intent.settle:
				_turn(ship, aim)
				_shoot(ship, brain, s, off <= 3.0 * turn, off <= 3.0 * turn, true)
			elif ship.is_direct:
				_brake(ship)
			else:
				# After firing a gun, the ship keeps it on the target and flies at it instead of
				# stopping.
				var at := s.sim.aim(ship, brain.last_gun, target) if brain.last_gun else bearing(-ship.velocity)
				_turn(ship, at)
				intent.thrust = 1.0 if off_nose(ship, at) < turn + 1.0 else 0.0
		M.SWARM:
			var mate := s.alive(brain.mate)
			var goal := mate.position + FcBody.direction(mate.heading) * ship.top_speed * 15.0 if mate else target.position
			var course := bearing(goal - ship.position)
			_turn(ship, course)
			intent.thrust = 1.0 if off_nose(ship, course) <= turn + 20.0 else 0.0
			_shoot(ship, brain, s, false, true, false)


## Chooses the weapon to fire in this step. The last three arguments say which kinds can fire, see
## [method FcWeaponChoice.ready].
static func _shoot(ship: FcShipState, brain: FcBrain, s: FcSituation, guns: bool, missiles: bool, turrets: bool) -> void:
	ship.intent.defends = turrets
	var bank := FcWeaponChoice.ready(ship, brain, s, guns, missiles, turrets)
	if bank:
		ship.intent.weapons.append(bank.weapon.id)
		brain.trigger = bank.weapon if bank.weapon.has(&"secondary") else null
		if bank.weapon.guidance in [FcWeaponRecord.Guidance.GUN, FcWeaponRecord.Guidance.ROCKET]:
			brain.last_gun = bank.weapon


## Fires the turrets of a ship that keeps formation at [member FcBrain.turret_target].
static func _escort_turret(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	if s.foe(brain.turret_target):
		ship.intent.target = brain.turret_target
		_shoot(ship, brain, s, false, false, true)


static func _keep_station(ship: FcLiveShip, brain: FcBrain, s: FcSituation) -> void:
	var leader := s.world.actor(brain.task_ship if brain.task == &"defend" else ship.leader)
	if not leader:
		return
	var goal := leader.position + brain.spot.rotated(deg_to_rad(leader.heading))
	var offset := goal - ship.position
	var distance := offset.length()
	if distance > CLOSE:
		var pace := ship.top_speed if distance > CHASE else _approach_speed(ship, distance - CLOSE * 0.5)
		_seek(ship, (leader.velocity + offset.normalized() * pace).limit_length(
				maxf(ship.top_speed, leader.velocity.length())), 0.1 * ship.top_speed)
		return
	ship.intent.in_formation = leader.id == ship.leader
	# A ship without inertia only slides sideways into place while the whole group moves.
	if distance > NEAR and leader.velocity.length() < 0.5 * ship.top_speed and ship.inertialess:
		_close_in(ship, goal, leader.velocity)
		return
	ship.intent.station = leader.id
	ship.intent.station_at = goal
	var lag := (leader.velocity - ship.velocity).abs()
	if maxf(lag.x, lag.y) > MATCHED:
		_seek(ship, leader.velocity, MATCHED * 0.5, 0.66)
	else:
		_turn(ship, leader.heading)


## Flies to a ship to board or help it, at half speed over the last 100 units. Close to it, the ship
## takes on the other's motion and heading and slides alongside.
static func _come_alongside(ship: FcLiveShip, mark: FcShipState, s: FcSituation) -> void:
	var box := _box(ship, mark.position)
	var lag := (mark.velocity - ship.velocity).abs()
	if box > FcNpcBoarding.berth(ship, s):
		_seek(ship, (mark.position - ship.position).normalized() * ship.top_speed * (1.0 if box > 100.0 else 0.5), 0.05 * ship.top_speed)
	elif maxf(lag.x, lag.y) > MATCHED:
		if maxf(absf(mark.velocity.x), absf(mark.velocity.y)) < STOPPED:
			_brake(ship)
		else:
			_seek(ship, mark.velocity, MATCHED * 0.5)
	else:
		_turn(ship, mark.heading)
		ship.intent.station = mark.id
		ship.intent.station_at = mark.position
		ship.intent.slide = s.campaign.rules.boarding_pace


## Flies to a point that moves with the velocity [param motion] and arrives with that velocity.
static func _close_in(ship: FcLiveShip, where: Vector2, motion: Vector2) -> void:
	var offset := where - ship.position
	var pace := _approach_speed(ship, offset.length())
	_seek(ship, motion + offset.normalized() * pace, maxf(0.03, 0.15 * pace))


## Returns the highest speed, in units per tick, from which a ship can still turn around and stop
## within [param distance].
static func _approach_speed(ship: FcLiveShip, distance: float) -> float:
	var turning := coming_about(ship)
	var push := push_of(ship)
	return minf(ship.top_speed, push * (sqrt(turning * turning + 2.0 * maxf(distance, 0.0) / push) - turning))


## Turns and thrusts to reach the velocity [param wanted]. [param tolerance] is the difference it
## accepts, in units per tick, and [param power] the highest thrust. Ships without drift fly by
## [method FcHandFlight.glide]; if they turned against their motion to slow down, they would fly in
## circles.
static func _seek(ship: FcLiveShip, wanted: Vector2, tolerance: float, power := 1.0) -> void:
	if ship.is_direct:
		if wanted or ship.inertialess:
			FcHandFlight.glide(ship.intent, ship, wanted)
		else:
			_brake(ship)
		return
	var change := wanted - ship.velocity
	var size := change.length()
	if size <= tolerance:
		_turn(ship, bearing(wanted) if wanted.length_squared() > 0.01 else ship.heading)
		return
	var course := bearing(change)
	_turn(ship, course)
	if off_nose(ship, course) <= maxf(ship.turn_rate, 1.0) + 4.0:
		ship.intent.thrust = clampf(size / maxf(ship.thrust * STEP, 0.0001), 0.0, power)


static func _brake(ship: FcShipState) -> void:
	ship.intent.brake = true


## Flies to [member FcBrain.rock], drifts along with it and shoots at it.
static func _work_rock(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	if not brain.rock:
		_brake(ship)
		return
	var course := bearing(brain.rock.position - ship.position)
	if _box(ship, brain.rock.position) > s.campaign.rules.mining_calm * (10.0 - ship.record.turn_rate):
		_turn(ship, course)
		ship.intent.thrust = 1.0 if off_nose(ship, course) < ship.turn_rate + 15.0 else 0.0
		return
	ship.intent.drift = brain.rock.velocity
	ship.intent.thrust = 1.5
	var aim := s.sim.aim(ship, brain.gun, brain.rock) if brain.gun else course
	_turn(ship, aim)
	if brain.gun and off_nose(ship, aim) < ship.turn_rate + 10.0:
		ship.intent.weapons.append(brain.gun.id)


## Stops, turns to [member FcBrain.place] and fires at it.
static func _bombard(ship: FcShipState, brain: FcBrain) -> void:
	if ship.velocity != Vector2.ZERO:
		_brake(ship)
		return
	var line := bearing(brain.place.position - ship.position)
	_turn(ship, line)
	if off_nose(ship, line) < ship.turn_rate + 15.0 and brain.gun:
		ship.intent.weapons.append(brain.gun.id)


static func _turn(ship: FcShipState, heading: float) -> void:
	ship.intent.turn = FcIntent.Turn.HEADING
	ship.intent.heading = heading


## Returns the distance to another ship or actor along the longer axis, in units. With the rule
## [member FcCampaignRules.hull_to_hull], it counts to the side of a large hull.
static func gap(ship: FcShipState, other: FcActor, s: FcSituation) -> float:
	var way := FcHullEdge.apart(s.campaign.rules, ship, other).abs()
	return maxf(way.x, way.y)


## Returns the distance to a point along the longer axis, in units.
static func _box(ship: FcShipState, where: Vector2) -> float:
	var offset := (where - ship.position).abs()
	return maxf(offset.x, offset.y)


static func _clear(intent: FcIntent) -> void:
	intent.turn = FcIntent.Turn.NONE
	intent.thrust = 0.0
	intent.afterburner = false
	intent.brake = false
	intent.settle = false
	intent.calls = false
	intent.pace = 1.0
	intent.fire_primary = false
	intent.fire_secondary = false
	intent.target = -1
	intent.attacks = false
	intent.jump = false
	intent.land_at = &""
	intent.cloak = false
	intent.board = false
	intent.defends = false
	intent.weapons.clear()
	intent.station = -1
	intent.slide = 0.0
	intent.drift = Vector2.INF
	intent.in_formation = false
