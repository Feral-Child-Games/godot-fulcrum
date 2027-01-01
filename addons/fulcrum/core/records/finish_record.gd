class_name FcFinishRecord
extends FcRecord
## How the surface of a hull reflects light: an entry of [code]finishes/[/code].
##
## A ship, a faction or a material in a model can name one. Every campaign has one for each
## [enum Nature], such as [code]polished[/code].

## Kinds of surface. A kind sets the usual values of all other members.
enum Nature { PLAIN, SATIN, BRUSHED, POLISHED, WET, GROWN, DEAD, RIFT, SEAM }

const UNSAID := -1.0                ## Value of a number that the file does not set.
const NO_COLOR := Color(0.0, 0.0, 0.0, 0.0)  ## Value of a color that the file does not set.
## Usual values of each kind, where they differ from [constant NOTHING].
const USUAL: Dictionary[FcFinishRecord.Nature, Dictionary] = {
	Nature.PLAIN: {},
	FcFinishRecord.Nature.SATIN: {"gloss": 0.7, "grain": 0.8, "bend": 12.0, "coat": 0.9, "coat_rough": 0.16, "shift": 0.45, "shift_color": Color("#7F8FE8"), "worlds": 0.8},
	FcFinishRecord.Nature.BRUSHED: {"gloss": 0.4, "grain": 1.0, "grain_size": 1.3, "bend": 8.0, "worlds": 0.5},
	FcFinishRecord.Nature.POLISHED: {"gloss": 0.9, "coat": 1.0, "coat_rough": 0.07, "worlds": 1.0},
	FcFinishRecord.Nature.WET: {"coat": 1.0, "coat_rough": 0.10, "ripple": 0.7, "worlds": 0.9},
	FcFinishRecord.Nature.GROWN: {"coat": 0.6, "coat_rough": 0.30, "ripple": 0.25, "shift": 0.6, "shift_color": Color("#A060E0"), "soft": 0.6, "worlds": 0.4},
	FcFinishRecord.Nature.DEAD: {"dead": 1.0},
	FcFinishRecord.Nature.RIFT: {"color": Color("#5FD8B4"), "edge_color": Color("#B8FFE6"), "stars": 0.6, "depth": 1.0, "pace": 1.0, "torn": 1.0},
	FcFinishRecord.Nature.SEAM: {"color": Color("#5FD8B4"), "edge_color": Color("#E4FFF3"), "stars": 1.0, "depth": 1.0, "pace": 0.6, "line": 1.0, "drive": 0.3},
}
## Values where neither the file nor the kind sets one.
const NOTHING := {"gloss": 0.0, "grain": 0.0, "grain_size": 1.0, "grain_angle": 0.0, "bend": 0.0, "coat": 0.0, "coat_rough": 0.2, "ripple": 0.0, "shift": 0.0,
	"shift_color": Color.WHITE, "soft": 0.0, "dead": 0.0, "worlds": 0.0, "color": Color.WHITE, "edge_color": Color.WHITE,
	"stars": 0.0, "depth": 1.0, "pace": 1.0, "torn": 0.0, "line": 0.0, "drive": 0.0}

var nature := Nature.PLAIN
## How much smoother it is than the model's textures say. 1 is a mirror.
var gloss := UNSAID
var grain := UNSAID                 ## How strongly it is brushed in one direction, from 0 to 1.
var grain_size := UNSAID            ## Coarseness of the brushing, as a multiplier.
## Direction of the brushing in degrees from the nose, for parts that do not set their own.
var grain_angle := UNSAID
## Degrees by which flat parts seem to curve, so that highlights move across them.
var bend := UNSAID
var coat := UNSAID                  ## Strength of the clear lacquer, from 0 to 1.
var coat_rough := UNSAID            ## Roughness of the lacquer.
var ripple := UNSAID                ## Unevenness of the lacquer.
## How far the color turns to [member shift_color] where the surface is seen edge-on.
var shift := UNSAID
var shift_color := NO_COLOR
var soft := UNSAID                  ## How far light spreads below the surface.
var dead := UNSAID                  ## How much light it absorbs.
var worlds := UNSAID                ## How clearly it reflects planets and moons.
var color := NO_COLOR               ## For a rift or seam: color of the haze inside.
var edge_color := NO_COLOR          ## For a rift or seam: color of the glow along its edges.
var stars := UNSAID                 ## For a rift or seam: how many stars show inside.
## For a rift or seam: thickness of its walls, as a multiple of its width.
var depth := UNSAID
var pace := UNSAID                  ## For a rift or seam: speed of its animation.
## For a rift or seam: how jagged it is. 0 is a clean, straight cut.
var torn := UNSAID
## For a rift or seam: strength of the line of light at its bottom.
var line := UNSAID
## For a rift or seam: share of that light that follows the engines.
var drive := UNSAID


## Returns a new entry for each kind. Each campaign gets its own, because its files can change them.
static func natures() -> Array[FcFinishRecord]:
	var made: Array[FcFinishRecord] = []
	for word: String in FcFinishRecord.Nature:
		var one := FcFinishRecord.new(FINISH, StringName(word.to_lower()))
		one.name = word.capitalize()
		one.source = "the engine"
		one.nature = Nature[word]
		made.append(one)
	return made


## Returns the finish of all surfaces whose material names none: that of the ship, else that of the
## faction that builds it, else [code]null[/code].
static func of(campaign: FcCampaignDb, ship: FcActorRecord) -> FcFinishRecord:
	var people: FcFactionRecord = campaign.find(FACTION, ship.makers())
	var said: FcFinishRecord = campaign.find(FINISH, ship.finish)
	return said if said else campaign.find(FINISH, people.finish) if people else null


## Returns [code]true[/code] for a rift or seam. The view draws these as an opening into another
## space, not as a surface.
func is_opening() -> bool:
	return nature in [FcFinishRecord.Nature.RIFT, FcFinishRecord.Nature.SEAM]


## Returns the value of a member, or the usual one of its kind if the file does not set it.
func value(field: StringName) -> Variant:
	var now: Variant = get(field)
	if now is Color and now == NO_COLOR or now is float and now == UNSAID:
		return USUAL[nature].get(String(field), NOTHING[String(field)])
	return now
