class_name FcBeamState
extends RefCounted
## A beam that fires in this step. See [member FcWorldState.beams].

var id := 0                         ## Id of the beam.
var weapon: FcWeaponRecord
var owner := -1                     ## Id of the ship or actor that fires it.
var target := -1                    ## Id of the target, or -1.
## Index in [member FcActor.mounts] of the mount that fires it, or -1.
var mount := -1
var muzzle := 0                     ## Index of the barrel on that mount.
var size := FcShipRecord.SlotSize.SMALL       ## Size of the slot of that mount.
## Beams with the same number are drawn as one. See [member FcShipMount.battery].
var group := 0
var life := 0.0                     ## Ticks left.
var from := Vector2.ZERO           ## Position of the muzzle.
var to := Vector2.ZERO              ## Position of the other end.
## Heights of [member from] (x) and [member to] (y), where ships fly in 3D.
var heights := Vector2.ZERO
var hit := -1                       ## Id of the ship or actor that it hits in this step, or -1.
## If [code]true[/code], it ends on something that it hits. Otherwise it ends at its full length.
var is_stopped := false
