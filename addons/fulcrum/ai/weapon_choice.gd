class_name FcWeaponChoice
extends Object
## Decides which weapon an AI ship fires. In each step it is the best one that is loaded and points at
## the target, so all weapons in range fire in turn.

const BAY_REACH := 1000.0           ## Range that counts for a ship with fighters in its bays, in units.

## How much ammunition a ship has. [constant ENOUGH]: at least one weapon that needs rounds or fuel
## can fire, or none needs any. [constant NO_ROUNDS]: all that need some are empty.
## [constant NOTHING]: all weapons are empty, or there are none.
enum Left { ENOUGH, NO_ROUNDS, NOTHING }

const G := FcWeaponRecord.Guidance  ## Short for [enum FcWeaponRecord.Guidance].


## Stores the weapons that a pilot can use in [member FcBrain.kit] and [member FcBrain.bays]. Call
## it when a ship gets a pilot or other weapons.
static func take_stock(ship: FcShipState, brain: FcBrain, rules: FcCampaignRules) -> void:
	brain.kit.clear()
	brain.bays.clear()
	brain.is_held = false
	for bank in ship.banks:
		var weapon := bank.weapon
		if weapon.has(&"ai_never"):
			continue
		if weapon.guidance == G.BAY:
			brain.bays.append(bank)
		elif weapon.guidance not in [G.BOMB, G.POINT_DEFENSE, G.POINT_DEFENSE_BEAM]:
			brain.kit.append(bank)
			brain.is_held = brain.is_held or FcBroadside.is_held(ship, bank)
	# Of two missiles or two bays, the one whose weapon id comes first is used.
	for banks: Array[FcShipState.FcBank] in [brain.kit, brain.bays]:
		banks.sort_custom(func(a: FcShipState.FcBank, b: FcShipState.FcBank) -> bool:
			return String(a.weapon.id).naturalnocasecmp_to(b.weapon.id) < 0)
	check_ammunition(ship, brain, rules)


## Updates [member FcBrain.reach], [member FcBrain.stand_off] and [member FcBrain.can_kill] from the
## weapons that have ammunition.
static func check_ammunition(ship: FcShipState, brain: FcBrain, rules: FcCampaignRules) -> void:
	brain.reach = 0.0
	brain.stand_off = 0.0
	brain.can_kill = false
	for bank in brain.kit:
		if loaded(ship, bank):
			brain.reach = maxf(brain.reach, bank.weapon.reach)
			brain.stand_off = maxf(brain.stand_off, bank.weapon.reach * (rules.missile_reach if bank.weapon.guidance == G.HOMING \
					else rules.rocket_reach if bank.weapon.guidance == G.ROCKET else 0.0 if bank.weapon.guidance == G.REAR_ARC else 1.0))
			# Missiles are too expensive to use on a disabled ship.
			brain.can_kill = brain.can_kill or bank.weapon.guidance != G.HOMING and bank.weapon.mass_damage > 0.0 \
					and not bank.weapon.has(&"cannot_kill")
	for bank in brain.bays:
		if bank.aboard() > 0:
			brain.reach = maxf(brain.reach, BAY_REACH)
			brain.stand_off = maxf(brain.stand_off, rules.carrier_reach)
	brain.stand_off *= rules.stand_off


## Returns [code]true[/code] if a weapon has rounds or fuel for a shot, or needs none.
static func loaded(ship: FcShipState, bank: FcShipState.FcBank) -> bool:
	if bank.count <= 0:
		return false
	match bank.weapon.ammo:
		FcWeaponRecord.Ammo.ROUNDS:
			return bank.rounds > 0
		FcWeaponRecord.Ammo.FUEL:
			return ship.fuel >= bank.weapon.fuel_per_shot
	return true


