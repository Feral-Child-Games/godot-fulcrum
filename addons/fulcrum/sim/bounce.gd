class_name FcBounce
extends FcCollisionResponse
## The default collision response. Two bodies that touch are pushed apart, the lighter one more, and
## can take damage. Overlap is corrected gradually, and slow contacts do not bounce, so that bodies
## that lie against each other come to rest.

const AT_ONCE := 0.2                ## Share of the overlap that is corrected in each step.
const SLACK := 0.5                  ## Overlap that is not corrected, in units.
## Speed in units per tick up to which bodies neither bounce nor take damage.
const SLOW := 0.5
## Impact energy at which the full damage applies: two of 100 tons that meet at 100 units per
## second.
const USUAL := 50.0 * (100.0 / 30.0) ** 2

var keeps := 0.5                    ## Share of the impact speed with which they part.
## Damage to the body on the first layer at an energy of [constant USUAL].
var harm_first := 0.0
## Damage to the body on the second layer at an energy of [constant USUAL].
var harm_second := 0.0


func meet(one: FcBody, other: FcBody, way: Vector2, deep: float) -> float:
	var along := Vector3(way.x, rise, way.y)
	var first := _gives_way(one)
	var second := _gives_way(other)
	var both := first + second
	if both <= 0.0:
		return 0.0
	var apart := maxf(deep - SLACK, 0.0) * AT_ONCE / both
	var ones := _goes(one, along)
	var the_others := _goes(other, along)
	_shift(one, -ones * apart * first)
	_shift(other, the_others * apart * second)
	var had := -_motion(one).dot(along)
	var others := _motion(other).dot(along)
	var speed := -had - others
	if speed <= 0.0:
		return 0.0
	var push := speed * (1.0 + keeps if speed > SLOW else 1.0) / both
	var middle := -had - speed * first / both                          # as fast as the two go on together
	_throw(one, -ones * _taken(one, push * first, had, -middle))
	_throw(other, the_others * _taken(other, push * second, others, middle))
	return speed


func harms() -> bool:
	return harm_first > 0.0 or harm_second > 0.0


func harm(sim: FcSimulation, one: FcBody, other: FcBody, way: Vector2, speed: float, is_mutual: bool) -> bool:
	if speed <= SLOW:
		return false
	var energy := speed * speed / (_gives_way(one) + _gives_way(other)) / USUAL
	var most := maxf(harm_first, harm_second)
	var to_one := most if is_mutual else harm_first
	var to_other := most if is_mutual else harm_second
	if to_one > 0.0:
		hurt(sim, one, to_one * energy, other, -way)
	if to_other > 0.0:
		hurt(sim, other, to_other * energy, one, way)
	return true


## Returns how much of a push an actor takes. The push raises its speed to [member FcActor.blown_to]
## at most, but always enough to get out of the way of the other body. [param had] is the speed it
## already has in that direction, and [param along] the speed at which both would move on together.
static func _taken(body: FcBody, gain: float, had: float, along: float) -> float:
	return clampf(maxf((body as FcActor).blown_to, along) - had, 0.0, gain) if body is FcActor else gain


## Returns how easily a body is moved: 1 divided by its mass, or 0 for an actor without a top speed
## that Godot's physics does not move. Less for a body on the plane that is hit from above or below.
func _gives_way(body: FcBody) -> float:
	var one := body as FcActor
	var mass := maxf(one.record.mass if one else (body as FcLiveRock).record.mass, 1.0)
	if one and one.record.top_speed <= 0.0 and not one.rigid:
		return 0.0
	return 1.0 / mass if body is FcLiveShip and (body as FcLiveShip).space else (1.0 - rise * rise) / mass


## Returns the direction in which a body moves so that it gets away by 1 along [param along]. A body
## on the plane moves horizontally, and therefore farther.
func _goes(body: FcBody, along: Vector3) -> Vector3:
	if body is FcLiveShip and (body as FcLiveShip).space:
		return along
	return Vector3(along.x, 0.0, along.z) / maxf(1.0 - rise * rise, 0.0001)


static func _motion(body: FcBody) -> Vector3:
	return FcInSpace.moving(body as FcActor) if body is FcActor else Vector3(body.velocity.x, 0.0, body.velocity.y)


static func _shift(body: FcBody, by: Vector3) -> void:
	body.position += Vector2(by.x, by.z)
	if body is FcLiveShip and (body as FcLiveShip).space:
		(body as FcLiveShip).space.height += by.y


static func _throw(body: FcBody, by: Vector3) -> void:
	body.velocity += Vector2(by.x, by.z)
	if body is FcLiveShip and (body as FcLiveShip).space:
		(body as FcLiveShip).space.climb += by.y
