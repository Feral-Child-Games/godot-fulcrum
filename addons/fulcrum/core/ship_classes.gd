class_name FcShipClasses
extends Object
## Finds the class of a ship, such as corvette or destroyer, and what follows from it.
##
## Classes are entries of [code]classes/[/code], see [FcWorldRecords.FcShipClass]. A campaign can do
## without them. A ship can name its class. Otherwise it gets the class with the highest rank that
## its length, mass and roles allow or, if none fits its length, the nearest one. A class that says
## nothing about length, mass or roles is only for ships that name it.
##
## The rank of a ship in flight is in [member FcActor.rank].

## The roles of ships that fight. [method label] calls these by their class, and others by what they
## do.
const FIGHTING: Array[StringName] = [&"fighter", &"gunship", &"warship", &"carrier"]
const HEAVIEST := 3800.0            ## Mass in tons above which [method turn_time] no longer grows.
const BY_MASS := 0.8                ## Exponent by which [method turn_time] grows with mass.
const LIGHT := 50                   ## Mass in tons below which a combat ship counts as a fighter.


## Returns the class of a ship, or [code]null[/code] if the campaign has none that fits. An actor
## only has the class it names.
static func of(campaign: FcCampaignDb, record: FcActorRecord) -> FcWorldRecords.FcShipClass:
	var named: FcWorldRecords.FcShipClass = campaign.find(FcRecord.SHIP_CLASS, record.ship_class)
	return named if named or record is not FcShipRecord else _work_out(campaign, record as FcShipRecord)


## Returns the rank of the class of a ship, 1 for the smallest, or 0 if it has no class.
static func rank(campaign: FcCampaignDb, ship: FcActorRecord) -> int:
	var found := of(campaign, ship)
	return found.rank if found else 0


## Fills in what ships and actors take from their class: rules, collision layers, turning, zoom and
## size of shots. Also works out what each weapon can hit. Called once when a campaign is loaded.
static func settle(campaign: FcCampaignDb) -> void:
	for each: FcWorldRecords.FcShipClass in campaign.all(FcRecord.SHIP_CLASS):
		each.rules = campaign.rules.with(each.own_rules) if each.own_rules else null
	for weapon: FcWeaponRecord in campaign.all(FcRecord.WEAPON):
		weapon.mask_bits = FcCollisionLayers.of_weapon(campaign, weapon)
	for each: FcActorRecord in campaign.all(FcRecord.SHIP) + campaign.all(FcRecord.ACTOR):
		settle_one(campaign, each, of(campaign, each))


## Does the work of [method settle] for one ship or actor. [param its] is its class, or
## [code]null[/code].
static func settle_one(campaign: FcCampaignDb, ship: FcActorRecord, its: FcWorldRecords.FcShipClass) -> void:
	ship.rules = its.rules if its else null
	if ship.own_rules:
		ship.rules = rules_of(campaign, ship).with(ship.own_rules)
	ship.layer_bits = FcCollisionLayers.of_ship(campaign, ship, its)
	if ship.turning <= 0.0:
		ship.turning = its.turning if its and rules_of(campaign, ship).class_turning else 1.0
	if ship.turn_time < 0.0 and its:
		ship.turn_time = its.turn_time
	if ship.shot_size <= 0.0:
		ship.shot_size = its.shot_size if its else 1.0
	if ship.zoom:
		ship.zoom_of = ship.id
	elif its and its.zoom:
		ship.zoom.assign(its.zoom)
		ship.zoom_of = its.id


## Returns the rules that apply to a ship: its own, those of its class or those of the campaign.
static func rules_of(campaign: FcCampaignDb, ship: FcActorRecord) -> FcCampaignRules:
	return ship.rules if ship.rules else campaign.rules


## Returns the turn rate of a ship in degrees per tick. [param added] is the turn rate that its
## outfits add. If [param is_players] is [code]true[/code], the rule [code]whole_degrees[/code]
## applies, which rounds the turn rate of the player's ship down to whole degrees.
static func turn_rate(campaign: FcCampaignDb, ship: FcShipRecord, added := 0.0, is_players := false) -> float:
	var rules := rules_of(campaign, ship)
	var share := ship.turning if ship.turning > 0.0 else 1.0
	var turn := maxf(ship.turn_rate * share + added, rules.min_turn * share)
	var by_file := ship.turn_rate + added
	if not is_players or not rules.whole_degrees or by_file <= 0.0:
		return turn
	return turn * maxf(floorf(by_file + 0.0001), 1.0) / by_file


