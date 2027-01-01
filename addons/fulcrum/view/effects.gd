class_name FcEffects
extends Node3D
## Plays the effects that [FcEffectBook] reads, such as explosions, sparks, smoke and flashes. Call
## [method play] to start one.


## Where and on what an effect is played.
class FcScene:
	var at := Vector3.ZERO
	var along := Vector3.FORWARD    ## Main direction, with length 1.
	var velocity := Vector3.ZERO    ## Velocity of what it happens to, in units per second.
	## Length of the ship, asteroid or explosion, in units. It sets the size of the effect.
	var length := 40.0
	var colour := Color.WHITE       ## Color of the weapon or ship, in linear space.
	var strength := 1.0             ## Multiplies sizes and numbers.
	var hull: FcActorView           ## The ship it happens to, or [code]null[/code].
	var turn := Basis.IDENTITY      ## Orientation of the ship, for effects that outlast it.
	## Color of the light that leaks from the ship, in linear space. Alpha is 0 for a ship that
	## burns.
	var burns := Color(0, 0, 0, 0)


## A burning piece that flies off and leaves a trail.
class FcStreamer:
	var at := Vector3.ZERO
	var velocity := Vector3.ZERO
	var born := 0.0
	var life := 1.0
	var size := 2.0
	var smoke := 1.0
	var then := &""                 ## The effect that is played where it ends, or empty.


## Particles of light by their name in [FcEffectBook].
const FIRE: Dictionary[String, int] = {
	"spark": FcMotes.Fire.SPARK, "flash": FcMotes.Fire.FLASH,
	"ember": FcMotes.Fire.EMBER, "glint": FcMotes.Fire.GLINT, "halo": FcMotes.Fire.HALO, "jet": FcMotes.Fire.JET, "flare": FcMotes.Fire.FLARE,
}
## Particles of smoke by their name in [FcEffectBook].
const SMOKE: Dictionary[String, int] = {
	"puff": FcMotes.Smoke.PUFF, "vapour": FcMotes.Smoke.VAPOUR,
}
## The layers that [FcBlasts] draws, by their name in [FcEffectBook]: the arguments of
## [method FcBlasts._init].
const BODIES: Dictionary[String, Array] = {
	"blast": [preload("shaders/blast.gdshader"), 1.0], "breach": [preload("shaders/breach.gdshader"), 1.0, 3, Vector2(0.40, 0.84)], "cloud": [preload("shaders/cloud.gdshader"), 1.0],
	"spout": [preload("shaders/spout.gdshader"), 0.62], "fluid": [preload("shaders/fluid.gdshader"), 0.86], "splash": [preload("shaders/fluid.gdshader"), 0.86],
	"pulse": [preload("shaders/pulse.gdshader"), 1.0], "collapse": [preload("shaders/breach.gdshader"), 1.0, 3, Vector2(0.40, 0.84)], "bubble": [preload("shaders/bubble.gdshader"), 1.0],
	"glare": [preload("shaders/glare.gdshader"), 1.0, 5], "tongue": [preload("shaders/tongue.gdshader"), 0.34, 4],
	"eye": [preload("shaders/eye.gdshader"), 1.0, 5, Vector2(0.10, 0.80)],
}
## Particles of one explosion that fly out and are drawn back into its middle.
class FcDrawn:
	var motes: FcMotes
	var at := Vector3.ZERO
	var drift := Vector3.ZERO
	var born := 0.0
	var ends := 0.0


## A particle that has not appeared yet. It is removed if its ship is gone before that.
class FcLeak:
	var motes: FcMotes
	var slot := 0
	var born := 0.0
	var hull: FcActorView


## Particles whose number does not depend on the graphics settings, because they show the player
## something important.
const ALWAYS: Array[String] = ["flash", "jet", "flare"]

const CHIPS := 320                  ## Most scraps of metal at once.
const CRUMBS := 480                 ## Most scraps of stone at once.
const MOST_HOLES := 8               ## Most places at once at which explosions pull in smoke and debris.

