class_name FcPassage
extends RefCounted
## The way of a ship through a gate or a wormhole, in [member FcShipState.passage]. On the way in,
## the ship waits for the gate to open and for ships before it, flies to the mouth and goes through.
## On the way out it does the same from the other side. The rules [code]gate_...[/code] in
## [FcCampaignRules] set the times.

var gate: StringName                ## Id of the gate, a stellar.
## If [code]true[/code], the ship comes out of the gate. Otherwise it goes in.
var comes_out := false
var time := 0.0                     ## Ticks since the passage began.
var waits := 0.0                    ## Ticks before the ship sets off.
var nears := 1.0                    ## Ticks from then until its bow reaches the mouth.
var takes := 1.0                    ## Ticks from then until its stern is through.
var from := Vector2.ZERO            ## Position at which a ship that goes in began.
var middle := Vector2.ZERO          ## Position of the gate.
## Speed with which a ship that comes out leaves the gate, in units per tick.
var speed := 0.0


## Returns the [member time] at which the bow reaches the mouth.
func meets() -> float:
	return waits + nears


## Returns [code]true[/code] if the ship is partly through and nothing can affect it. Always
## [code]true[/code] for a ship that comes out.
func is_in_the_mouth() -> bool:
	return comes_out or time > meets()


## Returns how far the ship is through the mouth, from 0 (its bow is there) to 1 (its stern is
## through). With [param late], returns how far it was that many ticks ago.
func share(late := 0.0) -> float:
	return clampf((time - late - meets()) / takes, 0.0, 1.0)
