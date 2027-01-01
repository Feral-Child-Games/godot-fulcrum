class_name FcExhaustRecord
extends FcRecord
## The look of an engine: an entry of [code]exhausts/[/code]. It has no effect on how a ship flies.
##
## Every campaign has one for each [enum Nature], such as [code]flame[/code]. Its members are the
## fields of the file, which [code]campaign/schema/fields.md[/code] describes. In code, times are in
## ticks of 1/30 second and speeds in units per tick.

## Kinds of exhaust. A kind sets the usual values of all other members.
enum Nature { FLAME, TORCH, ION, WASH, AURA, NONE }

const SECOND := FcCampaignRules.TICKS_PER_SECOND  ## Ticks per second.
const UNSAID := -1.0                ## Value of a number that the file does not set.
const NO_COLOR := Color(0.0, 0.0, 0.0, 0.0)  ## Value of a color that the file does not set.
## Usual values of each kind.
const USUAL: Dictionary[FcExhaustRecord.Nature, Dictionary] = {
	Nature.FLAME: {"color": Color("#7FA6FF"), "core_color": Color("#D8E1FF"), "flicker": 0.5, "pulse": 0.0, "trail": 0.0, "idle": 0.0},
	FcExhaustRecord.Nature.TORCH: {"color": Color("#FF7A24"), "core_color": Color("#FFF3CF"), "flicker": 0.6, "pulse": 0.0, "trail": 0.7 * SECOND, "idle": 0.0},
	FcExhaustRecord.Nature.ION: {"color": Color("#7C8CFF"), "core_color": Color("#EEF3FF"), "flicker": 0.05, "pulse": 0.0, "trail": 0.35 * SECOND, "idle": 0.0},
	FcExhaustRecord.Nature.WASH: {"color": Color("#2F8CFF"), "core_color": Color("#B4ECFF"), "flicker": 0.3, "pulse": 1.6 / SECOND, "trail": 1.8 * SECOND, "idle": 0.22},
	FcExhaustRecord.Nature.AURA: {"color": Color("#3F9BFF"), "core_color": Color("#DCEBFF"), "flicker": 0.2, "pulse": 0.28 / SECOND, "trail": 0.0, "idle": 0.25},
	FcExhaustRecord.Nature.NONE: {"color": Color.BLACK, "core_color": Color.BLACK, "flicker": 0.0, "pulse": 0.0, "trail": 0.0, "idle": 0.0},
}

var nature := Nature.FLAME
var color := NO_COLOR               ## Color of the gas or glow.
var core_color := NO_COLOR          ## Color where it is hottest.
var length := 1.0                   ## Length, as a multiplier.
var width := 1.0                    ## Width, as a multiplier.
var bright := 1.0                   ## Brightness, as a multiplier.
var flicker := UNSAID               ## How unsteady it is, from 0 to 1.
var pulse := UNSAID                 ## How often it swells, per tick.
var trail := UNSAID                 ## Ticks for which its trail stays visible.
var idle := UNSAID                  ## Share of it that shows while the engines rest, from 0 to 1.


## Returns a new entry for each kind. Each campaign gets its own, because its files can change them.
static func natures() -> Array[FcExhaustRecord]:
	var made: Array[FcExhaustRecord] = []
	for word: String in FcExhaustRecord.Nature:
		var one := FcExhaustRecord.new(EXHAUST, StringName(word.to_lower()))
		one.name = word.capitalize()
		one.source = "the engine"
		one.nature = Nature[word]
		made.append(one)
	return made


## Returns the exhaust of a ship: its own, else that of the faction that builds it, else that of the
## campaign's rules, else one that fits the ship. A ship drawn as gas or as pods has none unless its
## entry names one.
static func of(campaign: FcCampaignDb, ship: FcShipRecord) -> FcExhaustRecord:
	var people: FcFactionRecord = campaign.find(FACTION, ship.makers())
	for word: StringName in [ship.exhaust, &"none" if ship.ether or ship.whirl else &"", people.exhaust if people else &"", campaign.rules.exhaust]:
		var said := named(campaign, word)
		if said:
			return said
	return named(campaign, &"none" if &"creature" in ship.roles else &"wash" if ship.has(&"inertialess") else &"flame")


## Returns the entry with this id, complete with the usual values of its kind, or [code]null[/code].
static func named(campaign: FcCampaignDb, word: StringName) -> FcExhaustRecord:
	var found: FcExhaustRecord = campaign.find(EXHAUST, word)
	if found:
		found._fill_in()
	return found


## Sets everything that the file left out to the usual value of its kind.
func _fill_in() -> void:
	var usual := USUAL[nature]
	for field: String in usual:
		var now: Variant = get(field)
		if now is Color and now == NO_COLOR or now is float and now == UNSAID:
			set(field, usual[field])
