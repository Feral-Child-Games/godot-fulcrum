@abstract class_name FcGuestLayer
extends Node3D
## A layer of a game or a module that draws in the scene of a [FcWorldView]: ground effects, warnings,
## or a swarm as one [MultiMesh]. Add it with [method FcWorldView.add_guest].


## Returns [code]true[/code] if this layer draws [param _actor] itself, so that the view gives it no
## model. Asked when the model would be made. The answer must not change later.
func draws_actor(_actor: FcActor) -> bool:
	return false


## Returns [code]true[/code] if this layer shows the end of the actor with the id [param _id], which
## it drew. The view then plays no explosion.
func ends_actor(_id: int) -> bool:
	return false


## Called when the view shows a system.
func on_show(_world: FcWorldState) -> void:
	pass


## Called every frame, after the camera and the actors have moved. [param _blend], from 0 to 1, is
## how far the frame lies between the last two steps.
func sync(_world: FcWorldState, _blend: float) -> void:
	pass


## Called every frame after [method sync], to draw light, strokes and particles with the view's own
## stage.
func sync_stage(_stage: FcStage) -> void:
	pass


## Called when the view clears its scene.
func on_clear() -> void:
	pass
