class_name FcLightning
extends RefCounted
## Draws a beam as lightning. A strike grows toward its target in short steps, with branches at its
## sides. When it arrives it is brightest, lights up again twice, and then breaks apart.
##
## [member FcWeaponRecord.lightning_size] sets how far its bends stray, and
## [member FcWeaponRecord.lightning_density] how close together they are.

const GROWS := 0.20                 ## Share of the duration of a strike after which it arrives.
const OUTLASTS := 1.6               ## When the last part of a strike is gone, relative to its duration.
const STEP := 5.0                   ## Distance between two small bends, in units.
const MOST_BENDS := 64              ## Most small bends of a strike.


## The line of a strike or of one of its branches.
class FcPath:
	## Its bends: along the line (x), to the side (y) and up (z). In units, but for a strike x is a
	## share of its length.
	var bends := PackedVector3Array()
	var bright := PackedFloat32Array() ## Brightness of the piece that ends at each bend.
	var lasts := PackedFloat32Array() ## How long that piece can be seen, from 0 to 1.
	var leaves := 0                 ## For a branch, the bend of the strike where it starts.


## One strike.
class FcStrike:
	var born := 0.0
	var spin := 0.0                 ## How fast it turns around the straight line, in radians per second.
	var again := Vector2.ZERO       ## When it lights up again, as shares of its duration.
	var strength := 1.0
	var has_arrived := false
	var path: FcPath
	var twigs: Array[FcPath] = []
	var at_start: Array[FcPath] = [] ## Branches over the hull that it leaves.
	var at_end: Array[FcPath] = []  ## Branches over the hull that it hits.


var _tone: Color                    ## Color, in linear space.
var _white: Color                   ## Color of the flash where it hits, in linear space.
var _bend := 25.0                   ## Distance between two large bends, in units.
var _strays := 5.0                  ## How far these stray, in units.
var _lasts := 0.1                   ## Duration of a strike, in seconds.
var _twigs := 2                     ## Number of branches of a strike.
var _core := 0.25                   ## Half the thickness of a strike, in units.
var _bright := 4.0
## If [code]true[/code], it is a single strong strike and not a stream of small ones.
var _is_blow := false
var _strikes: Array[FcStrike] = []


## [param tone] is the color in linear space. With [param is_blow], it is a single strong strike and
## not a stream of small ones.
func _init(weapon: FcWeaponRecord, tone: Color, is_blow: bool) -> void:
	_tone = tone / maxf(maxf(tone.r, maxf(tone.g, tone.b)), 0.05)
	_tone.a = 1.0
	_white = FcStage.linear(weapon.beam_color).lerp(Color.WHITE, 0.7)
	_strays = maxf(weapon.lightning_size, 0.8)
	_bend = clampf(200.0 / maxf(weapon.lightning_density, 1.0), 12.0, 70.0)
	_is_blow = is_blow
	_lasts = 0.22 if _is_blow else clampf(0.060 + _strays * 0.0085, 0.07, 0.16)
	_twigs = 7 if _is_blow else clampi(roundi(2.0 + _strays * 0.35), 2, 6)
	_core = clampf(0.13 + weapon.beam_width * 0.04, 0.17, 0.30) * (1.7 if _is_blow else 1.0)
	_bright = 7.0 if _is_blow else 4.6


## Returns [code]true[/code] if it is time for the next strike of a weapon that keeps firing.
func wants_another(now: float) -> bool:
	return _strikes.is_empty() or now - _strikes[-1].born >= _lasts * 0.55


## Draws the strikes for this frame. Returns [code]false[/code] once none is left. [param kept]
## multiplies their light, so that a beam can fade.
func draw(from: Vector3, to: Vector3, kept: float, stage: FcStage) -> bool:
	var length := from.distance_to(to)
	for i in range(_strikes.size() - 1, -1, -1):
		if stage.now - _strikes[i].born > _lasts * OUTLASTS:
			_strikes.remove_at(i)
		elif length > 1.0:
			_draw_strike(_strikes[i], from, to, length, kept, stage)
	return not _strikes.is_empty()


# --- Shape ---

