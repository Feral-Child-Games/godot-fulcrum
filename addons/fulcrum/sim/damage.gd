@abstract
class_name FcDamage
extends RefCounted
## Base class for damage models.
##
## Change only [code]shield[/code] and [code]armor[/code] here. Pushes, disabling, destruction and
## effects are handled elsewhere.
##
## Register a model with [method FcRuleTypes.add] and select it with the rule [code]damage[/code], in
## the campaign, a class or a ship. Its fields in the data files set the variables of the script. Ships
## of a class share one object, so keep per-ship state in the ship's [code]notes[/code].


## Applies one hit, [code]hit.mass[/code] and [code]hit.energy[/code], to a ship or actor. Either can
## be 0. A hit with [code]hit.pierces[/code] ignores the shield. A beam hits once per tick. Returns
## [code]true[/code] if the hit reached the armor.
@abstract func take(ship: FcActor, hit: FcImpact) -> bool


## Returns the damage one hit of [param weapon] would do to [param ship] in its current state. The AI
## chooses weapons by it. Return -1 or less for a weapon that repairs.
@abstract func harm(weapon: FcWeaponRecord, ship: FcActor) -> float


## Returns the value by which the AI ranks its weapons against [param ship]. Defaults to [method harm].
func worth(weapon: FcWeaponRecord, ship: FcActor) -> float:
	return harm(weapon, ship)


## Returns the damage still needed to destroy [param ship]. The AI sends no more missiles than that
## takes.
func left(ship: FcActor) -> float:
	return maxf(ship.shield, 0.0) + ship.armor
