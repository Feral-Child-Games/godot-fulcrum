class_name FcEnding
extends RefCounted
## Draws how a ship blows up: the time while it breaks up, and then the explosion. The
## [enum FcWorldRecords.FcExplosion.Nature] in the campaign chooses one of the
## [code]explosions[/code] in [code]look.json[/code].

const LARGE := 55.0                 ## Length in units above which a ship gets the explosion for large ships.
## Ticks for which a failing reactor goes dark at the end, or a quarter of the time if that is less.
const BREATH := 9.0
## Ticks between two pulses of its light at first. At the end it pulses 4 times as fast.
const BEAT := 11.0
const HEART := 13.0                 ## Ticks between two pulses of the light of an organic ship.
const VENTS := 5                    ## Number of places at which light breaks out of the hull, one after another.

var colour := Color.WHITE           ## Color of the explosion, in linear space.
## Color of the light that leaks from the ship when it is damaged, in linear space. Alpha is 0 for a
## ship that burns.
var leaks := Color(0, 0, 0, 0)

var cracks := 1.0                   ## Share of the cracks in the hull from which that light shines.
var clenches := false               ## If [code]true[/code], the ship closes its arms as it dies.

var _looks: Dictionary
var done := 0.0                     ## Share of the time to break up that has passed, from 0 to 1.

var _fuse := 0.0                    ## Ticks that the ship takes to break up.
var _next := 0.0                    ## Time of the next small explosion.
var _beat := 0.0                    ## Number of pulses so far.
var _hatches := 0                   ## Number of small explosions so far.

var fires := 1.0                    ## Multiplies the fires, or the light that leaks out.


func _init(how: FcWorldRecords.FcExplosion) -> void:
	_looks = looks_of(how)
	colour = FcStage.linear(how.color if how and how.color != FcWorldRecords.FcExplosion.NO_COLOR else Color(_looks["color"]))
	cracks = _looks.get("cracks", 1.0)
	clenches = _looks.has("clench")
	if _looks.has("leaks"):
		leaks = FcStage.linear(Color(_looks["leaks"]))


## Returns the entry of [code]look.json[/code] for an explosion. For [code]null[/code] it is that of
## [code]fire[/code].
static func looks_of(how: FcWorldRecords.FcExplosion) -> Dictionary:
	return FcViewLook.section("explosions")[String(FcWorldRecords.FcExplosion.Nature.keys()[maxi(how.nature, 0) if how else 0]).to_lower()]


## Plays the explosion of a ship.
func blow(effects: FcEffects, scene: FcEffects.FcScene) -> void:
	if not scene.hull or scene.hull.body.is_built():    # a ship without a metal hull keeps its own color
		scene.colour = colour
	effects.play(StringName(_looks["large" if scene.length > LARGE else "small"]), scene)


## Plays the explosion of a shot, without a ship.
func burst(effects: FcEffects, scene: FcEffects.FcScene) -> void:
	scene.colour = colour
	effects.play(StringName(_looks["burst"]), scene)


## Returns for how many seconds the lamps of a ship at [param place] go out.
func darkens_for(place: Vector3, scene: FcEffects.FcScene) -> float:
	var far := Vector2(place.x - scene.at.x, place.z - scene.at.z).length() / scene.length
	return _looks.get("darkens", 0.0) * clampf(1.4 - far, 0.0, 1.0)


## Draws a ship that is breaking up, for this frame.
func burn(ship: FcActor, view: FcActorView, stage: FcStage) -> void:
	var left := ship.dying
	_fuse = maxf(_fuse, left)
	done = 1.0 - left / _fuse
	if _looks.has("wane"):
		_wane(view, stage)
	elif clenches:
		_clench(view, stage)
	elif _looks.has("strain"):
		_strain(left, view, stage)
	elif _looks.has("vent"):
		_beat_out(left, view, stage)
	else:
		_cook(left, view, stage)


## Draws small explosions that come faster and faster, then a short pause.
func _cook(left: float, view: FcActorView, stage: FcStage) -> void:
	var hush := left < 3.9 and _fuse > 12.0
	view.show_heat(lerpf(0.06, 0.46, done) * (0.5 if hush else 1.0))
	if hush or stage.now < _next:
		return
	var pace: Array = _looks.get("pace", [0.24, 0.05])
	_next = stage.now + lerpf(pace[0], pace[1], done) * randf_range(0.6, 1.4)
	var spot := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * 0.9        # across the hull, along it
	if _looks.has("pace"):          # from both ends toward the middle, on both sides
		_hatches += 1
		spot = Vector2(0.24 if _hatches % 4 < 2 else -0.24, lerpf(0.82, 0.12, done) * (1.0 if _hatches % 2 else -1.0))
	var scene := view.scene_at(view.body.global_transform * view.body.spot_at(spot.length(), spot.angle()), view.length)
	if _looks.has("pace"):
		scene.along = view.body.global_basis.x.normalized() * signf(spot.x)
	scene.colour = colour
	scene.strength = lerpf(0.7, 1.15, done)
	stage.effects.play(StringName(_looks["fuse"]), scene)