var smoke: FcMotes                  ## Particles of smoke.
var fire: FcMotes                   ## Particles of light.
var chips: FcMotes                  ## Scraps of metal.
var crumbs: FcMotes                 ## Scraps of stone.
var wakes: FcMotes                  ## Waves that some engines leave behind.
var bodies: Dictionary[String, FcBlasts] = {} ## Everything in [constant BODIES], by name.
var lights: FcEventLights           ## The lights of effects.
var blows: FcBlowTable              ## The table that tells the shaders where explosions pull in smoke.
var wrecks: FcWrecks                ## The pieces of destroyed ships and asteroids.
var folding := FcFolding.new()      ## Draws ships that fold into their middle.
var share := 1.0                    ## Multiplies the number of particles. The graphics settings set it.
## Bends the picture around explosions and wormholes. For the compositor of the camera.
var pull := FcPull.new()
var wormholes := PackedFloat32Array() ## The wormholes of this frame, in the form that [method FcPull.hold] takes.
var now := 0.0                      ## The time, in seconds as in [member FcStage.now].

var _wakes_until := -1.0            ## Time at which the last wake has faded.

var _streamers: Array[FcStreamer] = []
var _rings: Array[FcRing] = []
var _drawn: Array[FcDrawn] = []
var _leaks: Array[FcLeak] = []
## If [code]true[/code], explosions bend the picture. Off with the lowest graphics settings.
var _bends := true
var _holes := PackedVector4Array()  ## Places at which smoke and debris are pulled in: position and reach (w).
var _hole_times := PackedVector4Array() ## When each of those starts (x) and ends (y).


## Creates the particles for these graphics settings.
func set_budget(settings: FcViewSettings) -> void:
	for old: Node in [smoke, fire, wakes, chips, crumbs]:
		if old:
			old.queue_free()
	if bodies.is_empty():
		add_child(folding)
		for word in BODIES:
			bodies[word] = FcBlasts.new.callv(BODIES[word])
			add_child(bodies[word])
		bodies["splash"].material_override.set(&"shader_parameter/thrown", true)
		bodies["collapse"].material_override.set(&"shader_parameter/whirl", Color(Color(FcViewLook.section("explosions")["collapse"]["whirl"]).srgb_to_linear(), 0.6))
		for i in 2:
			bodies["glare"].material_override.set([&"shader_parameter/one_side", &"shader_parameter/other_side"][i], Color(FcViewLook.section("explosions")["glare"]["edges"][i]))
	for word: String in ["glare", "eye"]:
		bodies[word].material_override.set(&"shader_parameter/soft", settings.flash)
	for word in bodies:
		bodies[word].set_steps(settings.blast_steps)
	smoke = FcMotes.new(preload("shaders/smoke.gdshader"), settings.particles / 4, 1)
	fire = FcMotes.new(preload("shaders/fire.gdshader"), settings.particles, 4)
	chips = FcMotes.new(preload("shaders/shards.gdshader"), CHIPS, 0, FcMotes.scrap())
	add_child(chips)
	crumbs = FcMotes.new(preload("shaders/shards.gdshader"), CRUMBS, 0, FcMotes.crumb())
	add_child(crumbs)
	wakes = FcMotes.new(preload("shaders/wake.gdshader"), settings.particles / 12, -1)
	add_child(smoke)
	add_child(fire)
	add_child(wakes)
	share = settings.particle_share
	_bends = settings.level != FcViewSettings.Level.LOW


## Removes all effects.
func clear() -> void:
	smoke.clear()
	fire.clear()
	chips.clear()
	crumbs.clear()
	wakes.clear()
	_wakes_until = -1.0
	for word in bodies:
		bodies[word].clear()
	folding.clear()
	_streamers.clear()
	_leaks.clear()
	_holes.clear()
	_hole_times.clear()
	_share_holes()
	for ring in _rings:
		ring.queue_free()
	_rings.clear()
	for each in _drawn:
		each.motes.queue_free()
	_drawn.clear()


## Adds a piece of the wake of an engine, [param far] units long in the direction [param way], with
## its middle at [param at]. It joins the pieces before and after it. It can be seen for
## [param lasts] seconds, and [param took] is how many seconds the ship needed for it. The alpha of
## [param tone] is a tenth of the waves per second.
func leave_wake(born: float, lasts: float, at: Vector3, way: Vector3, far: float, took: float, sizes: Vector2, tone: Color, bright: float) -> void:
	wakes.add(0, born, lasts, at, way, sizes, tone, bright, 0.0, far * -1.3 / 6.0, took * 0.65)
	_wakes_until = maxf(_wakes_until, born + lasts)


## Returns how much longer effects last on a ship of this length, from 0.7 for a fighter to 2.2 for
## the largest ships.
static func size_timer(length: float) -> float:
	return clampf(sqrt(length / 60.0), 0.7, 2.2)


