class_name FcWingman
extends RefCounted
## Moves a ship slightly while it keeps formation. The simulation holds such a ship exactly in
## place, so without this a group would look like copies of one ship. The drawn ship follows a turn
## or a change of speed a moment late, moves slightly too far, and corrects its position now and
## then. The simulation does not change.

## Seconds after which the lightest and the heaviest ship follow their leader.
const LATE := Vector2(0.4, 0.9)
const TEMPER := 0.6                 ## Share by which these times vary between ships.
## Largest distance from its true position, for the lightest and the heaviest ship, as a share of
## its length.
const STRAY := Vector2(0.2, 0.14)
const SWING := 40.0                 ## Largest angle from its true heading, in degrees.
## Shortest and longest time between two corrections, as multiples of its delay.
const REST := Vector2(6.0, 18.0)
const IDLE := 0.15                  ## Share of the largest correction up to which its engines stay off.
const DIP := 0.4                    ## How far it leans in the largest correction.
const NOD := 4.0                    ## Angle by which its nose turns in the largest correction, in degrees.
## Share of [constant DIP] and [constant NOD] that can remain between corrections.
const TRIM := 0.5
const FADE := 0.5                   ## Seconds in which it changes to and from its true position.
const ALARM := 4.0                  ## Seconds for which it is drawn at its true position after a hit.

var is_following := false           ## If [code]false[/code], the ship is drawn at its true position.
var turn := 0.0                     ## How hard it turns as drawn, for [method FcShipBody.fly].
var push := 0.0                     ## How hard it accelerates as drawn, for [method FcShipBody.fly].
var burn := 0.0                     ## How brightly its engines burn, 0 to 1.
var aside := Vector2.ZERO           ## Offset from its true position on the plane, in units.
var swing := 0.0                    ## Angle from its true heading, in degrees.

var _late := 0.0
var _lean := 0.0
var _most := 0.0
## Its own random numbers, so that those of the simulation do not change.
var _dice := RandomNumberGenerator.new()
var _share := 0.0
var _calm_at := 0.0
var _turn_seen := 0.0
var _push_seen := 0.0
var _burn_seen := 0.0
var _off := Vector2.ZERO
var _off_speed := Vector2.ZERO
var _yaw := 0.0
var _aim := Vector2.ZERO            ## The offset it now corrects to, with the nose pointing up.
var _trim := 0.0                    ## How far it leans between corrections, from -1 (left) to 1 (right).
var _next_aim := 0.0


## [param weight] is from 0 for a fighter to 1 for a carrier. The same [param number] always gives
## the same behavior.
func _init(number: int, length: float, weight: float) -> void:
	_dice.seed = hash(number)
	_late = lerpf(LATE.x, LATE.y, weight) * _dice.randf_range(1.0 - TEMPER, 1.0 + TEMPER)
	_lean = _dice.randf_range(1.0 - TEMPER, 1.0 + TEMPER * 0.5)
	_most = length * lerpf(STRAY.x, STRAY.y, weight)


## Draws it at its true position for [constant ALARM] seconds.
func alarm(now: float) -> void:
	_calm_at = now + ALARM


## Updates it for this frame. [param true_turn] and [param true_push] are how hard the ship really
## turns and accelerates, as shares of what it can do.
func fly(ship: FcShipState, true_turn: float, true_push: float, stage: FcStage) -> void:
	var leader := _followed(ship, stage)
	_share = move_toward(_share, 1.0 if leader else 0.0, stage.seconds / FADE)
	is_following = _share > 0.0
	turn = true_turn
	push = true_push
	if not is_following:
		_turn_seen = turn
		_push_seen = push
		_burn_seen = ship.engines
		_off = Vector2.ZERO
		_off_speed = Vector2.ZERO
		_yaw = 0.0
		burn = 0.0
		return
	var step := minf(stage.seconds, 0.1)
	var seen := 1.0 - exp(-step / _late)
	_turn_seen += (turn - _turn_seen) * seen
	_push_seen += (push - _push_seen) * seen
	_burn_seen += ((leader if leader else ship).engines - _burn_seen) * seen

	if stage.now >= _next_aim:
		_next_aim = stage.now + _late * _dice.randf_range(REST.x, REST.y)
		_aim = Vector2.from_angle(_dice.randf() * TAU) * _most * _dice.randf_range(0.5, 1.3)
		_trim = _dice.randf_range(-TRIM, TRIM)
	var nose := FcBody.direction(ship.heading)
	var quick := 0.45 / _late
	# How far it falls behind, limited so that it does not stay at the largest distance.
	var slip := minf(ship.thrust * FcStage.TICKS * FcStage.TICKS, _most / (_late * _late))
	var moving := 0.4 + 0.6 * minf(ship.velocity.length() / maxf(ship.top_speed, 0.1), 1.0)
	var fix := ((_aim.rotated(deg_to_rad(ship.heading)) * moving - _off) * quick - 1.4 * _off_speed) * quick
	_off_speed += (nose * slip * (_push_seen - push) + fix) * step
	_off += _off_speed * step
	fix = (fix / (_most * quick * quick)).limit_length(1.0)
	var side := clampf(_trim * moving - fix.dot(nose.orthogonal()), -1.0, 1.0)      # to its right
	_yaw += ((_turn_seen - true_turn) * ship.turn_rate * FcStage.TICKS + (NOD * side - _yaw) / _late) * step

	var share := smoothstep(0.0, 1.0, _share)
	aside = _off.normalized() * _most * tanh(_off.length() / _most) * share
	swing = SWING * tanh(_yaw / SWING) * share
	# It leans as soon as the leader turns, and until it has turned itself.
	turn = lerpf(turn, clampf(((true_turn + _turn_seen) * 0.7 + DIP * side) * _lean, -1.0, 1.0), share)
	push = lerpf(push, _push_seen, share)
	burn = clampf(_burn_seen + maxf(fix.dot(nose) - IDLE, 0.0), 0.0, 1.0) * share


## Returns the leader, or [code]null[/code] if the ship must be drawn at its true position: while it
## fires, is the player's target, was just hit or is not at the speed of its leader.
func _followed(ship: FcShipState, stage: FcStage) -> FcShipState:
	var leader := stage.world.ship(ship.intent.station)
	var me := stage.world.player_ship()
	if not leader or ship.intent.weapons or stage.now < _calm_at or me and me.target == ship.id \
			or leader.velocity.distance_squared_to(ship.velocity) > 0.3:
		return null
	return leader
