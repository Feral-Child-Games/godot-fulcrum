class_name FcWrecks
extends Node3D
## Draws what is left of destroyed ships and broken asteroids: the pieces of their models. They fly
## apart, tumble, cool down and stay for a while.

const STAYS := Vector2(40.0, 80.0)  ## Shortest and longest life of a piece, in seconds.
const LEAVES := 2.5                 ## Seconds in which a piece disappears at the end of its life.
## Number of times per second that dust falls off a piece of an asteroid while it disappears.
const CRUMBLES := 9.0
const COMES_APART := 14.0           ## Seconds in which a skeleton loses its limbs, one after the other.
## Shortest and longest time that a limb then drifts on in one piece, in seconds.
const DRIFTS := Vector2(3.0, 8.0)
const THINS := Vector2(5.0, 8.0)    ## Shortest and longest time in which a limb disappears, in seconds.
const EASES := 2.5                  ## Seconds in which a limb that came loose takes on its own motion.
## Seconds for which the pieces of a ship stay together inside the explosion.
const PARTS_AFTER := 0.22
const JERK := 3.2                   ## How much faster the pieces of an asteroid fly apart at first.
const JERK_ENDS := 4.5              ## Rate at which that extra speed fades, per second.
const SLOWS := 0.16                 ## Rate at which the speed from an explosion fades, per second.
## The same, in addition, for the vertical speed, so that pieces stay at some height.
const LEVELS := 0.5
## Largest distance to which a piece flies below the plane, in units. Stations begin at
## [constant FcScenery.STATION_BELOW].
const DEEPEST := 38.0
const HIGHEST := 150.0              ## Largest height to which a piece flies above the plane, in units.


## A piece of a body, as [method FcShipBody.break_up] returns it.
class FcPart:
	var mesh: Mesh
	var material: Material
	var place := Transform3D.IDENTITY ## Transform of its middle on the body.
	var within := Transform3D.IDENTITY ## Transform of the mesh relative to that middle.
	var size := 10.0                ## Length of its longest side, in units.
	var inside := AABB()            ## Room for decks and ribs inside it. Empty for small parts.
	var values := {}                ## Shader parameters for each instance.
	## The limbs of a skeleton, used instead of [member mesh]. It stays in place while the hull
	## flies apart, and later loses its limbs in this order.
	var limbs: Array[ArrayMesh] = []
	var crumbles: StringName        ## Effect to play while it disappears, or empty.
	var flutters := 1.0             ## Factor on how fast it turns.

	static func make(from: Mesh, made_of: Material, at: Transform3D, wide: float, shader_values: Dictionary) -> FcPart:
		var made := FcPart.new()
		made.mesh = from
		made.material = made_of
		made.place = at
		made.size = wide
		made.values = shader_values
		return made


## A piece that is flying now.
class FcPiece:
	var node: Node3D                ## Its node. In a level it is a [RigidBody3D].
	## Its meshes. There is more than one if it has decks inside or is a skeleton.
	var shown: Array[MeshInstance3D] = []
	var ship := Vector3.ZERO        ## Velocity of the ship when it was destroyed, in units per second.
	var away := Vector3.ZERO        ## Velocity from the explosion, in units per second.
	var spin := Vector3.ZERO
	var own_way := Vector3.ZERO     ## Velocity that a loose limb takes on, relative to the skeleton.
	var own_spin := Vector3.ZERO    ## The same for how it turns.
	var born := 0.0
	var life := 60.0                ## Seconds from [member born] until it is gone.
	var leaves := LEAVES            ## Seconds of its life in which it disappears.
	var is_skeleton := false
	var lets_go := 0.0              ## Time at which its next limb comes loose.
	var size := 10.0
	## Share of its life after which it is pulled into the middle of the explosion, or 0 for never.
	var back := 0.0
	var middle := Vector3.ZERO      ## The middle of the explosion.
	var off := Vector3.ZERO         ## Offset from there to where the piece was at the start.
	var turn := Basis.IDENTITY
	var burns := true
	## Color of the light and embers of a burning piece, in linear space. Alpha is the amount of
	## smoke, or below 0 for no smoke and embers.
	var fire := Color.WHITE
	var crumbles: StringName


