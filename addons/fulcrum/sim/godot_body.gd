class_name FcGodotBody
extends RefCounted
## The body of a ship, shot or asteroid in Godot's physics. [member FcBody.rigid] refers to it, and
## it is freed with that reference.
##
## A simulation step decides where a ship moves. Before Godot's solver runs, [method hand_over]
## gives the body the velocity that takes it there. After the run, [method take_over] moves the ship
## to where the body is and changes its velocity as much as that of the body has changed. One run of
## the solver covers all steps of a frame.

const STEP := FcCampaignRules.TICKS_PER_STEP
const TOUCHES := 32                 ## Number of contact points that the solver reports.

var rid := PhysicsServer3D.body_create()  ## The body in [PhysicsServer3D].
var made_for: FcRecord                ## The entry whose shape it has.
var layer := -1                     ## Its collision layers, or -1 before they are set.
## Group, destination and carrier of its ship, which decide what it passes through.
var ties := Vector3i(-1, -1, -1)
var steps := 0                      ## Steps since the last run of the solver.
## After [method listen]: what it touched in the last run, by instance id, and the direction of each
## contact.
var met: Dictionary[int, Vector2] = {}
var brought := Vector2.ZERO         ## Velocity of its ship before the last run.
var left := Vector2.ZERO            ## Velocity of its ship after the last run.

var _space: FcGodotSpace
var _shape: RID
## Half the size of the shape without its rounded ends, in units.
var _half := Vector3.ZERO
var _passes: Array[RID] = []        ## Bodies that it passes through.
var _run := 0                       ## Number of the last run of the solver that was taken over.
var _from := Vector2.ZERO           ## Position in Godot's space, in units.
var _to := Vector2.ZERO             ## Position of its ship after the last step.
var _heading := 0.0                 ## Heading in Godot's space, in degrees.
var _to_heading := 0.0              ## Heading of its ship after the last step.
var _turn := 0.0                    ## How far it has turned in the steps since the last run.
var _seconds := 0.0                 ## Time that the next run covers, in seconds.
var _given := Vector3.ZERO          ## Velocity it was given for that run.
var _given_spin := Vector3.ZERO     ## Angular velocity it was given for that run.
var _listens := false

# For a body that tumbles
var _tumbles := false
var _tumble := Vector3.ZERO         ## Turn rate around the horizontal axes, in radians per tick.
var _turned := Basis.IDENTITY       ## Orientation in Godot's space, with the nose along -Z.
var _stands := Basis.IDENTITY       ## Orientation after the last step.
var _stood := Basis.IDENTITY        ## Orientation after the step before.


## Creates the body. [param spin] is the turn rate it starts with, in degrees per tick. A body that
## tumbles starts with a tilt that depends on its id, because all bodies are at the same height and
## an upright one would never be hit above or below its middle.
func _init(space: FcGodotSpace, body: FcBody, record: FcRecord, how: FcGodotRigid, spin := 0.0) -> void:
	_space = space
	_run = space.runs
	made_for = record
	_from = body.was_position
	_to = _from
	_heading = body.was_heading
	_to_heading = _heading
	_turned = Basis(Vector3.UP, -deg_to_rad(_heading))
	_tumbles = how.tumbles
	if _tumbles:
		_turned *= askew(body.id)
		_tumble = -deg_to_rad(spin) * _turned.y * Vector3(1.0, 0.0, 1.0)
	_stands = _turned
	PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_RIGID)
	PhysicsServer3D.body_set_param(rid, PhysicsServer3D.BODY_PARAM_BOUNCE, how.bounce)
	PhysicsServer3D.body_set_param(rid, PhysicsServer3D.BODY_PARAM_FRICTION, how.friction)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_CAN_SLEEP, false)
	PhysicsServer3D.body_set_omit_force_integration(rid, true)      # neither gravity nor drag: what pulls and slows is ours
	PhysicsServer3D.body_set_enable_continuous_collision_detection(rid, true)
	PhysicsServer3D.body_set_axis_lock(rid, PhysicsServer3D.BODY_AXIS_LINEAR_Y, true)
	PhysicsServer3D.body_set_axis_lock(rid, PhysicsServer3D.BODY_AXIS_ANGULAR_X, not _tumbles)
	PhysicsServer3D.body_set_axis_lock(rid, PhysicsServer3D.BODY_AXIS_ANGULAR_Z, not _tumbles)
	PhysicsServer3D.body_set_space(rid, space.rid)
	_put()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		PhysicsServer3D.free_rid(rid)
		PhysicsServer3D.free_rid(_shape)


