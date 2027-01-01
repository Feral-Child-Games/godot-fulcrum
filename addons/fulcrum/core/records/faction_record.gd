class_name FcFactionRecord
extends FcRecord
## A faction: an entry of [code]factions/[/code].
##
## Its members are the fields of the file, which [code]campaign/schema/fields.md[/code] describes.
## In code, times are in ticks of 1/30 second and speeds in units per tick.

## The tags that an entry can have.
const TAGS: Array[StringName] = [
	&"xenophobic", &"nosy", &"always_attacks_player", &"player_shots_pass", &"retreats",
	&"unmourned", &"never_attacks_player", &"weak_jamming", &"persons_return",
	&"silent", &"derelict", &"plunders",
	&"no_distress_calls", &"avoids_gates", &"prefers_gates",
	&"prefers_wormholes",
]

## The classes it belongs to. [member allies] and [member enemies] name classes, not factions.
var classes: Array[StringName] = []
var allies: Array[StringName] = []  ## Classes that it helps.
var enemies: Array[StringName] = []  ## Classes that it attacks.
## Standing that the player loses for shooting at one of its ships. With 0, its ships ignore most
## stray hits.
var shoot_penalty := 0
## Odds that its pilots accept in a fight, in percent of their own strength.
var max_odds := 100
var skill := 1.0                    ## How well its pilots fly. 1 is ordinary.
## Jamming of its ships on each of the four channels, in percent.
var jamming := PackedInt32Array([0, 0, 0, 0])
var medium_name := ""
var map_color := Color.WHITE
var hull_tint := Color.WHITE
var exhaust: StringName             ## Id of the exhaust of ships it builds.
var finish: StringName              ## Id of the finish of ships it builds.
var explosion: StringName           ## Id of the final explosion of ships it builds.
var scope := FcShipRecord.Scope.SWEPT ## Quality of the radar in ships it builds.
## Shield look of ships it builds, and of others that fight for it.
var shield_look := FcShieldLook.new()
var weapon_looks: Array[FcWeaponLook] = []    ## Weapon looks on ships it builds.
## Voice set of the player's escorts in ships it builds. -1 for none.
var voice := -1
## Which of the two speakers of a voice set to use, 1 or 2. 0 for either, by ship.
var voice_variant := 0