## A destroyed ship whose pieces are still being prepared on another thread.
class FcWhole:
	var body: FcShipBody
	var is_living := false
	var length := 0.0
	var velocity := Vector3.ZERO
	var fire := Color.WHITE
	var layer: FcEffectBook.FcLayer


var most := 90                      ## Largest number of pieces. Above it, the oldest disappear.
var shadows := true                 ## If [code]true[/code], pieces cast shadows.
## If [code]true[/code], pieces are rigid bodies that fall onto the level.
var falls := false

var _pieces: Array[FcPiece] = []
var _whole: Array[FcWhole] = []

static var _guts: ArrayMesh
static var _dark: ShaderMaterial


## Removes all pieces.
func clear() -> void:
	for piece in _pieces:
		piece.node.queue_free()
	_pieces.clear()
	for whole in _whole:
		whole.body.queue_free()
	_whole.clear()


## Breaks a ship into pieces. If they are not ready yet, it draws the whole ship until they are.
## [param fire] is the color of the explosion in linear space, and [param layer] the entry of the
## effect that asked for the pieces.
func break_up(ship: FcActorView, velocity: Vector3, now: float, fire: Color, layer: FcEffectBook.FcLayer) -> void:
	var whole := FcWhole.new()
	whole.body = ship.body
	whole.is_living = ship.record.is_living()
	whole.length = ship.length
	whole.velocity = velocity
	whole.fire = fire
	whole.layer = layer
	if not ship.body.model.is_whole():
		_take_apart(whole, now)
		return
	ship.body.model.is_lost = true      # it keeps drifting until its pieces are ready
	ship.body.reparent(self)
	_whole.append(whole)


func _take_apart(whole: FcWhole, now: float) -> void:
	var at := whole.body.global_transform.orthonormalized()
	var parts := whole.body.break_up(clampf(most / 90.0, 0.35, 1.0))
	if whole.is_living:
		for part in parts:
			part.inside = AABB()
	scatter(parts, at, at.origin, whole.length, whole.velocity, now,
			whole.fire, whole.layer if whole.body.is_built() else null, whole.body.tumble)


