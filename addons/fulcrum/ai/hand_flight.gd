class_name FcHandFlight
extends Object
## Flies a ship with the controls that a player has: turn and thrust. It never uses
## [member FcIntent.brake] or [member FcIntent.station], which make AI ships stop and keep
## formation. A game can use it for an autopilot. [FcManeuvers] uses it for ships without drift.

## Speed relative to the goal, in units per tick, below which the ship has arrived.
const SLOW := 0.6
## Speed along each axis relative to a disabled ship, in units per tick, below which the ship counts
## as still.
const STILL := 0.4
const ALIGNED := 12.0               ## Degrees off course within which the ship thrusts or can hit with a fixed gun.
const THERE := 30.0                 ## Distance to the goal, in units, within which the ship has arrived.
## Speed of the other ship, in units per tick, up to which [method stay] turns the ship while it
## flies in space.
const RESTS := 0.2
## Share of the other ship's length within which the ship is near enough to turn along it.
const CLOSE := 0.35
## Share of the remaining distance that a ship without drift covers per tick at the end.
const CREEP := 0.02


## Returns the heading of a direction, in degrees clockwise from up, from 0 to 360.
static func bearing(way: Vector2) -> float:
	return wrapf(rad_to_deg(way.angle()) + 90.0, 0.0, 360.0)


## Returns the angle between the nose and a heading, from 0 to 180 degrees.
static func off_nose(me: FcShipState, heading: float) -> float:
	return absf(wrapf(heading - me.heading, -180.0, 180.0))


## Turns to a heading, in degrees.
static func face(intent: FcIntent, heading: float) -> void:
	intent.turn = FcIntent.Turn.HEADING
	intent.heading = heading


## Returns [code]true[/code] if the ship is at its goal and moves with it. [param gap] is the way to
## the goal and [param moving] the velocity of the goal, in units per tick.
static func is_there(me: FcShipState, gap: Vector2, moving: Vector2) -> bool:
	return gap.length() < THERE and (me.velocity - moving).length() < SLOW


## Flies to a goal that can move, no faster than the ship can still stop in time. [param gap] is the
## way to the goal and [param moving] its velocity, in units per tick.
static func go(intent: FcIntent, me: FcLiveShip, gap: Vector2, moving: Vector2) -> void:
	if is_there(me, gap, moving):
		return
	var strength := FcManeuvers.push_of(me)
	var turning := FcManeuvers.coming_about(me)
	var fastest := strength * (sqrt(turning * turning + 2.0 * gap.length() / strength) - turning)
	var wanted := moving + gap.normalized() * minf(fastest, me.top_speed)
	if me.cut_to > me.top_speed:      # nothing limits its speed, so it must not chase what is faster
		wanted = wanted.limit_length(me.top_speed)
	if _goes_as_told(me):
		glide(intent, me, wanted)
	else:
		push(intent, me, wanted - me.velocity)


## Turns in the direction of [param change], a change of velocity, and thrusts once the nose points
## there. Ignores changes below 0.15 units per tick.
static func push(intent: FcIntent, me: FcShipState, change: Vector2) -> void:
	if change.length() < 0.15:
		return
	var way := bearing(change)
	face(intent, way)
	if off_nose(me, way) < ALIGNED:
		intent.thrust = 1.0


## Brings a ship to the velocity [param moving], in units per tick, by default to a stop.
static func halt(intent: FcIntent, me: FcLiveShip, moving := Vector2.ZERO) -> void:
	if me.inertialess:
		intent.turn = FcIntent.Turn.REVERSE
		return
	if _goes_as_told(me):
		glide(intent, me, moving)
		return
	push(intent, me, moving - me.velocity)
	intent.thrust = minf(intent.thrust, (moving - me.velocity).length() / (FcManeuvers.push_of(me) * FcCampaignRules.TICKS_PER_STEP))


## Returns [code]true[/code] if the ship has no drift to turn against. In space, that is a ship that
## loses its sideways motion, because turning around would only turn the motion with it.
static func _goes_as_told(me: FcLiveShip) -> bool:
	var in_space := me.rules.movement as FcSpaceFlight
	return me.is_direct or in_space and in_space.grip > 0.0 and in_space.slide > 0.0


## Brings a ship without drift to another velocity. Most ships turn to its direction and set their
## thrust to a share of their top speed. A ship without inertia slows down with the control for
## turning around, and a ship in space with its thrusters, without turning.
static func glide(intent: FcIntent, me: FcLiveShip, wanted: Vector2) -> void:
	if not me.inertialess:
		face(intent, bearing(wanted) if wanted else me.heading)
		if me.space:
			var lacks := maxf(wanted.dot(me.nose()), 0.0) - me.velocity.dot(me.nose())
			var share := clampf(lacks / (FcManeuvers.push_of(me) * FcCampaignRules.TICKS_PER_STEP), -1.0, 1.0)
			intent.thrust = maxf(share, 0.0)
			me.space.slide = Vector3(0.0, 0.0, maxf(-share, 0.0))
		else:
			intent.thrust = minf(wanted.length() / maxf(me.top_speed, 0.001), 1.0)
		return
	var speed := me.velocity.length()
	if speed > wanted.length() + 0.15:
		intent.turn = FcIntent.Turn.REVERSE
	else:
		face(intent, bearing(wanted))
		intent.thrust = 1.0 if speed < wanted.length() - 0.15 and off_nose(me, bearing(wanted)) < ALIGNED else 0.0


