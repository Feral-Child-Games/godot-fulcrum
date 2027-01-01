class_name FcLiveShot
extends FcShotState
## The part of a shot's state that only the simulation uses.

## How a shot flies.
enum Way { STRAIGHT, HOMING, ROCKET, BOMB }

var way := Way.STRAIGHT
var radius := 2.0                   ## Radius for hits, in units.
var small_radius := 2.0            ## Radius for hits on a ship up to 32 units long.
var delay := 0.0                    ## Ticks that a homing shot flies straight before it turns.
## Share of its speed that a rocket keeps each step while it accelerates.
var keeps := 0.0
## Distance from a ship at which it explodes, in units. 0 if it must hit.
var fuse := 0.0
## If [code]true[/code], it is a point defense shot, which hits missiles.
var against_missiles := false
## If [code]true[/code], the player or the player's group fired it.
var player_side := false
## If [code]true[/code], it passes through the player's group. See [member FcActor.spares_player].
var spares_player := false
var garrison_of: StringName         ## Id of the stellar whose defender fired it, or empty.
## Id of the stellar that fired it, or empty. It only hits its target.
var battery: StringName
var inert := false                  ## If [code]true[/code], its target is gone and it hits no ship.
## If [code]true[/code], only its fuse reached the last ship it was tested against.
var by_fuse := false
## If [code]true[/code], [member target] is an asteroid or a decoy.
var astray := false
var gone := false
