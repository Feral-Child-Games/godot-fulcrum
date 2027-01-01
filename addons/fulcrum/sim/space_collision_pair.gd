class_name FcSpaceCollisionPair
extends FcCollisionPair
## [FcCollisionPair] for systems where ships can fly in 3D. The smaller of two bodies collides with
## the exact hull of the larger one. Asteroids, and ships that stay on the plane, are at height 0.

## The hulls, or [code]null[/code] while nothing in the system flies in 3D.
var _hulls: FcSpaceHulls


func run(sim: FcSimulation) -> void:
	_hulls = sim.hulls if sim.world.in_space else null
	response.rise = 0.0             # Godot's bodies meet on the sheet
	super(sim)


func _out(body: FcBody) -> float:
	if not _hulls or body is not FcActor:
		return super(body)
	return _hulls.of(body as FcActor).reach + (_place(body) - _was_at(body)).length()


func _try(sim: FcSimulation, one: FcBody, other: FcBody) -> void:
	response.rise = 0.0
	if not _hulls or not _is_up(one) and not _is_up(other):
		super(sim, one, other)
		return
	if _place(one).distance_to(_place(other)) >= _out(one) + _out(other) or _pass(one, other):
		return
	var is_smaller := one is not FcActor or other is FcActor and _hulls.of(one as FcActor).reach <= _hulls.of(other as FcActor).reach
	var small := one if is_smaller else other
	var great := (other if is_smaller else one) as FcActor
	var met := _hulls.touch(small, great, _was_at(small) - _was_at(great), _place(small) - _place(great))
	if met.is_empty():
		return
	# Back to where they met, the lighter one the more. What they go together they keep: two that lean on each other fly on.
	var closing: Vector3 = (_place(one) - _was_at(one) - _place(other) + _was_at(other)) * (1.0 - met[0])
	var gives := Vector2(_gives_way(one), _gives_way(other))
	if gives:
		FcBounce._shift(one, -closing * gives.x / (gives.x + gives.y))
		FcBounce._shift(other, closing * gives.y / (gives.x + gives.y))
	var way: Vector3 = -met[1] if is_smaller else met[1]
	response.rise = way.y
	var spot: Vector3 = _place(great) + met[3]
	_meet(sim, one, other, _flat(way), met[2], _flat(spot - _place(one)), _flat(spot - _place(other)))


static func _flat(way: Vector3) -> Vector2:
	return Vector2(way.x, way.z)


## Returns how easily a body is moved: 1 divided by its mass, or 0 for an actor without a top speed.
static func _gives_way(body: FcBody) -> float:
	var one := body as FcActor
	if one and one.record.top_speed <= 0.0 and not one.rigid:
		return 0.0
	return 1.0 / maxf(one.record.mass if one else (body as FcLiveRock).record.mass, 1.0)


static func _is_up(body: FcBody) -> bool:
	return body is FcLiveShip and (body as FcLiveShip).space != null


static func _place(body: FcBody) -> Vector3:
	return FcInSpace.place_of(body as FcActor) if body is FcActor else Vector3(body.position.x, 0.0, body.position.y)


static func _was_at(body: FcBody) -> Vector3:
	return Vector3(body.was_position.x, (body as FcLiveShip).space.was_height if _is_up(body) else 0.0, body.was_position.y)
