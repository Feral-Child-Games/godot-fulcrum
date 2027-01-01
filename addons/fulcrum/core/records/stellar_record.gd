class_name FcStellarRecord
extends FcRecord
## A planet, moon, station, gate or wormhole: an entry of [code]stellars/[/code].
##
## Its members are the fields of the file, which [code]campaign/schema/fields.md[/code] describes.
## In code, times are in ticks of 1/30 second and speeds in units per tick.

## Kinds of gate. A hypergate lets the player choose where to go, a wormhole does not.
enum Gate { NONE, HYPERGATE, WORMHOLE }

const WORLD := 380.0                ## Radius in units of a planet that does not set its own.
## Default distance from a landing place within which ships land, as a multiple of the stellar's
## width.
const REACH := 1.75
const SHARE := 0.3333               ## Highest such distance on a planet, as a share of its radius.
const LEAST := 80.0                 ## Lowest such distance on a planet, in units.
## Radius in units from which the default landing place of a planet is not in its middle.
const LARGE := 250.0
## Nearest and farthest distance of that place from the middle, in radii.
const OFF := Vector2(0.3, 0.5)
const SUN := 315.0                  ## Direction of the sun, in degrees clockwise from up.
## Degrees to either side of the sun within which that place lies.
const DAY := 55.0
const PICTURE := 128.0              ## Width in units of a stellar without sprites.

## The tags that an entry can have.
const TAGS: Array[StringName] = [
	&"landable", &"station", &"uninhabited",
	&"landable_when_destroyed", &"alternate_first_frame", &"random_frames",
	&"starts_destroyed", &"animates_when_destroyed", &"deadly",
	&"fires_if_provoked", &"passed_by",
]

## How far beyond the edge of a station or gate with a [member play_size] ships can land, in units.
const BESIDE := 60.0


## A place where ships land, such as a port on a planet or a dock of a station.
class FcLandingPlace:
	var position := Vector2.ZERO    ## Position from the middle of the stellar, in units.
	## Distance in units within which ships can land. 0 for the default.
	var reach := 0.0
	var name := ""
	## How far below the ships it lies, in units, for a port on a model around a planet. 0 for one
	## on the ground.
	var deep := 0.0


var position := Vector2.ZERO
var faction: StringName
## Where ships land. If empty, [method places_to_land] returns a default place.
var landing_places: Array[FcLandingPlace] = []
var gate := Gate.NONE
var gate_links: Array[StringName] = []
var gate_angle := -1.0              ## Direction in which ships leave it, in degrees. -1 for any.
var gravity := 0.0
var weapon: StringName
var strength := 0                   ## Damage that destroys it. 0 if it cannot be destroyed.
var explosion: StringName
var look: StringName
var destroyed_look: StringName
var model := ""
## Width in units of a station or gate with a model. 0 for the width of its sprites.
var play_size := 0
## How parts of its model move, by name. See [method FcThingTables.moves].
var moves: Dictionary[StringName, Dictionary] = {}
## How it looks if it is a planet or moon. Empty for a station or gate.
var planet: Dictionary = {}
var frame_time := 0.0
var type_name := ""


## Returns the radius of a planet in units, or 0 for a station or gate.
func world_radius() -> float:
	return planet.get("size", WORLD) if planet else 0.0


## Returns the radius of a planet with the model around it, such as a ring, in units. The range of
## its weapon counts from there.
func outer_radius() -> float:
	return world_radius() * planet.get("around_size", 1.5 if planet.has("around") else 1.0)


## Returns the places where ships land, relative to the middle of the stellar: those in its file, or
## one default place. That is in the middle or, on a planet with a radius of [constant LARGE] or
## more, on the day side, always at the same spot. [param wide] is the width of its sprites in
## units, or 0 if it has none.
func places_to_land(wide: float) -> Array[FcLandingPlace]:
	var radius := world_radius()
	var reach := floorf((wide if wide > 0.0 else PICTURE) * REACH)
	if play_size > 0 and radius == 0.0:
		reach = play_size * 0.5 + BESIDE
	if radius > 0.0:
		reach = minf(reach, maxf(roundf(radius * SHARE), LEAST))
	var found: Array[FcLandingPlace] = []
	for named in landing_places:
		var place := FcLandingPlace.new()
		place.position = named.position
		place.reach = named.reach if named.reach > 0.0 else reach
		place.name = named.name
		place.deep = named.deep
		found.append(place)
	if found.is_empty():
		var place := FcLandingPlace.new()
		place.reach = reach
		if radius >= LARGE:
			var turn := absi(hash("%s bearing" % id)) % 1000 / 999.0
			var out := absi(hash("%s distance" % id)) % 1000 / 999.0
			place.position = (Vector2.UP.rotated(deg_to_rad(SUN + lerpf(-DAY, DAY, turn))) * radius * lerpf(OFF.x, OFF.y, out)).round()
		found.append(place)
	return found
