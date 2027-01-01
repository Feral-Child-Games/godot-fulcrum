class_name FcGateMouth
extends Node3D
## The opening of a gate or wormhole, through which ships come and go. While a ship approaches,
## sparks run around the opening. They jump to its hull when it is near and follow the hull as it
## goes through.
##
## [FcCrossing] calls [method answer] for each ship. [code]gates[/code] in [code]look.json[/code]
## sets how it looks. A wormhole has no ends for sparks and only lights the hull.

const TICKS := FcCampaignRules.TICKS_PER_SECOND ## Ticks in one second.
const BENDS := Vector2i(7, 22)      ## Fewest and most bends of a spark.
const BEND := 5.0                   ## Distance between two bends, in units.
const ON_THIS_SIDE := 1.5           ## How far in front of the opening sparks touch the hull, in units.
const FOLLOWS := 16.0               ## How fast the end of a spark follows the edge of the hull, per second.
const LETS_GO := 0.14               ## Seconds in which a spark goes out when the hull is gone.
const RIM := 12                     ## Number of ends for sparks around a gate without moving parts.


## A spark.
class FcSpark:
	var from := 0                   ## Index of the end where it starts.
	var to := -1                    ## Index of the end that it reaches, or -1 for the hull.
	var turn := 0.0                 ## Where it touches the hull, as in [method FcGateMouth.FcCut.edge].
	var drift := 0.0                ## How fast that changes, in radians per second.
	var born := 0.0
	var lasts := 0.5
	var number := 0.0               ## A random number that gives it a shape of its own.
	var bow := 0.2                  ## How far it bends outward, as a share of its length.
	var strength := 1.0
	var thick := 1.0                ## Multiplies its thickness.
	## Its end on the hull, relative to the middle of the opening. [constant Vector3.INF] before it
	## touches.
	var held := Vector3.INF


## A ship that is close to the opening or goes through it.
class FcCut:
	var view: FcShipView
	## Place on the ship that is nearest to the opening: its distance from the middle, toward the
	## nose, in units.
	var along := 0.0
	var passes := false             ## If [code]true[/code], the ship is in the opening now.

	## Returns the point on the hull, in the world, at an angle around it in radians. 0 is the port
	## side, and [constant @GDScript.PI] the starboard side.
	func edge(turn: float) -> Vector3:
		var side := 1.0 if cos(turn) >= 0.0 else -1.0
		var half := view.model.size.x * 0.5 + 1.0
		var from := Vector3(side * half, 0.0, along)
		var hull := view.model.boundary()
		return view.body.global_transform * (hull.plating(from, Vector3(-side, 0.0, 0.0), half * 0.6 * (1.0 - absf(cos(turn)))) if hull else from * 0.5)

	## Returns the middle of the ship at that place, in the world.
	func middle() -> Vector3:
		return view.position + view.basis.z * along


var way := Vector3.UP               ## Direction in which ships come out, with length 1.
var radius := 50.0                  ## Radius of the opening, in units.
var heat := 0.0                     ## How bright the gate is, from 0 at rest to 1 with a ship in it.

var _look := FcViewLook.section("gates")
var _tone := FcStage.linear(Color(_look["colour"]))
var _noise := FastNoiseLite.new()
var _sparks: Array[FcSpark] = []
var _wanted := 0.0                  ## The [member heat] that it should reach. Set again in each frame.
var _cut: FcCut                     ## The ship at the opening, or [code]null[/code].
var _did_pass := false              ## If [code]true[/code], a ship was in the opening in the last frame.
var _owed := Vector2.ZERO           ## Number of sparks that are due: around the opening (x) and to the hull (y).
var _runs := 0.0                    ## Where around the opening most sparks start, from 0 to 1.
var _order := PackedInt32Array()    ## Indices of the ends in their order around the opening.
var _rim := PackedVector3Array()    ## The ends of a gate without moving parts, relative to its middle.


## [param wide] is the radius in units.
func _init(wide: float) -> void:
	RenderingServer.global_shader_parameter_set(&"fc_mouth_light", Vector3(_tone.r, _tone.g, _tone.b))
	radius = wide
	_noise.frequency = 1.0
	_runs = randf()


## Adds ends for sparks around the edge. For a gate without moving parts.
func give_rim() -> void:
	var side := way.cross(Vector3.FORWARD).normalized() * radius
	for i in RIM:
		_rim.append(side.rotated(way, TAU * (i + randf_range(-0.2, 0.2)) / RIM))


## Returns [code]true[/code] while there is something to draw.
func is_awake() -> bool:
	return heat > 0.001 or _wanted > 0.0 or _cut or _did_pass or not _sparks.is_empty()


