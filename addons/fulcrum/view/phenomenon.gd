class_name FcPhenomenon
extends RefCounted
## A storm or lightning on a planet, as seen from space. A campaign lists them in
## [code]phenomena[/code] of a planet. Other planets get a few that suit their kind, from the ranges
## in [code]look.json[/code].

enum Kind { STORM, LIGHTNING }

const MOST := 6                     ## Largest number on one planet.

var kind := Kind.STORM
## Degrees east of the side that faces arriving ships (x) and north of the equator (y).
var at := Vector2.ZERO
var size := 10.0                    ## Radius in degrees.
var colour := Color.WHITE
var seconds := 60.0                 ## Seconds for one turn of a storm, or between two flashes.


## Creates one from an entry of [code]phenomena[/code]. What the entry leaves out keeps its default.
static func named(said: Dictionary) -> FcPhenomenon:
	var made := FcPhenomenon.new()
	made.kind = Kind[String(said["kind"]).to_upper()]
	var place: Variant = said.get("at", Vector2.ZERO)     # a list in look.json, a point from a campaign
	made.at = Vector2(place[0], place[1])
	made.size = said.get("size", made.size)
	made.colour = Color(said.get("colour", "#FFFFFF"))
	made.seconds = said.get("seconds", made.seconds)
	return made


## Returns random phenomena for a planet that names none. [param ranges] is the entry for its kind
## of planet in [code]look.json[/code]. The same [param seed_value] always gives the same result.
static func drawn(ranges: Array, seed_value: int) -> Array[FcPhenomenon]:
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_value * 7919 + 13
	var found: Array[FcPhenomenon] = []
	for range_of: Dictionary in ranges:
		for i in dice.randi_range(range_of["count"][0], range_of["count"][1]):
			var made := FcPhenomenon.new()
			made.kind = Kind[String(range_of["kind"]).to_upper()]
			var north := dice.randf_range(range_of["north"][0], range_of["north"][1])
			made.at = Vector2(dice.randf_range(-180.0, 180.0), north if dice.randf() < 0.5 else -north)
			made.size = dice.randf_range(range_of["size"][0], range_of["size"][1])
			made.seconds = dice.randf_range(range_of["seconds"][0], range_of["seconds"][1])
			var colours: Array = range_of["colours"]
			made.colour = Color(colours[dice.randi() % colours.size()])
			found.append(made)
	return found
