class_name FcRecord
extends RefCounted
## Base class for the entries of a campaign, such as [FcShipRecord] and [FcWeaponRecord]. Get one
## with [method FcCampaignDb.find].
##
## The constants are the kinds of entry. Each kind has its own folder in the campaign.

const SHIP := &"ship"               ## An [FcShipRecord], in [code]ships/[/code].
const ACTOR := &"actor"             ## An [FcActorRecord], in [code]actors/[/code].
const SHIP_CLASS := &"ship_class"   ## An [FcWorldRecords.FcShipClass], in [code]classes/[/code].
const ETHER := &"ether"             ## An [FcEtherRecord], in [code]ethers/[/code].
const WHIRL := &"whirl"             ## An [FcWhirlRecord], in [code]whirls/[/code].
const WEAPON := &"weapon"           ## An [FcWeaponRecord], in [code]weapons/[/code].
const EXHAUST := &"exhaust"         ## An [FcExhaustRecord], in [code]exhausts/[/code].
const FINISH := &"finish"           ## An [FcFinishRecord], in [code]finishes/[/code].
## An [FcWorldRecords.FcMountKind], in [code]mount_kinds/[/code].
const MOUNT_KIND := &"mount_kind"
const OUTFIT := &"outfit"           ## An [FcOutfitRecord], in [code]outfits/[/code].
const SYSTEM := &"system"           ## An [FcSystemRecord], in [code]systems/[/code].
const STELLAR := &"stellar"         ## An [FcStellarRecord], in [code]stellars/[/code].
const FACTION := &"faction"         ## An [FcFactionRecord], in [code]factions/[/code].
const SPRITE := &"sprite"           ## An [FcWorldRecords.FcLook], in [code]looks/[/code].
const EXPLOSION := &"explosion"     ## An [FcWorldRecords.FcExplosion], in [code]explosions/[/code].
const TEXT := &"text"               ## An [FcWorldRecords.FcText], in [code]text/[/code].
## An [FcWorldRecords.FcShipGroup], in [code]ship_groups/[/code].
const SHIP_GROUP := &"ship_group"
const FLEET := &"fleet"             ## An [FcWorldRecords.FcFleet], in [code]fleets/[/code].
const ASTEROID := &"asteroid"       ## An [FcWorldRecords.FcAsteroid], in [code]asteroids/[/code].
const COLLISION := &"collision"     ## An [FcWorldRecords.FcCollision], in [code]collisions/[/code].
const GOOD := &"good"               ## An [FcWorldRecords.FcGood], in [code]goods/[/code].
const NEBULA := &"nebula"           ## An [FcWorldRecords.FcNebula], in [code]nebulae/[/code].

var kind: StringName                ## Its kind, such as [constant SHIP].
## The name by which other entries and your code refer to it. Unique within its kind.
var id: StringName
var number := -1                    ## Its number in the older game it was imported from, or -1.
var name := ""                      ## Name shown to the player.
var source := ""                    ## The file it comes from, for error messages.
## For an entry made with [code]like[/code], the id of the original. See [method face].
var made_up_as: StringName
var tags: Dictionary[StringName, bool] = {} ## Its tags. Ask for one with [method has].
## Values of the fields added with [method FcRecordKind.add_fields] that its class has no member
## for.
var extra: Dictionary[StringName, Variant] = {}


func _init(record_kind: StringName, record_id: StringName) -> void:
	kind = record_kind
	id = record_id


## Returns [code]true[/code] if it has this tag.
func has(tag: StringName) -> bool:
	return tags.has(tag)


## Returns the id from which the shape of a generated model is chosen. A copy made with
## [code]like[/code] has that of the original, so that both look the same.
func face() -> StringName:
	return made_up_as if made_up_as else id


## Returns the name of a kind in words, such as [code]ship class[/code], in the plural if
## [param count] is not 1.
static func spoken(of_kind: StringName, count := 1) -> String:
	var word := String(of_kind).replace("_", " ")
	if count == 1:
		return word
	return "nebulae" if of_kind == NEBULA else word + "es" if word.ends_with("s") else word + "s"