## Returns how much ammunition a ship has.
static func rounds_left(ship: FcShipState) -> FcWeaponChoice.Left:
	var fitted := 0
	var hungry := 0
	for bank in ship.banks:
		if bank.count > 0:
			fitted += 1
			if bank.weapon.ammo in [FcWeaponRecord.Ammo.ROUNDS, FcWeaponRecord.Ammo.FUEL]:
				hungry += 1
				if loaded(ship, bank):
					return Left.ENOUGH
	return Left.NOTHING if fitted == hungry else Left.NO_ROUNDS if hungry > 0 else Left.ENOUGH


## Returns [code]true[/code] for turrets, beam turrets and weapons with a rear arc.
static func is_turret(weapon: FcWeaponRecord) -> bool:
	return weapon.guidance in [G.TURRET, G.TURRET_BEAM, G.REAR_ARC]


## Returns [code]true[/code] if a weapon of the ship is meant for the class rank of the target, or
## if none is limited to certain ranks. Only weapons with ammunition count, and with
## [param turrets_only] only turrets.
static func is_meant(ship: FcShipState, brain: FcBrain, target: FcActor, turrets_only := false) -> bool:
	var is_choosy := false
	for bank in brain.kit:
		var weapon := bank.weapon
		if (weapon.least_rank > 0 or weapon.most_rank > 0) and loaded(ship, bank) and (is_turret(weapon) or not turrets_only):
			if weapon.suits(target.rank):
				return true
			is_choosy = true
	return not is_choosy


## Chooses the weapons for a target and stores them in [member FcBrain.guns],
## [member FcBrain.turrets], [member FcBrain.missile] and [member FcBrain.gun].
static func choose(ship: FcLiveShip, brain: FcBrain, target: FcActor, s: FcSituation) -> void:
	brain.missile = null
	var rules := s.campaign.rules
	var offset := FcHullEdge.apart(rules, ship, target).abs()
	var off := offset.length()
	var guns: Array[FcShipState.FcBank] = []
	var missiles: Array[FcShipState.FcBank] = []
	var has_gun := false
	for bank in brain.kit:
		var weapon := bank.weapon
		if _swings(weapon) or not _suits(ship, bank, target):
			continue
		var is_missile := weapon.guidance == G.HOMING
		has_gun = has_gun or not is_missile
		# Not when the missiles already on the way will probably finish the target.
		if is_missile and not brain.missile and _can_lock(ship, target) and off * off * 0.95 <= weapon.reach * weapon.reach \
				and _can_track(weapon, target, rules) and s.incoming(target) < rules.overkill * target.rules.damage.left(target) \
				and (weapon.suits(target.rank) or brain.kit.size() == 1):
			brain.missile = bank
		if off > weapon.reach + rules.reach_margin:
			continue
		if weapon.guidance == G.ROCKET and minf(offset.x, offset.y) < rules.rocket_berth * weapon.fuse_radius:
			continue
		if is_missile:
			missiles.append(bank)
		else:
			guns.append(bank)
	# Without any gun, missiles serve as guns while no weapon with its own trigger is in use. ready() checks that, and
	# which is loaded.
	brain.guns = _ranked(guns if has_gun else missiles, target)
	brain.gun = brain.guns[0].weapon if brain.guns and (has_gun or not brain.trigger) else null
	choose_turrets(ship, brain, target, rules)


## Returns [code]true[/code] if a missile can be aimed at the target. If the target is tagged
## [code]untargetable[/code], the ship needs a cloak scanner that allows it.
static func _can_lock(ship: FcLiveShip, target: FcActor) -> bool:
	return not target.record.has(&"untargetable") or ship.figures.cloak_scanner.has(&"untargetable")


## Stores the turrets that reach the target in [member FcBrain.turrets], best first.
static func choose_turrets(ship: FcShipState, brain: FcBrain, target: FcActor, rules: FcCampaignRules) -> void:
	if target.record.has(&"untargetable"):
		brain.turrets.clear()
		return
	var off := FcHullEdge.apart(rules, ship, target).length()
	var turrets: Array[FcShipState.FcBank] = []
	for bank in brain.kit:
		if _swings(bank.weapon) and _suits(ship, bank, target) \
				and off <= bank.weapon.reach + rules.reach_margin:
			turrets.append(bank)
	brain.turrets = _ranked(turrets, target)


