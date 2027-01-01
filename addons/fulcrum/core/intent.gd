class_name FcIntent
extends RefCounted
## What a pilot wants a ship or actor to do in this step.
##
## Player controls, the AI and play scripts all fill in this object, and the simulation carries it out.

## Ways to turn: [constant REVERSE] against the direction of flight, [constant FACE_TARGET] toward
## [member target], [constant HEADING] toward [member heading].
enum Turn { NONE, LEFT, RIGHT, REVERSE, FACE_TARGET, HEADING }

var turn := Turn.NONE               ## How the ship turns.
var heading := 0.0                  ## Direction to turn to with [constant HEADING], in degrees clockwise from up.
var thrust := 0.0                   ## Forward thrust, 0 to 1.
## Direction to fly in regardless of heading; set it with [method go]. If zero, the ship flies by
## [member thrust].
var way := Vector2.ZERO
## Share of the top speed up to which [member thrust] accelerates. It does not slow the ship
## down, except with the movement [code]directional[/code], and AI ships that are
## [code]inertialess[/code].
var pace := 1.0
var afterburner := false            ## If [code]true[/code], the ship uses its afterburner.
var brake := false                  ## If [code]true[/code], the ship brakes to a stop.
## If [code]true[/code], the ship loses extra speed while it brakes, to come to rest at a destination.
var calls := false
## If [code]true[/code], the ship gradually loses its remaining speed, whatever its heading.
var settle := false
var fire_primary := false           ## If [code]true[/code], the primary trigger is pulled.
var fire_secondary := false         ## If [code]true[/code], the secondary trigger is pulled.
var primary_weapon: StringName      ## The only weapon the primary trigger fires. Empty for all primary weapons.
var secondary_weapon: StringName    ## The weapon the secondary trigger fires. Empty for none.
var target := -1                    ## Id of the target, or [code]-1[/code].
## Point in 3D at which the turrets fire while there is no target, where ships fly in 3D or bodies
## fight in a level. [constant Vector3.INF] for none.
var aim := Vector3.INF
var land_at: StringName             ## Id of the stellar to land on. Empty for none.
var jump := false                   ## If [code]true[/code], the ship starts to jump to the next system.
var cloak := false                  ## If [code]true[/code], the ship cloaks and stays cloaked.
var board := false                  ## If [code]true[/code], the ship boards its target.
var eject := false                  ## If [code]true[/code], the pilot leaves the ship.
## If [code]true[/code], the ship is attacking its target, not only following it. Set by the AI.
var attacks := false
## If [code]true[/code], point defense can fire. For the player's ship it always can.
var defends := false
## If not empty, exactly these weapons fire this step and both triggers are ignored. The AI uses it to
## fire one kind of weapon per step.
var weapons: Array[StringName] = []
## Id of the ship to keep formation with, or [code]-1[/code].
var station := -1
## Position in the formation, in world units. The simulation keeps the ship there. For an actor with an
## [FcHunter], the position to go to.
var station_at := Vector2.ZERO
## Speed at which the ship slides to [member station_at], in units per tick. With 0 it uses its
## thrust.
var slide := 0.0
## Velocity to reach by thrust, whatever the heading, or [constant Vector2.INF] for none.
var drift := Vector2.INF
## If [code]true[/code], the ship is flying in its leader's formation, so that a cloak that covers the formation
## covers it too.
var in_formation := false


## Flies in the direction of [param there], a stick position with y pointing down, at a speed given by
## its length. [member turn] sets the heading independently.
##
## Only for ships that can fly in any direction, such as those with the movement
## [code]directional[/code]. The player's ship stops when this is no longer set. AI ships glide on
## until they [member brake].
func go(there: Vector2) -> void:
	way = there.limit_length()
	thrust = way.length()
