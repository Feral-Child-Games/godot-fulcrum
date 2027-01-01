class_name FcSimEvent
extends RefCounted
## Something that happened in a simulation step, such as a shot, a hit or the loss of a ship.
##
## Read [member FcWorldState.events] after each step. The list is cleared when the next one begins.
## What [member actor], [member subject] and the other members hold depends on [member kind].

enum Kind {
	## [member actor] fired the weapon [member record]. [member subject] is the target, or -1.
	SHOT_FIRED,
	## [member actor] fired the beam weapon [member record]. [member subject] is the target, or -1.
	BEAM_FIRED,
	## [member actor] hit the shield of [member subject] with the weapon [member record].
	SHIELD_HIT,
	ARMOR_HIT,                      ## [member actor] hit the armor of [member subject] with the weapon [member record].
	SHIP_DISABLED,                  ## [member actor] disabled [member subject].
	SHIP_REPAIRED,                  ## [member subject] is no longer disabled.
	## [member subject] has no armor left and is about to explode. [member actor] destroyed it.
	SHIP_BREAKING_UP,
	SHIP_DESTROYED,                 ## [member subject] exploded and is gone. [member actor] destroyed it.
	SHIP_ARRIVED,                   ## The AI ship [member actor] came into the system.
	SHIP_LEFT,                      ## [member actor] left the system, or went into a bay of [member subject].
	SHIP_BOARDED,                   ## [member actor] boarded [member subject].
	## [member actor] captured [member subject]. The simulation does not emit this; a game can.
	SHIP_CAPTURED,
	ROCK_BROKEN,                    ## The asteroid [member subject], of the kind [member record], broke apart.
	CARGO_COLLECTED,                ## [member actor] picked up a box of the good [member record].
	## [member actor] scanned [member subject] and found [member text], a list of goods or outfits
	## separated by commas. The simulation does not emit this; a game can.
	SCANNED,
	## The player or one of the player's group, [member actor], did [member text]
	## ([code]disable[/code], [code]kill[/code] or [code]board[/code]) to [member subject] of the
	## faction [member record].
	CRIME,
	## [member actor] started a jump. For the player's ship, [member record] is the next system and
	## [member amount] the time until the ship is gone, in seconds.
	JUMP_STARTED,
	JUMPED,                         ## The player's ship left for the system [member record]. This ends the visit.
	## The player's ship landed on the stellar [member record]. This ends the visit, unless the
	## stellar is a gate.
	LANDED,
	## [member actor] launched [member subject] from the bay [member record], or the player's ship
	## took off from the stellar [member record].
	LAUNCHED,
	MESSAGE,                        ## [member text] is a message for the player.
	## A shot exploded without hitting a ship: by its fuse, on an asteroid, or shot down by point
	## defense.
	SHOT_BURST,
	## The pilot of [member actor] left it in [member subject], an escape pod or a fighter of the type
	## [member record].
	EJECTED,
	RESCUED,                        ## The flight of the player's escape pod is over. This ends the visit.
	STELLAR_DESTROYED,              ## [member actor] destroyed the stellar [member record].
	INCOMING,                       ## The pilot of [member subject] noticed a missile that the player fired at it.
	ROCK_HIT,                       ## The asteroid [member subject], of the kind [member record], was hit.
	GATE_PASSED,                    ## The player's ship went through the gate [member record]. This ends the visit.
	## The player crossed the edge of the map. Everything nearby was moved by [member way] to the
	## other side.
	CROSSED_OVER,
	## Help that the player called arrived and cost [member amount] credits. The simulation does not
	## emit this; a game can.
	HELP_PAID,
	CAME_IN,                        ## The player's ship arrived by a jump, or through the gate [member record].
	GATE_OPENS,                     ## The gate [member record] opened for [member actor].
	CARGO_THROWN,                   ## [member actor] threw out cargo.
	## One of the player's escorts, [member actor], says something. [member text] is the occasion:
	## [code]order[/code], [code]target[/code] or [code]victory[/code].
	SPOKE,
	ACTOR_BREAKING_UP,              ## Like [constant SHIP_BREAKING_UP], for an actor that is not a ship.
	ACTOR_DESTROYED,                ## Like [constant SHIP_DESTROYED], for an actor that is not a ship.
	WALL_HIT,                       ## A shot of [member actor] hit a wall of the level.
}

var kind: FcSimEvent.Kind           ## What happened.
var step := 0                       ## The step in which it happened.
var actor := -1                     ## Id of the ship or actor that caused it, or -1. See [method FcWorldState.actor].
var subject := -1                   ## Id of the ship, actor or asteroid it happened to, or -1.
var record: StringName               ## Id of the campaign entry involved, such as a weapon, an explosion or a stellar.
var position := Vector2.ZERO        ## Where it happened, on the plane.
## Direction in which a hit traveled, with length 1, or zero if it came from no direction.
var way := Vector2.ZERO
## Where ships fly in 3D: the height of [member position], and the vertical part of [member way].
var rise := Vector2.ZERO
var drift := Vector2.ZERO           ## Velocity of the asteroid that was hit or broke, in units per tick.
var normal := Vector3.ZERO          ## Surface normal of the wall that was hit.
var amount := 0.0                   ## Damage of a hit, number of shots fired, or what [enum Kind] says.
## If [code]true[/code], the shot or beam itself hit and did damage. Otherwise it was only its
## blast, or the hit did no damage.
var direct := false
## If [code]true[/code], the hit was aimed at [member subject]. Otherwise it was in the way.
var aimed := false
var mount := -1                     ## Index in [member FcActor.mounts] of the bay that launched a fighter, or -1.
var text := ""                       ## Text of the event; see [enum Kind].


func _init(event_kind: FcSimEvent.Kind, at_step: int, where := Vector2.ZERO) -> void:
	kind = event_kind
	step = at_step
	position = where
