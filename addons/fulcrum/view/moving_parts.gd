class_name FcMovingParts
extends RefCounted
## The parts of a ship's or station's model that move, such as turning rings, folding arms and
## blinking lamps.
##
## A part is a mesh node named [code]part_...[/code], or one with [code]move[/code] or
## [code]light[/code] in its extras. It is drawn as a node of its own beside the hull. [FcPartMove]
## combines what the model and the [code]moves[/code] of the campaign entry say about it. The shader
## moves it, so a part costs nothing here until its movement changes.
##
## The simulation does not know where a part is. Weapons mounted on a part hang from
## [method holder].

const TURN := FcPartMove.TURN
const SLIDE := FcPartMove.SLIDE
const GROW := FcPartMove.GROW
## How a part moves: without end, back and forth, to a place where it stays, or back and forth
## irregularly. The shader gets the sum of this and [constant TURN], [constant SLIDE] or
## [constant GROW].
enum { RUNS = 10, SWAYS = 20, GOES = 30, WANDERS = 40 }

## What a ship or station can be doing, as bits for [method live].
const DOING: Dictionary[StringName, int] = {&"landing": 1, &"jump": 2, &"thrust": 4, &"fire": 8, &"open": 16, &"cloak": 32, &"dying": 64}
## What can add an offset to a part ([code]leans[/code]): the keys of [constant DOING] and the way
## the ship flies.
const LEANS: Array[StringName] = [&"landing", &"jump", &"thrust", &"fire", &"open", &"cloak", &"dying", &"speed", &"turn", &"port", &"starboard", &"brake"]
const OVERSHOOTS := 0.72            ## Damping of a part that follows an offset. At 1 it does not overshoot.
const SMALLEST := 2.0               ## Size in pixels below which a part is not drawn.
## Speed of a part that slows down when the ship is disabled, as a share of its normal speed.
const SLOW := 0.2
## Range for how far a part sags when the ship is disabled, as a share of its movement.
const LIMP := Vector2(0.15, 0.5)
const SAGS_FOR := 5.0               ## Seconds in which it sags.
## Offset of a part while the ship is dying, as a multiple of its offset for [code]cloak[/code], if
## it has none for [code]dying[/code].
const CLENCHES := 2.5
const CLENCHES_IN := 0.30           ## Seconds in which a part follows its offset while the ship is dying.


## A moving part, as read from the model.
class FcPart:
	var name := ""
	var mesh: Mesh
	var place: Transform3D          ## Transform in the model. The scale is already in the mesh.
	var extras := {}                ## The extras of its node.
	var on := ""                    ## Name of the part it rides on, or empty.
	## If [code]true[/code], it is nearly as long as the hull and breaks up with it. Other parts
	## come off in one piece.
	var is_large := false


## A part of a ship and its movement now.
class FcMover:
	var node: MeshInstance3D
	## [constant TURN], [constant SLIDE], [constant GROW], or 0 if it does not move.
	var what := 0
	var axis := Vector3.UP
	var full := 0.0                 ## How far it moves: radians, units or a share of its size.
	var seconds := 2.0              ## Seconds for one cycle, or to get there.
	var phase := 0.0                ## Where in its cycle it starts, in cycles.
	## The bits of [constant DOING] that move it, or 0 if it moves by itself.
	var states := 0
	var is_random := false
	var pause := Vector2(4.0, 12.0) ## Shortest and longest pause between two random moves, in seconds.
	## What it does when the ship is disabled: [code]stop[/code], [code]slow[/code],
	## [code]sag[/code] or [code]run[/code].
	var disabled := &"stop"
	var leans := PackedFloat32Array() ## Its offsets, in the unit of [member full].
	var leans_to := PackedInt32Array() ## For each offset, the index of its cause in [constant LEANS].
	var settles := 0.6              ## Seconds in which it follows a change of its offset.
	## Seconds it keeps an offset after the cause has ended (x), and seconds to return (y). With 0
	## it returns in [member settles].
	var lingers := Vector2.ZERO
	## For each offset, the time until which it is kept. [code]INF[/code] while its cause lasts.
	var until := PackedFloat32Array()
	## When it breaks off, as a share of the time in which the ship breaks up. [code]INF[/code] for
	## never.
	var falls := INF
	var lean := 0.0                 ## The sum of its offsets now.
	var drift := 0.0                ## Rate of change of [member lean], per second.
	var stir := 0.0                 ## Strength of the strongest cause now, from 0 to 1.
	var told := 0.0                 ## The value of [member lean] that the shader has.
	var lights := Vector4.ZERO      ## The value of [code]light_by[/code] that the shader has.
	## Seconds from one light to the next at rest (x) and with its offsets at their fullest (y). 0
	## if that does not change.
	var beats := Vector2.ZERO
	## If [code]true[/code], it is at the far end of its movement or on the way there.
	var is_out := false
	var wakes := INF                ## Time of the next random move.
	## How it moves now: [constant RUNS], [constant SWAYS], [constant GOES] or [constant WANDERS].
	var how := 0
	var by := Vector4.ZERO          ## The value of [code]move_by[/code] in the shader, without the offset.
	## For an endless turn: seconds to reach full speed (x) and to run down (y).
	var gathers := Vector2.ZERO
	var way: FcPartMove             ## How the campaign and the model say it moves.
	var riders: Array[int] = []     ## Indices in [member _movers] of the parts that ride on it.
	## Index in [member _movers] of the part it rides on, or -1. An index, because two objects that
	## hold each other are never freed.
	var above := -1
	var holder: Node3D              ## The node from which the weapons on it hang, or [code]null[/code].


