class_name FcSpaceShotLayer
extends FcShotLayer
## Shots in a game with ships that fly in 3D. A shot of a ship that does is drawn at its true
## height.


func _init() -> void:
	super(FcSpaceBeamLayer.new())


## Returns the position of an event in the scene. If the event has no height, it is that of
## [param subject], or the plane without one.
static func place_of(event: FcSimEvent, subject: FcActorView) -> Vector3:
	return FcStage.at(event.position, event.rise.x if event.rise or not subject else subject.position.y)


func _place(shot: FcShotState, stage: FcStage) -> FcCourse:
	var it: FcSpaceShot = stage.world.space_shots.get(shot.id)
	if not it:
		return super(shot, stage)
	var place := it.drawn(stage.blend)
	var course: FcCourse = _courses.get(shot.id)
	if not course:
		course = _launch(shot, shot.position, stage)
		course.at = place + course.off
		course.way = never_upright(it.motion().normalized() if it.motion() else _nose(it, stage.blend))
		_courses[shot.id] = course
	var at := place + course.off * (1.0 - smoothstep(0.0, course.over, course.flown))
	course.moved = at.distance_to(course.at)
	if course.moved > 0.01:
		course.way = never_upright((at - course.at) / course.moved)
	course.flown += maxf(course.moved, 0.001)
	course.at = at
	course.seen = stage.now
	return course


## Starts the shot at the muzzle that is closest to where it was fired in 3D.
func _flash(shot: FcShotState, course: FcCourse, mouth: Vector3, owner: FcActorView, way: Vector3, stage: FcStage) -> void:
	var it: FcSpaceShot = stage.world.space_shots.get(shot.id)
	if it:
		var ship := stage.world.actor(shot.owner)
		var from := it.place() - it.motion() * shot.age
		var off := from - (FcInSpace.place_of(ship) - FcInSpace.moving(ship) * shot.age)
		way = _nose(it, stage.blend)
		mouth = owner.body.muzzle_of(shot.mount, shot.barrel, level(owner, off), heading_on(owner, way), stage.now).tip()
		course.off = mouth - from
	super(shot, course, mouth, owner, way, stage)


func _draw_solid(shot: FcShotState, course: FcCourse, ahead: Vector3, stage: FcStage) -> void:
	var it: FcSpaceShot = stage.world.space_shots.get(shot.id)
	super(shot, course, never_upright(_nose(it, stage.blend)) if it else ahead, stage)


static func _nose(it: FcSpaceShot, blend: float) -> Vector3:
	return FcStage.at(FcBody.direction(it.shot.drawn_heading(blend))) * cos(it.pitch) + Vector3.UP * sin(it.pitch)


## Returns a direction that is not exactly vertical. Drawing needs that to find a direction to the
## side.
static func never_upright(way: Vector3) -> Vector3:
	return way if absf(way.y) < 0.999 else (way + Vector3(0.05, 0.0, 0.0)).normalized()


## Converts an offset from the center of a ship in the scene to one on the plane, as if the ship
## were level with its heading. [FcShipBody] uses such offsets.
static func level(owner: FcActorView, off: Vector3) -> Vector2:
	var its := owner.global_basis.inverse() * off
	return Vector2(-its.x, -its.z).rotated(deg_to_rad(owner.body.heading))


## Returns the heading in degrees of a direction in the scene, as if the ship were level.
static func heading_on(owner: FcActorView, way: Vector3) -> float:
	return rad_to_deg(level(owner, way).angle()) + 90.0