## Adds the pieces of a body and lets them fly away from [param middle]. [param body] is its
## transform, [param length] its length in units, [param velocity] in units per second, and
## [param tumble] how it was turning.
##
## Without a [param layer], the pieces do not burn and turn slowly, as those of an asteroid. The
## layer sets how fast they fly apart, how much they glow in the color [param fire], how much smoke
## they leave, and whether the ship breaks into two halves first.
func scatter(parts: Array[FcPart], body: Transform3D, middle: Vector3, length: float, velocity: Vector3, now: float,
		fire := Color.WHITE, layer: FcEffectBook.FcLayer = null, tumble := Vector3.ZERO) -> void:
	# If the ship breaks in two, the halves turn away from each other as if each were one body, and break up on the way.
	var keel := body.basis.z
	var cut := randf_range(-0.07, 0.07) * length
	var side := keel.cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
	var swing := (-keel.cross(side) * randf_range(0.20, 0.30) * clampf(sqrt(80.0 / length), 0.6, 2.0)).rotated(keel, randf_range(-1.3, 1.3))
	for part in parts:
		var piece := FcPiece.new()
		piece.crumbles = part.crumbles
		piece.node = RigidBody3D.new() if falls else Node3D.new()
		piece.node.transform = body * part.place
		piece.is_skeleton = not part.limbs.is_empty()
		for mesh: Mesh in part.limbs if part.limbs else [part.mesh] as Array[ArrayMesh]:
			var shown := MeshInstance3D.new()
			shown.mesh = mesh
			shown.material_override = part.material
			shown.transform = part.within
			shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for key: StringName in part.values:
				shown.set_instance_shader_parameter(key, part.values[key])
			shown.set_instance_shader_parameter(&"broke", now)
			piece.node.add_child(shown)
			piece.shown.append(shown)
		if part.inside.size.length() > 9.0:
			_fill(piece, part.inside, now)
		var off := piece.node.position - middle
		var out := off
		var is_small := part.size < length * 0.14
		out = (out.normalized() + Vector3(randf_range(-0.35, 0.35), randf_range(-0.9, 0.9), randf_range(-0.35, 0.35))).normalized()
		piece.ship = velocity
		piece.away = out * (length * randf_range(0.10, 0.26) + 7.0) * (2.4 if is_small else 1.0) * (layer.speed_l.y if layer else 1.0)
		var raised := clampf(off.y / maxf(off.length(), length * 0.15), -1.0, 1.0)
		piece.away.y = lerpf(-DEEPEST, minf(30.0 + length * 0.6, HIGHEST), randf() * (1.0 - absf(raised)) + maxf(raised, 0.0)) * (SLOWS + LEVELS)
		piece.spin = Vector3(randf_range(-1.0, 1.0), randf_range(-0.7, 0.7), randf_range(-1.0, 1.0)) \
				* clampf(26.0 / maxf(part.size, 4.0), 0.12, 2.4) * (1.0 if layer else 0.45) * part.flutters
		piece.born = now
		piece.life = randf_range(STAYS.x, STAYS.y)
		piece.size = part.size
		piece.burns = layer != null
		if piece.is_skeleton:
			piece.away = side * length * randf_range(-0.012, 0.012)
			piece.spin = Vector3(randf_range(-0.05, 0.05), randf_range(-0.07, 0.07), randf_range(-0.16, 0.16))
		piece.spin += tumble
		if not layer or layer.back <= 0.0:
			piece.away += tumble.cross(off)
			piece.away.y = clampf(piece.away.y, -DEEPEST * (SLOWS + LEVELS), HIGHEST * (SLOWS + LEVELS))
		if layer:
			piece.fire = Color(fire, layer.alpha)
			if layer.count.y == 2 and not (is_small and randf() < 0.6):
				var end := signf((piece.node.position - middle).dot(keel) - cut)
				piece.spin = swing * end + keel * 0.10 * end
				piece.away = (keel * end * (length * 0.050 + 2.0) + side * length * 0.035) * layer.speed_l.y \
						+ piece.spin.cross(piece.node.position - middle - keel * (cut + end * length * 0.25))
			if layer.back > 0.0:
				piece.spin *= 3.0
				piece.away = out * length * randf_range(0.6, 1.0) * layer.speed_l.y * (1.5 if is_small else 1.0)
				_give_to(piece, middle, layer.life.x * (FcEffects.size_timer(length) if layer.timed else 1.0), layer.back)
			if layer.bright > 0.0 and part.values.has(&"heat"):     # sprites have no heat value
				var hue := FcActorView.hue(fire)
				var glow := Vector4(-randf_range(0.5, 1.6) * (1.0 if piece.is_skeleton else layer.bright), (part.values[&"heat"] as Vector4).y, hue.x, hue.y)
				for shown in piece.shown:
					shown.set_instance_shader_parameter(&"heat", glow)
		if falls:
			_throw(piece, part)
		add_child(piece.node)
		_pieces.append(piece)
	# Too many: the oldest begin to disappear, but none vanishes from one frame to the next.
	for i in mini(_pieces.size() - most, _pieces.size()):
		_pieces[i].life = minf(_pieces[i].life, now - _pieces[i].born + (COMES_APART if _pieces[i].is_skeleton else _pieces[i].leaves))


## Lets Godot's physics move a piece in a level. It collides with the level, but shots and bodies do
## not collide with it.
static func _throw(piece: FcPiece, part: FcPart) -> void:
	var body := piece.node as RigidBody3D
	var box := part.within * (part.limbs[0] if part.limbs else part.mesh).get_aabb()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = box.size
	shape.position = box.get_center()
	body.add_child(shape)
	body.collision_layer = 0
	body.process_mode = PROCESS_MODE_PAUSABLE
	body.linear_velocity = piece.ship + Vector3(piece.away.x, absf(piece.away.y) * 0.3, piece.away.z)
	body.angular_velocity = piece.spin


static func _give_to(piece: FcPiece, middle: Vector3, life: float, back: float) -> void:
	piece.life = life
	piece.back = back
	piece.middle = middle
	piece.off = piece.node.position - middle
	piece.turn = piece.node.basis


