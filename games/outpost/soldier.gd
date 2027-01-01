extends CharacterBody3D
## The body of a soldier on foot. It walks where [member FcIntent.way] points and faces
## [member FcIntent.aim].

const SPEED := 6.0

@onready var actor: FcActorBody = $Actor


func _physics_process(delta: float) -> void:
	var intent := actor.intent
	velocity = Vector3(intent.way.x * SPEED, velocity.y, intent.way.y * SPEED) + get_gravity() * delta
	move_and_slide()
	if intent.aim.is_finite() and Vector2(intent.aim.x - position.x, intent.aim.z - position.z).length() > 0.5:
		look_at(Vector3(intent.aim.x, position.y, intent.aim.z))
