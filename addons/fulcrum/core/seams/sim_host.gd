@abstract class_name FcSimHost
extends RefCounted
## Base class for what the simulation needs to know about the player: ship, outfits, cargo, route
## and escorts.
##
## [FcSimpleSimHost] keeps all of it in memory. A game that saves these things extends this class
## and returns them from its save. The simulation changes the returned arrays and dictionaries in
## place.

var escorts: Array[FcEscortState] = []        ## The player's escorts.

## Returns the id of the player's ship type.
@abstract func ship_id() -> StringName
## Returns the name of the player's ship.
@abstract func ship_name() -> String
## Returns the tint of the player's ship.
@abstract func paint() -> Color
## Returns the fuel aboard at the start of a visit.
@abstract func fuel() -> float
## Returns [code]true[/code] for strict play. Otherwise the player and the escorts get the bonus of
## the rule [member FcCampaignRules.relaxed_speed_bonus].
@abstract func is_strict() -> bool
## Returns the outfits aboard and how many of each. [member FcSimulation.figures] holds their
## combined effects.
@abstract func outfits() -> Dictionary[StringName, int]
## Returns what the player's ship carries and can do, weapons included. Called when the player gets
## a ship of another type. Return [code]null[/code] if the game sets [member FcSimulation.figures]
## itself, from the outfits aboard.
func figures(_ship: FcShipRecord, _campaign: FcCampaignDb) -> FcOutfitFigures:
	return null
## Returns the cargo aboard, in tons per good.
@abstract func cargo() -> Dictionary[StringName, int]
## Returns the systems the player plans to jump to, next one first.
@abstract func route() -> Array[StringName]
## Returns the player's combat rating. AI ships go easier on beginners and dodge experts.
@abstract func rating() -> int
## Adds [param gain] to the combat rating, up to [param most].
@abstract func add_rating(gain: int, most: int) -> void
## Called when the player boards a disabled ship. Return [code]true[/code] if the game handles it.
## Otherwise the ship counts as boarded and [constant FcSimEvent.SHIP_BOARDED] is emitted.
@abstract func on_player_boards(ship: FcShipState, other: FcShipState, sim: FcSimApi) -> bool
## Returns [code]true[/code] if a stellar is destroyed, on this visit or an earlier one.
@abstract func is_destroyed(stellar: FcStellarRecord) -> bool
## Returns [code]true[/code] if a stellar belongs to the player. Its guns then never fire at the
## player's side.
@abstract func owns(stellar: FcStellarRecord) -> bool
## Called with the fuel left and the rounds and fighters left for each weapon, at the end of a visit
## and whenever [method FcSimulation.write_back] is called.
@abstract func write_back(fuel_left: float, rounds: Dictionary[StringName, int], sim: FcSimApi) -> void
