class_name FcActorBody
extends Node3D
## Turns its parent, a body in your Godot level, into an actor with weapons, armor, a faction and an
## AI. The parent can be a [CharacterBody3D], [VehicleBody3D], [RigidBody3D] or a body that stands
## still.
##
## Place this node in the middle of the body, where others aim, with -Z to the front. The script of
## the body moves it as [member intent] asks; the framework never does. The actor takes part in the
## fight once the level is passed to [method FcSimulation.enter_level], and while this node is in
## the tree. If you remove the body and add it again, its shield and armor stay as they were.

## Emitted when the actor is hit. [param event] is a [constant FcSimEvent.SHIELD_HIT] or
## [constant FcSimEvent.ARMOR_HIT].
signal hit(event: FcSimEvent)
## Emitted when a hit or its own gun pushes the actor. Add [param change], in units per second, to
## the velocity of the body. Never emitted if the entry has no [code]top_speed[/code].
signal pushed(change: Vector3)
## Emitted when the actor is destroyed. The body stays in the level as an obstacle, unless its
## script removes it.
signal destroyed(event: FcSimEvent)
## Emitted when the player takes control of the actor ([param by_player] is [code]true[/code]) or
## gives it up.
signal possessed(by_player: bool)

## Id of its entry in [code]actors/[/code]. The entry needs the movement [code]body[/code].
@export var entry: StringName
## Id of the faction it fights for.
@export var faction: StringName

var actor: FcActor                    ## The actor, or [code]null[/code] before its level is entered.
## What the player or its AI wants it to do. Empty while the actor is disabled or destroyed.
var intent: FcIntent:
	get: return actor.intent if actor and actor.is_able() else _nothing

var _nothing := FcIntent.new()
var _motion := Vector3.ZERO         ## Velocity in the last step, in units per tick.
var _speed: StringName              ## Name of the velocity property of the body.
var _by_player := false


func _enter_tree() -> void:
	var body := get_parent()
	_speed = &"velocity" if body is CharacterBody3D else &"linear_velocity" if body is RigidBody3D else &""


## Takes over the position of the body without showing a move to it. The simulation calls it when
## the body joins the fight.
func stand() -> void:
	_by_player = false
	if not actor.space:
		actor.space = FcInSpace.new()
	actor.space.stand(actor, global_position, global_basis.orthonormalized())
	_take_motion()


## Reads the position and velocity of the body. The simulation calls it every step.
func read() -> void:
	if actor.is_player != _by_player:
		_by_player = actor.is_player
		possessed.emit(_by_player)
	var thrown := FcInSpace.moving(actor) - _motion
	if thrown:
		pushed.emit(thrown * FcCampaignRules.TICKS_PER_SECOND)
	var space := actor.space
	space.remember()
	space.height = global_position.y
	space.attitude = global_basis.orthonormalized()
	var nose := space.nose()
	if absf(nose.y) < 0.99:
		actor.heading = FcFlight.bearing(Vector2(nose.x, nose.z))
	space.heading = actor.heading
	actor.position = Vector2(global_position.x, global_position.z)
	_take_motion()


func _take_motion() -> void:
	_motion = get_parent().get(_speed) / FcCampaignRules.TICKS_PER_SECOND if _speed else Vector3.ZERO
	actor.space.set_motion(actor, _motion)
