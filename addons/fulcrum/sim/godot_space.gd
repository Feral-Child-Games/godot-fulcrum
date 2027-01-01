class_name FcGodotSpace
extends RefCounted
## A space in Godot's 3D physics for one simulation. [FcGodotRigid] puts its bodies here. The plane
## is horizontal in it: X and Y on the plane are X and Z here.
##
## Godot's solver runs once per frame, after the steps of that frame, and only if there was a step,
## so the bodies stand still while the game is paused. The space is freed when neither the
## simulation nor an [FcGodotBody] refers to it.

## Meters per unit. Godot's solver works best with bodies between 0.1 and 10 meters. At this scale,
## a ship of 40 units is 2 meters long.
const METERS := 0.05
## Number of steps in one frame after which a warning is printed, because the bodies do not collide
## then.
const LONELY := 60

static var _has_told := false

var rid := PhysicsServer3D.space_create()  ## The space in [PhysicsServer3D].
var runs := 0                       ## How often the solver has run, as of the last step.
## Time that the next run of the solver covers, in seconds.
var seconds := Engine.time_scale / Engine.physics_ticks_per_second
var _step := -1                     ## The last step.
var _frame := -1                    ## The frame of the last step.
var _steps_alone := 0               ## Steps since the solver ran.


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		PhysicsServer3D.free_rid(rid)


## Prepares the space for a step of the simulation. Each movement with bodies in it calls this. Only
## the first call in a step has an effect.
func begin_step(sim: FcSimulation) -> void:
	if sim.world.step == _step:
		return
	_step = sim.world.step
	var tree := Engine.get_main_loop() as SceneTree
	if tree and not tree.physics_frame.is_connected(_begin_frame):     # a tool may step before there is one
		tree.physics_frame.connect(_begin_frame)
	_steps_alone += 1
	if Engine.get_physics_frames() != _frame:
		if tree and Engine.get_physics_frames():
			seconds = tree.root.get_physics_process_delta_time()
		runs += 1
		_steps_alone = 0
	_frame = Engine.get_physics_frames()
	PhysicsServer3D.space_set_active(rid, true)
	if _steps_alone > LONELY and not _has_told:
		_has_told = true
		push_warning("Ships, shots and asteroids that Godot's physics moves do not meet each other while many steps run in one frame.")


## Converts a position on the plane to one in this space.
static func raised(at: Vector2) -> Vector3:
	return Vector3(at.x, 0.0, at.y) * METERS


## Converts a position in this space to one on the plane.
static func grounded(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z) / METERS


## Lets the solver run in this frame only if there was a step.
func _begin_frame() -> void:
	PhysicsServer3D.space_set_active(rid, _frame == Engine.get_physics_frames())