var nodes: Array[MeshInstance3D] = [] ## The node of each part, in the order of the parts in the model.
var _names: Array = []              ## The names of the parts, in the same order.

var _movers: Array[FcMover] = []
var _heeds := 0                     ## The bits of [constant DOING] that move at least one part.
var _doing := -1
var _is_dead := false
var _wakes := INF
var _last := 0.0                    ## Time at which the offsets were last updated.
var _drawn_at := 0.0                ## Time of the last frame.
var _flew := Vector3.ZERO           ## How the ship flew when the offsets were last updated.
var _did := -1
var _leans := false                 ## If [code]true[/code], at least one part has offsets.
var _is_settled := false            ## If [code]true[/code], no offset is changing.
## Random start time, so that ships of the same type do not move in step.
var _own := randf() * 1000.0
var _tips: Dictionary[Mesh, PackedVector3Array] = {}
## Parts whose exhaust is still to be added, by index, and the id of the exhaust.
var _lets_out: Dictionary[int, StringName] = {}


## Creates the parts of a model as children of [param into]. [param said] is the [code]moves[/code]
## of the campaign entry and [param length] the length of the ship in units. Returns
## [code]null[/code] if there are no parts.
static func of(parts: Array[FcPart], said: Dictionary, length: float, into: Node3D) -> FcMovingParts:
	if parts.is_empty():
		return null
	var made := FcMovingParts.new()
	for part in parts:
		made._add(part, FcPartMove.of(part.name, part.extras, part.on, said, length), into, length)
	for mover in made._movers:
		made._mount(mover, parts)
	return made


## Replaces the meshes by those of a more detailed model, without interrupting the movement. Returns
## [code]false[/code] and changes nothing if that model has different parts.
func take(parts: Array[FcPart]) -> bool:
	if parts.map(func(part: FcPart) -> String: return part.name) != _names:
		return false
	for i in parts.size():
		nodes[i].mesh = parts[i].mesh
	return true


## Links a part to the one it rides on, and to the one that carries that. A longer chain is ignored.
func _mount(mover: FcMover, parts: Array[FcPart]) -> void:
	var carrier := mover
	for step in 2:
		var found := -1
		for i in parts.size():
			if parts[i].name == carrier.way.on and _movers[i] != mover:
				found = i
		if found < 0:
			return
		carrier = _movers[found]
		if step == 0:
			carrier.riders.append(_movers.find(mover))
			mover.above = found
		var far := mover.node.position.distance_to(carrier.node.position) + mover.node.mesh.get_aabb().size.length()
		mover.node.extra_cull_margin += absf(carrier.full) if carrier.what == SLIDE else 2.0 * far


