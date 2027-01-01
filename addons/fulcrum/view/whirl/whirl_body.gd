class_name FcWhirlBody
extends FcSolidBody
## Draws a living ship whose pods circle a seed and draw arms of light behind them (see
## [FcWhirlRecord]). Near the middle of a system it glows; farther out it is nearly dark. Before it
## fires, the pods run faster and closer to the seed, and the light is drawn into the middle for a
## moment. When it dies, the arms come loose one after the other, and it ends in a burst of light.

## Angle by which it leans toward the nose, in degrees, at rest (x) and just before it fires (y).
const LEAN := Vector2(22.0, 47.0)
## Largest angle from the nose to the target at which it is about to fire, in degrees.
const AIMS := 20.0
const HOLDS := 0.9                  ## Longest time for which the light stays drawn in, in seconds.
const SPENT := 2.4                  ## Seconds in which the pods slow down after it has fired.
const REARMS := 2.5                 ## Seconds after it has fired before the light is drawn in again.
const WAKES := 3.0                  ## Seconds in which it starts or stops to glow.
const LETS_GO := [2.9, 1.3, 2.0]    ## Seconds before its end at which each arm begins to come loose.
const GONE := 3.6                   ## Seconds until the last of its light is gone.
const FORMS := 1.6                  ## Seconds in which it appears when it arrives.
const TOGETHER := 0.30              ## Hits less than this many seconds apart are shown as one.
## Distance to a target within which it speeds up, as a multiple of the range of its weapon.
const HUNTS := 3.0
const LAMPS := 1.6                  ## Brightness of the lights on its skin.

var whirl: FcWhirlModel

var _arms: Array[MeshInstance3D] = []
var _throat: MeshInstance3D
var _burst: MeshInstance3D          ## The burst of light after it is destroyed.
var _angles := PackedFloat32Array() ## Angle of each pod at rest, in radians.
var _rests: Array[Basis] = []
var _light := Vector4(0.0, 1.0, 0.0, 0.0)
var _reach := 300.0
var _phase := 0.0                   ## Time offset, so that ships of the same type do not move in step.

var _turned := 0.0
var _ran := 0.0                     ## How far the light has moved along the arms.
var _awake := 0.0
var _is_new := true
var _wound := 0.0                   ## How far the pods have sped up, 0 to 1.
var _is_spent := false              ## If [code]true[/code], it slows down after it has fired.
var _breath := 0.0                  ## How far the light is drawn into the middle, 0 to 1.
var _held := 0.0
var _began := -100.0                ## Time at which its last shot began.
var _ended := -100.0
var _formed := 1.0
var _forms_in := 0.0
var _strength := 1.0
var _wake := Vector3.ZERO           ## Its velocity, slightly delayed. The arms trail behind it.
var _blow := Vector4(0.0, 0.0, 0.0, -100.0)
var _struck: Array[Vector2] = []    ## Strength (x) and time (y) of the last hit on each pod.


func _init(from: FcHullModel, mass: float, number: int, tint: Color) -> void:
	super(from, mass, Color.WHITE, tint)
	whirl = from.whirl
	_phase = fmod(number * 0.618, 1.0) * 40.0
	_turned = _phase
	for i in from.moving.size():
		var arm := from.whirl.record.arms[i % maxi(whirl.tones.size(), 1)]
		var paint := _made(preload("whirl_arm.gdshader"))
		paint.set_shader_parameter(&"root", arm.near_color)
		paint.set_shader_parameter(&"tail", arm.far_color)
		paint.set_shader_parameter(&"number", i * 0.37)
		_arms.append(_show(FcWhirlMesh.arm(i), paint, 1))
		var rest := from.moving[i].place
		_angles.append(atan2(rest.origin.z, -rest.origin.x))
		_rests.append(rest.basis)
		_struck.append(Vector2(0.0, -100.0))
	var disc := QuadMesh.new()
	disc.size = Vector2.ONE * 0.34
	_throat = _show(disc, _made(preload("whirl_throat.gdshader")), 0)


static func _made(shader: Shader) -> ShaderMaterial:
	var made := FcViewMaterials.make(shader)
	made.set_shader_parameter(&"noise", FcViewMaterials.noise())
	return made


func _show(mesh: Mesh, paint: ShaderMaterial, order: int) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.mesh = mesh
	made.material_override = paint
	made.set_instance_shader_parameter(&"tint", _shown[&"tint"])
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paint.render_priority = order
	if paint.shader != preload("whirl_arm.gdshader"):
		FcWhirlModel.give_tones(paint, whirl.tones)
	add_child(made)
	return made


