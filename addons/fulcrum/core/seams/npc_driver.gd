@abstract class_name FcNpcDriver
extends RefCounted
## Base class for the AI of all ships except the player's. It controls a ship by filling in its
## [FcIntent].
##
## The default driver is in [code]ai/[/code].

## Called when a visit to a system begins.
@abstract func enter_system(world: FcWorldState, sim: FcSimApi) -> void
## Called every second step: spawns ships, picks targets, gives orders and changes behavior.
@abstract func think(world: FcWorldState, sim: FcSimApi) -> void
## Called every step: sets heading, thrust and triggers.
@abstract func steer(world: FcWorldState, sim: FcSimApi) -> void
## Called after damage is applied, so that pilots can react to this step's events.
@abstract func react(world: FcWorldState, sim: FcSimApi) -> void
## Called just before the player jumps, lands or uses a gate, while the ships still exist. Saves the
## state of the escorts and returns fighters to their bays.
@abstract func leave_system(world: FcWorldState, sim: FcSimApi) -> void
## Called when the player has taken over another ship. Leaders and followers may have changed.
func regroup() -> void:
	pass


## Returns [code]true[/code] if the guns of a station or planet of [param people] should fire at [param
## ship]. With [code]null[/code] they never fire.
@abstract func hostile(people: FcFactionRecord, ship: FcActor) -> bool
## Returns the id of the ship that this one flies to in order to board, help, guard or scan it, or
## [code]-1[/code]. The two do not collide. Only called when ships are solid.
func comes_to(_ship: FcShipState) -> int:
	return -1
## Returns how the ship's pilot regards the player: hostile, friendly or neutral. Has no side effects.
@abstract func regards(ship: FcActor) -> FcSighting.Side
