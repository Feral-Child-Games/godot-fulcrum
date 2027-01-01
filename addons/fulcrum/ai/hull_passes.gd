class_name FcHullPasses
extends Object
## Lets AI ships fly around a large hull instead of over it, with the rule
## [member FcCampaignRules.hull_to_hull]. A much smaller ship turns aside in front of the hull,
## flies along it while it fires, and comes round again at its end. A larger one stops beside the
## hull and fires.

const LARGE := 64.0                 ## Length in units up to which ships fly over a hull as usual.
## How many times longer than the ship a hull must be for the ship to fly along it.
const TIMES := 3.0
const SKIM := 30.0                  ## Distance in units that a ship flying along a hull keeps from it.
## Up to this many times [constant SKIM] from the hull, a fast ship glides with its engine off.
const GLIDE := 6.0
const PACE := 0.4                   ## Share of its top speed above which a ship glides.
const TURNING := 140.0              ## Degrees that a ship may have to turn before it can thrust away from the hull.
const NEARER := 0.65                ## Where ships aim, from 0 for the middle of the hull to 1 for its nearest side.


## Steers and fires for one step. [param aim] is the heading at which the ship hits its target, in
## degrees. Returns [code]false[/code] if the ship can fly as usual.
static func fly(ship: FcLiveShip, brain: FcBrain, target: FcActor, aim: float, s: FcSituation) -> bool:
	var size := s.sim.hull_size(target)
	if size <= LARGE:
		return false
	var own := s.sim.hull_size(ship)
	var middle := target.position - ship.position
	var way := FcHullEdge.toward(ship.position, target)
	var gap := way.length() - own * 0.45
	var inward := way.normalized() if gap > 0.0 else middle.normalized()
	var drift := ship.velocity - target.velocity
	var closing := maxf(drift.dot(inward), 0.0)
	var room := closing * TURNING / maxf(ship.turn_rate, 0.5) + closing * closing / (2.0 * maxf(FcManeuvers.push_of(ship), 0.001))
	aim += wrapf(FcManeuvers.bearing(middle.lerp(way, NEARER)) - FcManeuvers.bearing(middle), -180.0, 180.0)
	if size < own * TIMES:
		if gap > room + own * 0.25:
			return false
		if closing > 0.02 * ship.top_speed:
			ship.intent.brake = true
			FcManeuvers._shoot(ship, brain, s, false, false, true)
		else:
			_aim(ship, brain, s, aim)
		return true
	room += SKIM
	if gap > maxf(room, SKIM * GLIDE):
		return false
	var along := inward.orthogonal()
	if drift.dot(along) < 0.0:
		along = -along
	if gap > room and drift.length() > PACE * ship.top_speed:
		_aim(ship, brain, s, aim)
		return true
	var out := clampf(1.0 - gap / SKIM, 0.0, 1.0) + 0.25
	FcManeuvers._seek(ship, target.velocity + (along - inward * out).normalized() * ship.top_speed, 0.2 * ship.top_speed)
	FcManeuvers._shoot(ship, brain, s, FcManeuvers.off_nose(ship, aim) <= 3.0 * maxf(ship.turn_rate, 1.0), false, true)
	return true


static func _aim(ship: FcShipState, brain: FcBrain, s: FcSituation, aim: float) -> void:
	FcManeuvers._turn(ship, aim)
	var is_on := FcManeuvers.off_nose(ship, aim) <= 3.0 * maxf(ship.turn_rate, 1.0)
	FcManeuvers._shoot(ship, brain, s, is_on, is_on, true)
