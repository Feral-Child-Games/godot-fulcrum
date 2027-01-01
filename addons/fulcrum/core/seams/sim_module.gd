@abstract class_name FcSimModule
extends RefCounted
## Base class for modules that run inside the simulation step.
##
## The script needs a static function [code]create_sim_module()[/code] that returns a new instance.
## List the module in [code]modules[/code] in [code]game.json[/code]; see [FcModuleRegistry].
##
## Do not store the simulation that a method receives. It would never be freed.


## Returns the name of the module, for [method FcSimApi.get_module].
@abstract func module_name() -> StringName


## Called when the simulation starts.
func on_attach(_sim: FcSimApi) -> void:
	pass


## Called once as each visit to a system ends: after the last [method post_step], when the next visit
## begins, or when the simulation is freed.
func on_clear() -> void:
	pass


## Called at the end of [method FcSimulation.enter_system]. By then, [method on_spawn_actor] has
## been called for every ship and actor that is there.
func on_enter_system(_sim: FcSimApi) -> void:
	pass


## Called when a ship or actor appears.
func on_spawn_actor(_actor: FcActor) -> void:
	pass


## Called when a ship or actor is removed, with its id.
func on_remove_actor(_id: int) -> void:
	pass


## Called at the start of every step, before the player's commands are read.
func begin_step(_sim: FcSimApi) -> void:
	pass


## Called every step after the AI has steered, before weapons and movement.
func pre_step(_sim: FcSimApi) -> void:
	pass


## Called every step after movement, collisions and beams, before damage is applied.
func post_move(_sim: FcSimApi) -> void:
	pass


## Called at the end of every step, before the sensors update.
func post_step(_sim: FcSimApi) -> void:
	pass


## Called when the player crosses the edge of the map and everything nearby moves by [param _by].
func on_cross_over(_by: Vector2) -> void:
	pass


## Called when a ship or actor changes its equipment.
func on_refit_actor(_actor: FcActor) -> void:
	pass