## Plays an effect of [code]look.json[/code] by its name. The body of the ship can replace it with
## another one or with none, see [method FcShipBody.effect_for].
func play(effect: StringName, scene: FcScene) -> void:
	if scene.hull and is_instance_valid(scene.hull):
		effect = scene.hull.body.effect_for(effect)
	if effect.is_empty():
		return
	for layer: FcEffectBook.FcLayer in FcEffectBook.layers(effect):
		_start(layer, scene)


## Starts one layer of an effect.
func _start(layer: FcEffectBook.FcLayer, scene: FcScene) -> void:
	if SMOKE.has(layer.draw) and scene.burns.a > 0.0:       # a ship that leaks light does not smoke
		return
	var stretch := size_timer(scene.length) if layer.timed else 1.0
	var born := now + layer.start * stretch
	var drift := scene.velocity if layer.ride else Vector3.ZERO
	var at := scene.at + drift * (layer.start * stretch)
	var colour := scene.colour if layer.data else scene.burns if layer.burns and scene.burns.a > 0.0 else layer.colour
	match layer.draw:
		"light":
			lights.flash(born, at + Vector3.UP * layer.lift * scene.length, drift, minf((layer.size.x + layer.size_l.x * scene.length) * sqrt(scene.strength), lights.widest()),
					layer.bright, colour, layer.rise, layer.hold * stretch, 0.055 * stretch + layer.life.x * 0.12, layer.gas, layer.hard)
			return
		"ring":
			var ring := FcRing.new((layer.size.x + layer.size_l.x * scene.length) * randf_range(0.9, 1.1), born,
					randf_range(layer.life.x, layer.life.y) * stretch, drift, colour)
			ring.position = at
			if scene.hull and is_instance_valid(scene.hull):
				ring.lie(scene.hull.body.global_basis)
			_rings.append(ring)
			add_child(ring)
			return
		"blast", "breach", "cloud", "pulse", "collapse", "bubble", "glare", "eye":
			for i in maxi(randi_range(layer.count.x, layer.count.y), 1):
				var off := _scattered(layer, scene)
				var made := bodies[layer.draw].add(at + off, drift + off * randf_range(layer.speed_l.x, layer.speed_l.y),
						(layer.size.x + layer.size_l.x * scene.length) * sqrt(scene.strength) * randf_range(0.88, 1.12),
						born + layer.over * i / maxf(layer.count.y, 1.0), randf_range(layer.life.x, layer.life.y) * stretch,
						layer.arms, colour, 0.3 if layer.draw == "glare" and lights.is_full(born) else layer.alpha, layer.back)
				if layer.draw == "eye":
					made.turn = scene.turn
				if layer.swallows:
					if layer.draw == "glare":
						_open_hole(made.at, made.size * 0.45, made.born - 0.01, made.born)
					else:
						_swallow(made, BODIES[layer.draw][3])
			return
		"spout":
			for i in maxi(randi_range(layer.count.x, layer.count.y), 1):
				_spout(layer, scene, at, drift, born + layer.over * i / maxf(layer.count.y, 1.0), stretch, colour, i % 2 == 1)
			return
		"tongue":
			_shoot_out(layer, scene, at, drift, born, stretch, colour)
			return
		"fluid", "splash":
			var hull := scene.hull.body if scene.hull and is_instance_valid(scene.hull) else null
			var wide := scene.hull.scatter(1.0, 0.0).length() / scene.hull.scatter(1.0, PI * 0.5).length() if hull else 0.6
			var made := bodies[layer.draw].add(at + _scattered(layer, scene), drift + scene.along * layer.speed_l.y * scene.length, (layer.size.x + layer.size_l.x * scene.length) * sqrt(scene.strength),
					born, randf_range(layer.life.x, layer.life.y) * stretch, 30 if layer.speed_l.y > 0.0 else roundi(wide * 100.0), colour, layer.alpha)
			if layer.speed_l.y > 0.0:       # it runs out of a tear
				made.turn = Basis.looking_at(-_spread(scene.along, layer.cone, layer.lift))
			elif hull:
				made.turn = hull.global_basis.orthonormalized()
			return
		"fold":
			if scene.hull:
				folding.add(scene, now, layer.life.x * stretch, StringName(layer.then))
			return
		"pieces":
			if scene.hull:
				wrecks.break_up(scene.hull, scene.velocity, now, colour, layer)
			return
	var amount := randi_range(layer.count.x, layer.count.y) * scene.strength
	if layer.draw not in ALWAYS:
		amount *= share
	if layer.back > 0.0:
		_draw_back(layer, scene, at, drift, born, layer.life.x * stretch, maxi(roundi(amount), 1), colour)
		return
	for i in maxi(roundi(amount), 1):
		var way := _spread(scene.along, layer.cone, layer.lift)
		var speed := randf_range(layer.speed.x, layer.speed.y) + randf_range(layer.speed_l.x, layer.speed_l.y) * scene.length
		var from := at + _scattered(layer, scene)
		var life := randf_range(layer.life.x, layer.life.y) * stretch
		var late := layer.over * i / maxf(amount, 1.0)
		from += drift * late
		if layer.draw == "streamer":
			var s := FcStreamer.new()
			s.at = from
			s.velocity = drift + way * speed
			s.born = born
			s.life = life
			s.size = layer.size.x
			s.smoke = layer.alpha
			s.then = StringName(layer.then)
			_streamers.append(s)
			continue
		var size := (layer.size + layer.size_l * scene.length) * randf_range(0.8, 1.2) * minf(scene.strength, 2.0)
		var paint := colour
		paint.a = layer.alpha
		if layer.draw == "chip" or layer.draw == "crumb":       # their size does not depend on the ship, and most are small
			(chips if layer.draw == "chip" else crumbs).add(0, born + late, life, from, way * speed + drift,
					layer.size * lerpf(0.35, 1.5, pow(randf(), 2.5)), paint, layer.bright, layer.drag, layer.gleam)
			continue
		var target := fire if FIRE.has(layer.draw) else smoke
		var shape: int = FIRE[layer.draw] if FIRE.has(layer.draw) else SMOKE[layer.draw]
		# Drag slows the particles relative to the ship, not the ship's own speed, so split the two.
		var splits := layer.drag > 0.0 and drift.length_squared() > 1.0
		var slot := target.add(shape, born + late, life, from, way * speed + drift * (0.85 if splits else 1.0), size, paint, layer.bright,
				layer.drag * (0.35 if splits else 1.0), layer.stretch, randf_range(-0.6, 0.6) if layer.stretch >= 0.0 else 0.0)      # for a trail, this is the time it took to lay
		if late > 0.5 and scene.hull and is_instance_valid(scene.hull) and scene.hull.exit != FcActorView.Exit.GONE:
			var leak := FcLeak.new()
			leak.motes = target
			leak.slot = slot
			leak.born = born + late
			leak.hull = scene.hull
			_leaks.append(leak)


