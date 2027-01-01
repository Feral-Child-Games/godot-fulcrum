class_name FcShieldLook
extends RefCounted
## The look of a ship's shield when it is hit: a type and two colors. [method of] combines what the
## ship's outfits, its entry and its factions say.

## Types of shield, from the plainest to the best. [constant NONE] means that no type is set.
enum Type { NONE, GLASS, LATTICE, SMOOTH, THREADS, HEXAGONS }

var type := Type.NONE
var color := Color.WHITE            ## Color of the shield. White means that none is set.
## Color when the shield is almost gone. White means that none is set.
var low_color := Color.WHITE


## Returns the look of a ship's shield. The type is that of its best shield outfit, else that of its
## entry, else that of the faction that builds it, else that of the faction it fights for, else the
## rule [member FcCampaignRules.shield_type]. The colors are chosen the same way, without outfits
## and rule.
static func of(ship: FcActor, campaign: FcCampaignDb) -> FcShieldLook:
	var made := FcShieldLook.new()
	made.type = ship.shield_type
	var said: Array[FcShieldLook] = [ship.record.shield_look]
	for people: StringName in [ship.record.makers(), ship.faction]:
		var record := campaign.find(FcRecord.FACTION, people) as FcFactionRecord
		if record:
			said.append(record.shield_look)
	for look in said:
		if made.type == Type.NONE:
			made.type = look.type
		if made.color == Color.WHITE:
			made.color = look.color
		if made.low_color == Color.WHITE:
			made.low_color = look.low_color
	if made.type == Type.NONE:
		made.type = Type[String(campaign.rules.shield_type).to_upper()]
	return made


## Returns the best shield type among outfits. [param outfits] holds the number of each by id.
static func best_of(outfits: Dictionary[StringName, int], campaign: FcCampaignDb) -> FcShieldLook.Type:
	var best := Type.NONE
	for id in outfits:
		var outfit := campaign.find(FcRecord.OUTFIT, id) as FcOutfitRecord
		if outfit and outfits[id] > 0:
			best = maxi(best, outfit.shield_type) as FcShieldLook.Type
	return best
