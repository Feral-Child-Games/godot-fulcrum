class_name FcTurret
extends MeshInstance3D
## A weapon on a hull, or the cover on an empty mount. A turret turns toward its target, more slowly
## the larger it is. A fixed gun does not turn. Both kick back when they fire.
##
## A shot or beam gives the exact direction with [method aim]. The turret then turns there quickly.
## For a while after the last shot it keeps the same lead on its target, instead of pointing
## straight at it.

const KICK := 0.10                  ## Distance by which it kicks back, as a share of its length.
## Largest angle by which it moves to either side without a target, in degrees.
const IDLE := 22.0
const HURRY := 3.0                  ## How many times faster it turns while it fires.
## Highest turn rate of the lightest and of the heaviest turret, in radians per second.
const TOP := Vector2(15.0, 7.0)
## Time in which a ring reaches its speed (x) and runs down (y), as a share of the time for one
## rotation.
const GATHERS := Vector2(0.25, 0.4)
## Seconds after a shot at which it begins (x) and ends (y) to turn from the line of fire to the
## target.
const KEEPS := Vector2(1.5, 3.0)

## Seconds in which rotating barrels reach their speed (x) and run down (y).
const SPIN := Vector2(0.7, 4.0)
## Speed of rotating barrels with a target ahead, as a share of their full speed.
const READY := 0.3
const AHEAD := 50.0                 ## Largest angle from the nose to such a target, in degrees.

var slot: FcShipRecord.FcSlot
var base: Node3D                    ## The ring or moving part that carries it, or [code]null[/code].
var mouths: PackedVector3Array      ## The muzzles of its barrels, relative to the weapon.
var length := 4.0                   ## Length in units.
## If [code]true[/code], it needs the position of the target, because it turns or its barrels
## rotate.
var is_led := false
var raised := 0.0:                  ## Height above its mount, in units.
	set(to):
		raised = to
		_lay(0.0)

var _arc := 0.0                     ## How far it turns to either side of its rest position, in radians.
var _used := -10.0                  ## Time of its last shot.
var _spin := 0.0                    ## Speed of its rotating barrels, as a share of their full speed.
var _roll := 0.0                    ## Rotation of those barrels, in radians.
var _angle := 0.0                   ## Its direction, as the rotation around Y in radians.
var _speed := 0.0
var _quick := 3.0
var _top := 10.0
var _home := 0.0
var _stands := Vector3.ZERO         ## Position on what carries it.
## Rate at which it circles without a target, in radians per second. 0 for one that rests.
var _round := 0.0
var _shot := 0.0                    ## Bearing of the last shot from the nose, in radians.
## If [code]true[/code], [member _lead] has not been updated since the last shot.
var _is_new := false
var _lead := 0.0                    ## Angle from the target to the line of fire, in radians.
## If [code]false[/code], it has not moved yet. In a port it stands as built.
var _has_begun := false
var _since := 100.0                 ## Seconds since the last call of [method aim].


## [param shape] has its origin at the mount and its barrels toward +Z. [param barrels] are the
## muzzles on it. [param arc] is how far it turns to either side, in degrees, and [param grown] a
## scale.
func _init(of: FcShipRecord.FcSlot, shape: Mesh, barrels: PackedVector3Array, arc: float, grown := 1.0) -> void:
	slot = of
	mesh = shape
	mouths = barrels
	scale = Vector3.ONE * grown
	length = shape.get_aabb().size.z * grown
	_arc = deg_to_rad(arc)
	_quick = clampf(24.0 / maxf(length, 1.0), 1.6, 9.0)
	_top = remap(_quick, 9.0, 1.6, TOP.x, TOP.y)
	is_led = _arc > 0.0 or slot.spins != 0.0
	_home = -deg_to_rad(slot.facing)
	_stands = FcHullMarks.swap(slot.at)
	_round = -TAU / slot.circles if slot.circles and _arc >= PI else 0.0
	_angle = _home
	_lay(0.0)


## Takes over the direction of the turret that stood here before.
func stand_as(other: FcTurret) -> void:
	_angle = other._angle
	_speed = other._speed
	_has_begun = other._has_begun
	_lay(0.0)


