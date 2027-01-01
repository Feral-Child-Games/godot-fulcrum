extends CharacterBody3D
## The body of a tank. The player drives it with [member FcIntent.turn] and
## [member FcIntent.thrust]. An [FcHunter] sets [member FcIntent.station_at], and the tank finds its
## way there with a [NavigationAgent3D].

const SPEED := 9.0
const PULL := 14.0
const TURN := 1.5                   ## Turn rate in radians per second.

@onready var actor: FcActorBody = $Actor
@onready var way: NavigationAgent3D = $Way


func _ready() -> void:
	actor.pushed.connect(func(change: Vector3) -> void: velocity += change)
	actor.destroyed.connect(func(_event: FcSimEvent) -> void: queue_free())


func _physics_process(delta: float) -> void:
	var intent := actor.intent
	var turn := float(intent.turn == FcIntent.Turn.LEFT) - float(intent.turn == FcIntent.Turn.RIGHT)
	var ahead := intent.thrust
	if intent.station >= 0:
		way.target_position = Vector3(intent.station_at.x, position.y, intent.station_at.y)
		var to := to_local(way.get_next_path_position())
		var off := atan2(-to.x, -to.z)
		turn = clampf(off * 4.0, -1.0, 1.0)
		ahead = float(absf(off) < 0.5)
	rotate_y(turn * TURN * delta)
	var wanted := -basis.z * ahead * SPEED
	velocity = velocity.move_toward(Vector3(wanted.x, velocity.y, wanted.z), PULL * delta) + get_gravity() * delta
	move_and_slide()
