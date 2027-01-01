class_name FcOutfitRecord
extends FcRecord
## An outfit, such as a scanner or an afterburner: an entry of [code]outfits/[/code].
##
## What all outfits of a ship do together is in [FcOutfitFigures].


## One effect of an outfit. What [member amount] and [member target] mean depends on [member type].
## Amounts are for each outfit owned, in units, degrees and ticks. Types that are not listed use
## [member amount] alone, or neither.
## [codeblock lang=text]
## weapon                target weapon, amount mounts
## rounds                target weapon; one outfit is one round or one fighter
## thrust                as FcActorRecord.thrust
## fuel_scoop            fuel per tick; negative drains
## afterburner           fuel per tick while it is on
## jamming               target "1" to "4" for the channel, amount in percent
## cloak                 fuel per tick; options quick_fade, on_radar, drops_shield,
##                       drops_when_hit, covers_formation. With the option uses_shield,
##                       amount is shield per tick
## cloak_scanner         options radar, screen, untargetable, target
## block_reinforcements  target class of factions, empty for all
## lethal_bomb           target text shown when it goes off
## bomb                  target explosion
## shield_period         ticks added to the time in which 1% of the shield returns;
##                       negative is faster
## [/codeblock]
class FcEffect:
	var type: StringName
	var amount := 0.0
	## Id of a weapon, explosion or class of factions, or a text, by [member type].
	var target: StringName
	var options: Array[StringName] = []


var effects: Array[FcEffect] = []   ## What the outfit does.
var shield_type := FcShieldLook.Type.NONE     ## Type of shield it gives a ship. See [FcShieldLook].
