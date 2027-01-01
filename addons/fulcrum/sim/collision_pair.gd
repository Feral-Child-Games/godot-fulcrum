class_name FcCollisionPair
extends RefCounted
## Two collision layers whose bodies do not pass through each other. The simulation has one for each
## entry of [code]collisions/[/code]. Two bodies that Godot's physics moves collide there instead,
## and only take their damage here; see [FcGodotRigid].

## Least number of steps for which a ship passes through others after it launches, arrives or leaves
## its leader.
const PASSES := 240
## Steps without contact after which the next contact counts as a new collision.
const APART := 30

var first := 0                      ## Bit of the first layer. See [FcCollisionLayers].
var second := 0                     ## Bit of the second layer.
var response: FcCollisionResponse   ## What happens on contact.

var _harms := false
## The pairs of bodies that touch, by their ids: the last step in which they did, and the speed of
## the collision.
var _blows: Dictionary[Vector2i, Vector2] = {}
var _near := FcGrid.new()


func _init(campaign: FcCampaignDb, said: FcWorldRecords.FcCollision) -> void:
	first = FcCollisionLayers.bits(campaign, [said.between[0]])
	second = FcCollisionLayers.bits(campaign, [said.between[1]])
	response = said.response
	_harms = response.harms()


## Finds the bodies that touch and applies the response. Called once per step, after everything has
## moved.
func run(sim: FcSimulation) -> void:
	var ones := _on(sim, first)
	var others := ones if second == first else _on(sim, second)
	if _harms:
		for one in ones:
			if one.rigid and one.rigid.steps == 1 and one.rigid.met:
				_hear(sim, one)
		if sim.world.step % APART == 0:
			for both: Vector2i in _blows.keys():
				if sim.world.step - _blows[both].x > APART:
					_blows.erase(both)
	if ones.is_empty() or others.is_empty() or ones.all(_is_godots) and others.all(_is_godots):
		return
	var widest := 0.0
	for one in ones:
		widest = maxf(widest, _out(one))
	for other in others:
		_near.add(other, _out(other) + widest)
	for one in ones:
		for other: FcBody in _near.cells.get(Vector2i((one.position * FcGrid.SHARE).floor()), []):
			_try(sim, one, other)
	_near.cells.clear()


## Applies the damage of collisions that Godot's physics has handled for a body. The speed is what
## the solver took away, because one collision can take two runs of it.
func _hear(sim: FcSimulation, one: FcBody) -> void:
	var others: Array[FcBody] = []
	for id in one.rigid.met:
		var other := instance_from_id(id) as FcBody
		if other and other.rigid and _layer(other) & second and not (one.id > other.id and _is_mutual(one, other)):
			others.append(other)
	others.sort_custom(func(a: FcBody, b: FcBody) -> bool: return a.id < b.id)     # the solver tells of them in any order
	for other in others:
		var way := one.rigid.met[other.get_instance_id()]
		var before := maxf((one.rigid.brought - other.rigid.brought).dot(way), 0.0)
		var after := clampf((one.rigid.left - other.rigid.left).dot(way), 0.0, before)
		_harm(sim, one, other, way, sqrt(before * before - after * after))


## Applies the damage of a collision. As long as two keep touching, it counts as one collision,
## unless they hit each other again at more than twice the speed.
func _harm(sim: FcSimulation, one: FcBody, other: FcBody, way: Vector2, speed: float) -> void:
	var both := Vector2i(one.id, other.id)
	var last: Vector2 = _blows.get(both, Vector2.ZERO)
	var counted := last.y if sim.world.step - last.x <= APART else 0.0
	var is_blow := speed > counted * 2.0 and response.harm(sim, one, other, way, speed, _is_mutual(one, other))
	_blows[both] = Vector2(sim.world.step, speed if is_blow else counted)


## Returns [code]true[/code] if both bodies are on both layers.
func _is_mutual(one: FcBody, other: FcBody) -> bool:
	return _layer(one) & second and _layer(other) & first


## Decides once per step, after the pilots have acted, which ship each one is coming to: the one it
## wants to reach, or else that of its leader. It does not collide with that ship.
##
## A ship passes through all others for at least [constant PASSES] steps when it leaves its leader, or
## goes elsewhere while it still overlaps the ship it was coming to. The same goes for one that has
## just jumped in, come out of a gate or scanned a ship, for its followers, and for the player on
## arrival. It never becomes solid while it is flying over another ship. A ship from
## [method FcSimulation.spawn] is solid at once.
static func settle(sim: FcSimulation) -> void:
	var step := sim.world.step
	for ship in sim.fleet:
		var whom := sim.world.actor(ship.target if ship.is_player else sim.driver.comes_to(ship) if sim.driver else -1)
		var comes_to := whom.group if whom and (whom.disabled or not ship.is_player) else -1
		var leader := sim.world.ship(ship.leader) as FcLiveShip
		if leader:
			ship.passes_until = maxi(ship.passes_until, leader.passes_until)
			if comes_to < 0 or comes_to == ship.group:
				comes_to = leader.comes_to
		if ship.comes_to != comes_to and ship.comes_to >= 0 and _is_over_any(sim, ship, func(other: FcActor) -> bool: return other.group == ship.comes_to) \
				or ship.was_in != ship.group and ship.was_in >= 0 and ship.was_in != ship.id:
			ship.passes_until = step + PASSES
		ship.comes_to = comes_to
		ship.was_in = ship.group
		if ship.passes_until == step and _is_over_any(sim, ship, func(other: FcActor) -> bool:
				return not belong(ship, other) and ship.velocity.distance_to(other.velocity) > FcBounce.SLOW):
			ship.passes_until += 1


