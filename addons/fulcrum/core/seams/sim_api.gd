@abstract class_name FcSimApi
extends RefCounted
## What the AI, modules and the game can ask of the simulation. [FcSimulation] implements it.

var world := FcWorldState.new()       ## Everything there is now: ships, actors, shots, and what happened in this step.
var host: FcSimHost                   ## What the game knows about the player.
var solids: FcSolids                  ## The level built in Godot that the simulation runs in, or [code]null[/code].

## Creates a ship. [param heading] is in degrees.
@abstract func spawn(ship: StringName, faction: StringName, where: Vector2, heading: float) -> FcShipState
## Removes a ship without an explosion.
@abstract func remove(ship: FcShipState) -> void
## Creates an actor from the campaign's [code]actors/[/code], undamaged and fully loaded. It stays
## until the visit ends. Returns [code]null[/code] if there is none of that name.
@abstract func spawn_actor(actor: StringName, faction: StringName, where: Vector2, heading: float) -> FcActor
## Removes an actor without an explosion.
@abstract func remove_actor(actor: FcActor) -> void
## Recalculates the stats of a ship after its hull, outfits or leader changed.
@abstract func refit(ship: FcShipState) -> void
## Launches a ship from a bay. Returns [code]null[/code] if that is not possible.
@abstract func launch_fighter(carrier: FcShipState, bank: FcShipState.FcBank) -> FcShipState
## Returns the heading, in degrees, that leads [param target] with this weapon.
@abstract func aim(ship: FcActor, weapon: FcWeaponRecord, target: FcBody) -> float
## Returns [code]true[/code] if the weapon can fire now. With [param anywhere], also if the target is
## out of range or arc.
@abstract func can_fire(ship: FcActor, bank: FcActor.FcBank, anywhere := false) -> bool
## Returns [code]true[/code] if a turret of this bank can turn to [param point] from the ship's current
## heading, at any distance.
@abstract func bears(ship: FcActor, bank: FcActor.FcBank, point: Vector2) -> bool
## Starts a jump in the direction [param bearing], in degrees.
@abstract func start_jump(ship: FcShipState, bearing: float) -> void
## Damages a ship. [param by] is the id of the attacker.
@abstract func damage(ship: FcActor, mass: float, energy: float, by: int) -> void
## Makes a ship that was created at a gate or wormhole come out of it, at the speed it was given.
@abstract func come_out(ship: FcShipState, gate: StringName) -> void
## Returns [code]true[/code] if others cannot see the ship because it is cloaked or still inside a
## gate.
@abstract func hidden(ship: FcActor) -> bool
## Returns [code]true[/code] if the ship with the id [param watcher] can see the cloaked [param other].
@abstract func sees_through_cloak(watcher: int, other: FcActor) -> bool
## Returns the length of a ship in units, for contact, spacing and boarding.
@abstract func hull_size(ship: FcActor) -> float
## Returns the landing place of a stellar or gate that is nearest to [param from].
@abstract func landing_point(stellar_id: StringName, from: Vector2) -> Vector2
## Counts a ship as one of the launched fighters of this bay. Returns [code]false[/code] if the bay has
## none left.
@abstract func count_out(fighter: FcShipState, carrier: FcShipState, bay: StringName) -> bool
## Returns a fighter to a matching bay from any distance, at the end of a visit. Returns
## [code]false[/code] if the carrier has no bay for it.
@abstract func dock(fighter: FcShipState, carrier: FcShipState) -> bool
## Returns where a fighter flies to dock: the mouth of the nearest bay that takes it. Returns the
## middle of the ship if it has no marked bay, or if the fighter has tried for too long.
@abstract func berth(fighter: FcShipState, carrier: FcShipState) -> Vector2
## Returns [code]true[/code] if a bay of this carrier takes ships of this type and has room.
@abstract func has_room_for(ship: FcShipState, carrier: FcShipState) -> bool
## Returns the attached [FcSimModule] with this name, or [code]null[/code] if it is not enabled.
func get_module(_name: StringName) -> FcSimModule:
	return null
