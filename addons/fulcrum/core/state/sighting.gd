class_name FcSighting
extends RefCounted
## Something that the player's sensors know about: a ship, a stellar, a missile and so on.
##
## Get them from [member FcSensors.list]. A radar or target display that reads them, and not
## [FcWorldState], shows nothing that a cloak or interference hides.

## What it is. [constant PLACE] is a planet or station and [constant ACTOR] anything else that
## fights but is not a ship.
enum Kind { SHIP, PLACE, GATE, BOX, ROCK, MISSILE, ACTOR }
## How it regards the player. [constant OWN] is for the player's escorts and fighters,
## [constant UNKNOWN] for a ship whose attitude the player cannot tell.
enum Side { UNKNOWN, NEUTRAL, FRIENDLY, HOSTILE, OWN }

var kind := Kind.SHIP               ## What it is.
## What [method FcSensors.find] finds it by: the id of a ship or actor, the id of a stellar, or a
## text.
var key: Variant
var body: FcBody                    ## The object itself. If it stands for several, the nearest one.
## How many objects it stands for. Missiles, cargo boxes and asteroids of one kind are counted
## together.
var count := 1
var all: Array[FcBody] = []         ## These objects, if it is of a kind that is counted together.
## How it regards the player. A disabled ship keeps the side it had.
var side := Side.UNKNOWN
## Its last known position. For a stellar, the place where the player would land.
var at := Vector2.ZERO
## If [code]false[/code], its position was never known, and [member at] means nothing.
var is_placed := false
## If [code]true[/code], it is seen now. If [code]false[/code], interference hides it and
## [member at] is out of date.
var is_sharp := false
var is_on_scope := true             ## If [code]false[/code], a cloak hides it from the radar.
var is_on_screen := true            ## If [code]false[/code], a cloak hides it on the screen.
var is_choosable := true            ## If [code]true[/code], the player can select it as a target.
var is_disabled := false            ## If [code]true[/code], it is disabled.
var is_objective := false           ## If [code]true[/code], a mission of the player is about it.
## If [code]true[/code], it has shot at the player and still targets the player, or did so in the
## last 4 seconds.
var is_attacker := false
## Share of its shield that is left or, once that is down, of its armor, from 0 to 1. -1 if the
## player cannot tell.
var left := -1.0
var good: StringName                ## Id of the good in a cargo box or asteroid.


## Returns the ship, or [code]null[/code] if it is something else.
func ship() -> FcShipState:
	return body as FcShipState if kind == Kind.SHIP else null


## Returns the ship or actor, or [code]null[/code] if it is something else.
func actor() -> FcActor:
	return body as FcActor


## Returns the position at which to draw it. [param blend] is how far the frame is between the last
## two steps, from 0 to 1.
func shown_at(blend := 1.0) -> Vector2:
	return body.drawn_position(blend) if is_sharp and not place() else at


## Returns the entry of the stellar, or [code]null[/code] if it is something else.
func place() -> FcStellarRecord:
	return (body as FcStellarBody).record if body is FcStellarBody else null