## Lets an explosion pull in the smoke, sparks and debris within its reach.
func _swallow(blast: FcBlasts.FcBlast, pulls: Vector2) -> void:
	var life := blast.ends - blast.born
	var shut := blast.born + life * pulls.y
	var at := blast.at + blast.velocity * (shut - blast.born)
	_open_hole(at, blast.size, blast.born + life * pulls.x, shut)
	wrecks.swallow(at, blast.size, blast.born, shut - blast.born, pulls.x / pulls.y)


## Pulls in all smoke, sparks and scraps that appeared before [param shut], from the time
## [param from] until [param shut]. If there are more than [constant MOST_HOLES] places, the oldest
## is dropped.
func _open_hole(at: Vector3, reach: float, from: float, shut: float) -> void:
	_holes.append(Vector4(at.x, at.y, at.z, reach))
	_hole_times.append(Vector4(from, shut, 0.0, 0.0))
	if _holes.size() > MOST_HOLES:
		_holes.remove_at(0)
		_hole_times.remove_at(0)
	_share_holes()


## Tells the shaders where smoke and debris are pulled in.
func _share_holes() -> void:
	for i in MOST_HOLES:
		blows.write(FcBlowTable.HOLES, i, _holes[i] if i < _holes.size() else Vector4.ZERO)
		blows.write(FcBlowTable.HOLES, MOST_HOLES + i, _hole_times[i] if i < _holes.size() else Vector4.ZERO)


## Adds the explosions that pull in the picture, in the form that [method FcPull.hold] takes.
func _add_pulls(from: FcBlasts, places: PackedFloat32Array) -> void:
	for i in from.pulling.size():
		var each := from.pulling[i]
		places.append_array(_on_screen(Vector3(each.x, each.y, each.z), from.reaches[i]) + PackedFloat32Array([each.w, 0.0]))


## Bends the picture around a wormhole in this frame. [param reach] is how far, and [param rim] the
## radius of its own light, both in units.
func bend_round(at: Vector3, reach: float, rim: float, strength: float) -> void:
	wormholes += _on_screen(at, reach) + PackedFloat32Array([strength, rim / reach])


