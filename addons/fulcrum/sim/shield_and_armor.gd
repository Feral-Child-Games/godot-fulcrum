class_name FcShieldAndArmor
extends FcDamage
## The default damage model. Energy damage wears down the shield, mass damage the armor behind it.
## The rules [member FcCampaignRules.single_pool], [member FcCampaignRules.shield_mass_share],
## [member FcCampaignRules.armor_energy_share] and [member FcCampaignRules.shield_floor] change it.


func take(ship: FcActor, hit: FcImpact) -> bool:
	var rules := ship.rules
	var mass := hit.mass
	var energy := hit.energy
	if not hit.gentle:
		mass += hit.energy * rules.armor_energy_share
		energy += hit.mass * rules.shield_mass_share
	if not hit.pierces and rules.single_pool:
		# One pool: whatever the shield could not stop of this hit goes on to the armor.
		var through := 1.0
		if energy > 0.0:
			through = clampf(1.0 - maxf(ship.shield, 0.0) / energy, 0.0, 1.0)
		elif ship.shield > 0.0:
			through = 0.0
		ship.shield = maxf(ship.shield - energy, 0.0)
		mass *= through
	elif not hit.pierces:
		ship.shield -= energy
		if ship.shield > 0.0:
			mass = 0.0
		ship.shield = maxf(ship.shield, -ship.max_shield * rules.shield_floor)
	ship.armor -= mass
	return mass > 0.0


## Returns the damage to the shield while there is any, else the damage to the armor.
func harm(weapon: FcWeaponRecord, ship: FcActor) -> float:
	if ship.shield > 0.0 and not weapon.has(&"pierces_shield"):
		return weapon.energy_damage + weapon.mass_damage * ship.rules.shield_mass_share
	return weapon.mass_damage + weapon.energy_damage * ship.rules.armor_energy_share