func _add(part: FcPart, way: FcPartMove, into: Node3D, length: float) -> void:
	var words := way.words
	var node := MeshInstance3D.new()
	node.mesh = part.mesh
	node.transform = part.place
	node.name = part.name
	_names.append(part.name)
	into.add_child(node)
	nodes.append(node)
	var reach := part.mesh.get_aabb().size.length()
	node.visibility_range_end = maxf(reach, 0.5) * FcViewCamera.SCREEN_HEIGHT * 0.5 / tan(deg_to_rad(12.0)) / SMALLEST
	var mover := FcMover.new()
	mover.node = node
	mover.way = way
	mover.seconds = maxf(float(words.get("seconds", 2.0)), 0.05)
	mover.phase = float(words.get("phase", 0.0))
	mover.disabled = StringName(words.get("disabled", "stop"))
	for word: String in way.when():
		mover.is_random = mover.is_random or word == "random"
		mover.states |= DOING.get(StringName(word), 0)
	var pause: Array = words.get("pause", [4.0, 12.0])
	mover.pause = Vector2(pause[0], pause[1])
	var gathers: Array = words.get("gathers", [0.0, 0.0])
	mover.gathers = Vector2(gathers[0], gathers[1])
	if way.what > 0:
		mover.what = way.what
		mover.axis = way.axis
		mover.full = way.full
		node.extra_cull_margin = absf(mover.full) if mover.what == SLIDE else reach * (absf(mover.full) if mover.what == GROW else 1.0)
	if way.leans:
		mover.settles = maxf(float(words.get("settles", 0.6)), 0.05)
		var lingers: Array = words.get("lingers", [0.0, 0.0])
		mover.lingers = Vector2(lingers[0], lingers[1])
		for i in LEANS.size():
			var far: float = way.leans.get(LEANS[i], way.leans.get(&"cloak", 0.0) * CLENCHES if LEANS[i] == &"dying" else 0.0)
			if far != 0.0:
				mover.leans.append(far)
				_leans = true
				mover.leans_to.append(i)
				mover.until.append(-INF)
	mover.falls = INF if part.is_large else float(words.get("falls", INF))
	_light(mover, words, length)
	if words.has("exhaust"):
		_lets_out[_movers.size()] = StringName(str(words["exhaust"]))
	_heeds |= mover.states
	_movers.append(mover)


## Adds the exhausts of parts that have one, each as wide as its part. Used for stations and
## planets.
func let_out(campaign: FcCampaignDb, length: float) -> void:
	for i in _lets_out:
		var look := FcExhaustRecord.named(campaign, _lets_out[i])
		if look and look.nature not in [FcExhaustRecord.Nature.NONE, FcExhaustRecord.Nature.AURA]:
			var box := nodes[i].mesh.get_aabb()
			var nozzle := FcJets.FcNozzle.new()
			nozzle.at = Vector3(box.get_center().x, box.get_center().y, box.position.z)
			nozzle.radius = maxf(box.size.x, box.size.y) * 0.5
			nozzle.look = look
			var jets := FcJets.new([nozzle] as Array[FcJets.FcNozzle], length)
			nodes[i].add_child(jets)
			jets.burn(1.0, 0.0, 0.0, fmod(i * 0.37, 1.0))
	_lets_out.clear()


func _light(mover: FcMover, words: Dictionary, length: float) -> void:
	var seconds := maxf(float(words.get("light_seconds", mover.seconds)), 0.05)
	match StringName(words.get("light", "")):
		&"blink":
			mover.lights = Vector4(1.0, seconds, mover.phase, words.get("light_share", 0.15))
		&"pulse":
			mover.lights = Vector4(2.0, seconds, mover.phase, words.get("light_share", 0.7))
		&"follow":
			mover.lights = Vector4(3.0, words.get("light_shut", 0.3), words.get("light_open", 2.5), mover.full)
		&"run":
			var apart := maxf(float(words.get("light_share", 0.5)), 0.02) * length
			mover.lights = Vector4(4.0, seconds, mover.phase + _own + mover.node.position.z / apart, 1.0 / apart)
		&"signal":
			var box := mover.node.mesh.get_aabb()
			var far := box.end.z if box.end.z > -box.position.z else box.position.z
			mover.lights = Vector4(5.0 + float(words.get("light_share", 0.25)), seconds, mover.phase + _own, 1.0 / far)
		_:
			return
	if mover.leans and words.has("light_stirred"):
		mover.beats = Vector2(seconds, maxf(float(words["light_stirred"]), 0.05))
	mover.node.set_instance_shader_parameter(&"light_by", mover.lights)


