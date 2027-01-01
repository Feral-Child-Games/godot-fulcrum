class_name FcEtherBody
extends FcShipBody
## Draws a ship of glowing gas (see [FcEtherRecord]): a small core, and gas and tendrils that trail
## behind it along the path the ship has flown. It has no separate engine flames, shield or damage
## marks. The gas itself shows thrust, hits, how strong the ship still is, and its end.

const NODES := 8                    ## Number of points on the line along which the gas lies.
const BEND := 0.21                  ## Largest angle by which the line turns at a point, in radians.
## Angle by which the line sways at each point, sideways (x) and up (y), in radians.
const STIRS := Vector2(0.17, 0.10)
const DRIFTS := 0.45                ## Speed at which the swaying moves down the line.
## How far the tendrils draw together at top speed without thrust, where 1 is full thrust.
const SWEPT := 0.8
const HITS := 3                     ## Number of hits that are shown at once.
## Hits less than this many seconds apart, at nearly the same place, are shown as one.
const TOGETHER := 0.10
const FORMS := 1.5                  ## Seconds in which the ship appears when it arrives.
## Seconds until nothing is left of a destroyed ship, by [enum FcEtherRecord.End].
const LETS_GO: Array[float] = [3.4, 1.3]
## Effect that is played when it is destroyed, by [enum FcEtherRecord.End].
const LOST: Array[StringName] = [&"ether_loosed", &"ether_snapped"]
## Effects that are not played for it.
const NOT_SHOWN: Array[StringName] = [&"disabled", &"repaired"]

static var _currents := FastNoiseLite.new()

var ether: FcEtherModel

var _tint: Color
var _core := MeshInstance3D.new()
var _gas := MeshInstance3D.new()
var _pose: FcFlightPose
var _line := PackedVector3Array()   ## Position of each point of the line in the scene.
var _rolls := PackedFloat32Array()
var _seed := 0.0
var _is_new := true
var _now := 0.0

## If [code]true[/code], the core is on the hidden side of the opening of a gate.
var _is_beyond := false
var _power := Vector4.ZERO          ## Engines, lamps, ions and cloak of the ship, each from 0 to 1.
var _thrust := 0.0
var _together := 0.0                ## How far the tendrils are drawn together: 0 at rest, 1 at full thrust.
var _run := 0.0                     ## How far the light has moved along the gas.
var _formed := 1.0
var _forms_in := 0.0                ## Seconds until it has appeared completely.
var _strength := 1.0
var _fired := -100.0
var _heat := 0.0                    ## Light that swells when it fires, 0 to 1.
var _loose := 0.0                   ## How far it has come apart after it was destroyed, 0 to 1.
var _next_hit := 0
var _last_hit := Vector4(0.0, 0.0, 0.0, -100.0)
var _hard := Vector4.ZERO           ## Strength of each hit.


func _init(from: FcHullModel, mass: float, number: int, tint: Color) -> void:
	model = from
	_tint = tint
	ether = from.ether
	_pose = FcFlightPose.new(from.size.z, mass)
	weight = _pose.weight
	_seed = fmod(number * 0.618, 1.0) * 10.0
	_core.mesh = ether.core
	_core.material_override = _tinted(ether.core_material)
	_core.position.z = ether.core_at
	_gas.mesh = ether.gas
	_gas.material_override = _tinted(ether.gas_material)
	_gas.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_core)
	add_child(_gas)
	_line.resize(NODES)
	_rolls.resize(NODES)
	for i in NODES:                 # straight, until it flies
		_share(StringName("node%d" % i), Vector4(0.0, 0.0, ether.core_at - _step() * i, 0.0))
	_tell()
	_share(&"last", Vector4(0.0, 0.0, ether.record.motes, 0.0))


## Returns the material, or a copy with the ship's own color. Ships without one share the material.
func _tinted(material: ShaderMaterial) -> ShaderMaterial:
	if _tint == Color.WHITE:
		return material
	var own := material.duplicate() as ShaderMaterial
	own.set_shader_parameter(&"tint", _tint)
	return own


func is_built() -> bool:
	return false