## Keeps a ship beside something that moves or stands still, facing [param heading]. In space, a
## ship moves where it points, so it only turns to [param heading] beside something that hardly
## moves.
static func stay(intent: FcIntent, me: FcLiveShip, moving: Vector2, heading: float) -> void:
	var is_told := _goes_as_told(me) and not me.inertialess
	if is_told and me.space:
		glide(intent, me, moving)
	elif is_told:
		intent.go(moving / maxf(me.top_speed, 0.001))
	if not (is_told and me.space) or moving.length() <= RESTS:
		face(intent, heading)


## Flies a ship over a disabled one, takes on its velocity and turns along it. Returns
## [code]true[/code] once it can be boarded.
static func alongside(intent: FcIntent, me: FcLiveShip, hulk: FcLiveShip, sim: FcSimulation) -> bool:
	var gap := hulk.position - me.position
	var drift := (me.velocity - hulk.velocity).abs()
	var is_still := maxf(drift.x, drift.y) < STILL
	if is_still and FcBoarding.refusal(sim, me, hulk).is_empty():
		return true
	if is_still and gap.length() < sim.hull_size(hulk) * CLOSE:
		var along := hulk.heading
		if off_nose(me, along) > 90.0:
			along += 180.0
		face(intent, wrapf(along, 0.0, 360.0))
	elif is_there(me, gap, hulk.velocity):
		# A ship without drift would stand still here and never come nearer.
		halt(intent, me, hulk.velocity + (gap * CREEP if _goes_as_told(me) else Vector2.ZERO))
	else:
		go(intent, me, gap, hulk.velocity)
	return false


## Flies into range of a weapon and turns the ship so that the weapon points at the target. Returns
## the heading at which it hits, in degrees.
static func bear_down(intent: FcIntent, me: FcLiveShip, foe: FcActor, gun: FcWeaponRecord, sim: FcSimulation) -> float:
	var gap := FcHullEdge.apart(sim.rules, me, foe)
	if gap.length() > gun.reach * 0.75:
		go(intent, me, gap.limit_length(gap.length() - gun.reach * 0.5), foe.velocity)
	else:
		var side := _side(me, foe, gun, sim)
		face(intent, sim.aim(me, gun, foe) - side)
		var in_space := sim.gunnery as FcSpaceGunnery
		if in_space and me.space and side == 0.0 and FcInSpace.apart(me, foe).x < gun.reach * 0.75:         # close enough to point up or down at it
			me.space.way = in_space.aim(FcInSpace.place_of(me), FcInSpace.moving(me), gun, foe)
	return sim.aim(me, gun, foe)


## Returns the bearing from the nose, in degrees, at which a turret with a limited arc can fire at
## the target. 0 for all other weapons.
static func _side(me: FcShipState, foe: FcActor, gun: FcWeaponRecord, sim: FcSimulation) -> float:
	for bank in me.banks:
		if bank.weapon == gun and FcBroadside.is_held(me, bank):
			var here := wrapf(bearing(foe.position - me.position) - me.heading, -180.0, 180.0)
			return FcBroadside.best(me, [bank], null, foe, sim, 0.0, here, me.position.distance_to(foe.position), here)
	return 0.0


## Returns [code]true[/code] if the target is in range and the weapon points at it. [param line] is
## the heading from [method bear_down]. Turrets always count as pointing at it.
static func can_hit(me: FcShipState, foe: FcActor, gun: FcWeaponRecord, line: float, sim: FcSimulation) -> bool:
	return FcHullEdge.apart(sim.rules, me, foe).length() <= gun.reach and (off_nose(me, line) < ALIGNED \
			or gun.guidance in [FcWeaponRecord.Guidance.TURRET, FcWeaponRecord.Guidance.TURRET_BEAM])


## Returns the weapon with the longest range that the primary trigger can fire, or
## [code]null[/code]. Weapons without ammunition do not count.
static func gun_of(me: FcShipState) -> FcWeaponRecord:
	var best: FcWeaponRecord
	for bank in me.banks:
		var weapon := bank.weapon
		if me.intent.primary_weapon and weapon.id != me.intent.primary_weapon:
			continue
		if not weapon.has(&"secondary") and weapon.guidance != FcWeaponRecord.Guidance.BAY \
				and (weapon.ammo == FcWeaponRecord.Ammo.FREE or bank.rounds > 0) \
				and (not best or weapon.reach > best.reach):
			best = weapon
	return best
