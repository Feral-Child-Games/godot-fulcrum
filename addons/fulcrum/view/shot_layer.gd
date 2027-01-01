class_name FcShotLayer
extends Node3D
## Draws bolts, missiles, mines and beams. The simulation gives the position of each shot on the
## plane. Here the shot also leaves from the barrel that fired it, and moves to the height at which
## its target is drawn.

const FRESH := 4.0                  ## Age in ticks up to which a shot counts as just fired.
const REMEMBERED := 0.25            ## Seconds for which the height of a shot is kept after it is gone.


## How a shot is drawn: from the barrel onto its path in the simulation.
class FcCourse:
	var grown := 1.0                ## Factor on its size, see [method FcShotLook.grown_by].
	## Offset from its position in the simulation to the barrel, at the start.
	var aside := Vector2.ZERO
	var began := Vector2.ZERO       ## Position on the plane at which it was fired.
	var over := 100.0               ## Distance in units after which it is where the simulation has it.
	var lift := 0.0                 ## Its height in the last frame, for [method FcStage.raised].
	var lift_from := 0.0
	var lift_to := 0.0
	var place := Vector2.ZERO       ## Its position on the plane in the last frame.
	var at := Vector3.ZERO          ## Its position in the scene in the last frame.
	var way := Vector3.FORWARD      ## Direction in which it is drawn.
	var flown := 0.0                ## Distance that it has flown as drawn, in units.
	var moved := 0.0                ## Distance since the last frame, in units.
	var seen := 0.0                 ## Time of the last frame in which it was drawn.
	var tail := Vector3.ZERO        ## Position of its engine in the last frame.
	## Offset from its position in the simulation to the muzzle at the start, in 3D.
	var off := Vector3.ZERO
	var look: FcShotLook


var _courses: Dictionary[int, FcCourse] = {}
var _looks: Dictionary[StringName, FcShotLook] = {}
var _rounds := FcRounds.new()
var _beams: FcBeamLayer


func _init(beams := FcBeamLayer.new()) -> void:
	_beams = beams
	add_child(_rounds)
	add_child(_beams)


func clear() -> void:
	_beams.clear()
	_courses.clear()
	_looks.clear()                  # another campaign may use the same names


## Returns how the shots of a weapon look. [param there] is what the ship that carries it says about
## it, or [code]null[/code].
func look_of(weapon: FcWeaponRecord, shop: FcHullShop, there: FcWeaponLook = null) -> FcShotLook:
	var key := StringName("%s %d" % [weapon.id, there.get_instance_id()]) if there else weapon.id
	if _looks.has(key):
		return _looks[key]
	var made := FcShotLook.of(weapon, shop, there)
	if not shop or shop.has_look(weapon.look):      # else its sprite is still loading and its color not known
		_looks[key] = made
	return made


## Returns the height of the shot that was last drawn near a point on the plane, for its explosion.
## Returns 0 if there was none.
func lift_near(place: Vector2) -> float:
	var best := 0.0
	var nearest := 40.0
	for course: FcCourse in _courses.values():
		var away := course.place.distance_to(place)
		if away < nearest:
			nearest = away
			best = course.lift
	return best


## Draws all shots and beams for this frame.
func draw(stage: FcStage) -> void:
	_rounds.begin()
	for shot in stage.world.shots:
		var course := _place(shot, stage)
		if course.look.is_solid():
			_draw_solid(shot, course, FcStage.at(FcBody.direction(shot.drawn_heading(stage.blend))), stage)
		elif course.look.kind == FcShotLook.Kind.ORB:
			_draw_orb(shot, course, stage)
		else:
			_draw_streak(shot, course, stage)
	_rounds.finish()
	for id: int in _courses.keys():
		if stage.now - _courses[id].seen > REMEMBERED:
			_courses.erase(id)
	_beams.draw(self, stage)


func _place(shot: FcShotState, stage: FcStage) -> FcCourse:
	var place := shot.drawn_position(stage.blend)
	var course: FcCourse = _courses.get(shot.id)
	if not course:
		course = _launch(shot, place, stage)
		_courses[shot.id] = course
	var target: FcActorView = stage.views.get(shot.target)
	if target:
		course.lift_to = target.lift
	var done := smoothstep(0.0, 1.0, place.distance_to(course.began) / course.over)
	course.lift = lerpf(course.lift_from, course.lift_to, done)
	place += course.aside * (1.0 - done)
	course.place = place
	course.seen = stage.now
	var at := FcStage.raised(place, course.lift)
	var moved := at - course.at
	var by := moved.length()
	var flown := course.flown
	course.moved = by
	if flown == 0.0 or by > 0.01:
		course.way = moved.normalized() if flown > 0.0 else _way_of(shot)
		course.flown = flown + maxf(by, 0.001)
	course.at = at
	return course


