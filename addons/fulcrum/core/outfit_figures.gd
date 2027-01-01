class_name FcOutfitFigures
extends RefCounted
## The combined effect of all outfits of a ship, together with its weapons and rounds. The player's
## own ship uses [member FcSimulation.figures].
##
## Values are added to those of the [FcShipRecord], in the units of the simulation: units, degrees
## and ticks of 1/30 second.

## The abilities that AI ships also get from the outfits in their file.
const PASSED_ON: Array[StringName] = [
	&"escape_pod", &"auto_eject", &"mining_scoop", &"quick_jump", &"inertialess", &"repair",
]

## How many of each weapon the ship has, those in its file included.
var mounts: Dictionary[StringName, int] = {}
var rounds: Dictionary[StringName, int] = {} ## Rounds or fighters aboard for each weapon.
var cargo := 0                      ## Cargo capacity added, in tons.
var shield := 0.0                   ## Shield points added.
var armor := 0.0                    ## Armor points added.
var shield_regen := 0.0             ## Shield points added per tick.
## Ticks added to the time in which the shield regains a hundredth of its strength. Below 0 it is
## faster.
var shield_period := 0.0
var armor_regen := 0.0              ## Armor points added per tick.
var thrust := 0.0                   ## Acceleration added: speed gained per tick.
var top_speed := 0.0                ## Top speed added, in units per tick.
var turn_rate := 0.0                ## Turn rate added, in degrees per tick.
var fuel := 0.0                     ## Fuel capacity added.
var fuel_scoop := 0.0               ## Fuel made per tick. Below 0 it is drained.
## Fuel that the afterburner uses per tick, or below 0 if there is none.
var afterburner := -1.0
## Units added to the distance from the middle of a system at which a jump can begin.
var jump_distance := 0.0
var multi_jump := 1                 ## Systems of the route that one jump covers.
var static_filter := 0              ## Interference removed, in percent.
var murk := 0                       ## Fog added, in percent. Below 0 it is cleared.
var ion_decay := 0.0                ## Ionization lost per tick in addition.
var ion_capacity := 0.0             ## Added to the ionization that the ship can take.
var jamming := PackedInt32Array([0, 0, 0, 0]) ## Jamming on each of the four channels, in percent.
var has_cloak := false              ## If [code]true[/code], the ship has a cloak.
var cloak_fuel := 0.0               ## Fuel used per tick while cloaked.
var cloak_shield := 0.0             ## Shield points used per tick while cloaked.
## The options of the cloak, such as [code]on_radar[/code].
var cloak: Dictionary[StringName, bool] = {}
## What the cloak scanner reveals, such as [code]radar[/code]. Empty without one.
var cloak_scanner: Dictionary[StringName, bool] = {}
## The abilities that one outfit is enough for, such as [code]iff[/code]. Ask for one with
## [method has].
var switches: Dictionary[StringName, bool] = {}


## Returns the abilities that a ship has from the outfits in its file. They do not change its
## shield, armor or speed.
static func of_stock(campaign: FcCampaignDb, hull: FcActorRecord) -> FcOutfitFigures:
	var made := FcOutfitFigures.new()
	var outfits: Dictionary[StringName, int] = hull.outfits
	for id in outfits:
		var outfit: FcOutfitRecord = campaign.find(FcRecord.OUTFIT, id)
		if not outfit or outfits[id] <= 0:
			continue
		made.take_cloak(outfit)
		for effect in outfit.effects:
			match effect.type:
				&"fuel_scoop":
					made.fuel_scoop += effect.amount * (outfits[id] if campaign.rules.scoops_stack else 1)
				&"cloak_scanner":
					for option in effect.options:
						made.cloak_scanner[option] = true
				&"jamming":
					var channel := int(effect.target) - 1
					if channel >= 0 and channel < 4:
						made.jamming[channel] += int(effect.amount)
				_:
					if effect.type in PASSED_ON:
						made.switches[effect.type] = true
	return made


## Returns [method of_stock] with the weapons and rounds in the file, for a player's ship.
static func as_built(campaign: FcCampaignDb, hull: FcActorRecord) -> FcOutfitFigures:
	var made := of_stock(campaign, hull)
	made.mounts = hull.stock()
	for mount in hull.mounts:
		var weapon: FcWeaponRecord = campaign.find(FcRecord.WEAPON, mount.weapon)
		if weapon:
			made.rounds[weapon.pool()] = made.rounds.get(weapon.pool(), 0) + mount.rounds
	return made


## Returns [code]true[/code] if an outfit gives this ability, such as [code]iff[/code] or
## [code]escape_pod[/code].
func has(effect: StringName) -> bool:
	return switches.has(effect)


## Adds the cloak of an outfit. A ship uses only its first one, but each of them can show it on
## radar or hide its formation.
func take_cloak(outfit: FcOutfitRecord) -> void:
	var is_first := not has_cloak
	for effect in outfit.effects:
		if effect.type != &"cloak":
			continue
		has_cloak = true
		for option in effect.options:
			if is_first or option in [&"on_radar", &"covers_formation"]:
				cloak[option] = true
		if is_first and &"uses_shield" in effect.options:
			cloak_shield += effect.amount
		elif is_first:
			cloak_fuel += effect.amount
