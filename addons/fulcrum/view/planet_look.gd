class_name FcPlanetLook
extends RefCounted
## Everything that decides how a planet looks. A value comes from [code]planet[/code] of the
## campaign entry, else from what the sprite of the planet shows, else from its kind in
## [code]look.json[/code].

enum Kind { GAS, LIVING, DESERT, ICE, BARREN, MOLTEN }

## The inputs that stay those of the planet if [member ground] is of another kind.
const OVERHEAD: Array[String] = ["clouds", "cloud_colour", "air", "air_amount", "sky", "daylight", "overhead", "volcanoes", "lamps", "nights", "land", "shore"]
## The names of the members that a campaign can set.
const INPUTS: Array[String] = ["kind", "colours", "clouds", "cloud_colour", "air", "air_amount", "sky", "glow", "lamps",
	"sea", "relief", "ring", "ring_colour", "ring_amount", "tilt", "day", "winds", "size", "seed", "around", "around_size", "phenomena", "sun_high", "nights", "land", "shore", "woods", "rock", "daylight", "water", "water_glows", "volcanoes", "overhead", "ground"]

var kind := Kind.LIVING
var colours: Array = []             ## Five colors, from low ground to high.
var clouds := 0.0                   ## Share of the sky covered by clouds, 0 to 1.
var cloud_colour := Color.WHITE
var air := Color("#7FB2FF")         ## Color of the air.
var air_amount := 0.0               ## Thickness of the air. 0 is none, 1 is a living planet's.
## Colors of the daytime sky seen from its ports, overhead and at the horizon. If empty, they follow
## from the air.
var sky: Array = []
var glow := Color.BLACK             ## Color of molten ground and volcanoes.
var lamps := Color.BLACK            ## Color of city lights at night. Black for none.
## Sea level, as a share of the way from low ground to high. 0 for no sea.
var sea := 0.0
var relief := 1.0                   ## Strength of mountains and valleys.
var ring: Array = [0.0, 0.0]        ## Inner and outer edge of its rings, as multiples of its radius.
var ring_colour := Color("#C9B79A")
var ring_amount := 0.0              ## How solid its rings look, 0 to 1. 0 for no rings.
var tilt := 62.0                    ## Tilt of its poles, in degrees.
var day := 700.0                    ## Seconds for one rotation.
## Seconds in which its clouds circle it once. 0 for a little faster than the ground.
var winds := 0.0
var size := FcStellarRecord.WORLD   ## Radius in units.
var around := ""                    ## Path of a model around it, or empty.
var around_size := 1.5              ## Outer radius of that model, as a multiple of the planet's radius.
## Storms and lightning, each as a dictionary for [method FcPhenomenon.named].
var phenomena: Array = []
var seed := 0
var sun_high: Array = [16.0, 42.0]  ## Range for the height of the sun over its ports, in degrees.
var nights := 0.0                   ## Share of such planets where ships land at night, 0 to 1.
## If [code]true[/code], its ports are on land. Otherwise they stand in open sea.
var land := true
var shore := false                  ## If [code]true[/code], there is water around its ports.
var woods := true                   ## If [code]true[/code], trees grow around the ports of a living planet.
## Ground around its ports: two colors of rock and one of soil. If empty, they follow from
## [member colours].
var rock: Array = []
## Color of the sunlight at its ports. Black for one that follows from the air.
var daylight := Color.BLACK
## Color of the water around its ports. Black for one that follows from the lowest ground.
var water := Color.BLACK
var water_glows := 0.0              ## How brightly that water glows by itself, 0 to 1.
var volcanoes := 0                  ## Number of volcanoes on the horizon around its ports.
## Id of another planet of the system that hangs in the sky over its ports, or empty.
var overhead := ""
## What is different around its ports, by the names in [constant INPUTS]. See [method at_ports].
var ground: Dictionary = {}


## Returns the look of a kind of planet from [code]look.json[/code], such as [code]ice[/code].
## [param said] replaces inputs by name.
static func of_kind(name: String, seed: int, said := {}) -> FcPlanetLook:
	var made := FcPlanetLook.new()
	made.kind = Kind[name.to_upper()]
	made.seed = seed
	made._take(FcViewLook.section("planets")[name])
	made._take(said)
	return made


func _take(values: Dictionary) -> void:
	for input in INPUTS:
		if input != "kind" and values.has(input):
			set(input, Color(values[input]) if values[input] is String and get(input) is Color else values[input])


## Returns the look of a planet of the campaign. [param picture] is what its sprite shows, or
## [code]null[/code]. If [param ruined], it is a molten planet of the same size without city lights.
static func of_stellar(record: FcStellarRecord, picture: FcPlanetPicture, ruined: bool) -> FcPlanetLook:
	var shape := absi(hash(record.face()))
	var said := record.planet
	var seen := picture.inputs if picture else {}
	if said.get("kind", seen.get("kind")) != seen.get("kind"):
		seen = {}                   # the sprite was read as another kind, so its colors do not fit
	var name: String = said.get("kind", seen.get("kind", _named(record, shape)))
	var made := of_kind(name, said.get("seed", shape % 10000), seen)
	made._take(said)
	if ruined:
		# The model around it stays where it was.
		return of_kind("molten", made.seed, {"lamps": Color.BLACK, "size": made.size, "tilt": made.tilt, "day": made.day,
				"around": made.around, "around_size": made.around_size})
	if not said.has("lamps") and (record.has(&"uninhabited") or made.kind == Kind.GAS):
		made.lamps = Color.BLACK
	return made


## Returns the look of the ground around its ports. That is the planet's own, unless [member ground]
## says otherwise.
func at_ports() -> FcPlanetLook:
	if ground.is_empty():
		return self
	var own := String(Kind.keys()[kind]).to_lower()
	var name: String = ground.get("kind", own)
	var said := {}
	for input in INPUTS if name == own else OVERHEAD:
		if input not in ["kind", "ground"]:
			said[input] = get(input)
	return of_kind(name, seed, said.merged(ground, true))


## Returns the storms and lightning on it: those in [member phenomena], or a few that suit its kind.
func happenings() -> Array[FcPhenomenon]:
	var found: Array[FcPhenomenon] = []
	for said: Dictionary in phenomena:
		found.append(FcPhenomenon.named(said))
	if found.is_empty():
		found = FcPhenomenon.drawn(FcViewLook.section("phenomena").get(String(Kind.keys()[kind]).to_lower(), []), seed)
	return found.slice(0, FcPhenomenon.MOST)


## Returns the kind of a planet whose campaign entry does not say it: from a word in its
## [code]type_name[/code], or else by [param shape], a number.
static func _named(record: FcStellarRecord, shape: int) -> String:
	var words: Dictionary = FcViewLook.section("planet_words")
	var about := record.type_name.to_lower()
	for word: String in words:
		if word in about:
			return words[word]
	return ["living", "desert", "ice", "barren"][shape % 4]