## Returns the position of a point on the screen, as shares of the width and height, and how long
## [param reach] units are there, as a share of the height.
func _on_screen(at: Vector3, reach: float) -> PackedFloat32Array:
	var camera := get_viewport().get_camera_3d()
	var whole := get_viewport().get_visible_rect().size
	var middle := camera.unproject_position(at)
	var edge := camera.unproject_position(at + camera.global_basis.x * reach)
	return PackedFloat32Array([middle.x / whole.x, middle.y / whole.y, middle.distance_to(edge) / whole.y])


## Adds particles that fly out and are drawn back.
func _draw_back(layer: FcEffectBook.FcLayer, scene: FcScene, at: Vector3, drift: Vector3, born: float, life: float, many: int, colour: Color) -> void:
	var is_chip := layer.draw == "chip"
	var made := FcDrawn.new()
	made.motes = FcMotes.new(preload("shaders/shards.gdshader") if is_chip else preload("shaders/fire.gdshader"), many, 0 if is_chip else 4, FcMotes.scrap() if is_chip else null)
	made.at = at
	made.drift = drift
	made.born = born
	made.ends = born + life
	for i in many:
		var far := _spread(scene.along, layer.cone, layer.lift) * randf_range(layer.speed_l.x, layer.speed_l.y) * scene.length
		var size := layer.size * (lerpf(0.35, 1.5, pow(randf(), 2.5)) if is_chip else randf_range(0.8, 1.2))
		made.motes.add(0 if is_chip else FIRE[layer.draw], born, life, Vector3.ZERO, far, size, colour, layer.bright, -layer.back, layer.stretch)
	_drawn.append(made)
	add_child(made.motes)


## Adds a jet of fire that comes out of the hull, away from its middle. With [param other], it is on
## the other side. It moves with the hull while that exists.
func _spout(layer: FcEffectBook.FcLayer, scene: FcScene, at: Vector3, drift: Vector3, born: float, stretch: float, colour: Color, other: bool) -> void:
	var off := _scattered(layer, scene)
	var along := scene.along
	if layer.scatter > 0.0 and off.length_squared() > 0.01:
		along = off.normalized()
		if scene.hull and is_instance_valid(scene.hull):
			var keel := scene.hull.body.global_basis.z.normalized()
			var beam := scene.hull.body.global_basis.x.normalized() * (-1.0 if other else 1.0)
			off += beam * (absf(off.dot(beam)) - off.dot(beam))
			along = (beam + keel * off.dot(keel) / scene.length + (off * 0.5 - keel * off.dot(keel) * 0.5) / scene.length).normalized()
	var way := _spread(along, layer.cone, layer.lift)
	var size := (layer.size.x + layer.size_l.x * scene.length) * sqrt(scene.strength) * randf_range(0.85, 1.15) * 0.5
	var made := bodies["spout"].add(at + off + way * size, drift, size, born, randf_range(layer.life.x, layer.life.y) * stretch, 0, colour, layer.alpha)
	made.turn = Basis.looking_at(-way, Vector3.UP if absf(way.y) < 0.95 else Vector3.FORWARD)
	if layer.ride and scene.hull and is_instance_valid(scene.hull):
		made.on = scene.hull.body
		made.place = made.on.global_transform.orthonormalized().affine_inverse() * Transform3D(made.turn, made.at)


## Adds tongues of plasma that come out of cracks in the hull: several from each crack, one long and
## the others shorter.
func _shoot_out(layer: FcEffectBook.FcLayer, scene: FcScene, at: Vector3, drift: Vector3, born: float, stretch: float, colour: Color) -> void:
	var view := scene.hull if scene.hull and is_instance_valid(scene.hull) else null
	var cracks := Array(view.body.model.cracks) if view else []
	cracks.shuffle()
	var shape := view.body.model.size / scene.length if view else Vector3.ONE
	var lies := view.body.global_basis.orthonormalized() if view else Basis.IDENTITY
	var first := randf() * TAU
	for i in randi_range(layer.count.x, layer.count.y):
		var angle := first + i * 2.4 + randf_range(-0.6, 0.6)
		var root := Vector3(cos(angle) * shape.x, 0.12, sin(angle) * shape.z) * randf_range(0.10, 0.34) * scene.length
		if i < cracks.size():
			root = cracks[i]
			angle = atan2(root.z / shape.z, root.x / shape.x) + randf_range(-0.4, 0.4)
		var strong := randf_range(0.55, 1.25)
		var late := randf() * layer.over
		for k in randi_range(3, 5):
			var off := angle + (0.0 if k == 0 else randf_range(-0.55, 0.55))
			var way := _spread(lies * Vector3(cos(off) / maxf(shape.x, 0.2), 0.0, sin(off) / maxf(shape.z, 0.2)).normalized(), 0.0, layer.lift)
			var size := scene.length * strong * (layer.size_l.x if k == 0 else lerpf(layer.size_l.y, layer.size_l.x, randf() * randf())) * 0.5
			var made := bodies["tongue"].add(at + lies * root + way * size, drift, size, born + late + (0.03 * randf() if k else 0.0),
					randf_range(layer.life.x, layer.life.y) * stretch, 0, colour, layer.alpha)
			made.turn = Basis.looking_at(-way, Vector3.UP if absf(way.y) < 0.95 else Vector3.FORWARD)