func effect_for(effect: StringName) -> StringName:
	if effect in NOT_SHOWN or effect == &"cook" and _snaps():
		return &""
	return LOST[ether.record.end] if effect in [&"small_death", &"big_death"] else effect


func own_colour() -> Color:
	return FcStage.linear(ether.record.color.lerp(ether.record.near_color, 0.35) * _tint)


# --- One drawn frame ----------------------------------------------------------

func fly(any: FcActor, turn: float, push: float, climb: float, stage: FcStage) -> void:
	var ship := any as FcShipState             # only ships can have this look
	_now = stage.now
	var dead := 1.0 if ship.disabled or ship.dying > 0.0 else 0.0
	_pose.fly(turn, push, climb, dead, ship.id, stage.seconds)
	_core.basis = _pose.basis()
	var works := 0.0 if dead else _power.x * (1.4 if ship.intent.afterburner else 1.0)
	_thrust = lerpf(_thrust, works, 1.0 - exp(-5.0 * stage.seconds))
	var swept := minf(ship.velocity.length() / maxf(ship.top_speed, 0.1), 1.0) * SWEPT
	var close := maxf(maxf(minf(works, 1.0), swept), clampf(ship.jump_time / FcShipView.FULL_SPIN_UP, 0.0, 1.0) * 1.25)
	var taut := ship.dying > 0.0 and _snaps()       # the gas contracts and glows
	_together = lerpf(_together, 1.25 if taut else close, 1.0 - exp(-(9.0 if taut else 2.6 if close > _together else 0.9) * stage.seconds))
	_run += stage.seconds * 0.75 * _thrust
	_forms_in = maxf(_forms_in - stage.seconds, 0.0)
	_formed = 1.0 - _forms_in / FORMS
	_strength = lerpf(_strength, 1.0 if taut else _strength_of(ship), 1.0 - exp(-(9.0 if taut else 2.5) * stage.seconds))
	_trail(_core.basis.get_euler().z, stage.seconds)
	_tell()
	_heat = lerpf(_heat, 1.0 if taut else exp(-maxf(_now - _fired, 0.0) * 4.5), 1.0 - exp(-14.0 * stage.seconds))
	_share(&"last", Vector4(_heat, 0.0, _aboard(ship), 0.22 if is_mine else 0.0))
	stage.lights.glow(global_position, 20.0 + model.size.z * 0.9, (0.05 + 0.10 * _thrust) * _formed * _strength * (1.0 - _power.w) * float(not _is_beyond), own_colour())


## Returns how strong the gas looks, from 0 to 1, by the shield and armor that are left.
static func _strength_of(ship: FcActor) -> float:
	if ship.dying > 0.0:
		return 0.05
	if ship.disabled:
		return 0.14
	var armor := ship.armor / maxf(ship.max_armor, 1.0)
	var shield := ship.shield / ship.max_shield if ship.max_shield > 0.0 else armor
	return smoothstep(-0.05, 0.75, (clampf(shield, 0.0, 1.0) + clampf(armor, 0.0, 1.0)) * 0.5)


func _aboard(ship: FcActor) -> float:
	var many := -1
	for bank in ship.banks:
		if bank.weapon.guidance == FcWeaponRecord.Guidance.BAY:
			many = maxi(many, 0) + bank.aboard()
	return ether.record.motes if many < 0 else mini(many, ether.record.motes)


func _step() -> float:
	return ether.tail * ether.reach / (NODES - 1.0) * (1.0 + 0.30 * minf(_together, 1.0))


