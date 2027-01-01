@abstract
class_name FcCollisionResponse
extends RefCounted
## Base class for what happens when two bodies on colliding layers touch. An entry of
## [code]collisions/[/code] names a response by its type and sets its variables; register one with
## [method FcRuleTypes.add]. [FcBounce] is the default.

## Vertical part of the direction from the first body to the second, set before [method meet] where
## ships fly in 3D. The horizontal part is then shorter than 1.
var rise := 0.0


## Called in every step in which two bodies touch, unless Godot's physics moves both. [param way] is
## the direction from [param one] to [param other], with length 1, and [param deep] how far they
## overlap, in units. Returns the speed at which they approached each other, in units per tick, or 0
## if they moved apart.
@abstract func meet(one: FcBody, other: FcBody, way: Vector2, deep: float) -> float


## Returns [code]true[/code] if this response can do damage. If not, [method harm] is never called.
func harms() -> bool:
	return false


## Called once for each collision, to do damage. [param _one] is on the first layer in
## [code]between[/code]. If [param _is_mutual] is [code]true[/code], both are on both layers, so
## each takes the damage of either. Returns [code]true[/code] if it did any damage. Otherwise the
## contact does not count as a collision.
func harm(_sim: FcSimulation, _one: FcBody, _other: FcBody, _way: Vector2, _speed: float, _is_mutual: bool) -> bool:
	return false


## Damages a ship, actor or asteroid. Shield and armor each take [param amount]. [param way] is the
## direction of the hit.
func hurt(sim: FcSimulation, body: FcBody, amount: float, by: FcBody, way: Vector2) -> void:
	var rock := body as FcLiveRock
	if rock:
		FcRocks.wear(sim, rock, amount, way)
		return
	var hit := FcImpact.new()
	hit.ship = body as FcActor
	hit.mass = amount
	hit.energy = amount
	hit.by = by.id if by is FcActor else -1
	hit.way = way
	hit.where = body.position - way * hit.ship.reach
	if sim.world.in_space:
		var at := FcInSpace.place_of(hit.ship)
		var up := absf(rise) * signf(at.y - FcSpaceShots.place_of(sim.world, by).y)
		FcSpaceContacts.point(hit, at - Vector3(way.x, up, way.y) * hit.ship.reach, Vector3(way.x, up, way.y))
	sim.impacts.append(hit)
