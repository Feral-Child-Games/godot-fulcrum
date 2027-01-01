class_name FcShotState
extends FcBody
## A shot in flight. See [member FcWorldState.shots].

var weapon: FcWeaponRecord          ## The weapon that fired it.
var owner := -1                     ## Id of the ship or actor that fired it, or -1 for a stellar.
## Id of the leader of the group it belongs to. It passes through that whole group.
var owner_group := -1
## Id of the faction it was fired for. It passes through ships of that faction.
var faction: StringName
var target := -1                    ## Id of the target, or -1.
var from_player := false            ## If [code]true[/code], the player fired it.
var age := 0.0                      ## Ticks since it was fired.
var life := 0.0                     ## Ticks left.
var mass_damage := 0.0              ## Damage to armor, before it fades in flight.
var energy_damage := 0.0            ## Damage to shields, before it fades in flight.
## Point defense damage it can still take. Once used up, the next hit destroys it.
var durability := 0.0
## For a homing shot, how sensitive it is to jamming on each of the four channels, in percent. See
## [method FcActor.confuses].
var jam_rolls := PackedInt32Array([0, 0, 0, 0])
## Shots from turrets pass through ships whose [member FcActor.size_rating] is lower than this.
var size_roll := 0
## If [code]true[/code], static has confused it: it flies in curves and ignores its target.
var weaves := false
## How often it has split: 0 for a shot from a weapon, 1 for its submunitions, and so on.
var generation := 0
## Index in [member FcActor.mounts] of the mount that fired it, or -1.
var mount := -1
var barrel := 0                     ## Index of the barrel on that mount.
var spent := false                  ## If [code]true[/code], it is removed at the end of the step.
