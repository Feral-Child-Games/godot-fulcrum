class_name FcEscortState
extends RefCounted
## One of the player's escorts, also called wingmen: its ship, its condition and its order, kept
## from one system to the next.
##
## Add one to [member FcSimHost.escorts] before [method FcSimulation.enter_system], which puts the
## ship beside the player:
## [codeblock]
## var wing := FcEscortState.new()
## wing.ship = &"fighter"
## wing.name = "Wing 1"
## wing.order = &"defend"
## host.escorts.append(wing)
## [/codeblock]
## At the end of a visit, the condition of the ship is written back. An escort that is lost is
## removed from the list. To make an escort of a ship that is in the system already, use
## [method FcNpcPilots.add_escort].
##
## If your game needs to know more about an escort, extend this class.

var ship: StringName                ## Id of its ship type.
var name := ""                      ## Name shown to the player.
var shield := 1.0                   ## Shield as a share of the full shield, 0 to 1.
var armor := 1.0                    ## Armor as a share of the full armor, 0 to 1.
var fuel := 1.0                     ## Fuel as a share of the full tank, 0 to 1.
## Rounds or fighters left for each weapon, by its id. A weapon that is not listed has the number
## from the file of the ship.
var rounds: Dictionary[StringName, int] = {}
## Its standing order: [code]formation[/code], [code]defend[/code], [code]attack[/code] or
## [code]hold[/code]. See [method FcNpcPilots.order_escorts].
var order: StringName = &"formation"