func is_built() -> bool:
	return false


func has_own_lights() -> bool:
	return false


func effect_for(effect: StringName) -> StringName:
	return {&"small_death": &"whirl_loosed", &"big_death": &"whirl_loosed", &"disabled": &"", &"repaired": &""}.get(effect, effect)


func own_colour() -> Color:
	return FcStage.linear(whirl.tones[0].lerp(whirl.tones[whirl.tones.size() / 2], 0.6) * (_shown[&"tint"] as Color))


## Stores the range of its weapons. No weapon is drawn on it.
func arm(ship: FcActor, _shop: FcHullShop) -> void:
	_reach = 0.0
	for bank in ship.banks:
		_reach = maxf(_reach, bank.weapon.reach)


## Adds the pods. The [code]moves[/code] of the entry are not used, because this script moves them.
func give_moves(_said: Dictionary) -> void:
	super({})


func move_parts(_doing: int, _flight: Vector3, _is_dead: bool, _now: float) -> void:
	pass


# --- One drawn frame ----------------------------------------------------------

func fly(ship: FcActor, turn: float, push: float, climb: float, stage: FcStage) -> void:
	var is_dead := ship.disabled or ship.dying > 0.0
	_pose.fly(turn * 0.4, push * 0.5, climb, 1.0 if is_dead else 0.0, ship.id, stage.seconds)
	basis = _pose.basis()
	var dying := ship.dying / FcCampaignRules.TICKS_PER_SECOND if ship.dying > 0.0 else INF
	_live(ship, is_dead, stage)
	_wake = _wake.lerp(FcStage.speed(ship) / maxf(ship.top_speed * FcStage.TICKS, 1.0), 1.0 - exp(-2.0 * stage.seconds))
	_strength = lerpf(_strength, clampf((ship.shield + ship.armor) / maxf(ship.max_shield + ship.max_armor, 1.0), 0.0, 1.0), 1.0 - exp(-2.5 * stage.seconds))
	_pose_all(stage.now, dying)
	_shine(stage, dying)


## Updates whether it glows, speeds up and fires.
func _live(ship: FcActor, is_dead: bool, stage: FcStage) -> void:
	var seconds := stage.seconds
	var now := stage.now
	var fires := stage.world.beams.any(func(beam: FcBeamState) -> bool: return beam.owner == ship.id)
	if fires:
		if now - _ended > 0.5:
			_began = now
			_wound = maxf(_wound, 0.6)
			_breath = 0.0
		_ended = now
		_is_spent = true
	var prey := stage.world.actor(ship.target) if not is_dead else null
	var off := prey.position - ship.position if prey and prey.faction != ship.faction else Vector2.INF
	var hunts := off.is_finite() and off.length() < _reach * HUNTS
	var is_winding := hunts and not _is_spent
	if fires or is_winding:
		_wound = minf(_wound + seconds / maxf(whirl.record.winds_for / FcCampaignRules.TICKS_PER_SECOND, 0.1), 1.0)
	else:
		_wound = maxf(_wound - seconds / SPENT, 0.0)
		_is_spent = _is_spent and _wound > 0.05
	# The light is drawn in when the target is nearly in range and ahead, for a limited time.
	var is_close := hunts and not fires and _wound > 0.7 and now - _ended > REARMS and off.length() < _reach * 1.2 \
			and absf(bearing_of(rad_to_deg(off.angle()) + 90.0)) < deg_to_rad(AIMS)
	_held = _held + seconds if is_close else maxf(_held - seconds * 0.5, 0.0)
	_breath = move_toward(_breath, 1.0 if is_close and _held < HOLDS else 0.0, seconds / 0.52)
	var feeds := 1.0
	if whirl.record.feeds_within > 0.0:
		feeds = 1.0 - smoothstep(1.0, 2.0, ship.position.length() / whirl.record.feeds_within)
	_awake = move_toward(_awake, 0.0 if is_dead else maxf(feeds, 1.0 if hunts else 0.0), 1.0 if _is_new else seconds / WAKES)
	_is_new = false
	_forms_in = maxf(_forms_in - seconds, 0.0)
	if _forms_in > 0.0:
		_formed = 1.0 - _forms_in / FORMS
	var spin := (0.030 + 0.115 * _wakes() + 1.35 * _winds()) * (0.15 if ship.dying > 0.0 else 1.0)
	_turned += spin * TAU * seconds
	_ran += (0.10 + 0.55 * _wakes() + 2.6 * _winds()) * seconds