static func _way_of(shot: FcShotState) -> Vector3:
	return FcStage.at(FcBody.direction(shot.heading)) if shot.velocity.length_squared() < 0.01 \
			else FcStage.at(shot.velocity.normalized())


func _launch(shot: FcShotState, place: Vector2, stage: FcStage) -> FcCourse:
	var course := FcCourse.new()
	course.look = look_of(shot.weapon, stage.shop)
	course.began = place
	var owner: FcActorView = stage.views.get(shot.owner)
	var ship := stage.world.actor(shot.owner)
	var target := stage.world.actor(shot.target)
	course.over = clampf(target.position.distance_to(place) * 0.6, 40.0 * FcStage.grain, 260.0) if target else 120.0 * FcStage.grain
	if shot.generation > 0:
		course.lift_from = lift_near(place)         # released by another shot
		course.grown = FcShotLook.grown_by(ship, shot.weapon.shown_size())
	elif owner and ship and shot.age <= FRESH:
		# Both have moved on since it was fired.
		var start := shot.position - shot.velocity * shot.age
		var from := start - (ship.position - ship.velocity * shot.age)
		course.look = look_of(shot.weapon, stage.shop, owner.body.look_at_mount(shot.mount))
		var mount := owner.body.muzzle_of(shot.mount, shot.barrel, from, shot.heading, stage.now)
		var mouth := mount.tip()
		var seen := FcStage.grounded(mouth)
		course.began = start
		course.aside = Vector2(seen.x, seen.z) - start
		course.lift_from = seen.y
		course.grown = FcShotLook.grown_by(ship, ship.mounts[shot.mount].slot.size if shot.mount >= 0 and shot.mount < ship.mounts.size() \
				else shot.weapon.shown_size())
		_flash(shot, course, mouth, owner, FcStage.at(FcBody.direction(shot.heading)), stage)
	elif shot.owner < 0 and shot.age <= FRESH and stage.places:         # fired by a station
		var start := shot.position - shot.velocity * shot.age
		var far := target.position.distance_to(start) if target else shot.velocity.length() * shot.life
		var to := start + FcBody.direction(shot.heading) * far
		var mouth := stage.places.mouth_of(start, to, stage.now)
		course.over = maxf(far, 1.0)    # its turrets can be far from its center, so the shot flies straight from there to the target
		if mouth.is_finite():
			var seen := FcStage.grounded(mouth)
			course.off = mouth - FcStage.at(start)
			course.began = start
			course.aside = Vector2(seen.x, seen.z) - start
			course.lift_from = seen.y
			var scene := FcEffects.FcScene.new()
			scene.at = mouth
			scene.length = 10.0 + minf(course.look.core, 1.0) * 24.0
			scene.along = FcStage.at((to - Vector2(seen.x, seen.z)).normalized())
			scene.colour = course.look.flame if course.look.is_solid() else course.look.colour
			stage.effects.play(&"launch" if course.look.is_solid() else &"muzzle", scene)
	course.lift_to = course.lift_from
	course.at = FcStage.raised(place + course.aside, course.lift_from)
	return course


func _flash(shot: FcShotState, course: FcCourse, mouth: Vector3, owner: FcActorView, way: Vector3, stage: FcStage) -> void:
	var look := course.look
	if shot.weapon.has(&"glows"):
		owner.body.glow_from_firing()
	var scene := owner.scene_at(mouth, minf((4.0 + minf(look.core, 1.0) * 20.0) * course.grown, owner.length * 0.3))
	scene.along = way
	scene.colour = look.flame if look.is_solid() else look.colour
	stage.effects.play(&"launch" if look.is_solid() else &"muzzle", scene)
	if look.is_heavy and shot.from_player:
		stage.camera.kick(clampf(sqrt(look.damage) * 0.035, 0.2, 0.55))