## Returns a random offset from the middle of the effect, on the hull if there is one.
static func _scattered(layer: FcEffectBook.FcLayer, scene: FcScene) -> Vector3:
	if layer.scatter <= 0.0:
		return Vector3.ZERO
	var a := randf() * TAU
	var r := sqrt(randf()) * layer.scatter * scene.length
	if scene.hull and is_instance_valid(scene.hull):
		return scene.hull.scatter(r / maxf(scene.length * 0.5, 1.0), a)
	return Vector3(cos(a), randf_range(-0.4, 0.4), sin(a)) * r


## Returns a random direction within a cone, in radians.
static func _spread(along: Vector3, cone: float, lift: float) -> Vector3:
	var turned := along.rotated(Vector3.UP, randf_range(-0.5, 0.5) * cone)
	turned.y += randf_range(-0.3, 1.0) * lift
	return turned.normalized()


## Updates all effects. [param time] is [member FcStage.now], and [param seconds] the time since the
## last frame.
func draw(time: float, seconds: float) -> void:
	now = time
	folding.draw(time, seconds, self)
	wakes.visible = now < _wakes_until      # they are only drawn when needed, because they copy the picture behind them
	var places := PackedFloat32Array()
	for word in bodies:
		bodies[word].draw(time)
		if _bends:
			_add_pulls(bodies[word], places)
	pull.hold(places + wormholes)
	wormholes.clear()
	for i in range(_leaks.size() - 1, -1, -1):
		var leak := _leaks[i]
		var is_gone := not is_instance_valid(leak.hull) or leak.hull.exit == FcActorView.Exit.GONE
		if is_gone and is_instance_valid(leak.motes):
			leak.motes.take_back(leak.slot, leak.born)
		if is_gone or leak.born <= now:
			_leaks.remove_at(i)
	for i in range(_rings.size() - 1, -1, -1):
		if _rings[i].fly(time, seconds):
			_rings[i].queue_free()
			_rings.remove_at(i)
	for i in range(_drawn.size() - 1, -1, -1):
		var each := _drawn[i]
		each.motes.position = each.at + each.drift * (time - each.born)
		if time >= each.ends:
			each.motes.queue_free()
			_drawn.remove_at(i)
	for i in range(_streamers.size() - 1, -1, -1):
		var s := _streamers[i]
		var t := (now - s.born) / s.life
		if t >= 1.0:
			_streamers.remove_at(i)
			if s.then:
				var scene := FcScene.new()
				scene.at = s.at
				scene.velocity = s.velocity * 0.4
				scene.length = s.size * 10.0
				play(s.then, scene)
		elif t >= 0.0 and seconds > 0.0:
			s.at += s.velocity * seconds
			s.velocity *= exp(-0.7 * seconds)
			lights.glow(s.at, 46.0, 0.22 * (1.0 - t), Color(1.0, 0.36, 0.1))
			fire.add(FcMotes.Fire.EMBER, now, 0.4, s.at, s.velocity * 0.4, Vector2(s.size, s.size * 0.4),
					Color(1.0, 0.42, 0.12), 3.0 * (1.0 - t * 0.6), 1.0, 0.06)
			if s.smoke > 0.0:
				smoke.add(FcMotes.Smoke.PUFF, now, 1.6, s.at, s.velocity * 0.12, Vector2(s.size * 0.9, s.size * 4.0),
						Color(0.045, 0.035, 0.04, 0.55 * s.smoke), 0.8, 1.0)