## Reacts to a ship that is on its way through. Call it for each of them in every frame, before
## [method draw]. [param ready] is how far the gate has prepared for the ship, from 0 to 1.
func answer(view: FcShipView, ready: float) -> void:
	_wanted = maxf(_wanted, pow(ready, 1.6))
	var half := view.length * 0.5
	var faces := view.basis.z.dot(way)
	var meets := (position - view.position).dot(way) / faces
	var along := clampf(meets, -half, half)
	if absf(meets - along) > radius * float(_look["reaches"]):
		return
	_cut = FcCut.new()
	_cut.view = view
	_cut.passes = meets == along
	_cut.along = clampf(along + signf(faces) * ON_THIS_SIDE, -half + ON_THIS_SIDE, half - ON_THIS_SIDE)


## Draws the sparks and lights for this frame. [param ends] are the ends of the moving parts of the
## gate, in the world. If it is empty, the ends of [method give_rim] are used.
func draw(ends: PackedVector3Array, stage: FcStage) -> void:
	if ends.is_empty():
		ends = Transform3D(Basis.IDENTITY, position) * _rim
	if stage.seconds > 0.0:
		var is_rising := _wanted > heat
		heat = lerpf(heat, _wanted, 1.0 - exp(-stage.seconds * (9.0 if is_rising else 1.0 / float(_look["settles"]))))
		if ends:
			_strike(ends, stage)
	var passes := _cut != null and _cut.passes
	if passes != _did_pass:
		stage.lights.flash(stage.now, position + way * 8.0, Vector3.ZERO, radius * 1.8, _look["light"] * 1.5, _tone, 0.05, 0.05, 0.16)
	for i in range(_sparks.size() - 1, -1, -1):
		var spark := _sparks[i]
		var age := stage.now - spark.born
		if spark.to < 0 and _cut:
			var on_hull := _cut.edge(spark.turn + spark.drift * age) - position
			spark.held = spark.held.lerp(on_hull, 1.0 - exp(-FOLLOWS * stage.seconds)) if spark.held.is_finite() else on_hull
		elif spark.to < 0:              # the hull is out of reach
			spark.lasts = minf(spark.lasts, age + LETS_GO)
		if age > spark.lasts:
			_sparks.remove_at(i)
		elif age >= 0.0:
			_burn(spark, ends[spark.from], position + spark.held if spark.to < 0 else ends[spark.to], stage)
	if heat > 0.01:
		var flicker := 0.8 + 0.35 * _noise.get_noise_2d(stage.now * 7.0, 3.0)
		stage.lights.glow(position + way * radius * 0.15, radius * 1.9, _look["light"] * heat * heat * flicker, _tone)
	if passes:
		_throw(stage)
	_did_pass = passes
	_cut = null
	_wanted = 0.0


## Adds new sparks at random places and times.
func _strike(ends: PackedVector3Array, stage: FcStage) -> void:
	if _order.size() != ends.size():
		_go_round(ends)
	var many := _order.size()
	if _did_pass and not (_cut and _cut.passes):        # the ship is through: one round of sparks behind it
		var first := randi_range(0, many - 1)
		for i in many:
			var last := _add_spark(_order[(first + i) % many], _order[(first + i + 1) % many], stage.now + 0.28 * i / many)
			last.strength = 1.35
	if heat < 0.02:
		return
	var rate: Array = _look["sparks"]
	_owed.x += stage.seconds * lerpf(rate[0], rate[1], heat * heat) * (0.35 if _cut else 1.0)
	var small: Array = _look["small"]
	var grown := clampf(_cut.view.model.size.x / float(small[0]), float(small[1]), 1.0) if _cut else 1.0
	_owed.y += stage.seconds * float(rate[2]) * clampf(0.5 + _cut.view.model.size.x / radius, 0.5, 1.6) * grown if _cut else 0.0
	_runs = fposmod(_runs + stage.seconds * lerpf(0.2, 1.3, heat), 1.0)
	while _owed.x >= 1.0:
		_owed.x -= randf_range(0.4, 1.6)
		var at := int(_runs * many) + randi_range(-2, 2) if randf() < 0.65 else randi_range(0, many - 1)
		_add_spark(_order[posmod(at, many)], _order[posmod(at + 1, many)], stage.now)
	while _owed.y >= 1.0:
		_owed.y -= randf_range(0.4, 1.6)
		var from := randi_range(0, many - 1)
		var out := ends[from] - position
		var spark := _add_spark(from, -1, stage.now)
		spark.turn = acos(clampf(out.normalized().dot(_cut.view.basis.x), -1.0, 1.0)) + randf_range(-0.5, 0.5)
		spark.drift = randf_range(-1.2, 1.2)
		spark.strength = randf_range(0.8, 1.3) * sqrt(grown)
		spark.thick = grown