## Starts a strike. With [param bites], there is something at its end that it hits.
func strike(from: Vector3, to: Vector3, bites: bool, now: float) -> void:
	var length := from.distance_to(to)
	var made := FcStrike.new()
	made.born = now
	made.spin = randf_range(-1.0, 1.0) * clampf(_strays * 0.6, 0.0, 6.0)
	made.again = Vector2(randf_range(0.42, 0.62), randf_range(0.75, 1.0))
	made.strength = randf_range(0.75, 1.15)
	var many := clampi(roundi(length / STEP), 8, MOST_BENDS)
	made.path = _wander(many, maxi(roundi(_bend * many / length), 2), _strays * 0.8 + length * 0.010, true)
	for i in many + 1:
		made.path.bends[i].x = clampf((i + randf_range(-0.35, 0.35)) / many, 0.0, 1.0) if i % many else float(i) / many
	for i in _twigs:
		var twig := _wander(randi_range(5, 10), 4, _strays * 0.4 + 0.9, false)
		twig.leaves = randi_range(maxi(many / 10, 1), many * 5 / 6)
		_lay(twig, minf(length * randf_range(0.05, 0.17), 60.0), randf_range(0.5, 1.1), randf() * TAU)
		made.twigs.append(twig)
	var reach := 3.5 + _strays * 0.7 + (5.0 if _is_blow else 0.0)
	for i in 2:
		made.at_start.append(_lay(_wander(5, 2, 0.8, false), reach * randf_range(0.5, 0.9), randf_range(2.0, 5.0), randf() * TAU))
	for i in (4 if _is_blow else 3) if bites else 0:
		made.at_end.append(_lay(_wander(6, 2, 1.0, false), reach * randf_range(0.7, 1.5), randf_range(2.5, 9.0), randf() * TAU))
	_strikes.append(made)


## Returns a line with [param many] pieces: large bends every [param span] pieces, and smaller ones
## on them. With [param is_held], its end is fixed like its start.
static func _wander(many: int, span: int, strays: float, is_held: bool) -> FcPath:
	var made := FcPath.new()
	made.bends.resize(many + 1)
	made.bright.resize(many + 1)
	made.lasts.resize(many + 1)
	while true:
		var last := Vector2.ZERO
		var next := Vector2.ZERO
		for i in many + 1:
			if i % span == 0:
				last = next
				next = Vector2.from_angle(randf() * TAU) * strays * (0.35 + 1.3 * randf() * randf())
			var off := last.lerp(next, float(i % span) / span)
			made.bends[i] += Vector3(0.0, off.x, off.y)
		if span == 1:
			break
		span = maxi(span / 2, 1)
		strays *= 0.58
	var glow := randf()
	for i in many + 1:
		var t := float(i) / many
		var held := minf(minf(t, 1.0 - t) * 7.0, 1.0) if is_held else minf(t * 4.0, 1.0)
		made.bends[i] = made.bends[i] * held
		glow = lerpf(glow, randf(), 0.6)
		made.bright[i] = 0.35 + 1.1 * glow * glow + (0.6 if randf() < 0.12 else 0.0)
		made.lasts[i] = lerpf(made.lasts[maxi(i - 1, 0)], randf(), 0.45)
	return made


## Turns a line into a branch. [param slant] is how steeply it leaves the strike, and [param side]
## on which side of it, in radians.
static func _lay(twig: FcPath, length: float, slant: float, side: float) -> FcPath:
	var way := Vector3(1.0, cos(side) * slant, sin(side) * slant).normalized()
	for i in twig.bends.size():
		twig.bends[i] += way * length * i / (twig.bends.size() - 1.0)
		twig.bright[i] *= 1.0 - 0.8 * i / (twig.bends.size() - 1.0)
	return twig


# --- Drawing ---