## Changes the time between two lights of a part without a jump in their cycle.
func _beat(mover: FcMover, now: float) -> void:
	var seconds := 1.0 / lerpf(1.0 / mover.beats.x, 1.0 / mover.beats.y, mover.stir)
	if absf(seconds - mover.lights.y) < 0.01 * seconds:
		return
	mover.lights.z = fposmod(now / mover.lights.y + mover.lights.z - now / seconds, 1000.0)
	mover.lights.y = seconds
	mover.node.set_instance_shader_parameter(&"light_by", mover.lights)


## Hides the parts that break off now, with the parts and weapons on them. [param done], from 0 to
## 1, is the share of the time in which the ship breaks up. Returns the transform of each on the
## model, by its index in [member nodes].
func fall(done: float, now: float) -> Dictionary[int, Transform3D]:
	var fallen: Dictionary[int, Transform3D] = {}
	for i in _movers.size():
		if nodes[i].visible and _lets_go(_movers[i], done):
			fallen[i] = _gone(_movers[i], func(each: FcMover) -> float: return _now_at(each, now) + each.lean) * nodes[i].transform
	for i in fallen:
		nodes[i].visible = false
		if _movers[i].holder:
			_movers[i].holder.visible = false
	return fallen


## Returns the transform on the model that a part had in the last frame. [param number] is its index
## in [member nodes].
func stood(number: int) -> Transform3D:
	return _gone(_movers[number], func(each: FcMover) -> float: return _now_at(each, _drawn_at) + each.lean) * nodes[number].transform


func _lets_go(mover: FcMover, done: float) -> bool:
	for step in 3:
		if mover.falls <= done:
			return true
		if mover.above < 0:
			return false
		mover = _movers[mover.above]
	return false


## Returns the height of the highest point that the parts reach, above the origin of the model. It
## counts the far end of a [code]swing[/code].
static func top_of(parts: Array[FcPart]) -> float:
	var highest := 0.0
	for part in parts:
		var box := part.mesh.get_aabb()
		highest = maxf(highest, (part.place * box).end.y)
		if part.extras.get("move", "") == "swing":
			var axis: Array = part.extras.get("axis", [1.0, 0.0, 0.0])
			var turned := Basis(Vector3(axis[0], axis[1], axis[2]).normalized(), deg_to_rad(part.extras.get("by", 0.0)))
			highest = maxf(highest, (part.place * Transform3D(turned, Vector3.ZERO) * box).end.y)
	return highest


## Returns the node from which the weapons on a part hang, or [code]null[/code] if there is no such
## part. It is at the origin while the part is where the simulation assumes it to be in a fight; see
## [method FcPartMove.in_a_fight].
func holder(part: StringName) -> Node3D:
	for mover in _movers:
		if mover.node.name == part:
			if not mover.holder:
				mover.holder = Node3D.new()
				mover.node.get_parent().add_child(mover.holder)
			return mover.holder
	return null


## Returns points on the model that the parts reach during their movement: the corners of their
## bounding boxes, about every [param step] units of a slide, or every 30 degrees of a full turn.
func reaches(step: float) -> PackedVector3Array:
	var all := PackedVector3Array()
	for mover in _movers:
		var above := _movers[mover.above] if mover.above >= 0 else null
		var box := mover.node.mesh.get_aabb()
		for carried: Transform3D in _poses(above, step):
			var carrier := above.node.transform * carried * above.node.transform.affine_inverse() if above else Transform3D.IDENTITY
			for pose: Transform3D in _poses(mover, step):
				for i in 8:
					all.append(carrier * mover.node.transform * pose * box.get_endpoint(i))
	return all


static func _poses(mover: FcMover, step: float) -> Array[Transform3D]:
	var all: Array[Transform3D] = [Transform3D.IDENTITY]
	if mover and mover.what == SLIDE:
		for i in ceili(absf(mover.full) / step):
			all.append(Transform3D(Basis.IDENTITY, mover.axis * mover.full * (i + 1.0) / ceilf(absf(mover.full) / step)))
	elif mover and mover.what == TURN:
		for i in 11:
			all.append(Transform3D(Basis(mover.axis.normalized(), TAU * (i + 1.0) / 12.0), Vector3.ZERO))
	return all


