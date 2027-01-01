class_name FcBody
extends RefCounted
## Anything that has a position in the simulation, such as an [FcActor], a shot or an asteroid.
##
## The simulation runs in steps, 60 a second. To draw a body smoothly at any frame rate, use
## [method drawn_position] and [method drawn_heading] with [method FcMain.blend].

var id := 0                         ## Its id. Never used again during a visit.
## Position on the plane in units. X points right (east), Y down (south).
var position := Vector2.ZERO
var velocity := Vector2.ZERO        ## Velocity in units per tick.
var heading := 0.0                  ## Direction it faces, in degrees clockwise from up (north).
var was_position := Vector2.ZERO    ## Position before the last step.
var was_heading := 0.0              ## Heading before the last step.
## Its body in Godot's physics, or [code]null[/code] if it does not have one.
var rigid: FcGodotBody


## Returns the unit vector of a heading.
static func direction(degrees: float) -> Vector2:
	return Vector2.UP.rotated(deg_to_rad(degrees))


## Stores the position and heading as those before the next step. Called by the simulation at the
## start of a step.
func remember() -> void:
	was_position = position
	was_heading = heading


## Places it at once, so that it is not drawn on its way there.
func appear_at(where: Vector2, facing: float) -> void:
	position = where
	heading = facing
	remember()


## Moves it by this much at once, so that it is not drawn on its way there.
func carry(by: Vector2) -> void:
	position += by
	was_position += by


## Returns the position at which to draw it. [param blend] is from 0 (before the last step) to 1
## (after it).
func drawn_position(blend: float) -> Vector2:
	return was_position.lerp(position, blend)


## Returns the heading with which to draw it. [param blend] is from 0 (before the last step) to 1
## (after it).
func drawn_heading(blend: float) -> float:
	return was_heading + wrapf(heading - was_heading, -180.0, 180.0) * blend
