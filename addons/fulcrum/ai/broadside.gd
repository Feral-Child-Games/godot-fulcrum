class_name FcBroadside
extends Object
## Chooses which side an AI ship turns to its target, so that turrets with a limited arc can fire.
## [FcManeuvers] uses it in a fight.
##
## A ship points its nose at the target if it can do about as much damage that way, or if all its
## turrets turn all the way round.

const M := FcBrain.Maneuver         ## Short for [enum FcBrain.Maneuver].
const LOOK := 15                    ## Degrees between two bearings that are compared.
const ALL := 24                     ## Number of bearings that are compared.
const EACH := 16                    ## Ticks between two choices.
const AS_GOOD := 0.9                ## Share of the highest possible damage at which a bearing is good enough.
## How many times the damage a ship must gain to change between its nose and its side.
const STAYS := 1.2
## Weight of a degree that the ship must turn now, compared with a degree away from the bearing that
## suits its course.
const FROM_HERE := 0.5
## Degrees by which the other side must be better before the ship turns that side to the target.
const SAME_SIDE := 25.0
## Lowest bearing, in degrees from the nose, at which a ship that backs away gains distance.
const AWAY := 100.0
## Longest range, in units, that counts for [constant NEAR] and [constant FAR], even if the weapon
## reaches farther.
const LONGEST := 400.0
const NEAR := 0.4                   ## Share of the range below which the ship moves away from its target.
const FAR := 0.7                    ## Share of the range above which the ship moves toward its target.
const PACE := 0.5                   ## Highest speed toward the target or away from it, as a share of the top speed.
## Lowest share of the thrust that must act along the line to the target. Otherwise the engine stays
## off.
const ACROSS := 0.17


## Returns [code]true[/code] if a turret of this bank can only turn within an arc or stands on
## another turret.
static func is_held(ship: FcShipState, bank: FcShipState.FcBank) -> bool:
	for i in bank.mounts if FcWeaponChoice.is_turret(bank.weapon) else PackedInt32Array():
		var slot := ship.mounts[i].slot
		if slot.arc < 180.0 and slot.type.turns or slot.ring:
			return true
	return false


## Steers and fires for one step if the target should not be straight ahead. Returns
## [code]false[/code] if the ship should point its nose at the target; the caller then steers.
static func fly(ship: FcShipState, brain: FcBrain, target: FcActor, s: FcSituation) -> bool:
	var backs := brain.maneuver == M.BACK_AWAY
	if not brain.is_held or not (brain.maneuver in [M.APPROACH, M.PURSUE] or backs
			or ship.intent.settle):
		return false
	var offset := FcHullEdge.apart(s.campaign.rules, ship, target)
	if (s.clock + ship.id) % EACH == 0 or brain.side_backs != backs or not brain.side_for:
		_look_again(ship, brain, target, s, backs, wrapf(FcManeuvers.bearing(target.position - ship.position) - ship.heading, -180.0, 180.0), ship.position.distance_to(target.position))
	if brain.side == 0.0 or backs and absf(brain.side) == 180.0 or offset.length() > brain.side_for.reach:
		return false
	var line := FcManeuvers.bearing(offset)
	var off := FcManeuvers.off_nose(ship, line - brain.side)
	var turn := maxf(ship.turn_rate, 1.0)
	ship.intent.board = brain.spares_victim
	FcManeuvers._turn(ship, line - brain.side)
	if backs:
		ship.intent.thrust = 1.0 if off <= turn + 20.0 else 0.0
	elif brain.maneuver != M.STOP_AND_SHOOT:
		ship.intent.thrust = _push(ship, brain, target, offset)
	FcManeuvers._shoot(ship, brain, s, FcManeuvers.off_nose(ship, line) <= 3.0 * turn, absf(brain.side) <= 90.0 and off <= 4.0 * turn, true)
	return true


## Returns the thrust, 0 or 1. The engine only runs while the nose lies along the line to the target
## and the thrust brings the ship nearer to the distance it wants.
static func _push(ship: FcShipState, brain: FcBrain, target: FcActor, offset: Vector2) -> float:
	var wanted := remap(clampf(offset.length() / _room(brain), NEAR, FAR), NEAR, FAR, -PACE, PACE) * ship.top_speed
	var short := wanted - (ship.velocity - target.velocity).dot(offset.normalized())
	var along := FcBody.direction(ship.heading).dot(offset.normalized())
	return 1.0 if absf(along) > ACROSS and short * along > 0.1 * ship.top_speed * absf(along) else 0.0