## Returns [code]true[/code] if the part that comes out to fire is more than half way out.
func is_out() -> bool:
	for mover in _movers:
		if mover.way.comes_out():
			var fights: float = mover.way.leans.get(&"fire", 0.0)
			return mover.lean / fights > 0.5 if fights else mover.is_out
	return false


## Returns how a part has moved from its rest position, with the parts it rides on. [param by]
## returns how far each of them has moved.
func _gone(mover: FcMover, by: Callable) -> Transform3D:
	var all := Transform3D.IDENTITY
	for step in 3:
		if mover:
			all = mover.way.carry(mover.node.transform, by.call(mover)) * all
			mover = _movers[mover.above] if mover.above >= 0 else null
	return all


## Returns the outer ends of all parts that turn during one of the [constant DOING] bits in
## [param doing], as positions on the model. There are two for each part, such as the tips of a
## gate's arms.
func ends(doing: int, now: float) -> PackedVector3Array:
	var found := PackedVector3Array()
	for mover in _movers:
		if mover.states & doing and mover.what == TURN:
			var stands := _gone(mover, func(each: FcMover) -> float: return _now_at(each, now) + each.lean) * mover.node.transform
			for tip in _tips_of(mover.node.mesh):
				found.append(stands * tip)
	return found


## Returns the point of a mesh that is farthest from its origin, and the one farthest from that
## among those about as far out. The result is kept for each mesh.
func _tips_of(mesh: Mesh) -> PackedVector3Array:
	if not _tips.has(mesh):
		var points := mesh.get_faces()
		var tips := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
		for point in points:
			if point.length_squared() > tips[0].length_squared():
				tips[0] = point
		for point in points:
			if point.length_squared() > tips[0].length_squared() * 0.94 and point.distance_squared_to(tips[0]) > tips[1].distance_squared_to(tips[0]):
				tips[1] = point
		_tips[mesh] = tips
	return _tips[mesh]


## Updates the parts. Call it every frame.
##
## [param doing] holds bits of [constant DOING]. [param flight] is the speed of the ship (x), how
## hard it turns, with port below 0 (y), and how hard it brakes (z), each as a share of what it can
## do. With [param at_once], parts are at their place without moving there.
func live(doing: int, is_dead: bool, now: float, at_once := false, flight := Vector3.ZERO) -> void:
	_drawn_at = now
	if _leans and (not is_dead or doing & DOING[&"dying"]):
		_lean(doing, flight, now, at_once or _doing < 0)
	_set_off(doing, is_dead, now, at_once)
	for mover in _movers:
		if mover.holder:
			mover.holder.transform = _gone(mover, func(each: FcMover) -> float: return _now_at(each, now) + each.lean) \
					* _gone(mover, func(each: FcMover) -> float: return each.way.in_a_fight()).affine_inverse()


## Moves the offset of each part toward the one it should have, like a damped spring.
func _lean(doing: int, flight: Vector3, now: float, at_once: bool) -> void:
	var since := clampf(now - _last, 0.0, 0.1)
	_last = now
	if _is_settled and doing == _did and flight.is_equal_approx(_flew):
		return
	_flew = flight
	_did = doing
	_is_settled = true
	var is_dying := doing & DOING[&"dying"] != 0
	var goes_on := PackedFloat32Array()
	for word in DOING:
		goes_on.append(1.0 if doing & DOING[word] else 0.0)
	goes_on.append_array([flight.x, absf(flight.y), maxf(-flight.y, 0.0), maxf(flight.y, 0.0), flight.z])
	for mover in _movers:
		if mover.leans.is_empty():
			continue
		var wanted := 0.0
		var stir := 0.0
		for i in mover.leans.size():
			var much := goes_on[mover.leans_to[i]]
			if mover.lingers.x > 0.0 and mover.leans_to[i] < DOING.size():
				if much > 0.0:
					mover.until[i] = INF
				elif mover.until[i] == INF:
					mover.until[i] = now + mover.lingers.x
				if much == 0.0 and now < mover.until[i]:
					much = 1.0
					_is_settled = false
			if much > 0.0:
				wanted += mover.leans[i] * much
				stir = maxf(stir, much)
		if at_once:
			mover.lean = wanted
			mover.stir = stir
		else:
			var takes := CLENCHES_IN if is_dying else mover.lingers.y if mover.lingers.y > 0.0 and absf(wanted) < absf(mover.lean) else mover.settles
			var quick := minf(3.0 / takes, 0.5 / maxf(since, 0.001))
			mover.drift += ((wanted - mover.lean) * quick - 2.0 * OVERSHOOTS * mover.drift) * quick * since
			mover.lean += mover.drift * since
			mover.stir = lerpf(mover.stir, stir, 1.0 - exp(-since / mover.settles))
		var least := 0.002 * maxf(absf(mover.full), 0.1)
		if absf(mover.lean - mover.told) > least:
			_tell_place(mover)
		if absf(wanted - mover.lean) > least or absf(mover.drift) > least or absf(stir - mover.stir) > 0.02:
			_is_settled = false
		if mover.beats.x > 0.0:
			_beat(mover, now)


