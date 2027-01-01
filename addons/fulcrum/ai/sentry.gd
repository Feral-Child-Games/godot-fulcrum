class_name FcSentry
extends FcActorPilot
## An [FcActorPilot] that turns to the nearest enemy in range of one of its weapons and fires every
## weapon that points at it.
##
## Its enemies are those of its faction, the player and the player's escorts if its faction attacks
## them, and, for ten seconds, anyone who shot at it.

## How far off its target a fixed gun fires, as a multiple of the degrees that the actor turns per
## tick, or of 1 degree if that is more.
const ALIGNED := 3.0


## Who shot at an actor last. Kept in its [member FcActor.brain].
class FcGrudge:
	var against := -1               ## Id of the one who shot.
	var since := 0                  ## When it was, by [member FcSituation.clock].


## Remembers who shot at the actor, if the shot was aimed at it.
func struck(one: FcActor, by: FcActor, aimed: bool, s: FcSituation) -> void:
	if not aimed:
		return
	var grudge := one.brain as FcGrudge
	if not grudge:
		grudge = FcGrudge.new()
		one.brain = grudge
	grudge.against = by.id
	grudge.since = s.clock


## Chooses a target, turns to it and selects the weapons that can hit it.
func think(one: FcActor, s: FcSituation) -> void:
	var intent := one.intent
	if s.clock % FcSituation.SURVEY_TICKS == one.id % FcSituation.SURVEY_TICKS:
		intent.target = _choose(one, s)
	intent.weapons.clear()
	intent.turn = FcIntent.Turn.FACE_TARGET
	intent.defends = true
	var foe := s.foe(intent.target)
	if not foe or s.sim.solids and not s.sim.solids.sees(one, foe):
		return
	var off := _off(one, foe, s)
	for bank in one.banks:
		if _reaches(bank, foe, off, s) and _is_on(one, bank.weapon, foe, s) and s.sim.can_fire(one, bank):
			intent.weapons.append(bank.weapon.id)


func _choose(one: FcActor, s: FcSituation) -> int:
	var best := -1
	var nearest := INF
	for other in _enemies(one, s):
		if not s.foe(other.id) or other.disabled or s.unseen(other, one):
			continue
		var off := _off(one, other, s)
		if off < nearest and one.banks.any(_reaches.bind(other, off, s)):
			nearest = off
			best = other.id
	return best


func _enemies(one: FcActor, s: FcSituation) -> Array[FcActor]:
	var all := s.side_of(one.faction).enemies.duplicate()
	var player := s.world.player_actor()
	if player and s.attacks_player(one.faction):
		all.append(player)
		all.append_array(s.followers.get(player.id, []))
	var grudge := one.brain as FcGrudge
	if grudge and s.clock - grudge.since < FcSituation.HURT_TICKS and s.foe(grudge.against):
		all.append(s.foe(grudge.against))
	return all


static func _off(one: FcActor, other: FcActor, s: FcSituation) -> float:
	return FcHullEdge.apart(s.campaign.rules, one, other).length()


static func _reaches(bank: FcActor.FcBank, foe: FcActor, off: float, s: FcSituation) -> bool:
	var weapon := bank.weapon
	return not FcGunnery.is_defense(weapon) and off <= weapon.reach + s.campaign.rules.reach_margin and weapon.mask_bits & foe.record.layer_bits and not weapon.has(&"ai_never")


## Returns [code]true[/code] if a weapon points at the enemy. Weapons that turn, and those with
## homing shots, always count.
static func _is_on(one: FcActor, weapon: FcWeaponRecord, foe: FcActor, s: FcSituation) -> bool:
	if weapon.guidance not in [FcWeaponRecord.Guidance.GUN, FcWeaponRecord.Guidance.ROCKET, FcWeaponRecord.Guidance.FIXED_BEAM]:
		return true
	return absf(FcFlight.turn_between(one.heading, s.sim.aim(one, weapon, foe))) <= ALIGNED * maxf(one.turn_rate, 1.0)