## Sets the shape of a ship: its outline, up to as high as it is wide, or a capsule or ball.
func be_hull(ship: FcLiveShip) -> void:
	if ship.record.outline:
		var box := Rect2(ship.record.outline[0], Vector2.ZERO)
		for at in ship.record.outline:
			box = box.expand(at)
		_half = Vector3(box.size.x, minf(box.size.x, box.size.y), box.size.y) * 0.5
		var corners := PackedVector3Array()
		for at in ship.record.outline:
			for up: float in [-_half.y, _half.y]:
				corners.append(Vector3(at.x, up, -at.y) * FcGodotSpace.METERS)
		_wear(PhysicsServer3D.convex_polygon_shape_create(), corners)
	elif ship.spine > 0.0:
		_half = Vector3(0.0, 0.0, ship.spine)
		_wear(PhysicsServer3D.capsule_shape_create(), {"radius": ship.girth * FcGodotSpace.METERS, "height": (ship.spine + ship.girth) * 2.0 * FcGodotSpace.METERS},
				Basis(Vector3.RIGHT, PI * 0.5))         # it stands upright by itself
	else:
		be_ball(ship.girth)


## Sets the shape to a ball with a radius in units.
func be_ball(radius: float) -> void:
	_wear(PhysicsServer3D.sphere_shape_create(), radius * FcGodotSpace.METERS)


func _wear(shape: RID, size: Variant, laid := Basis.IDENTITY) -> void:
	_shape = shape
	PhysicsServer3D.shape_set_data(shape, size)
	PhysicsServer3D.body_add_shape(rid, shape, Transform3D(laid))


## Sets the mass in tons.
func weigh(tons: float) -> void:
	PhysicsServer3D.body_set_param(rid, PhysicsServer3D.BODY_PARAM_MASS, maxf(tons, 0.1))


## Sets the layers it is on and those it collides with, as bits of [FcCollisionLayers]. Godot's
## physics only knows the first 32.
func meet(on: int, mask: int) -> void:
	layer = on
	PhysicsServer3D.body_set_collision_layer(rid, layer & FcCollisionLayers.GODOTS)
	PhysicsServer3D.body_set_collision_mask(rid, mask & FcCollisionLayers.GODOTS)


## Makes it record in [member met] what it touches.
func listen(body: FcBody) -> void:
	_listens = true
	PhysicsServer3D.body_attach_object_instance_id(rid, body.get_instance_id())
	PhysicsServer3D.body_set_max_contacts_reported(rid, TOUCHES)


## Stores what the body touched in the last run, with the velocity of its ship before and after.
func _hear(had: Vector2, has: Vector2) -> void:
	brought = had
	left = has
	met.clear()
	var state := PhysicsServer3D.body_get_direct_state(rid)
	for i in state.get_contact_count():
		met[state.get_contact_collider_id(i)] = -FcGodotSpace.grounded(state.get_contact_local_normal(i)) * FcGodotSpace.METERS


## Sets the bodies that it passes through. It is enough if one of two does this.
func let_through(others: Array[RID]) -> void:
	for other in _passes:
		if other not in others:
			PhysicsServer3D.body_remove_collision_exception(rid, other)
	for other in others:
		if other not in _passes:
			PhysicsServer3D.body_add_collision_exception(rid, other)
	_passes = others


