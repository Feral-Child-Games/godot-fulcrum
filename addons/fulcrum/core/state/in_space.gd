class_name FcInSpace
extends RefCounted
## Height, orientation and 3D controls of an actor that moves in 3D: a ship with the movement
## [code]space_6dof[/code], or a body in a level. See [member FcActor.space].
##
## The rest of its position is in the actor. In the 3D scene, X is right, Y is up and Z is down on
## the plane:
## [codeblock]
## var at := Vector3(ship.position.x, ship.space.height, ship.position.y)    # as FcInSpace.place_of(ship)
## [/codeblock]
## To place a ship, call [method stand]. To steer it, set [member stick] or [member way] before a
## step. Thrust and triggers are in [member FcActor.intent]. [FcSpaceHelm] sets all of this from the
## player's input.

var height := 0.0                   ## Height above the plane, in units.
var climb := 0.0                    ## Vertical speed in units per tick. Positive is up.
var attitude := Basis.IDENTITY      ## Orientation. The nose is -Z, the right side X and the top Y.
## Current turn rate around its own axes, in radians per tick: nose up (x), nose to the left (y),
## left side down (z).
var turning := Vector3.ZERO
## Heading that belongs to [member attitude], in degrees. The movement compares it with
## [member FcBody.heading] to notice that something has turned the ship on the plane.
var heading := 0.0
var was_height := 0.0               ## Height before the last step, for drawing.
var was_attitude := Basis.IDENTITY  ## Orientation before the last step, for drawing.

# What its pilot wants
## Turns the ship: nose up (x), nose to the right (y), right side down (z). Each is from -1 to 1, a
## share of its highest rate.
var stick := Vector3.ZERO
## Direction to turn the nose to while [member stick] is zero. With [constant Vector3.ZERO],
## [member FcIntent.turn] applies.
var way := Vector3.ZERO
## Thrust to the right (x) and up (y), each from -1 to 1, and backward (z), from 0 to 1. Forward
## thrust is [member FcIntent.thrust].
var slide := Vector3.ZERO
## If [code]true[/code], the engines are off: the ship keeps its motion whatever way it turns.
var coasts := false
## Height to which a ship returns in this step if its pilot only gives headings. The AI sets it, for
## example to the height of its target. It goes back to 0, the plane, after every step.
var home := 0.0
## If [code]true[/code], the ship keeps its height. Otherwise it returns to [member home] while its
## pilot only gives headings.
var stays_up := false


# For the AI. Times are those of FcSituation.clock
## For the AI: direction in which it slides during a fight, right and up. [constant Vector2.ZERO]
## for none.
var slides := Vector2.ZERO
## For the AI: value of [member FcSituation.clock] until which it slides.
var slides_until := 0
## For the AI: direction in which it breaks off a fight. [constant Vector3.ZERO] for none.
var breaks := Vector3.ZERO
## For the AI: value of [member FcSituation.clock] until which it breaks off.
var breaks_until := 0
## For the AI: value of [member FcSituation.clock] when it last pointed at its target or was not in
## a close fight.
var bore_at := 0


## Releases the controls: [member stick], [member way], [member slide], [member coasts] and
## [member stays_up].
func let_go() -> void:
	stick = Vector3.ZERO
	way = Vector3.ZERO
	slide = Vector3.ZERO
	coasts = false
	stays_up = false


## Returns [code]true[/code] if the pilot steers in 3D, not only by headings.
func is_flown_in_space() -> bool:
	return stays_up or stick != Vector3.ZERO or way != Vector3.ZERO


## Returns the direction of the nose, with length 1.
func nose() -> Vector3:
	return -attitude.z


## Sets it level at height 0, with the heading [param facing] in degrees, and stops its climb and
## its turn. Called when a ship arrives, is launched or comes out of a gate.
func lie(facing: float) -> void:
	height = 0.0
	climb = 0.0
	turning = Vector3.ZERO
	heading = facing
	attitude = Basis(Vector3.UP, -deg_to_rad(facing))
	remember()


## Moves [param ship], the owner of this object, to a position and orientation at once. [param lies]
## has the nose along -Z. Its velocity stays; see [method set_motion].
func stand(ship: FcBody, at: Vector3, lies: Basis) -> void:
	height = at.y
	attitude = lies
	if absf(nose().y) < 0.99:
		ship.heading = fposmod(rad_to_deg(atan2(nose().x, -nose().z)), 360.0)
	ship.position = Vector2(at.x, at.z)
	ship.remember()
	heading = ship.heading
	remember()


## Returns [code]true[/code] if the height [param other] is at most [param within] units away.
func is_near(other: float, within: float) -> bool:
	return absf(height - other) <= within


## Stores the height and orientation as those of the last step. The movement calls it every step.
func remember() -> void:
	was_height = height
	was_attitude = attitude


## Returns the velocity of [param ship], the owner of this object, in 3D, in units per tick.
func motion_of(ship: FcBody) -> Vector3:
	return Vector3(ship.velocity.x, climb, ship.velocity.y)


## Sets the velocity of [param ship], the owner of this object, in units per tick.
func set_motion(ship: FcBody, motion: Vector3) -> void:
	ship.velocity = Vector2(motion.x, motion.z)
	climb = motion.y


## Returns the position of any actor in 3D. One that stays on the plane is at height 0.
static func place_of(who: FcActor) -> Vector3:
	return Vector3(who.position.x, height_of(who), who.position.y)


## Returns the height of any actor above the plane, in units.
static func height_of(who: FcActor) -> float:
	return who.space.height if who.space else 0.0


## Returns the velocity of any actor in 3D, in units per tick.
static func moving(who: FcActor) -> Vector3:
	return Vector3(who.velocity.x, who.space.climb if who.space else 0.0, who.velocity.y)


## Returns the orientation of any actor, with the nose along -Z. One that stays on the plane is
## level.
static func attitude_of(who: FcActor) -> Basis:
	return who.space.attitude if who.space else Basis(Vector3.UP, -deg_to_rad(who.heading))


## Returns the difference between two actors in height (x), in units, and in vertical speed (y), in
## units per tick.
static func apart(ship: FcActor, other: FcActor) -> Vector2:
	return Vector2(height_of(ship) - height_of(other), moving(ship).y - moving(other).y).abs()


## Puts a ship at a height, for example one that comes out of another ship. [param climbing] is its
## vertical speed. Does nothing for a ship that stays on the plane.
static func lift(ship: FcShipState, to: float, climbing := 0.0) -> void:
	if ship.space:
		ship.space.height = to
		ship.space.climb = climbing
		ship.space.remember()


## Returns the position and orientation to draw any actor with. [param blend], from 0 to 1, is how
## far the frame lies between the last two steps. The nose is along -Z. One that stays on the plane
## is level, at height 0.
static func drawn(who: FcActor, blend: float) -> Transform3D:
	var at := who.drawn_position(blend)
	var space := who.space
	if not space:
		return Transform3D(Basis(Vector3.UP, -deg_to_rad(who.drawn_heading(blend))), Vector3(at.x, 0.0, at.y))
	return Transform3D(space.was_attitude.slerp(space.attitude, blend), Vector3(at.x, lerpf(space.was_height, space.height, blend), at.y))