func _wakes() -> float:
	return smoothstep(0.0, 1.0, _awake)


func _winds() -> float:
	return pow(smoothstep(0.0, 1.0, _wound), 1.6)


## Returns the transform from the axes of its shaders, with X to starboard, Y to the nose and Z up,
## to the body.
func _frame(now: float) -> Transform3D:
	var since := now - _began
	var kick := exp(-since * 2.2) * smoothstep(0.0, 0.07, since)
	var lean := Basis(Vector3.RIGHT, deg_to_rad(lerpf(LEAN.x, LEAN.y, smoothstep(0.1, 0.85, _wound)))) \
			* Basis(Vector3.BACK, 0.05 * sin((now + _phase) * 0.7))
	return Transform3D(lean, lean.y * whirl.measure * -0.10 * kick)


func _pose_all(now: float, dying: float) -> void:
	var t := now + _phase
	var wakes := _wakes()
	var winds := _winds()
	var since := now - _began
	var kick := exp(-since * 2.2) * smoothstep(0.0, 0.07, since)
	var flare := exp(-since * 1.5)
	var frame := _frame(now)
	var strips := frame * Transform3D(Basis(Vector3.LEFT, Vector3.BACK, Vector3.UP).scaled(Vector3.ONE * whirl.measure), Vector3.ZERO)
	var far := 0.60 - 0.17 * winds - 0.05 * _breath + 0.17 * kick + 0.012 * sin(t * 1.1)
	var power := (lerpf(0.045 + 0.015 * sin(t * 1.3), 0.72, wakes) * (1.0 + 0.35 * winds) + flare * 0.9) \
			* lerpf(0.55, 1.0, _strength) * (1.0 - _light.w)
	var lag := strips.basis.inverse() * global_basis.inverse() * _wake * whirl.measure * 0.36
	for i in _arms.size():
		var loose := clampf((LETS_GO[i % LETS_GO.size()] - dying) / 2.6, 0.0, 1.0)
		var struck := now - _struck[i].y
		var push := _struck[i].x * exp(-struck * 3.0) * smoothstep(0.0, 0.05, struck)
		var angle := _angles[i] + _turned
		var out := far * (1.0 + 0.03 * sin(t * 0.8 + i * 2.0)) + loose * 0.30
		var side := Vector3(cos(angle), sin(angle), 0.0)
		if _moving:
			var pod := _moving.nodes[i]
			var tumble := t * (0.25 + 0.2 * i) + loose * loose * 3.0
			pod.transform = Transform3D(frame.basis * Basis(Vector3.UP, _turned) * _rests[i] * Basis(Vector3.LEFT, tumble),
					strips * (side * (out + push * 0.10) + Vector3.BACK * (0.05 * sin(t * 0.9 + i * 2.1) + push * 0.08)))
			_tell(pod, &"power", Vector4(_light.x, LAMPS * (0.12 + 1.2 * power) * (1.0 - loose) * (1.0 - 0.7 * _breath), _light.z, _light.w))
		_arms[i].transform = strips
		var full := lerpf(0.55, 1.15, wakes) * smoothstep(0.0, 1.0, _formed)
		var values := {&"pod_at": angle, &"pod_far": out, &"ran": _ran, &"wind": lerpf(1.25, 3.7, wakes) + 5.6 * winds,
				&"power": power * (1.0 - 0.6 * push * (0.5 + 0.5 * sin(t * 71.0 + i))) * (1.0 - 0.75 * _breath) * _formed,
				&"grown": lerpf(0.05, full, smoothstep(0.05, 1.1, since)), &"heat": clampf(winds * 0.45 + flare * 0.4, 0.0, 1.0),
				&"drain": _breath, &"loose": loose, &"pinch": 1.0 - 0.35 * winds + 0.5 * kick, &"blow": _blow,
				&"lag": -lag * (1.0 - 0.6 * winds)}
		var paint := _arms[i].material_override as ShaderMaterial
		for key: StringName in values:
			paint.set_shader_parameter(key, values[key])
	_hull.transform = Transform3D(frame.basis * Basis(Vector3.UP, _turned * 0.35)
			* Basis.from_scale(Vector3.ONE * (1.0 + 0.025 * sin(t * 1.9) * wakes - 0.07 * _breath + 0.05 * kick)), frame.origin)
	var spark := 1.0
	if dying < INF:
		spark = lerpf(1.0, 0.25 + 0.75 * absf(sin(t * 23.0) * sin(t * 9.0)), smoothstep(2.9, 1.9, dying)) * smoothstep(0.0, 0.5, dying)
	_hull.set_instance_shader_parameter(&"power", Vector4(_light.x, LAMPS * (0.12 + 1.2 * power) * spark * _formed, _light.z, _light.w))
	_throat.transform = strips
	_open_throat((lerpf(0.05, 0.75, wakes) * (1.0 + 0.22 * sin(t * 1.9)) + 1.4 * winds + 1.6 * _breath + 5.0 * flare) * spark * _formed,
			clampf(winds * 0.6 + flare, 0.0, 1.0))