## Returns [code]true[/code] if a ship overlaps any actor for which [param of] returns
## [code]true[/code].
static func _is_over_any(sim: FcSimulation, ship: FcLiveShip, of: Callable) -> bool:
	var is_one := func(other: FcActor) -> bool: return other != ship and of.call(other) and _is_over(ship, other)
	return sim.fleet.any(is_one) or sim.world.actors.any(is_one)


static func _is_over(ship: FcActor, other: FcActor) -> bool:
	var half := _half(ship)
	var other_half := _half(other)
	var ends := Geometry2D.get_closest_points_between_segments(ship.position - half, ship.position + half,
			other.position - other_half, other.position + other_half)
	return ends[0].distance_to(ends[1]) < ship.girth + other.girth


## Returns the layers that collide with any of these layers.
static func partners(sim: FcSimulation, layers: int) -> int:
	var all := 0
	for pair in sim.pairs:
		all |= (pair.second if layers & pair.first else 0) | (pair.first if layers & pair.second else 0)
	return all


## Returns [code]true[/code] if a collision can damage something on these layers.
static func harms(sim: FcSimulation, layers: int) -> bool:
	return sim.pairs.any(func(pair: FcCollisionPair) -> bool: return pair._harms and layers & (pair.first | pair.second))


## Returns the bodies on a layer that can collide now.
static func _on(sim: FcSimulation, layer: int) -> Array[FcBody]:
	var found: Array[FcBody] = []
	for ship in sim.fleet:
		if ship.record.layer_bits & layer and sim.world.step >= ship.passes_until and ship.is_in_the_way():
			found.append(ship)
	for one in sim.world.actors:
		if one.record.layer_bits & layer and one.is_in_the_way():
			found.append(one)
	if layer & FcCollisionLayers.ROCKS:
		found.append_array(sim.world.rocks)
	return found


## Tests two bodies and applies the response if they touch. Ships and actors have the capsule shape
## that shots hit, asteroids are circles.
func _try(sim: FcSimulation, one: FcBody, other: FcBody) -> void:
	var out := _out(one) + _out(other)
	if one.position.distance_squared_to(other.position) >= out * out or _pass(one, other):
		return
	var half := _half(one)
	var other_half := _half(other)
	var skin := _girth(one) + _girth(other)
	# What is so quick that it could be past the other in one step is looked at on the way.
	var looks := maxi(ceili(((one.position - one.was_position) - (other.position - other.was_position)).length() / maxf(skin, 1.0)), 1)
	for i in range(1, looks + 1):
		var at := one.was_position.lerp(one.position, float(i) / looks)
		var other_at := other.was_position.lerp(other.position, float(i) / looks)
		var ends := Geometry2D.get_closest_points_between_segments(at - half, at + half, other_at - other_half, other_at + other_half)
		var gap := ends[0].distance_to(ends[1])
		if gap < skin:
			if i < looks:
				one.position = at
				other.position = other_at
			var way := ends[1] - ends[0] if gap > 0.01 else other_at - at if other_at != at else Vector2.UP
			way = way.normalized()
			_meet(sim, one, other, way, skin - gap, ends[0] + way * _girth(one) - at, ends[1] - way * _girth(other) - other_at)
			return


## Returns [code]true[/code] if two bodies pass through each other, or if their pair is tested the
## other way around.
func _pass(one: FcBody, other: FcBody) -> bool:
	if one == other or one.rigid and other.rigid or one.id > other.id and _is_mutual(one, other):
		return true                 # both are on both layers, and the other has looked at this one
	return one is FcActor and other is FcActor and belong(one as FcActor, other as FcActor)


## Applies the response to two bodies that touch. [param there] is the point of contact relative to
## the middle of [param one], and [param other_there] relative to that of [param other].
func _meet(sim: FcSimulation, one: FcBody, other: FcBody, way: Vector2, deep: float, there: Vector2, other_there: Vector2) -> void:
	var had := one.velocity
	var other_had := other.velocity
	var speed := response.meet(one, other, way, deep)
	if _harms:
		_harm(sim, one, other, way, speed)
	if one.rigid:
		one.rigid.strike(one, there, one.velocity - had)
	if other.rigid:
		other.rigid.strike(other, other_there, other.velocity - other_had)


## Returns [code]true[/code] if two actors may overlap without a collision. These are the members of
## a group, a carrier and its fighters, a ship and all who come to it, along with the followers of
## both, and two that come to the same ship.
static func belong(one: FcActor, other: FcActor) -> bool:
	if one.group == other.group:
		return true
	var ship := one as FcLiveShip
	var other_ship := other as FcLiveShip
	return ship and (ship.carrier == other.id or ship.comes_to == other.group) \
			or other_ship and (other_ship.carrier == one.id or other_ship.comes_to == one.group) \
			or ship and other_ship and ship.comes_to >= 0 and ship.comes_to == other_ship.comes_to


static func _is_godots(body: FcBody) -> bool:
	return body.rigid != null


static func _layer(body: FcBody) -> int:
	return (body as FcActor).record.layer_bits if body is FcActor else FcCollisionLayers.ROCKS


## Returns half the width of a body, in units.
static func _girth(body: FcBody) -> float:
	return (body as FcActor).girth if body is FcActor else (body as FcLiveRock).radius


## Returns the vector from the middle of a body to the front end of its middle line.
static func _half(body: FcBody) -> Vector2:
	return FcBody.direction(body.heading) * (body as FcActor).spine if body is FcActor else Vector2.ZERO


## Returns the greatest distance from its position that any point of a body had in this step.
func _out(body: FcBody) -> float:
	var one := body as FcActor
	return (one.spine + one.girth if one else (body as FcLiveRock).radius) + body.position.distance_to(body.was_position)
