class_name FcCrossing
extends RefCounted
## Draws a ship on its way through a gate. In the simulation, the ship only stands level over the
## gate. Here it turns its nose into the mouth of the gate and disappears in it from bow to stern.
## It comes out the same way and then levels off, and so does a ship that is disabled on its way in.
##
## [code]gates[/code] in [code]look.json[/code] holds the speeds. The rules of the campaign set the
## duration.

const TICKS := FcCampaignRules.TICKS_PER_SECOND
const SPARE := 2.0                  ## Distance behind the mouth at which a ship is through completely, in units.
## Distance in front of the mouth within which the flames of the engines are dimmed, in units.
const FADES := 6.0

## If [code]true[/code], the ship is through, and [FcShipView] draws it as usual again.
var is_over := false

var _view: FcShipView
var _look := FcViewLook.section("gates")
var _gate: StringName
var _mouth := Plane()               ## The plane at which the ship is cut off.
var _nose := Vector3.UP             ## The direction in which the gate turns the ship's nose.
var _turned := 1.0                  ## How far the nose has turned that way, from 0 to 1.
## If [code]true[/code], the ship is on this side when its passage ends, and then levels off.
var _flies_on := false
var _last := Vector3.ZERO           ## Its last position with all of it on this side.
var _left_at := 0.0                 ## The time of that, in seconds as in [member FcStage.now].
## Offset from its position in the simulation at that time. [constant Vector3.INF] before it is
## known.
var _off := Vector3.INF
var _pace := Vector3.ZERO           ## How fast that offset changed, in units per second.


func _init(view: FcShipView) -> void:
	_view = view


## Places the ship for this frame. Returns [code]false[/code] while all of it is behind the mouth.
func pose(ship: FcShipState, stage: FcStage) -> bool:
	var way := ship.passage
	var gate := stage.places.gate_mouth(way.gate) if way else null
	if gate:
		_gate = way.gate
		return _pass(way, gate, stage)
	is_over = not _flies_on or not _level_off(stage)
	if not is_over and stage.places.gate_mouth(_gate):
		stage.places.gate_mouth(_gate).answer(_view, 0.0)       # sparks still reach for its stern
	if is_over or _mouth.normal != Vector3.ZERO:
		_mouth = Plane()
		_view.veil = 0.0
		_view.body.cut(_mouth)
		_view.drive.seen = 1.0
	return true


## Places a ship that is in its passage. Returns [code]false[/code] while all of it is behind the
## mouth.
func _pass(way: FcPassage, gate: FcGateMouth, stage: FcStage) -> bool:
	var late := (1.0 - stage.blend) * FcCampaignRules.TICKS_PER_STEP
	var share := way.share(late)
	var out := gate.way
	var middle := gate.position
	var half := _view.length * 0.5
	var whole := _view.length + SPARE
	var hurry: float = _look["hurry"]
	var pace := whole * (1.0 - hurry) * TICKS / way.takes       # of its bow or its stern at the mouth
	_nose = out if way.comes_out else -out
	_turned = 1.0
	_flies_on = way.comes_out or share <= 0.0
	var gone := share
	if way.comes_out:
		gone = 1.0 - (1.0 + hurry) * share + hurry * share * share
		# Before that, it moves up behind the mouth, so that sparks can reach for it.
		_view.position = middle + out * (half - whole * gone - pace * maxf(way.meets() - way.time + late, 0.0) / TICKS)
		_last = middle + out * half
		_left_at = stage.now + (1.0 - share) * way.takes / TICKS
		_pace = out * pace
	elif share <= 0.0:
		var time := way.nears / TICKS
		var t := clampf((way.time - late - way.waits) / way.nears, 0.0, 1.0)
		_turned = smoothstep(0.0, 0.94, t)
		_view.position += (middle + out * half - _view.position) * t * t * (3.0 - 2.0 * t) + out * pace * time * t * t * (1.0 - t)
		if stage.seconds > 0.0 and _left_at > 0.0:
			_pace = (_view.position - _last) / stage.seconds
		_last = _view.position
		_left_at = stage.now
	else:
		gone = (1.0 - hurry) * share + hurry * share * share
		_view.position = middle + out * (half - whole * gone)
	_tip(_nose, _turned)
	_mouth = Plane(out, middle.dot(out))
	_view.veil = 0.0 if _view.body.cut(_mouth) else gone
	_view.drive.seen = clampf(_mouth.distance_to(_view.position - _view.basis.z * half) / FADES, 0.0, 1.0)
	if share < 1.0 or way.comes_out:
		gate.answer(_view, clampf((way.time - late) / way.meets(), 0.0, 1.0) if share < 1.0 else 0.0)
	return gone < 1.0


## Moves a ship from the gate to its position in the simulation. Returns [code]false[/code] once it
## is there.
func _level_off(stage: FcStage) -> bool:
	var since := stage.now - _left_at
	if _off == Vector3.INF:
		_off = _last - (_view.position - _view.velocity * since)
		_pace -= _view.velocity
	var t := since / float(_look["levels_off"])
	if t >= 1.0:
		return false
	_view.position += _off * (1.0 + 2.0 * t) * (1.0 - t) * (1.0 - t) + _pace * since * (1.0 - t) * (1.0 - t)
	_tip(_nose, _turned * (1.0 - smoothstep(0.0, 1.0, t)))
	return true


## Turns the nose of the ship toward [param way] by this share of the angle.
func _tip(way: Vector3, share: float) -> void:
	_view.basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(_view.basis.z.normalized(), way), share)) * _view.basis
