class_name FcFlightPose
extends RefCounted
## How a hull leans as it flies: into a turn, back under thrust, forward when it slows down, and
## nose up when it climbs. Hits tilt it in addition. A heavy ship leans less and more slowly, and a
## single hit hardly moves it.
##
## In constants with two numbers, the first is for the lightest and the second for the heaviest
## ship.

const ROLL := Vector2(56.0, 7.0)    ## Roll in the tightest turn, in degrees.
const PITCH := Vector2(15.0, 3.0)   ## Pitch at full thrust, in degrees.
const QUICK := Vector2(10.0, 1.8)   ## How fast the hull leans, per second.
const SETTLE := 0.72                ## Damping of the lean. Below 1 the hull goes slightly too far.
## How far a hit worth the full shield and armor would tilt the hull, in degrees.
const BLOW := Vector2(64.0, 460.0)
const SWAY := Vector2(17.5, 51.0)   ## Most degrees by which all hits together tilt the hull.
const SWAYS := Vector2(7.9, 0.45)   ## How fast the hull tilts after a hit, per second.
const CALMS := Vector2(1.7, 0.7)    ## Damping of the tilt after a hit. Below 2 the hull goes slightly too far.
## How strongly a hit at the bow or stern tilts the hull, relative to one at the side.
const NOD := Vector2(0.5, 1.25)
const GATHERS := Vector2(0.0, 1.2)  ## Seconds over which hits add up or cancel each other.
const LIGHT := 10.0                 ## Mass of the lightest ship, in tons.
const HEAVY := 2000.0               ## Mass of the heaviest ship, in tons.
const SMALL := 20.0                 ## Length of the shortest ship, in units.
const LARGE := 220.0                ## Length of the longest ship, in units.
const LIST := Vector2(13.0, 6.0)    ## Roll (x) and pitch (y) of a disabled ship, in degrees.

## How heavy the ship looks, by its mass and length, from 0 for a fighter to 1 for a carrier.
var weight := 0.0

var _roll := 0.0
var _pitch := 0.0
var _roll_speed := 0.0
var _pitch_speed := 0.0
var _sway := Vector2.ZERO           ## Roll and pitch caused by hits, in radians.
var _sway_speed := Vector2.ZERO
var _blows := Vector2.ZERO          ## Hits that still have to move the hull.
var _slow := 0.0                    ## Where the ship lies between the two numbers for hits, from 0 to 1.
var _sways := 0.0                   ## Its value of [constant SWAYS].


func _init(length: float, mass: float) -> void:
	var by_mass := log(maxf(mass, LIGHT) / LIGHT) / log(HEAVY / LIGHT)
	var by_length := log(maxf(length, SMALL) / SMALL) / log(LARGE / SMALL)
	weight = clampf(by_mass * 0.45 + by_length * 0.55, 0.0, 1.0)
	_slow = weight * weight
	_sways = SWAYS.x * pow(SWAYS.y / SWAYS.x, _slow)


## Returns the value for this ship from those for the lightest and the heaviest.
func _by_weight(ends: Vector2) -> float:
	return lerpf(ends.x, ends.y, pow(weight, 0.75))


## Moves the hull by [param seconds]. [param turn] and [param push] are the turn rate and the
## acceleration along the nose, from -1 to 1 as a share of what the ship can do. [param climb] is in
## degrees. At a [param dead] of 1 the ship is disabled and leans to a side that depends on
## [param number].
func fly(turn: float, push: float, climb: float, dead: float, number: int, seconds: float) -> void:
	var side := 1.0 if number % 2 else -1.0
	var to_roll := deg_to_rad(lerpf(turn * _by_weight(ROLL), side * LIST.x, dead))
	var to_pitch := deg_to_rad(lerpf(-push * _by_weight(PITCH) - climb, LIST.y, dead))
	var quick := _by_weight(QUICK) * lerpf(1.0, 0.25, dead)
	var left := minf(seconds, 0.25)
	while left > 0.0:                       # a spring needs short steps
		var step := minf(left, 0.2 / quick)
		left -= step
		_roll_speed += ((to_roll - _roll) * quick - 2.0 * SETTLE * _roll_speed) * quick * step
		_pitch_speed += ((to_pitch - _pitch) * quick - 2.0 * SETTLE * _pitch_speed) * quick * step
		_roll += _roll_speed * step
		_pitch += _pitch_speed * step
	var calms := lerpf(CALMS.x, CALMS.y, _slow)
	var gathers := maxf(lerpf(GATHERS.x, GATHERS.y, _slow), 0.001)
	left = minf(seconds, 0.25)
	while left > 0.0:
		var step := minf(left, 0.2 / _sways)
		left -= step
		var passed := _blows * (1.0 - exp(-step / gathers))
		_blows -= passed
		_sway_speed += passed - (_sway * _sways + _sway_speed * calms) * _sways * step
		_sway += _sway_speed * step


## Pushes the hull by a hit. [param where] is its place, from -1 to 1 across and along the hull, and
## [param share] the damage as a share of the full shield and armor.
func knock(where: Vector2, share: float) -> void:
	var most := deg_to_rad(lerpf(SWAY.x, SWAY.y, _slow))
	# The farther the hull is tilted already, the less the next hit adds.
	var speed := (_sway_speed + _blows) / _sways
	var room := maxf(1.0 - sqrt(_sway.length_squared() + speed.length_squared()) / most, 0.0)
	var give := minf(deg_to_rad(lerpf(BLOW.x, BLOW.y, _slow)) * share, most) * room * _sways
	_blows += Vector2(where.x, -where.y * lerpf(NOD.x, NOD.y, _slow)).limit_length(1.0) * give


## Returns how fast the hull turns around its own axes, in radians per second.
func tumble() -> Vector3:
	return Vector3(_pitch_speed + _sway_speed.y, 0.0, _roll_speed + _sway_speed.x)


## Returns the orientation of the hull relative to its heading.
func basis() -> Basis:
	return Basis(Vector3.RIGHT, _pitch + _sway.y) * Basis(Vector3.BACK, _roll + _sway.x)
