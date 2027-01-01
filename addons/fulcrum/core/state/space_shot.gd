class_name FcSpaceShot
extends RefCounted
## Height and vertical motion of a shot, where ships fly in 3D. See
## [member FcWorldState.space_shots]. The rest is in [member shot].

var shot: FcShotState               ## The shot.
var height := 0.0                   ## Height above the plane, in units.
var was_height := 0.0               ## Height before the last step.
var climb := 0.0                    ## Vertical speed in units per tick. Positive is up.
var pitch := 0.0                    ## Angle of the nose above the plane, in radians.
var born := 0                       ## Step in which it was fired. It flies from the next one on.


## Returns its position in 3D.
func place() -> Vector3:
	return Vector3(shot.position.x, height, shot.position.y)


## Returns its position in 3D before the last step.
func was() -> Vector3:
	return Vector3(shot.was_position.x, was_height, shot.was_position.y)


## Returns its velocity in 3D, in units per tick.
func motion() -> Vector3:
	return Vector3(shot.velocity.x, climb, shot.velocity.y)


## Returns the position at which to draw it. [param blend] is from 0 (before the last step) to 1
## (after it).
func drawn(blend: float) -> Vector3:
	return was().lerp(place(), blend)