## Returns the tilt with which a tumbling body with this id starts.
static func askew(id: int) -> Basis:
	return Basis.from_euler(Vector3(id * 1.7, 0.0, id * 0.9))


## Moves its ship to where the solver has moved the body, and the body to where the simulation has
## moved the ship. Returns by how much the spin has changed, in degrees per tick.
func take_over(body: FcBody) -> float:
	var moved := body.position - _to
	var swung := wrapf(body.heading - _to_heading, -180.0, 180.0)
	var spun := 0.0
	if _run != _space.runs:
		_run = _space.runs
		var at: Transform3D = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM)
		var speed: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
		var spin: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)
		var share := _seconds / (steps * STEP)        # from the solver's seconds to ticks of ours
		_from = FcGodotSpace.grounded(at.origin)
		_turned = at.basis.orthonormalized()
		_heading = wrapf(_heading - rad_to_deg(spin.y) * _seconds if _tumbles else -rad_to_deg(_turned.get_euler().y), 0.0, 360.0)
		_tumble += (spin - _given_spin) * share * Vector3(1.0, 0.0, 1.0)
		body.position = _from + moved
		body.heading = wrapf(_heading + swung, 0.0, 360.0)
		var had := body.velocity
		body.velocity += FcGodotSpace.grounded(speed - _given) * share
		if _listens:
			_hear(had, body.velocity)
		spun = rad_to_deg(_given_spin.y - spin.y) * share
		steps = 0
		_turn = 0.0
	if moved or swung:
		_from += moved
		_heading = wrapf(_heading + swung, 0.0, 360.0)
		_turned = Basis(Vector3.UP, -deg_to_rad(swung)) * _turned
		_put()
	_to = body.position
	_to_heading = body.heading
	return spun


## Gives the body the velocity that takes it to where its ship is now. Called at the end of a step.
func hand_over(body: FcBody) -> void:
	steps += 1
	_seconds = _space.seconds
	_turn += wrapf(body.heading - _to_heading, -180.0, 180.0)
	_to = body.position
	_to_heading = body.heading
	_given = FcGodotSpace.raised(_to - _from) / _seconds
	_given_spin = (_tumble * steps * STEP + Vector3(0.0, -deg_to_rad(_turn), 0.0)) / _seconds
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, _given)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, _given_spin)
	if _tumbles:
		var by := _given_spin * _seconds
		_stood = _stands
		_stands = Basis(by.normalized(), by.length()) * _turned if by else _turned


## Returns the orientation at which to draw a tumbling body, with the nose along -Z. [param blend]
## is from 0 to 1 between the last two steps.
func drawn(blend: float) -> Basis:
	return _stood.slerp(_stands, blend)


## Turns its ship after a hit by something that Godot does not move. [param there] is the point of
## the hit relative to the middle, and [param change] how much the hit has changed the velocity of
## the ship. A hit away from the middle turns the ship.
func strike(body: FcBody, there: Vector2, change: Vector2) -> void:
	var ship := body as FcLiveShip
	if not ship or not change:      # an asteroid is round
		return
	var lever := FcGodotSpace.raised(there)
	if _tumbles:
		for axis in 3:              # the end that it turns toward the blow
			lever.y += signf(_turned[axis].dot(lever)) * _half[axis] * _turned[axis].y * FcGodotSpace.METERS
	var mass: float = PhysicsServer3D.body_get_param(rid, PhysicsServer3D.BODY_PARAM_MASS)
	var blow := lever.cross(FcGodotSpace.raised(change))
	var turns := PhysicsServer3D.body_get_direct_state(rid).inverse_inertia_tensor * blow * mass
	turns /= 1.0 + turns.dot(blow) / FcGodotSpace.raised(change).length_squared()
	ship.spin -= rad_to_deg(turns.y)
	if _tumbles:
		_tumble += turns * Vector3(1.0, 0.0, 1.0)


## Moves the body in [PhysicsServer3D] to its current position and orientation.
func _put() -> void:
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(_turned, FcGodotSpace.raised(_from)))