## Pulls pieces that already drift within [param reach] units into the middle of an explosion that
## collapses. [param life] is the time that takes, in seconds, and [param back] the share of it
## before the pull begins.
func swallow(middle: Vector3, reach: float, now: float, life: float, back: float) -> void:
	for piece in _pieces:
		if piece.back <= 0.0 and piece.node.position.distance_to(middle) < reach:
			piece.away = (piece.ship + piece.away) * life * back / 3.0
			piece.ship = Vector3.ZERO
			piece.born = now
			_give_to(piece, middle, life, back)


## Adds decks and ribs, which can be seen where the hull is torn open.
static func _fill(piece: FcPiece, room: AABB, now: float) -> void:
	if not _guts:
		_guts = FcBreakage.guts()
		_dark = FcViewMaterials.make(preload("shaders/wreck.gdshader"))
		_dark.set_shader_parameter(&"noise", FcViewMaterials.noise())
	var guts := MeshInstance3D.new()
	guts.mesh = _guts
	guts.material_override = _dark
	guts.scale = room.size * Vector3(0.40, 0.32, 0.62)
	guts.position = room.get_center()
	guts.set_instance_shader_parameter(&"broke", now)
	guts.set_instance_shader_parameter(&"hollow", 1.0)
	piece.node.add_child(guts)
	piece.shown.append(guts)


func _drop(index: int) -> void:
	_pieces[index].node.queue_free()
	_pieces.remove_at(index)


## Moves all pieces for this frame.
func draw(stage: FcStage) -> void:
	for i in range(_whole.size() - 1, -1, -1):
		var whole := _whole[i]
		whole.body.global_position += whole.velocity * stage.seconds
		if not whole.body.model.is_whole():
			_take_apart(whole, stage.now)
			whole.body.queue_free()
			_whole.remove_at(i)
	for i in range(_pieces.size() - 1, -1, -1):
		var piece := _pieces[i]
		var age := stage.now - piece.born
		if age > piece.life and (not piece.is_skeleton or piece.back > 0.0):
			_drop(i)
			continue
		if piece.back > 0.0:
			_fall(piece, age / piece.life, age, stage)
			continue
		if piece.node is RigidBody3D:
			piece.ship = piece.node.linear_velocity
			piece.away = Vector3.ZERO
		else:
			_drift(piece, age, stage.seconds)
		if piece.is_skeleton:
			if age > piece.life - COMES_APART and stage.now > piece.lets_go:
				_let_go(piece, stage.now)
		elif age > piece.life - piece.leaves:
			for shown in piece.shown:
				shown.set_instance_shader_parameter(&"power", Vector4(0.0, 0.0, 0.0, 1.0 - (piece.life - age) / piece.leaves))
			if piece.crumbles and randf() < stage.seconds * CRUMBLES:
				_crumble(piece, stage)
		if piece.burns and age < 6.0:
			_burn(piece, age, stage)


static func _drift(piece: FcPiece, age: float, seconds: float) -> void:
	piece.ship *= exp(-0.10 * seconds)
	piece.away *= exp(-SLOWS * seconds)
	piece.away.y *= exp(-LEVELS * seconds)
	var parted := 1.0
	if piece.burns:
		parted = smoothstep(0.0, PARTS_AFTER, age)
	elif not piece.own_way:
		parted += JERK * exp(-JERK_ENDS * age)
	piece.node.position += (piece.ship + piece.away * parted) * seconds
	if seconds > 0.0 and piece.spin.length_squared() > 0.0001:
		piece.node.rotate(piece.spin.normalized(), piece.spin.length() * seconds * minf(parted, 1.0))
	if piece.own_way and age < EASES:
		piece.away += piece.own_way * seconds / EASES
		piece.spin += piece.own_spin * seconds / EASES


