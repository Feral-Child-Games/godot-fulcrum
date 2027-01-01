class_name FcStellarBody
extends FcBody
## A planet, station or gate in the system the player is in. See [member FcSimulation.stellars].

## A place where ships land.
class FcSpot:
	var at := Vector2.ZERO          ## Position in the system, in units.
	var reach := 0.0                ## Distance in units within which ships can land.
	var name := ""                  ## Name shown to the player, or empty.

	## Returns [code]true[/code] if a ship at this position is close enough to land.
	func holds(where: Vector2) -> bool:
		return where.distance_to(at) <= reach


var record: FcStellarRecord         ## Its entry in the campaign.
var width := 128.0                  ## Width in units.
var spots: Array[FcSpot] = []         ## Its landing places. There is always at least one.
var destroyed := false              ## If [code]true[/code], it is destroyed.
var strength := 0.0                 ## Damage it can still take from weapons that can destroy it.
var weapon: FcWeaponRecord          ## The weapon it fires, or [code]null[/code].
var wait := 0.0                     ## Ticks until it can fire again.
var volleys := 0                    ## Shots fired in the current burst.
## If [code]true[/code], the player's side has attacked it or its defenders.
var provoked := false
## For a gate: time in ticks until which ships are passing through it.
var busy_until := 0.0


## Sets [member spots] from its entry.
func take_spots() -> void:
	spots.clear()
	for place in record.places_to_land(width):
		var spot := FcSpot.new()
		spot.at = position + place.position
		spot.reach = place.reach
		spot.name = place.name
		spots.append(spot)


## Returns half its width as drawn, in units. A planet is wider than its sprites.
func half_width() -> float:
	return maxf(width * 0.5, record.world_radius())


## Returns the landing place for a ship at this position.
func nearest_spot(where: Vector2) -> FcSpot:
	var best := spots[0]
	for spot in spots:
		if where.distance_to(spot.at) - spot.reach < where.distance_to(best.at) - best.reach:
			best = spot
	return best