## Moves the line. Each point stays where it was in the scene, except that the one before it pulls
## it along. So the line follows the path of the ship. Within the [code]lag[/code] of the entry it
## becomes straight again, and it always sways a little.
func _trail(roll: float, seconds: float) -> void:
	var step := _step()
	var before := Vector2(0.0, ether.core_at)       # across, and toward the nose
	var is_far := _is_new or to_local(_line[0]).length() > step * NODES * 3.0
	var each := 1.0 - exp(-seconds * FcCampaignRules.TICKS_PER_SECOND * (NODES - 1.0) / maxf(ether.record.lag, 0.1))
	var stir := STIRS * ether.record.sway * (1.0 - 0.6 * minf(_together, 1.0))
	var straight := Vector2.UP                      # astern
	var up := 0.0
	_is_new = false
	for i in NODES:
		if i > 0:
			var was := to_local(_line[i])
			var bend := 0.0 if is_far else straight.angle_to(Vector2(was.x, was.z) - before)
			var down := i / (NODES - 1.0) * 1.6 - _now * DRIFTS
			bend = lerpf(bend, _wander(down) * stir.x, each)
			straight = straight.rotated(BEND * tanh(bend / BEND))
			before += straight * step
			up += _wander(down + 40.0) * stir.y * step
		_rolls[i] = roll if i == 0 or is_far else lerpf(_rolls[i], _rolls[i - 1], each)
		_line[i] = to_global(Vector3(before.x, 0.0, before.y))
		_share(StringName("node%d" % i), Vector4(before.x, up, before.y, _rolls[i]))


## Returns smooth noise from about -1 to 1 that is different for each ship.
func _wander(at: float) -> float:
	return _currents.get_noise_2d(at * 100.0, _seed * 1000.0) * 1.8


func _tell() -> void:
	_share(&"state", Vector4(_thrust, minf(_together, 1.25), _run, _seed))
	_share(&"life", Vector4(_formed, _strength, _power.w, _power.z))


func _share(key: StringName, value: Variant) -> void:
	_core.set_instance_shader_parameter(key, value)
	_gas.set_instance_shader_parameter(key, value)


func cut(mouth: Plane) -> bool:
	_is_beyond = mouth.normal != Vector3.ZERO and not mouth.is_point_over(global_position)
	_share(&"mouth", Vector4(mouth.normal.x, mouth.normal.y, mouth.normal.z, mouth.d))
	return true


func show_value(key: StringName, value: Variant) -> void:
	if key != &"power":
		return
	_power = value
	if _is_new:                     # on show in port, where nothing calls fly()
		_thrust = _power.x * 0.4
		_tell()


# --- What happens to it ---------------------------------------------------------

func take_blow(at: Vector3, harm: float, now: float) -> bool:
	var place := Vector3(_last_hit.x, _last_hit.y, _last_hit.z)
	if now - _last_hit.w < TOGETHER and at.distance_to(place) < model.size.z * 0.15:
		return false
	_last_hit = Vector4(at.x, at.y, at.z, now)
	_hard[_next_hit] = clampf(0.3 + sqrt(harm) * 0.07, 0.3, 1.2)
	_share(&"hard", _hard)
	_share(StringName("hit%d" % _next_hit), _last_hit)
	_next_hit = (_next_hit + 1) % HITS
	return true


func knock(where: Vector3, share: float) -> void:
	_pose.knock(Vector2(where.x / model.size.x, where.z / model.size.z) * 2.0, share * 0.5)


func glow_from_firing() -> void:
	_fired = _now


func form(by_jump: bool) -> void:
	_forms_in = FORMS * (0.55 if by_jump else 1.0)
	_formed = 1.0 - _forms_in / FORMS
	_tell()


func _snaps() -> bool:
	return ether.record.end == FcEtherRecord.End.SNAP


func let_go(since: float) -> bool:
	_loose = minf(since / LETS_GO[ether.record.end], 1.0)
	_gas.extra_cull_margin = model.size.z       # its tendrils now fly farther out
	_share(&"last", Vector4(_heat * (1.0 - _loose), _loose, -1.0 if _snaps() else 0.0, 0.0))
	return _loose >= 1.0


func cast(is_shadow: bool) -> void:
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func has_own_lights() -> bool:
	return false


## Returns the nose of the core, from which all shots leave.
func muzzle_of(_mount: int, _barrel: int, _place: Vector2, _way: float, at: float) -> FcMuzzle:
	_fired = at
	return FcMuzzle.on(self, Vector3(0.0, 0.0, ether.core_at + ether.record.core_length * model.size.z * 0.55))


func spot_at(out: float, angle: float) -> Vector3:
	return Vector3(cos(angle) * out * model.size.x * 0.4, 0.0, sin(angle) * out * model.size.z * 0.4)


## Returns an empty array, because no wreckage is left.
func break_up(_share_of: float) -> Array[FcWrecks.FcPart]:
	return []
