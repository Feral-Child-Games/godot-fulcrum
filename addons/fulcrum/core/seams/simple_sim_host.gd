class_name FcSimpleSimHost
extends FcSimHost
## An [FcSimHost] without a saved game. It keeps everything in memory, and the player's ship has the
## guns and outfits in its file.
##
## Use it for a game that saves nothing about the player, or while you try things out:
## [codeblock]
## var sim := FcSimulation.new(campaign, FcSimpleSimHost.new(&"scout"), FcNpcPilots.new())
## [/codeblock]

var ship: StringName                ## Id of the player's ship type.
var called := ""                    ## Name of the player's ship.
var colour := Color.WHITE           ## Tint of the player's ship.
var tank: float                     ## Fuel aboard.
var strict := true                  ## If [code]true[/code], play is strict; see [method FcSimHost.is_strict].
## Outfits aboard and how many of each. Only a game that overrides [method FcSimHost.figures] gives
## them an effect.
var fitted: Dictionary[StringName, int] = {}
var hold: Dictionary[StringName, int] = {} ## Cargo in tons per good.
var course: Array[StringName] = []  ## Systems to jump to, next one first.
var combat_rating := 5000           ## Combat rating. The default is high enough that AI ships do not go easy on the player.
## Stellars whose state differs from the [code]starts_destroyed[/code] tag in their file.
var destroyed: Dictionary[StringName, bool] = {}


## [param flown] is the id of the player's ship type.
func _init(flown: StringName, fuel_aboard := 300.0) -> void:
	ship = flown
	tank = fuel_aboard


## Returns [member ship].
func ship_id() -> StringName:
	return ship


## Returns [member called].
func ship_name() -> String:
	return called


## Returns [member colour].
func paint() -> Color:
	return colour


## Returns [member tank].
func fuel() -> float:
	return tank


## Returns [member strict].
func is_strict() -> bool:
	return strict


## Returns [member fitted].
func outfits() -> Dictionary[StringName, int]:
	return fitted


## Returns the guns and the outfits in the file of the ship.
func figures(flown: FcShipRecord, campaign: FcCampaignDb) -> FcOutfitFigures:
	return FcOutfitFigures.as_built(campaign, flown)


## Returns [member hold].
func cargo() -> Dictionary[StringName, int]:
	return hold


## Returns [member course].
func route() -> Array[StringName]:
	return course


## Returns [member combat_rating].
func rating() -> int:
	return combat_rating


## Adds [param gain] to [member combat_rating], up to [param most].
func add_rating(gain: int, most: int) -> void:
	combat_rating = mini(combat_rating + gain, most)


## Returns [code]false[/code], so that the ship counts as boarded and
## [constant FcSimEvent.SHIP_BOARDED] is emitted.
func on_player_boards(_ship: FcShipState, _other: FcShipState, _sim: FcSimApi) -> bool:
	return false


## Returns the entry of a stellar in [member destroyed] or, without one, whether it has the tag
## [code]starts_destroyed[/code].
func is_destroyed(stellar: FcStellarRecord) -> bool:
	return destroyed.get(stellar.id, stellar.has(&"starts_destroyed"))


## Returns [code]false[/code]: the player owns no stellars.
func owns(_stellar: FcStellarRecord) -> bool:
	return false


## Stores the fuel left in [member tank]. The rounds left are not stored.
func write_back(fuel_left: float, _rounds: Dictionary[StringName, int], _sim: FcSimApi) -> void:
	tank = fuel_left