## Returns the ticks in which a ship reaches its full turn rate, and in which it stops turning.
static func turn_time(rules: FcCampaignRules, ship: FcActorRecord) -> float:
	if ship.turn_time >= 0.0:
		return ship.turn_time
	return rules.turn_weight * FcCampaignRules.TICKS_PER_SECOND * pow(minf(ship.mass, HEAVIEST) / 1000.0, BY_MASS)


## Returns what a ship is for, the main role first. If its file does not say, this is worked out
## from its bays, its AI and its mass.
static func roles(campaign: FcCampaignDb, ship: FcShipRecord) -> Array[StringName]:
	if ship.roles:
		return ship.roles
	for mount in ship.mounts:
		var weapon: FcWeaponRecord = campaign.find(FcRecord.WEAPON, mount.weapon)
		if weapon and weapon.guidance == FcWeaponRecord.Guidance.BAY:
			return [&"carrier"]
	if ship.role == FcShipRecord.Role.FREIGHTER or ship.ai in [FcShipRecord.Ai.TIMID_TRADER, FcShipRecord.Ai.BRAVE_TRADER]:
		return [&"freighter"]
	return [&"fighter" if ship.role == FcShipRecord.Role.FIGHTER or ship.mass < LIGHT else &"warship"]


## Returns [code]true[/code] if one of the roles of a ship is in [constant FIGHTING]. Always
## [code]true[/code] for actors.
static func fights(campaign: FcCampaignDb, record: FcActorRecord) -> bool:
	return record is not FcShipRecord or roles(campaign, record as FcShipRecord).any(func(use: StringName) -> bool: return use in FIGHTING)


static func _work_out(campaign: FcCampaignDb, ship: FcShipRecord) -> FcWorldRecords.FcShipClass:
	var uses := roles(campaign, ship)
	var best: FcWorldRecords.FcShipClass
	var least := INF
	for each: FcWorldRecords.FcShipClass in campaign.all(FcRecord.SHIP_CLASS):
		var takes_any: bool = each.least_length or each.most_length or each.least_mass or each.roles
		if not takes_any or ship.mass < each.least_mass or each.roles and not each.roles.any(func(use: StringName) -> bool: return use in uses):
			continue
		var out := _outside(campaign, ship, each)
		if out < least or out == least and each.rank > best.rank:
			least = out
			best = each
	return best


## Returns by how many units a ship is too short or too long for a class, or 0 if it fits.
static func _outside(campaign: FcCampaignDb, ship: FcShipRecord, its: FcWorldRecords.FcShipClass) -> float:
	var long := campaign.length_of(ship)
	return maxf(maxf(its.least_length - long, long - its.most_length if its.most_length > 0 else 0.0), 0.0)


## Returns a message if a ship is too long or too short for the class that its file names, or an
## empty string.
static func misfit(campaign: FcCampaignDb, ship: FcShipRecord) -> String:
	var its: FcWorldRecords.FcShipClass = campaign.find(FcRecord.SHIP_CLASS, ship.ship_class)
	if not its or _outside(campaign, ship, its) == 0.0:
		return ""
	return "it is %d long, and its class, %s, goes from %d %s" % [campaign.length_of(ship), its.name, its.least_length,
			"to %d" % its.most_length if its.most_length > 0 else "up"]


## Returns what kind of ship it is, for the player, such as "Corvette", "Light freighter" or
## "Miner". Empty in a campaign without classes.
static func label(campaign: FcCampaignDb, ship: FcShipRecord) -> String:
	var its := of(campaign, ship)
	if not its:
		return ""
	if fights(campaign, ship):
		return its.name
	var uses := roles(campaign, ship)
	if uses[0] == &"freighter":
		return its.civil_name if its.civil_name else its.name
	return String(uses[0]).capitalize()


## Returns the line under the name of a ship: its [method label], and after it [param said], the
## text of the campaign. Text that only repeats the class is left out. Set [param in_flight] for a
## ship that is not for sale, to leave out its [member FcShipRecord.subtitle] if that mentions a
## class.
static func line(campaign: FcCampaignDb, ship: FcShipRecord, said: String, in_flight := false) -> String:
	var its := label(campaign, ship)
	if its.is_empty():
		return said
	if said.is_empty() or said.nocasecmp_to(its + " class") == 0 or in_flight and said == ship.subtitle and said.containsn("class") \
			or not said.containsn(its) and campaign.all(FcRecord.SHIP_CLASS).any(func(each: FcRecord) -> bool:
				return said.containsn(each.name + " class")):
		return its
	return said if said.containsn(its) else "%s, %s" % [its, said]
