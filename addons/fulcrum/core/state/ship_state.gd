class_name FcShipState
extends FcActor
## An [FcActor] that is a ship, with fuel, cargo, a cloak and a jump drive.


var subtitle := ""                  ## Second line of its name.
## Number of the mission in your game that is about this ship, or -1. Setting it also sets
## [member is_objective].
var mission_slot := -1:
	set(slot):
		mission_slot = slot
		is_objective = slot >= 0
## If [code]true[/code], a mission of the player is about this ship. Attacking it is no crime.
var is_objective := false

# Set for this one ship. Call FcSimApi.refit() after a change
var shield_scale := 1.0             ## Multiplies its shield and armor. Call [method FcSimApi.refit] after a change.
## Weapons besides those of its hull. A negative count removes some. Call [method FcSimApi.refit]
## after a change.
var own_mounts: Array[FcShipRecord.FcMount] = []
var has_pod := false                ## If [code]true[/code], its captain leaves in an escape pod when it breaks up.

# Calculated from its hull, its outfits and the values above
var max_fuel := 0.0                 ## Fuel it can hold.
var jamming := PackedInt32Array([0, 0, 0, 0]) ## Strength of its jamming on each of the four channels, in percent.

var fuel := 0.0                     ## Fuel left.
var ion := 0.0                      ## Ionization, which slows it down.
var cloak := 0.0                    ## How far it is cloaked, from 0 (visible) to 1 (hidden).
var paint := Color.WHITE            ## Color it is painted in, over the colors of its hull.
var cargo: Dictionary[StringName, int] = {} ## Tons in its hold per good.
var boarded := false                ## If [code]true[/code], it has been boarded, and the player cannot board it again.
## If [code]true[/code], it lies still like a disabled ship although it is intact. Set by your game.
var waits := false
## What it was to the player before it was disabled: [code]escort[/code], [code]bay[/code] for a
## launched fighter, or empty.
var was_ours: StringName
var held_by := -1                   ## Id of the ship whose tractor beam holds it, or -1.
var held_for := 0.0                 ## Ticks until a tractor beam lets go of it.
var engines := 0.0                  ## How hard its engines work in this step, 0 to 1.
var jump_time := -1.0               ## Ticks since its jump began, or -1 if it is not jumping.
var slows := false                  ## If [code]true[/code], it arrived faster than its top speed and is slowing down.
var passes_until := 0               ## Step until which it passes through others, in a campaign where ships collide.
var passage: FcPassage                ## Its way through a gate or wormhole, or [code]null[/code].


## Returns [code]true[/code] if its jamming is strong enough for this homing shot.
func confuses(shot: FcShotState) -> bool:
	if disabled:
		return false
	var rolls := shot.jam_rolls
	for i in 4:
		if rolls[i] > 0 and jamming[i] > 100 - rolls[i]:
			return true
	return false
