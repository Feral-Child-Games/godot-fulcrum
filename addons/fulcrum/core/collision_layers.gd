class_name FcCollisionLayers
extends Object
## Turns the names of collision layers into bits, as in Godot's physics. A ship is on the layers in
## its [code]collision_layer[/code], and a weapon hits the layers in its
## [code]collision_mask[/code]. Data files can use any names. Each gets its own bit when the
## campaign is loaded, up to [constant MOST].

const SHIPS := 1                    ## Layer of all ships and actors that name no other.
## Layer of ships and actors tagged [code]planet_class[/code], if they name no other.
const PLANET_CLASS := 2
const ROCKS := 4                    ## Layer of all asteroids.
## The layers that every campaign has.
const FIRST: Dictionary[StringName, int] = {&"ships": SHIPS, &"planet_class": PLANET_CLASS, &"rocks": ROCKS}
const MOST := 64                    ## Highest number of layers in a campaign.
## The first 32 layers, which are the ones Godot's physics knows.
const GODOTS := 0xFFFFFFFF


## Returns the bits of these layers together. A name that is new to the campaign gets the next free
## bit. Once there are [constant MOST] layers, a new name gets no bit and collides with nothing; the
## loader reports it.
static func bits(campaign: FcCampaignDb, words: Array[StringName]) -> int:
	var all := 0
	for word in words:
		if not campaign.layers.has(word):
			campaign.layers[word] = 1 << campaign.layers.size() if campaign.layers.size() < MOST else 0
		all |= campaign.layers[word]
	return all


## Returns the layers of a ship or actor: its own, or those of its class [param its], or the default
## for its tags.
static func of_ship(campaign: FcCampaignDb, ship: FcActorRecord, its: FcWorldRecords.FcShipClass) -> int:
	if ship.collision_layer or its and its.collision_layer:
		return bits(campaign, ship.collision_layer if ship.collision_layer else its.collision_layer)
	return PLANET_CLASS if ship.has(&"planet_class") else SHIPS


## Returns the layers that the shots, beams and blasts of a weapon hit: its own, or the default for
## its tags.
static func of_weapon(campaign: FcCampaignDb, weapon: FcWeaponRecord) -> int:
	if weapon.collision_mask:
		return bits(campaign, weapon.collision_mask)
	return (PLANET_CLASS if weapon.has(&"planet_class") else SHIPS) | (0 if weapon.has(&"passes_rocks") else ROCKS)
