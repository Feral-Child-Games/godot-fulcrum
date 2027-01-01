class_name FcSolids
extends RefCounted
## The walls and bodies of the level that the simulation runs in, and what they stop: shots, beams
## and sight.
##
## [method FcSimulation.enter_level] creates it; get it from [member FcSimApi.solids]. It asks
## Godot's physics with rays. Every body with an [FcActorBody] is hit by its own collision shapes.
## An [Area3D] stops nothing.

const OFF := 0.05                   ## Distance in units before a wall at which a shot explodes.

## The nodes of the actors that have a body in the level, by the id of the actor.
var bodies: Dictionary[int, FcActorBody] = {}
var others: Array[FcActor] = []     ## The actors without a body in the level.

## The simulation. A weak reference, because the simulation holds this object.
var _sim: FcSimulation:
	get: return _owner.get_ref()
var _owner: WeakRef
var _level: Node3D
var _state: PhysicsDirectSpaceState3D
var _look := PhysicsRayQueryParameters3D.new()
## The actor of each body in the level, by the instance id of the body.
var _whose: Dictionary[int, FcActor] = {}
## Every actor that had a body here, by the instance id of its [FcActorBody].
var _known: Dictionary[int, FcActor] = {}
var _stopped: Dictionary[FcLiveShot, Dictionary] = {}


func _init(sim: FcSimulation, level: Node3D) -> void:
	_owner = weakref(sim)
	_level = level
	_state = level.get_world_3d().direct_space_state
	_look.hit_from_inside = true    # a wall that a barrel sticks in, a body that has come toward the shot
	level.get_tree().node_added.connect(_on_node)
	level.tree_exiting.connect(_close)


## Adds every [FcActorBody] that is in the level. Called by the simulation; later ones are added by
## themselves.
func fill() -> void:
	for body: FcActorBody in _level.find_children("*", "FcActorBody", true, false):
		join(body)


## Called when the level is removed.
func _close() -> void:
	_level.get_tree().node_added.disconnect(_on_node)
	_level.tree_exiting.disconnect(_close)
	if _sim.solids == self:
		_sim.solids = null
		_sim.world.level = null


func _on_node(node: Node) -> void:
	if node is FcActorBody and _level.is_ancestor_of(node):
		join(node)


## Creates the actor of a body, or puts it back if it was here before.
func join(body: FcActorBody) -> void:
	var sim := _sim
	var number := body.get_instance_id()
	for id: int in _known.keys():
		if not is_instance_id_valid(id):
			_known.erase(id)
	if _known.has(number):
		sim.put_back(_known[number])
	else:
		var one := sim.spawn_actor(body.entry, body.faction, Vector2.ZERO, 0.0)
		if not one:
			return
		if one.record.movement is not FcBodyMovement:
			sim.world.campaign.report("simulation", "the actor '%s' has a body in the level, so its movement must be `body`" % body.entry)
		_known[number] = one
	body.actor = _known[number]
	bodies[body.actor.id] = body
	_whose[body.get_parent().get_instance_id()] = body.actor
	body.stand()
	body.tree_exiting.connect(sim.remove_actor.bind(body.actor), CONNECT_ONE_SHOT)
	sim.is_sorted = false


## Removes an actor. If its body stays in the level, it counts as a wall.
func leave(one: FcActor) -> void:
	var body: FcActorBody = bodies.get(one.id)
	if not body:
		return
	bodies.erase(one.id)
	_whose.erase(body.get_parent().get_instance_id())
	if body.tree_exiting.is_connected(_sim.remove_actor):
		body.tree_exiting.disconnect(_sim.remove_actor)
	_sim.is_sorted = false


# What is in the way

## Returns the first thing that a straight line meets, or an empty dictionary if the way is free.
## The keys are those of [method PhysicsDirectSpaceState3D.intersect_ray], and [code]actor[/code]
## with the [FcActor] whose body it is, or [code]null[/code] for a wall. [param spares] takes an
## actor and returns [code]true[/code] if the line passes through it.
func first(from: Vector3, to: Vector3, spares: Callable) -> Dictionary:
	var past: Array[RID] = []
	_look.from = from
	_look.to = to
	_look.exclude = past
	while true:
		var found := _state.intersect_ray(_look)
		if found.is_empty():
			return found
		var whom: FcActor = _whose.get(found["collider_id"])
		if not whom or not spares.call(whom):
			found["actor"] = whom
			return found
		past.append(found["rid"])
		_look.exclude = past
	return {}


