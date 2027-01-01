class_name FcLiveRock
extends FcRockState
## The part of an asteroid's state that only the simulation uses.

var radius := 16.0                  ## Radius for hits, in units.
var struck := Vector2.ZERO          ## Direction of the last hit, with length 1.