## Returns the weapon to fire in this step, or [code]null[/code]. [param guns], [param missile] and
## [param turrets] say which kinds can fire.
##
## A loaded missile comes first, except from a ship that stands still, which prefers its turrets.
## After that, a ship that pursues its target prefers its guns, and all others prefer their turrets.
static func ready(ship: FcShipState, brain: FcBrain, s: FcSituation, guns: bool, missile: bool, turrets: bool) -> FcShipState.FcBank:
	var is_missile_up := missile and brain.missile and s.sim.can_fire(ship, brain.missile)
	if is_missile_up and brain.maneuver != FcBrain.Maneuver.STOP_AND_SHOOT:
		return brain.missile
	var gun := _first_ready(ship, brain.guns, s) if guns else null
	if gun and gun.weapon.guidance == G.HOMING and brain.trigger:
		gun = null              # a missile only serves as a gun while no weapon with its own trigger is in use
	if gun and brain.maneuver in [FcBrain.Maneuver.PURSUE, FcBrain.Maneuver.BOOST]:
		return gun
	var turret := _first_ready(ship, brain.turrets, s) if turrets else null
	if turret:
		return turret
	if is_missile_up:
		return brain.missile
	if gun:
		return gun
	# A weapon with its own trigger stays in use until another one is chosen. It fires at any distance and, with the rule
	# wastes_rounds, even if no shot can leave it.
	if guns and brain.trigger:
		for bank in brain.bays if brain.trigger.guidance == G.BAY else brain.kit:
			if bank.weapon == brain.trigger and s.sim.can_fire(ship, bank, s.campaign.rules.wastes_rounds):
				return bank
	return null


## Returns the first of these weapons that can fire now, or [code]null[/code].
static func _first_ready(ship: FcShipState, banks: Array[FcShipState.FcBank], s: FcSituation) -> FcShipState.FcBank:
	for bank in banks:
		if s.sim.can_fire(ship, bank):
			return bank
	return null


## Returns the weapon with which a miner breaks asteroids: of those that point ahead and can fire
## now, the one with the highest [code]mass_damage[/code]. Returns [code]null[/code] if there is
## none.
static func rock_gun(ship: FcShipState, brain: FcBrain, s: FcSituation) -> FcWeaponRecord:
	var best: FcWeaponRecord = null
	for bank in brain.kit:
		if bank.weapon.guidance in [G.GUN, G.ROCKET, G.FIXED_BEAM, G.FRONT_ARC] and not bank.weapon.has(&"planet_class") \
				and s.sim.can_fire(ship, bank) and (not best or maxf(bank.weapon.mass_damage, 1.0) > maxf(best.mass_damage, 1.0)):
			best = bank.weapon
	return best


## Returns a weapon with ammunition that can attack a stellar, or [code]null[/code].
static func siege_gun(ship: FcShipState, brain: FcBrain) -> FcWeaponRecord:
	for bank in brain.kit:
		if bank.weapon.has(&"planet_class") and loaded(ship, bank):
			return bank.weapon
	return null


## Returns [code]true[/code] for weapons that turn to the target by themselves.
static func _swings(weapon: FcWeaponRecord) -> bool:
	return is_turret(weapon) or weapon.guidance == G.FRONT_ARC