## Draws light that pulses in the seams of the hull, faster and brighter, and breaks out in one
## place after another. Before the explosion everything goes dark for a moment.
func _beat_out(left: float, view: FcActorView, stage: FcStage) -> void:
	var alive := smoothstep(0.0, 1.0, clampf(left / minf(BREATH, _fuse * 0.25) - 0.3, 0.0, 1.0))
	_beat += stage.seconds * FcStage.TICKS / BEAT * lerpf(1.0, 4.0, done * done)
	var swell := 0.5 - 0.5 * cos(_beat * TAU)
	var glow := lerpf(0.10, 0.62, done) * lerpf(0.45, 1.0, swell) * smoothstep(0.0, 0.08, done) * alive
	view.show_heat(-glow)
	stage.lights.glow(view.position, 30.0 + view.length * 1.1, 0.34 * glow, colour)
	for i in VENTS:
		var open := smoothstep(0.0, 0.10, done - 0.12 - 0.15 * i) * alive
		if open <= 0.0:
			continue
		var at := view.body.spot_at(0.62, (i * 0.38 + 0.07) * TAU + view.id)
		var out := (view.body.global_basis * (at * Vector3(1.6, 0.5, 1.0)).normalized()) * view.length * (0.20 + 0.32 * open) * lerpf(0.85, 1.0, swell)
		at = view.body.global_transform * at
		stage.strokes.add(FcStrokes.Shape.PLUME, at + out, out, out.length() * 0.62, colour, 5.0 * lerpf(0.6, 1.0, swell), open, i * 0.23)
		if stage.seconds > 0.0 and randf() < stage.seconds * 9.0:
			var scene := view.scene_at(at, view.length)
			scene.along = out.normalized()
			scene.colour = colour
			stage.effects.play(StringName(_looks["vent"]), scene)


## Draws a ship that folds in on itself: its fires go out, and light gathers in its middle.
func _clench(view: FcActorView, stage: FcStage) -> void:
	fires = 1.0 - done
	view.show_heat(-0.30 * done, leaks)
	var eye := view.body.global_transform * view.body.model.eye()
	stage.strokes.add(FcStrokes.Shape.LAMP, eye, Vector3.ZERO, view.length * lerpf(0.06, 0.16, done), leaks, 3.0 * done)
	stage.lights.glow(eye, 20.0 + view.length, 0.25 * done, leaks)


## Draws light that presses out through the seams and cracks of the hull, brighter and brighter
## until the explosion, with small explosions in between.
func _strain(left: float, view: FcActorView, stage: FcStage) -> void:
	fires = 1.0 + 1.3 * done * done
	_beat += stage.seconds * lerpf(9.0, 34.0, done)
	var glow := lerpf(0.40, 0.95, done * done) * (0.92 + 0.08 * sin(_beat) * sin(_beat * 0.37 + 1.0))
	view.show_heat(-glow, leaks)
	stage.lights.glow(view.position, 30.0 + view.length * 1.1, 0.30 * glow, leaks)
	if stage.now < _next or left < 2.0:
		return
	_next = stage.now + lerpf(0.26, 0.06, done) * randf_range(0.7, 1.3)
	_hatches += 1
	var scene := view.scene_at(view.body.global_transform * view.body.spot_at(randf_range(0.25, 0.7), _hatches * 2.4 + view.id), view.length)
	scene.colour = colour
	scene.strength = lerpf(0.7, 1.2, done)
	stage.effects.play(StringName(_looks["strain"]), scene)


## Draws an organic ship that dies: its light pulses more and more slowly and weakly, its fires go
## out, and a wound opens at each pulse.
func _wane(view: FcActorView, stage: FcStage) -> void:
	fires = clampf(1.0 - done * 3.0, 0.0, 1.0)
	var before := floorf(_beat)
	_beat += stage.seconds * FcStage.TICKS / HEART * lerpf(1.6, 0.55, done)
	var at := fmod(_beat, 1.0)          # it brightens quickly and fades slowly
	var glow := smoothstep(0.0, 0.16, at) * (1.0 - smoothstep(0.16, 1.0, at)) * lerpf(0.52, 0.24, done) * smoothstep(0.0, 0.05, done)
	view.show_heat(-glow - 0.02 * done, colour)
	stage.lights.glow(view.position, 24.0 + view.length, 0.16 * glow, colour)
	if floorf(_beat) > before:
		_hatches += 1
		var scene := view.scene_at(view.body.global_transform * view.body.spot_at(0.55, _hatches * 2.4 + view.id), view.length)
		scene.colour = colour
		stage.effects.play(StringName(_looks["wane"]), scene)
