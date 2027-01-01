class_name FcSystemRecord
extends FcRecord
## A star system: an entry of [code]systems/[/code].
##
## Its members are the fields of the file, which [code]campaign/schema/fields.md[/code] describes.
## In code, times are in ticks of 1/30 second and speeds in units per tick.


## Ships that can come into the system: a ship group or a fleet.
class FcTraffic:
	var group: StringName           ## Id of the ship group, or empty for a fleet.
	var fleet: StringName           ## Id of the fleet, or empty for a ship group.
	var weight := 0                 ## How often it is picked, relative to the others.


## An actor placed in the system.
class FcPlaced:
	var actor: StringName           ## Id of its entry in [code]actors/[/code].
	var at := Vector2.ZERO          ## Position from the middle of the system, in units.
	var facing := 0.0               ## Direction it faces, in degrees clockwise from up.
	var faction: StringName


var map_position := Vector2.ZERO    ## Position on the star map.
var links: Array[StringName] = []   ## Ids of the systems one jump away.
var stellars: Array[StringName] = []
var actors: Array[FcPlaced] = []      ## Actors that are here at the start of each visit.
## Distance from the middle, in units, beyond which ships can jump.
var jump_from := 1000.0
var faction: StringName          ## Id of the faction that owns it, or empty.
var traffic: Array[FcTraffic] = []  ## Ships that come into the system.
var fleets: Dictionary[StringName, int] = {}  ## Chance of further fleets to come, in percent by id.
var average_ships := 0              ## Usual number of ships besides the player's.
var asteroid_count := 0
var asteroid_types: Array[StringName] = []
var interference := 0               ## Radar static, in percent.
var murk := 0                       ## Fog, in percent.
var starfield := true
var background := Color.BLACK
## Clouds and light in the distance. What is left out is derived from [member background] and the
## id.
var sky: Dictionary = {}
## Id of the fleet that comes when a ship on its side calls for help.
var help_fleet: StringName
var help_delay := 0.0               ## Ticks before that fleet arrives.
var help_restock_days := 1          ## Days before that fleet can be called again.


## Adds every type of ship that can appear in the system to [param ships], with their fighters. Used
## to load models in advance.
func who_comes(campaign: FcCampaignDb, ships: Dictionary[StringName, FcShipRecord]) -> void:
	for each in traffic:
		_expect_group(campaign, each.group, ships)
		_expect_fleet(campaign, each.fleet, ships)
	for fleet in fleets:
		_expect_fleet(campaign, fleet, ships)
	_expect_fleet(campaign, help_fleet, ships)


static func _expect_group(campaign: FcCampaignDb, group_id: StringName, ships: Dictionary[StringName, FcShipRecord]) -> void:
	var group := campaign.find(FcRecord.SHIP_GROUP, group_id) as FcWorldRecords.FcShipGroup
	if group:
		for ship in group.ships:
			expect(campaign, campaign.find(FcRecord.SHIP, ship) as FcShipRecord, ships)
		for member in group.members:
			expect(campaign, campaign.find(FcRecord.SHIP, member.ship) as FcShipRecord, ships)
			_expect_fleet(campaign, member.fleet, ships)


static func _expect_fleet(campaign: FcCampaignDb, fleet_id: StringName, ships: Dictionary[StringName, FcShipRecord]) -> void:
	var fleet := campaign.find(FcRecord.FLEET, fleet_id) as FcWorldRecords.FcFleet
	if fleet:
		expect(campaign, campaign.find(FcRecord.SHIP, fleet.leader) as FcShipRecord, ships)
		for escort in fleet.escorts:
			expect(campaign, campaign.find(FcRecord.SHIP, escort.get("ship", &"")) as FcShipRecord, ships)


## Adds a type of ship and its fighters to [param ships].
static func expect(campaign: FcCampaignDb, ship: FcShipRecord, ships: Dictionary[StringName, FcShipRecord]) -> void:
	if not ship or ships.has(ship.id):
		return
	ships[ship.id] = ship
	for mount in ship.mounts:
		var weapon := campaign.find(FcRecord.WEAPON, mount.weapon) as FcWeaponRecord
		if weapon:
			expect(campaign, campaign.find(FcRecord.SHIP, weapon.carried_ship) as FcShipRecord, ships)