## Draws a strike for this frame.
func _draw_strike(strike: FcStrike, from: Vector3, to: Vector3, length: float, kept: float, stage: FcStage) -> void:
	var u := (stage.now - strike.born) / _lasts
	var ahead := (to - from) / length
	var side := ahead.cross(Vector3.UP).normalized()
	var turned := Basis(ahead, side, side.cross(ahead)) * Basis(Vector3.RIGHT, strike.spin * (stage.now - strike.born))
	var light := 0.42
	var reaches := 1.0
	var fading := 0.0
	if u < GROWS:
		reaches = (floorf(u / GROWS * 4.0) + 1.0) * 0.25
	else:
		light = exp((GROWS - u) * 7.0)
		if u > strike.again.x:
			light += 0.65 * exp((strike.again.x - u) * 8.0)
		if u > strike.again.y:
			light += 0.40 * exp((strike.again.y - u) * 8.0)
		fading = (u - GROWS) / (OUTLASTS - GROWS)
	light *= strike.strength * _bright * kept
	var places := PackedVector3Array()
	for bend in strike.path.bends:
		if bend.x > reaches:
			break
		places.append(from + ahead * (bend.x * length) + turned * Vector3(0.0, bend.y, bend.z))
	_burn(strike.path, places, light, fading, 1.0, stage)
	for i in range(0, places.size() - 1, 2):
		var end := mini(i + 2, places.size() - 1)
		_add(places[i], places[end], 0.0, _core * 14.0, light * 0.07 * (1.0 - fading), stage)
	var twigs := light * (0.8 if u < GROWS else 0.6 * exp((GROWS - u) * 5.0))
	for twig in strike.twigs:
		if twig.leaves < places.size():
			_burn(twig, _twig_at(twig, places[twig.leaves], turned), twigs, fading, 0.65, stage)
	for feeler in strike.at_start:
		_burn(feeler, _twig_at(feeler, from, turned), light * 0.6, fading, 0.7, stage)
	if u >= GROWS:
		for feeler in strike.at_end:
			_burn(feeler, _twig_at(feeler, to, turned), light * 0.8, fading, 0.8, stage)
		if not strike.has_arrived:
			strike.has_arrived = true
			_bite(to, -ahead, not strike.at_end.is_empty(), stage)
	# What it touches is lit unevenly, but does not go dark between two strikes.
	var lit := (0.12 + 0.05 * minf(light, 6.0)) * kept
	stage.lights.glow(from, 20.0 + _strays * 1.5, lit * 0.6, _tone)
	if u >= GROWS:
		stage.lights.glow(to, (44.0 if _is_blow else 26.0) + _strays * 2.0, lit, _tone)


## Returns the bends of a branch in the world.
static func _twig_at(twig: FcPath, root: Vector3, turned: Basis) -> PackedVector3Array:
	var places := PackedVector3Array()
	for bend in twig.bends:
		places.append(root + turned * bend)
	return places


## Draws a line. As [param fading] goes from 0 to 1, its pieces disappear one after another.
func _burn(path: FcPath, places: PackedVector3Array, light: float, fading: float, thin: float, stage: FcStage) -> void:
	for i in range(1, places.size()):
		var bright := light * path.bright[i] * smoothstep(fading * 1.1 - 0.35, fading * 1.1 + 0.20, path.lasts[i] + 0.12)
		if bright > 0.05:
			var core := _core * thin * (0.6 + 0.5 * path.bright[i])
			_add(places[i - 1], places[i], core, core * 5.0 + 0.8, bright, stage)


## Draws one straight piece. It overlaps the next one, and both fade there.
func _add(from: Vector3, to: Vector3, core: float, wide: float, bright: float, stage: FcStage) -> void:
	var half := (to - from) * 0.5
	var long := half.length()
	if long < 0.05:
		return
	var over := minf(wide * 0.35, long * 0.5)
	stage.strokes.add(FcStrokes.Shape.ARC, from + half, half * (1.0 + over / long), wide, _tone, bright,
			2.0 * over / (long + over), core)


## Draws the sparks where a strike hits.
func _bite(at: Vector3, back: Vector3, is_hit: bool, stage: FcStage) -> void:
	if not is_hit:
		return
	for i in 9 if _is_blow else 2:
		var way := (back + Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 1.0), randf_range(-1.0, 1.0)) * 1.2).normalized()
		stage.effects.fire.add(FcMotes.Fire.SPARK, stage.now, randf_range(0.10, 0.35), at, way * randf_range(50.0, 240.0),
				Vector2(0.30, 0.12), _tone.lerp(Color.WHITE, 0.6), 5.0, 3.0, 0.03)
	if _is_blow:
		stage.effects.fire.add(FcMotes.Fire.FLASH, stage.now, 0.06, at, Vector3.ZERO, Vector2(4.5, 6.0), _white, 12.0)


## Draws sparks that run over a ball of plasma. They change 15 times a second. [param number] is the
## id of the shot.
static func crawl(at: Vector3, radius: float, tone: Color, number: int, stage: FcStage) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = number * 7919 + int(stage.now * 15.0)
	for i in 3:
		var axis := Vector3(dice.randf_range(-1.0, 1.0), dice.randf_range(-1.0, 1.0), dice.randf_range(-1.0, 1.0)).normalized()
		var arm := axis.cross(Vector3(0.3, 1.0, 0.2)).normalized() * radius
		var last := arm
		for k in 5:
			arm = arm.rotated(axis, dice.randf_range(0.2, 0.6))
			var next := arm * dice.randf_range(0.9, 1.45)
			var half := (next - last) * 0.5
			stage.strokes.add(FcStrokes.Shape.ARC, at + last + half, half * 1.15, radius * 0.45, tone, 4.0 * (1.0 - k * 0.15), 0.25, radius * 0.045)
			last = next