## Returns the same as [method first] for a shot. It also finds a wall or floor between the middle of
## [param owner] and the mouth of the gun. A gun above low cover fires over it.
func first_from(owner: FcActor, mouth: Vector3, to: Vector3, spares: Callable) -> Dictionary:
	var middle := FcInSpace.place_of(owner)
	var beside := Vector3(middle.x, mouth.y, middle.z)
	var between := first(middle, beside, spares)
	var is_below: bool = not between.is_empty() and between["normal"] != Vector3.ZERO       # the mouth is under the floor. Without a normal, the middle itself is in a wall
	var found := first(middle if is_below else beside, mouth, spares)
	return found if found else first(mouth, to, spares)


## Returns [code]true[/code] if no wall is between two actors. Other actors do not block the view.
func sees(one: FcActor, other: FcActor) -> bool:
	return first(FcInSpace.place_of(one), FcInSpace.place_of(other), _passes).is_empty()


## Returns [code]true[/code] if no wall is between a place and an actor.
func reaches(place: Vector3, one: FcActor) -> bool:
	return first(place, FcInSpace.place_of(one), _passes).is_empty()


func _passes(_one: FcActor) -> bool:
	return true


# In every step

## Finds what stops each shot in this step. Called by the simulation.
func stop_shots(sim: FcSimulation) -> void:
	others.assign(sim.world.actors.filter(func(one: FcActor) -> bool: return not bodies.has(one.id)))
	_stopped.clear()
	for it: FcSpaceShot in sim.world.space_shots.values():
		var shot := it.shot as FcLiveShot
		if shot.spent or it.born == sim.world.step:
			continue
		var spares := _spares.bind(shot)
		var owner := sim.world.actor(shot.owner) if it.born == sim.world.step - 1 and shot.generation == 0 else null
		# A shot can appear some way ahead of the gun, see [param head_start] in [FcGunnery].
		var found := first_from(owner, it.was() - it.motion() * (shot.age - FcSpaceShots.STEP), it.place(), spares) if owner \
				else first(it.was(), it.place(), spares)
		if found:
			_put(it, found["position"])
			_stopped[shot] = found


static func _spares(one: FcActor, shot: FcLiveShot) -> bool:
	return shot.against_missiles or shot.age < shot.weapon.arm_delay or not FcContacts.may_hit(shot, one)


static func _put(it: FcSpaceShot, at: Vector3) -> void:
	it.shot.position = Vector2(at.x, at.z)
	it.height = at.y


## Applies the hits found by [method stop_shots]. Called by the simulation.
func strike(sim: FcSimulation) -> void:
	for shot in _stopped:
		if shot.spent:
			continue
		var found := _stopped[shot]
		var it := sim.world.space_shots[shot.id]
		if found["actor"]:
			FcSpaceContacts._strike(sim, it, found["actor"], found["position"], false)
			continue
		var event := sim.world.emit(FcSimEvent.Kind.WALL_HIT, shot.position)
		event.actor = shot.owner
		event.record = shot.weapon.id
		var way := it.motion().normalized()
		event.way = Vector2(way.x, way.z)
		event.rise = Vector2(it.height, way.y)
		event.normal = found["normal"] if found["normal"] else -way
		_put(it, found["position"] - way * OFF)
		shot.spent = true
		if shot.weapon.blast_radius > 0.0:
			FcShots.burst(sim, shot, shot.position, null)


## Emits the signals of each [FcActorBody] for what happened to its actor in this step. Called by
## the simulation.
func tell(sim: FcSimulation) -> void:
	for event in sim.world.events:
		var body: FcActorBody = bodies.get(event.subject)
		if not body:
			continue
		match event.kind:
			FcSimEvent.Kind.SHIELD_HIT, FcSimEvent.Kind.ARMOR_HIT: body.hit.emit(event)
			FcSimEvent.Kind.ACTOR_DESTROYED: body.destroyed.emit(event)