func _set_off(doing: int, is_dead: bool, now: float, at_once: bool) -> void:
	doing &= _heeds
	if doing == _doing and is_dead == _is_dead and now < _wakes:
		return
	var is_first := _doing < 0
	var died := is_dead != _is_dead
	_doing = doing
	_is_dead = is_dead
	_wakes = INF
	for mover in _movers:
		if mover.what > 0:
			if died or is_first:
				_begin(mover, now)
			elif mover.is_random and now >= mover.wakes and not is_dead:
				_wander(mover, now)
			if mover.states and not is_dead:
				var wanted := mover.states & doing != 0
				if wanted != mover.is_out or is_first or died:
					mover.is_out = wanted
					if mover.gathers and mover.way.goes_round():
						_run(mover, wanted, now, at_once or is_first)
					else:
						_go(mover, mover.full if wanted else 0.0, now, at_once or is_first)
		_wakes = minf(_wakes, mover.wakes)


func _begin(mover: FcMover, now: float) -> void:
	if _is_dead:
		mover.wakes = INF
		_fail(mover, now)
	elif mover.is_random:
		mover.wakes = now + randf() * mover.pause.y
		_tell(mover, GOES, Vector4(_now_at(mover, now), _now_at(mover, now), now, 1.0))
	elif mover.states == 0 and mover.way.goes_round():
		if mover.how:
			_run(mover, true, now)
		else:                       # already turning, and not in step with other ships of the type
			_tell(mover, RUNS, Vector4(mover.phase * TAU, mover.full / mover.seconds, now - _own, 0.0))
	elif "wander" in mover.way.when():
		_tell(mover, WANDERS, Vector4(0.0, mover.full, mover.phase + _own, mover.seconds))
	elif mover.states == 0:
		_tell(mover, SWAYS, Vector4(0.0, mover.full, mover.phase, mover.seconds))


## Lets a part stop, slow down or sag when the ship is disabled.
func _fail(mover: FcMover, now: float) -> void:
	var at := _now_at(mover, now)
	match mover.disabled:
		&"run":
			pass
		&"slow" when mover.how == RUNS:
			_tell(mover, RUNS, Vector4(at, mover.full / mover.seconds * SLOW, now, 0.0))
		&"slow" when mover.how == SWAYS:
			var slower := mover.by.w / SLOW
			_tell(mover, SWAYS, Vector4(mover.by.x, mover.by.y, fposmod(now / mover.by.w + mover.by.z, 1.0) - now / slower, slower))
		&"slow" when mover.how == WANDERS:
			var slower := mover.by.w / SLOW
			_tell(mover, WANDERS, Vector4(mover.by.x, mover.by.y, now / mover.by.w + mover.by.z - now / slower, slower))
		&"sag":
			_tell(mover, GOES, Vector4(at, at + mover.full * randf_range(LIMP.x, LIMP.y), now, SAGS_FOR))
		_:
			_run(mover, false, now)