## Returns the weapons sorted by their effect on the target, best first. Weapons meant for other
## class ranks are only included if there are no others, and weapons that repair never are.
static func _ranked(banks: Array[FcShipState.FcBank], target: FcActor) -> Array[FcShipState.FcBank]:
	if banks.size() == 1 and _worth(banks[0].weapon, target) > -1.0 or not banks:
		return banks
	var meant := banks.filter(func(bank: FcShipState.FcBank) -> bool: return bank.weapon.suits(target.rank))
	var found: Array[FcShipState.FcBank] = []
	var worths: Array[float] = []
	for bank: FcShipState.FcBank in meant if meant else banks:
		var worth := _worth(bank.weapon, target)
		if worth <= -1.0:
			continue                # it repairs
		var at := worths.size()
		while at > 0 and worths[at - 1] < worth:
			at -= 1
		worths.insert(at, worth)
		found.insert(at, bank)
	return found


## Returns the damage that a bank does to the target per tick if every shot hits.
static func harm_a_tick(bank: FcShipState.FcBank, target: FcActor) -> float:
	var weapon := bank.weapon
	var each := target.rules.damage.harm(weapon, target)
	if weapon.harm_by_rank or weapon.follow_by_rank:
		each *= _part(weapon, target.rank)
	if weapon.is_beam():
		each *= weapon.life
	var pause := weapon.burst_reload / weapon.burst_count if weapon.burst_count > 0 else 0.0
	return each * maxi(bank.count, 1) / (maxf(weapon.reload, 1.0) + pause)


## Returns the value by which [method _ranked] sorts, see [method FcDamage.worth].
static func _worth(weapon: FcWeaponRecord, target: FcActor) -> float:
	var worth := target.rules.damage.worth(weapon, target)
	return worth * _part(weapon, target.rank) if weapon.harm_by_rank or weapon.follow_by_rank else worth


## Returns the share of its damage that a weapon does to ships of this class rank.
static func _part(weapon: FcWeaponRecord, rank: int) -> float:
	return FcWeaponRecord.share(weapon.harm_by_rank, rank) * FcWeaponRecord.share(weapon.follow_by_rank, rank)


## Returns the weapon by whose speed a pilot aims ahead of a moving target, or [code]null[/code] to
## point straight at it. With the rule [member FcCampaignRules.pilots_lead], it is always the main
## gun. Otherwise it is the gun or rocket that was fired last, but from farther away only one with
## the tag [code]secondary[/code].
static func leads_with(ship: FcShipState, brain: FcBrain, s: FcSituation) -> FcWeaponRecord:
	if s.campaign.rules.pilots_lead:
		return main_gun(ship, brain)
	if brain.maneuver not in [FcBrain.Maneuver.APPROACH, FcBrain.Maneuver.PURSUE]:
		return null
	if brain.trigger:
		return brain.trigger if brain.trigger.guidance in [G.GUN, G.ROCKET] else null
	return brain.last_gun if brain.maneuver == FcBrain.Maneuver.PURSUE else null


## Returns [member FcBrain.gun], or the first gun with ammunition while no target is in range.
## Returns [code]null[/code] if there is none.
static func main_gun(ship: FcShipState, brain: FcBrain) -> FcWeaponRecord:
	if brain.gun:
		return brain.gun
	for bank in brain.kit:
		if not is_turret(bank.weapon) and bank.weapon.guidance != G.HOMING and loaded(ship, bank):
			return bank.weapon
	return null


## Returns [code]true[/code] if a weapon can hurt this target and has ammunition.
static func _suits(ship: FcShipState, bank: FcShipState.FcBank, target: FcActor) -> bool:
	var weapon := bank.weapon
	return loaded(ship, bank) \
			and weapon.mask_bits & target.record.layer_bits != 0 \
			and not (weapon.has(&"blocked_by_ion") and ship.record.ion_capacity > 0.0 \
				and ship.ion >= ship.record.ion_capacity)


## Returns [code]true[/code] if a missile turns fast enough to hit the target.
static func _can_track(weapon: FcWeaponRecord, target: FcActor, rules: FcCampaignRules) -> bool:
	return target.turn_rate < rules.agile_turn \
			or weapon.turn_rate > rules.tracking_turn and not weapon.has(&"ai_avoids_agile")
