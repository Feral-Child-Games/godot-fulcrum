class_name FcWeaponLook
extends RefCounted
## How a weapon looks on certain ships. A ship can set it for itself, a faction for all ships it
## builds. It changes only what is shown, not what the weapon does.

## Values of [member shot].
const SHOTS: Array[StringName] = [&"bolt", &"slug", &"orb", &"missile", &"torpedo", &"rocket", &"mine", &"canister"]

var weapon: StringName              ## Id of the weapon it applies to. Empty for any.
## Family of weapons it applies to, if [member weapon] is empty. NONE for any.
var family := FcWeaponRecord.Family.NONE
# What is shown, one of these
var part: StringName                ## Part of the ship's own model.
var model := ""                     ## Path of a model file.
var shown_as := FcWeaponRecord.Family.NONE    ## Another family, whose model is shown.
var make := FcWeaponRecord.Make.ANY   ## Style in which the weapon's own family is shown.
# How its shots look, if different
## Shape of the shot, one of [constant SHOTS]. Empty for the usual one.
var shot: StringName
var shot_color := Color.WHITE       ## Color of the shot. White for the usual one.


## Returns the look of a weapon on a ship: that of the ship, else that of the faction that builds
## it, else [code]null[/code].
static func of(ship: FcActorRecord, weapon: FcWeaponRecord, campaign: FcCampaignDb) -> FcWeaponLook:
	var found := _in(ship.weapon_looks, weapon)
	if found:
		return found
	var people := campaign.find(FcRecord.FACTION, ship.makers()) as FcFactionRecord
	return _in(people.weapon_looks, weapon) if people else null


## Returns the entry that names the weapon, else the last one for its family, else the first one
## that applies to any weapon. The latter does not apply to bays.
static func _in(looks: Array[FcWeaponLook], weapon: FcWeaponRecord) -> FcWeaponLook:
	var best: FcWeaponLook = null
	for look in looks:
		if look.weapon == weapon.id:
			return look
		if look.weapon.is_empty() and look.family == weapon.shown_family():
			best = look
		elif look.weapon.is_empty() and look.family == FcWeaponRecord.Family.NONE and not best \
				and weapon.shown_family() != FcWeaponRecord.Family.SHED:
			best = look
	return best