func _open_throat(power: float, heat: float) -> void:
	var paint := _throat.material_override as ShaderMaterial
	for word: Array in [[&"ran", _ran * 1.4], [&"turned", _turned], [&"power", power], [&"heat", heat],
			[&"wide", 1.0 + 7.0 * _breath], [&"there", 1.0 - _light.w]]:
		paint.set_shader_parameter(word[0], word[1])


## Lights the scene around it.
func _shine(stage: FcStage, dying: float) -> void:
	var flare := exp(-(stage.now - _began) * 1.5)
	var bright := (lerpf(0.05, 0.75, _wakes()) + 1.4 * _winds() + 3.0 * flare) * _formed * (1.0 - _light.w) * minf(dying, 1.0)
	var tone := own_colour()
	stage.lights.glow(global_transform * (_frame(stage.now) * Vector3(0.0, whirl.measure * 0.25, 0.0)), whirl.measure * (1.6 + 1.2 * flare), 0.16 * bright, tone)


func show_value(key: StringName, value: Variant) -> void:
	super(key, value)
	if key == &"power":
		_light = value
		if _began < -99.0 and _awake == 0.0:            # on show in port, where nothing calls fly()
			_awake = 1.0
			_pose_all(0.0, INF)


# --- What happens to it ---------------------------------------------------------

func take_blow(at: Vector3, harm: float, now: float) -> bool:
	if now - _blow.w < TOGETHER:
		return false
	var hard := clampf(0.3 + sqrt(harm) * 0.07, 0.3, 1.0)
	var strips := _throat.transform
	var place := strips.affine_inverse() * at
	_blow = Vector4(place.x, place.y, place.z, now)
	var nearest := 0
	for i in _angles.size():
		if absf(angle_difference(_angles[i] + _turned, atan2(place.y, place.x))) < absf(angle_difference(_angles[nearest] + _turned, atan2(place.y, place.x))):
			nearest = i
	for i in _struck.size():
		_struck[i] = Vector2(hard * (1.0 if i == nearest else 0.25), now)
	return true


func muzzle_of(_mount: int, _barrel: int, _place: Vector2, _way: float, now: float) -> FcMuzzle:
	return FcMuzzle.on(self, _frame(now) * Vector3(0.0, whirl.measure * 0.05, 0.0))


func form(by_jump: bool) -> void:
	_forms_in = FORMS * (0.55 if by_jump else 1.0)
	_formed = 0.0


## Draws the burst of light.
func let_go(since: float) -> bool:
	if not _burst:
		_burst = _show(FcWhirlMesh.burst(), _made(preload("whirl_burst.gdshader")), 1)
		_burst.transform = _throat.transform
		for node: MeshInstance3D in _arms + _moving.nodes + ([_hull] as Array[MeshInstance3D]):
			node.hide()
	(_burst.material_override as ShaderMaterial).set_shader_parameter(&"age", since)
	var flash := exp(-since * 3.2) * 4.0
	_open_throat(flash * (1.0 - _light.w), clampf(flash * 0.4, 0.0, 1.0))
	_throat.scale = Vector3.ONE * whirl.measure * minf(1.0, flash)
	return since >= GONE


func spot_at(out: float, angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle)) * out * model.size.z * FcWhirlRecord.PODS


## Returns the pods and the seed, dark and in one piece each.
func break_up(_share: float) -> Array[FcWrecks.FcPart]:
	var parts: Array[FcWrecks.FcPart] = []
	var values := {&"hollow": -1.0, &"heat": Vector2(0.0, 2.5 + model.size.z * 0.055)}
	var origin := global_transform.affine_inverse()
	for node: MeshInstance3D in _moving.nodes + ([_hull] as Array[MeshInstance3D]):
		parts.append(FcWrecks.FcPart.make(node.mesh, model.wreck_material(), origin * node.global_transform, node.mesh.get_aabb().size.length(), values))
	return parts