## Draws an energy bolt or a glowing shell.
func _draw_streak(shot: FcShotState, course: FcCourse, stage: FcStage) -> void:
	var look := course.look
	var core := look.core * course.grown
	if not shot.from_player and shot.target == stage.world.player:
		core *= 1.25                # larger only as drawn, not for hits
	core = maxf(core, stage.pixel * 0.65)
	var speed := shot.velocity.length() * FcStage.TICKS
	var fading := clampf(shot.life / 3.0, 0.15, 1.0) if shot.life > 0.0 else 1.0
	# Never longer than the distance it has flown, so that it grows out of the barrel.
	var half := course.way * minf(maxf(speed * look.long, core * 8.0), maxf(course.flown, core * 2.0)) * 0.5
	var number := fmod(shot.id * 0.377, 1.0)
	stage.strokes.add(FcStrokes.Shape.BOLT, course.at - half, half, core * 2.6, Color(look.colour, fading), look.bright, number,
			1.0 if look.kind == FcShotLook.Kind.BOLT else 0.0)
	for i in range(1, look.stream):
		# The other tracers of the burst, behind the one that is the shot.
		var back := speed * (0.024 * i + 0.008 * sin(shot.id * 7.3 + i * 2.9))
		if back < course.flown:
			var side := course.way.cross(Vector3.UP) * sin(shot.id * 3.1 + i * 4.7) * (0.6 + back * 0.028)
			stage.strokes.add(FcStrokes.Shape.BOLT, course.at - half - course.way * back + side, half, core * 2.6,
					Color(look.colour, fading), look.bright, number + i * 0.19)
	var behind := minf(speed * look.wake, course.flown)
	if behind > 4.0 * FcStage.grain:
		stage.strokes.add(FcStrokes.Shape.WAKE, course.at - course.way * behind * 0.5, course.way * behind * 0.5,
				1.6 * FcStage.grain + core * 2.0, Color(look.colour, fading), 2.4, course.flown, number)
	if look.damage > 25.0:
		stage.lights.glow(course.at, 20.0 * FcStage.grain + core * 9.0, 0.03 + 0.025 * core, look.colour)


## Draws a ball of plasma with a tail.
func _draw_orb(shot: FcShotState, course: FcCourse, stage: FcStage) -> void:
	var look := course.look
	var fading := clampf(shot.life / 3.0, 0.15, 1.0) if shot.life > 0.0 else 1.0
	var tone := Color(look.colour, fading)
	var heart := look.core * course.grown * (0.9 + 0.12 * sin(stage.now * 31.0 + shot.id))
	var half := course.way * minf(heart * 1.6, maxf(course.flown, heart) * 0.5)
	stage.strokes.add(FcStrokes.Shape.BOLT, course.at - half * 0.4, half, heart * 1.7, tone, 3.4, 0.0, 1.0)
	FcLightning.crawl(course.at, heart * 1.5, tone, shot.id, stage)
	var behind := minf(shot.velocity.length() * FcStage.TICKS * 0.12, course.flown)
	if behind > 3.0:
		stage.strokes.add(FcStrokes.Shape.WAKE, course.at - course.way * behind * 0.5, course.way * behind * 0.5,
				heart * 1.5, tone, 2.6, course.flown, fmod(shot.id * 0.377, 1.0))
	stage.lights.glow(course.at, 24.0 + heart * 12.0, 0.08, look.colour)


func _draw_solid(shot: FcShotState, course: FcCourse, ahead: Vector3, stage: FcStage) -> void:
	var look := course.look
	if look.has_motor() and course.way.dot(ahead) > 0.5:
		ahead = course.way
	var roll := stage.now * (5.0 if look.kind == FcShotLook.Kind.ROCKET else 1.2 if look.has_motor() else 0.8) + shot.id
	var size := look.size * course.grown
	if look.has_motor():
		size = minf(size, maxf(look.size, course.flown * 2.0))       # a large one also grows out of its launcher
	_rounds.add(look.kind, course.at, ahead, roll, size)
	if look.kind == FcShotLook.Kind.MINE:
		var beat := maxf(sin(stage.now * 5.0 + shot.id), 0.0)
		stage.lights.glow(course.at, 24.0, 0.10 * beat, Color(1.0, 0.25, 0.08))
		return
	if not look.has_motor():
		return
	var tail := course.at - ahead * size * 0.5
	var push := clampf(shot.age / 5.0, 0.2, 1.0)
	stage.strokes.add(FcStrokes.Shape.LAMP, tail, Vector3.ZERO, size * 0.20, look.flame, 2.4 * push)
	stage.lights.glow(tail - ahead * 4.0, 24.0 + size, 0.13 * push, look.flame)
	if stage.seconds > 0.0:
		# Each piece of the trail runs from the last position of the engine to this one, so there are no gaps.
		# Neighboring pieces overlap and fade there.
		var laid := tail - course.tail
		if course.tail != Vector3.ZERO and laid.length_squared() > 0.0001:
			stage.effects.smoke.add(FcMotes.Smoke.TRAIL, stage.now, look.smoke_life, tail - laid * 0.5, laid.normalized() * 6.0,
					Vector2(size * 0.09, size * look.smoke_wide), look.smoke, 3.0, 0.0, laid.length() * -1.3 / 6.0, stage.seconds * 0.65)
		course.tail = tail
		if look.kind == FcShotLook.Kind.ROCKET and randf() < stage.seconds * 40.0 * stage.effects.share:
			stage.effects.fire.add(FcMotes.Fire.SPARK, stage.now, randf_range(0.15, 0.4), tail, ahead * randf_range(20.0, 90.0)
					+ Vector3(randf_range(-1.0, 1.0), randf_range(-0.5, 1.0), randf_range(-1.0, 1.0)) * 26.0,
					Vector2(0.25, 0.12), look.flame, 4.0, 2.0, 0.03)
