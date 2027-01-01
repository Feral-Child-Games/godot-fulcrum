class_name FcSpaceShots
extends Object
## Motion of shots in systems where ships fly in 3D. Once a ship there flies in 3D, every shot has
## an [FcSpaceShot] with its height. Age, guidance, decoys, jamming, fuses and submunitions are
## handled by [FcShots].

const STEP := FcCampaignRules.TICKS_PER_STEP


## Gives an [FcSpaceShot] at height 0 to all shots in flight. Called when the first ship that flies
## in 3D appears.
static func take_over(sim: FcSimulation) -> void:
	for shot in sim.world.shots:
		_with(sim, shot).born = -1
	for shot in sim.fresh:
		_with(sim, shot)


## Creates the [FcSpaceShot] of a shot.
static func _with(sim: FcSimulation, shot: FcLiveShot) -> FcSpaceShot:
	var it := FcSpaceShot.new()
	it.shot = shot
	it.born = sim.world.step
	sim.world.space_shots[shot.id] = it
	return it


## Places a shot that was made on the plane at a position in 3D. [param way] is the direction of its
## nose, and [param motion] its velocity in units per tick. A shot whose weapon has a movement of
## its own stays at this height.
static func put(sim: FcSimulation, shot: FcLiveShot, at: Vector3, way: Vector3, motion: Vector3) -> FcSpaceShot:
	var it := _with(sim, shot)
	it.height = at.y
	it.was_height = at.y
	it.climb = motion.y if not shot.weapon.movement else 0.0
	it.pitch = asin(clampf(way.y, -1.0, 1.0)) if not shot.weapon.movement else 0.0
	shot.velocity = Vector2(motion.x, motion.z)
	shot.appear_at(Vector2(at.x, at.z), FcFlight.bearing(Vector2(way.x, way.z)) if absf(way.y) < 0.9999 else shot.heading)
	return it


## Returns the greatest distance from its position at which a shot can hit in one step.
static func step_of(sim: FcSimulation, shot: FcLiveShot) -> float:
	var speed := sim.world.space_shots[shot.id].motion().length()
	if shot.way == FcLiveShot.Way.ROCKET:
		speed += shot.weapon.speed
	elif shot.way == FcLiveShot.Way.HOMING:
		speed = maxf(speed, shot.weapon.speed)
	return speed * STEP + shot.fuse + maxf(shot.radius, shot.small_radius)


## Returns the difference in height between a shot and its target in units (x), and the angle
## between its nose and the target in degrees (y).
static func ahead_of(sim: FcSimulation, shot: FcLiveShot, target: FcBody) -> Vector2:
	var it := sim.world.space_shots[shot.id]
	var gap := place_of(sim.world, target) - it.place()
	var flat := FcBody.direction(shot.was_heading) * cos(it.pitch)
	var nose := Vector3(flat.x, sin(it.pitch), flat.y)
	return Vector2(absf(gap.y), rad_to_deg(nose.angle_to(gap)))


## Moves shots in height. Called every step after [method FcShots.move], whose result it corrects
## for homing shots and rockets that do not fly level.
static func move(sim: FcSimulation) -> void:
	for it: FcSpaceShot in sim.world.space_shots.values():
		var shot := it.shot as FcLiveShot
		if shot.spent or it.born == sim.world.step:
			continue
		it.was_height = it.height
		if shot.weapon.movement:
			continue
		if shot.way == FcLiveShot.Way.HOMING:
			_chase(sim, it)
			it.climb = shot.weapon.speed * sin(it.pitch)
			shot.velocity = FcBody.direction(shot.heading) * shot.weapon.speed * cos(it.pitch)
			shot.position = shot.was_position + shot.velocity * STEP
		elif shot.way == FcLiveShot.Way.ROCKET:
			var gains := shot.weapon.speed * (1.0 - shot.keeps)
			it.climb = it.climb * shot.keeps + gains * sin(it.pitch)
			shot.velocity -= FcBody.direction(shot.was_heading) * gains * (1.0 - cos(it.pitch))      # Shots gave it all of that
			shot.position = shot.was_position + shot.velocity * STEP
		it.height += it.climb * STEP


## Turns a homing shot toward its target in 3D, by the shortest way. It follows the same target as
## in [FcShots], and does not turn when it does not turn there.
static func _chase(sim: FcSimulation, it: FcSpaceShot) -> void:
	var shot := it.shot as FcLiveShot
	var target: FcBody = FcShots._lure(sim, shot.target) if shot.astray else sim.world.actor(shot.target)
	if not target or shot.weaves or shot.age <= shot.delay:
		return
	var one := target as FcActor
	var away := false
	if one:
		if one.hidden and not sim.sees_through_cloak(shot.owner, one):
			return
		if one.confuses(shot):
			if not shot.weapon.has(&"flees_when_jammed"):
				return
			away = true
	var gap := (it.place() - place_of(sim.world, target)) if away else (place_of(sim.world, target) - it.place())
	var flat := FcBody.direction(shot.was_heading) * cos(it.pitch)
	var nose := Vector3(flat.x, sin(it.pitch), flat.y)
	var about := nose.cross(gap) if nose.cross(gap) else Vector3.UP
	nose = nose.rotated(about.normalized(), minf(nose.angle_to(gap), deg_to_rad(shot.weapon.turn_rate) * STEP))
	it.pitch = asin(clampf(nose.y, -1.0, 1.0))
	shot.heading = FcFlight.bearing(Vector2(nose.x, nose.z)) if absf(nose.y) < 0.9999 else shot.was_heading


## Gives the submunitions of a shot their height and direction in 3D. They are the shots in
## [code]sim.fresh[/code] from index [param first] on. They start where the shot was and fly on as
## it did, or toward their target if its weapon has the tag [code]subs_seek_nearest[/code].
static func come_out(sim: FcSimulation, shot: FcLiveShot, first: int) -> void:
	var from := sim.world.space_shots[shot.id]
	for i in range(first, sim.fresh.size()):
		var made := sim.fresh[i]
		var target := sim.world.actor(made.target)
		var way := from.motion().normalized()
		if target and shot.weapon.has(&"subs_seek_nearest"):
			way = (place_of(sim.world, target) - from.place()).normalized()
		if not way:
			way = Vector3(FcBody.direction(made.heading).x, 0.0, FcBody.direction(made.heading).y)
		var flat := FcBody.direction(made.heading) * Vector2(way.x, way.z).length()
		way = Vector3(flat.x, way.y, flat.y)
		put(sim, made, from.place(), way, from.motion() if made.way == FcLiveShot.Way.ROCKET else way * made.weapon.speed)


## Removes the [FcSpaceShot] of each shot that is gone.
static func forget_spent(sim: FcSimulation) -> void:
	var all := sim.world.space_shots
	for id: int in all.keys():
		if all[id].shot.spent:
			all.erase(id)


## Returns the position of a body in 3D. Anything but an actor or shot is at height 0.
static func place_of(world: FcWorldState, body: FcBody) -> Vector3:
	var one := body as FcActor
	if one:
		return FcInSpace.place_of(one)
	var it: FcSpaceShot = world.space_shots.get(body.id) if body is FcShotState else null
	return it.place() if it else Vector3(body.position.x, 0.0, body.position.y)