## Speeds up an endless turn, or lets it run down from its present speed.
func _run(mover: FcMover, is_on: bool, now: float, at_once := false) -> void:
	var takes := 0.0 if at_once else mover.gathers.x if is_on else mover.gathers.y
	var rate := mover.full / mover.seconds
	var at := _now_at(mover, now)
	var by := mover.by
	var speed := 0.0 if mover.how != RUNS else 1.0 if by.w == 0.0 else clampf((now - by.z) / by.w, 0.0, 1.0) if by.w > 0.0 else clampf(1.0 + (now - by.z) / by.w, 0.0, 1.0)
	if is_on:
		_tell(mover, RUNS, Vector4(at - rate * speed * speed * takes * 0.5, rate, now - speed * takes, takes))
	elif takes == 0.0 or speed == 0.0:
		_tell(mover, GOES, Vector4(at, at, now, 1.0))
	else:
		_tell(mover, RUNS, Vector4(at - rate * (1.0 - speed * speed) * takes * 0.5, rate, now - (1.0 - speed) * takes, -takes))


## Moves a random part out or back. One that turns all the way around goes on by a random step.
func _wander(mover: FcMover, now: float) -> void:
	mover.is_out = not mover.is_out
	var to := mover.full if mover.is_out else 0.0
	if mover.what == TURN and is_equal_approx(absf(mover.full), TAU):
		to = _now_at(mover, now) + mover.full * randf_range(0.1, 0.5)
	_go(mover, to, now, false)
	mover.wakes = now + mover.seconds + randf_range(mover.pause.x, mover.pause.y) * (0.3 if mover.is_out else 1.0)


func _go(mover: FcMover, to: float, now: float, at_once: bool) -> void:
	_tell(mover, GOES, Vector4(_now_at(mover, now), to, now - (mover.seconds * 2.0 if at_once else -mover.phase * mover.seconds), mover.seconds))


func _tell(mover: FcMover, how: int, by: Vector4) -> void:
	mover.how = how
	mover.by = by
	mover.node.set_instance_shader_parameter(&"move_way", Vector4(mover.axis.x, mover.axis.y, mover.axis.z, how + mover.what))
	for rider in mover.riders:
		_carry(_movers[rider], mover, &"ride")
		for last in _movers[rider].riders:
			_carry(_movers[last], mover, &"ride2")
	_tell_place(mover)


## Tells the shader of a part how the part it rides on moves, relative to its own origin.
static func _carry(rider: FcMover, by: FcMover, which: String) -> void:
	var here := rider.node.transform.affine_inverse()
	var axis := here.basis * by.node.transform.basis * by.axis
	rider.node.set_instance_shader_parameter(which + "_way", Vector4(axis.x, axis.y, axis.z, by.how + by.what))
	rider.node.set_instance_shader_parameter(which + "_at", here * by.node.position)


## Passes how far a part has moved, with its offset, to its own shader and to those of the parts
## that ride on it.
func _tell_place(mover: FcMover) -> void:
	mover.told = mover.lean
	var by := mover.by + Vector4(mover.lean, 0.0 if mover.how == RUNS else mover.lean, 0.0, 0.0)
	mover.node.set_instance_shader_parameter(&"move_by", by)
	for rider in mover.riders:
		_movers[rider].node.set_instance_shader_parameter(&"ride_by", by)
		for last in _movers[rider].riders:
			_movers[last].node.set_instance_shader_parameter(&"ride2_by", by)


## Returns how far a part has moved, without the offset. [code]moved()[/code] in
## [code]moves.gdshaderinc[/code] computes the same.
static func _now_at(mover: FcMover, now: float) -> float:
	var by := mover.by
	match mover.how:
		RUNS:
			var since := now - by.z
			var changes := minf(since, absf(by.w))
			var gained := changes * changes / maxf(2.0 * absf(by.w), 0.0001)
			return fmod(by.x + by.y * (changes - gained if by.w < 0.0 else since - changes + gained), TAU)
		SWAYS:
			return lerpf(by.x, by.y, 0.5 - 0.5 * cos(TAU * fposmod(now / by.w + by.z, 1.0)))
		GOES:
			return lerpf(by.x, by.y, smoothstep(0.0, 1.0, (now - by.z) / by.w))
		WANDERS:
			var t := TAU * (now / by.w + by.z)
			return lerpf(by.x, by.y, 0.5 + 0.27 * sin(t) + 0.14 * sin(t * 0.618034 + 1.9) + 0.09 * sin(t * 1.754878 + 4.1))
	return 0.0