## Takes the next limb off a skeleton. The limb keeps its motion and slowly takes on its own. The
## last one is the skeleton itself.
func _let_go(piece: FcPiece, now: float) -> void:
	var limb := piece
	var shown := piece.shown[0]
	var from := piece.node.position
	var whole := piece.size
	if piece.shown.size() > 1:
		piece.lets_go = now + maxf((piece.life - now + piece.born) / piece.shown.size(), 0.2) * randf_range(0.4, 1.6)
		piece.shown.remove_at(0)
		limb = FcPiece.new()
		limb.node = Node3D.new()
		limb.node.transform = Transform3D(piece.node.basis, shown.global_transform * shown.mesh.get_aabb().get_center())
		add_child(limb.node)
		shown.reparent(limb.node)
		limb.shown = [shown]
		limb.ship = piece.ship
		limb.spin = piece.spin
		limb.away = piece.away + piece.spin.cross(limb.node.position - from)
		limb.fire = piece.fire
		_pieces.append(limb)
	limb.is_skeleton = false
	limb.burns = false
	if limb != piece:
		limb.size = shown.mesh.get_aabb().get_longest_axis_size()
	limb.born = now
	limb.leaves = randf_range(THINS.x, THINS.y)
	limb.life = randf_range(DRIFTS.x, DRIFTS.y) + limb.leaves
	var out := (limb.node.position - from).normalized() + Vector3(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4), randf_range(-0.4, 0.4))
	limb.own_way = out * whole * randf_range(0.02, 0.045)
	limb.own_spin = Vector3(randf_range(-0.16, 0.16), randf_range(-0.16, 0.16), randf_range(-0.16, 0.16))


## Moves a piece that is pulled into the middle of an explosion: first outward until it stops, then
## inward faster and faster, stretched toward the middle. The closest pieces go first.
static func _fall(piece: FcPiece, share: float, age: float, stage: FcStage) -> void:
	var out := 1.0 - pow(maxf(1.0 - share / piece.back, 0.0), 3.0)
	var off := piece.off + piece.away * out
	var pulled := maxf((share - piece.back) / (1.0 - piece.back), 0.0)
	var left := 1.0 - pow(pulled, 1.6 + 1.4 * clampf(off.length() / (piece.off + piece.away).length(), 0.0, 1.0))
	off = off.rotated(Vector3.UP, -1.7 * pow(pulled, 3.0)) * left
	piece.node.position = piece.middle + piece.ship * age + off
	if stage.seconds > 0.0 and piece.spin.length_squared() > 0.0001:
		piece.turn = piece.turn.rotated(piece.spin.normalized(), piece.spin.length() * stage.seconds)
	var along := off.normalized()
	var wide := maxf(left, 0.001) * (1.0 - 0.6 * pulled)
	var long := maxf(left, 0.001) * (1.0 + 1.6 * pulled) - wide
	piece.node.basis = Basis(Vector3.RIGHT * wide + along * along.x * long, Vector3.UP * wide + along * along.y * long,
			Vector3.BACK * wide + along * along.z * long) * piece.turn
	if piece.burns:
		stage.lights.glow(piece.node.position, 14.0 * FcStage.grain + piece.size * 1.5, 0.13 * left, piece.fire)


static func _crumble(piece: FcPiece, stage: FcStage) -> void:
	var scene := FcEffects.FcScene.new()
	scene.at = piece.node.position
	scene.length = piece.size
	scene.velocity = piece.ship + piece.away
	stage.effects.play(piece.crumbles, scene)


## Draws the light, smoke and embers of a burning piece.
static func _burn(piece: FcPiece, age: float, stage: FcStage) -> void:
	var hot := exp(-age * 0.7)
	var at := piece.node.position
	stage.lights.glow(at, 14.0 * FcStage.grain + piece.size * 1.5, 0.13 * hot, piece.fire)
	if stage.seconds <= 0.0 or piece.fire.a < 0.0 or randf() > stage.seconds * 14.0 * hot:
		return
	var wide := clampf(piece.size * 0.16, 0.8 * FcStage.grain, 6.0)
	var slow := (piece.ship + piece.away) * 0.35
	if piece.fire.a > 0.0:
		stage.effects.smoke.add(FcMotes.Smoke.PUFF, stage.now, randf_range(1.2, 2.6), at, slow, Vector2(wide, wide * 3.2),
				Color(0.022, 0.019, 0.02, 0.55 * piece.fire.a), 1.4 * hot, 0.6)
	stage.effects.fire.add(FcMotes.Fire.EMBER, stage.now, randf_range(0.5, 1.4), at, slow + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 14.0 * FcStage.grain,
			Vector2(0.7, 0.3) * FcStage.grain, Color(piece.fire, 1.0), 3.0, 0.8)