static func _room(brain: FcBrain) -> float:
	return minf(brain.side_for.reach, LONGEST)


## Chooses [member FcBrain.side] again. [param here] is the bearing of the target now, in degrees
## from the nose, and [param far] its distance in units.
static func _look_again(ship: FcShipState, brain: FcBrain, target: FcActor, s: FcSituation, backs: bool, here: float, far: float) -> void:
	var share := FcHullEdge.apart(s.campaign.rules, ship, target).length() / (_room(brain) if brain.side_for else LONGEST)
	var course := 180.0 if backs or share < NEAR else 0.0 if share > FAR else brain.side
	# Leave out turrets that could not fire there even if they turned all the way round.
	var ahead := _point(ship, 180.0 if backs else 0.0, far)
	var turrets := brain.kit.filter(func(bank: FcShipState.FcBank) -> bool:
			return FcWeaponChoice.is_turret(bank.weapon) and FcWeaponChoice._suits(ship, bank, target) \
					and not FcGunnery.is_blind(s.campaign.rules, ship, bank.weapon, ahead))
	var main := FcWeaponChoice.main_gun(ship, brain)
	var gun: FcShipState.FcBank = null
	for bank in brain.kit:
		gun = bank if bank.weapon == main else gun
	brain.side = best(ship, turrets, gun, target, s.sim, course, here, far, brain.side, backs)
	brain.side_backs = backs
	brain.side_for = main
	var most := -1.0
	for bank: FcShipState.FcBank in turrets:
		var harm := FcWeaponChoice.harm_a_tick(bank, target)
		if harm > most and s.sim.bears(ship, bank, _point(ship, brain.side, far)):
			most = harm
			brain.side_for = bank.weapon


## Returns the point at a bearing in degrees from the nose and a distance in units.
static func _point(ship: FcShipState, bearing: float, far: float) -> Vector2:
	return ship.position + FcBody.direction(ship.heading + bearing) * maxf(far, 1.0)


## Returns the bearing at which the target should be, in degrees clockwise from the nose: 0 for
## straight ahead, or 180 if the ship backs away. Of the bearings with nearly the highest damage, it
## is the one nearest to [param course], the bearing that suits the course of the ship.
##
## [param here] is the bearing of the target now, [param far] its distance in units and [param side]
## the last choice. Sorts [param turrets] by damage. [param gun] is the main gun, or
## [code]null[/code].
static func best(ship: FcShipState, turrets: Array, gun: FcShipState.FcBank, target: FcActor, sim: FcSimApi,
		course: float, here: float, far: float, side: float, backs := false) -> float:
	var harm: Dictionary[FcShipState.FcBank, float] = {}
	for bank: FcShipState.FcBank in turrets:
		harm[bank] = FcWeaponChoice.harm_a_tick(bank, target)
	turrets.sort_custom(func(a: FcShipState.FcBank, b: FcShipState.FcBank) -> bool: return harm[a] > harm[b])
	var brings := func(bearing: float) -> float:
		for bank: FcShipState.FcBank in turrets:
			if sim.bears(ship, bank, _point(ship, bearing, far)):
				return harm[bank]
		return 0.0
	var straight := 180.0 if backs else 0.0
	var by_nose: float = brings.call(straight)
	if turrets.is_empty() or by_nose >= harm[turrets[0]] * AS_GOOD:
		return straight
	by_nose += FcWeaponChoice.harm_a_tick(gun, target) if gun and not backs else 0.0
	var by_side: Array[float] = []
	for i in ALL:
		by_side.append(brings.call(i * LOOK))
	var most := 0.0
	var inside: Array[float] = []
	for i in ALL:                    # not at the very end of an arc
		inside.append(minf(by_side[i], minf(by_side[i - 1], by_side[(i + 1) % ALL])))
		most = maxf(most, inside[i])
	if by_nose * STAYS >= most if side == 0.0 else by_nose >= most * STAYS:
		return straight
	var least := INF
	var found := straight
	for i in ALL:
		var at := wrapf(i * LOOK, -180.0, 180.0)
		if inside[i] < most * AS_GOOD or inside[i] == 0.0 or backs and absf(at) < AWAY:
			continue
		var cost := absf(wrapf(at - course, -180.0, 180.0)) + FROM_HERE * absf(wrapf(at - here, -180.0, 180.0))
		if side != 0.0 and signf(at) == signf(side):
			cost -= SAME_SIDE
		if cost < least:
			least = cost
			found = at
	return found