## Adds a spark that starts at the time [param at]. For [param from] and [param to], see
## [FcGateMouth.FcSpark].
func _add_spark(from: int, to: int, at: float) -> FcSpark:
	var made := FcSpark.new()
	made.from = from
	made.to = to
	made.born = at
	var lasts: Array = _look["lasts"]
	made.lasts = randf_range(lasts[0], lasts[1])
	made.number = randf() * 500.0
	made.bow = float(_look["bow"]) * randf_range(0.2, 1.4)
	made.strength = randf_range(0.6, 1.1)
	if _sparks.size() < int(_look["most"]) or to < 0:
		_sparks.append(made)
	return made


## Sorts the ends by their order around the opening.
func _go_round(ends: PackedVector3Array) -> void:
	var side := way.cross(Vector3.FORWARD).normalized()
	var other := way.cross(side)
	var turns := {}
	for i in ends.size():
		turns[i] = atan2((ends[i] - position).dot(side), (ends[i] - position).dot(other))
	var order := range(ends.size())
	order.sort_custom(func(a: int, b: int) -> bool: return turns[a] < turns[b])
	_order = PackedInt32Array(order)


## Draws a spark. Its shape changes all the time, and its bend grows.
func _burn(spark: FcSpark, from: Vector3, to: Vector3, stage: FcStage) -> void:
	var span := to - from
	var long := span.length()
	if long < 0.5:
		return
	var age := (stage.now - spark.born) / spark.lasts
	var light := smoothstep(0.0, 0.10, age) * (1.0 - smoothstep(0.45, 1.0, age)) * spark.strength \
			* (0.9 + 0.5 * _noise.get_noise_2d(stage.now * 11.0, spark.number))
	if light < 0.02:
		return
	var outward := ((from + to) * 0.5 - position).slide(way).normalized()
	var up := (way + outward * (0.6 if spark.to >= 0 else 0.0)).slide(span / long).normalized()
	var side := up.cross(span / long)
	var many := clampi(roundi(long / BEND), BENDS.x, BENDS.y)
	var strays: float = float(_look["strays"]) * long + 0.7
	var core := maxf(_look["thick"], stage.pixel * 0.6) * spark.thick
	var bright: float = float(_look["bright"]) * light
	var last := from
	for i in range(1, many + 1):
		var t := float(i) / many
		var free := sqrt(sin(PI * t)) if i < many else 0.0
		var u := t * long
		var a := _noise.get_noise_3d(u / 30.0, stage.now * 1.6, spark.number) + 0.45 * _noise.get_noise_3d(u / 9.0, stage.now * 4.0, spark.number + 40.0)
		var b := _noise.get_noise_3d(u / 30.0, stage.now * 1.6, spark.number + 80.0) + 0.45 * _noise.get_noise_3d(u / 9.0, stage.now * 4.0, spark.number + 120.0)
		var next := from + span * t + up * (spark.bow * long * (0.5 + 0.7 * age) * sin(PI * t) + a * strays * free) + side * b * strays * free
		var runs := bright * (1.0 + 0.7 * _noise.get_noise_2d(u / 14.0 - stage.now * 7.0, spark.number))
		_thread(last, next, core, core * 5.0 + 0.8 * spark.thick, runs, stage)
		if i % 2:
			_thread(last, next, 0.0, core * 15.0, runs * 0.06, stage)
		last = next
	stage.strokes.add(FcStrokes.Shape.LAMP, from, Vector3.ZERO, 2.6 + core * 2.0, _tone, 1.6 * light)
	if spark.to < 0:
		stage.lights.glow(to, 16.0 + long * 0.35, 0.22 * light, _tone)


## Draws one straight piece of a spark.
func _thread(from: Vector3, to: Vector3, core: float, wide: float, bright: float, stage: FcStage) -> void:
	var half := (to - from) * 0.5
	var long := half.length()
	if long > 0.05:
		var over := minf(wide * 0.35, long * 0.5)
		stage.strokes.add(FcStrokes.Shape.ARC, from + half, half * (1.0 + over / long), wide, _tone, bright, 2.0 * over / (long + over), core)


## Throws hot sparks off the hull where it goes through the opening.
func _throw(stage: FcStage) -> void:
	var rate := float(_look["crumbs"]) * clampf(_cut.view.model.size.x / 50.0, 0.3, 2.0) * stage.effects.share
	for i in int(rate * stage.seconds + randf()):
		var out := _cut.edge(randf() * TAU)
		stage.effects.fire.add(FcMotes.Fire.SPARK, stage.now, randf_range(0.18, 0.55), out,
				((out - _cut.middle()).normalized() * randf_range(10.0, 55.0) + way * randf_range(15.0, 90.0)), Vector2(0.24, 0.10), _tone.lerp(Color.WHITE, 0.5), 4.0, 1.6, 0.04)