## Turns it for this frame. [param bearing] is the direction of its target from the nose, in radians
## clockwise, or [constant @GDScript.NAN] if there is none.
func follow(bearing: float, now: float, seconds: float, is_dead := false) -> void:
	var since := now - _used
	if slot.spins:
		_go_round(0.0 if is_dead else 1.0 if since < KEEPS.x else READY if absf(bearing) < deg_to_rad(AHEAD) else 0.0, seconds)
	if _round and (is_dead or is_nan(bearing) and _since >= KEEPS.y):
		_circle(is_dead, seconds)
	elif _arc > 0.0 and not is_dead:
		_turn(_wanted(bearing, now), not is_nan(bearing) or _since < KEEPS.y, seconds)
	elif since > 1.0:
		return
	_has_begun = true
	_since += seconds
	_lay(KICK * length * (1.0 - smoothstep(0.03, 0.35, since)) if since >= 0.0 else 0.0)


## Returns the angle to turn to, in radians from its rest position.
func _wanted(bearing: float, now: float) -> float:
	if _is_new:
		_lead = 0.0 if is_nan(bearing) else angle_difference(bearing, _shot)
		_is_new = false
	if _since < KEEPS.y:
		bearing = _shot if is_nan(bearing) else bearing + _lead * (1.0 - smoothstep(KEEPS.x, KEEPS.y, _since))
	if is_nan(bearing):
		var sway := sin(now * 0.31 + slot.at.x) if _arc > PI * 0.5 else 0.0
		return clampf(deg_to_rad(IDLE) * signf(sway) * smoothstep(0.2, 0.6, absf(sway)), -_arc, _arc)
	var off := angle_difference(_home, -_on_base(bearing))
	# If the target is outside its arc, a turret waits at the edge and a gun in the middle.
	return off if absf(off) <= _arc else signf(off) * _arc if _arc > PI * 0.5 else 0.0


## Turns it toward an angle like a critically damped spring. The exact solution is used, so it
## behaves the same at any frame rate.
func _turn(to: float, has_aim: bool, seconds: float) -> void:
	var off := _angle - _home - to
	if _arc >= PI:                          # otherwise it must turn within its arc
		off = wrapf(off, -PI, PI)
	var quick := _quick * (HURRY if _since < KEEPS.x else 1.0 if has_aim else 0.3)
	var pull := (_speed + quick * off) * seconds
	var fades := exp(-quick * seconds)
	var step := (off + pull) * fades - off
	_speed = clampf((_speed - quick * pull) * fades, -_top, _top)
	_angle += clampf(step, -_top * seconds, _top * seconds)


## Rotates its barrels around their axis.
func _go_round(wanted: float, seconds: float) -> void:
	_spin = move_toward(_spin, wanted, seconds / (SPIN.x if wanted > _spin else SPIN.y))
	_roll = wrapf(_roll + _spin * TAU / slot.spins * seconds, -PI, PI)
	rotation.z = _roll


## Returns the position of a muzzle on the weapon. If the barrels rotate, returns the one that is
## now at the place of [param barrel].
func mouth(barrel: int) -> Vector3:
	var there := mouths[barrel % mouths.size()]
	var found := there
	if slot.spins:
		var far := INF
		for each in mouths:
			var off := each.rotated(Vector3.BACK, _roll).distance_squared_to(there)
			if off < far:
				far = off
				found = each
	return found


func _circle(is_dead: bool, seconds: float) -> void:
	if not _has_begun and not is_dead:      # already turning when it first appears, and not in step with others
		_speed = _round
		_angle = randf_range(-PI, PI)
	var most := absf(_round)
	_speed = lerpf(_speed, clampf(_speed, -most, most), 1.0 - exp(-_quick * seconds))      # first slows down from a faster turn
	_speed = move_toward(_speed, 0.0 if is_dead else _round, most / absf(slot.circles) / (GATHERS.y if is_dead else GATHERS.x) * seconds)
	_angle = wrapf(_angle + _speed * seconds, -PI, PI)


func _lay(back: float) -> void:
	rotation.y = _angle
	position = _stands + Vector3(-sin(_angle) * back, raised, -cos(_angle) * back)


## Converts a bearing from the nose of the ship to one from the front of what carries it.
func _on_base(bearing: float) -> float:
	return bearing + base.rotation.y if base else bearing


## Points it along the line of a shot or beam. [param bearing] is as in [method follow].
func aim(bearing: float) -> void:
	_shot = bearing
	_is_new = true
	_since = 0.0


## Raises its barrels, for ships that fly in 3D. [param up] is the angle above the deck in radians,
## and [param most] holds the smallest and largest one in degrees.
func rise_to(up: float, most: Vector2, seconds: float) -> void:
	if _arc > 0.0:
		rotation.x = move_toward(rotation.x, -clampf(up, deg_to_rad(most.x), deg_to_rad(most.y)), _top * seconds)


## Points it along the line of a shot and lets it kick back.
func fire(bearing: float, now: float) -> void:
	aim(bearing)
	_used = now
