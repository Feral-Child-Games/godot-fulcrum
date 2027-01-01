@abstract
class_name FcMovement
extends RefCounted
## Base class for the ways ships, shots, asteroids and actors move.
##
## Register one with [method FcRuleTypes.add] and select it with the rule [code]movement[/code], in the
## campaign, a class or a ship. Its fields in the data files set the variables of the script. All ships
## with the same movement are moved in one call per step.
##
## A movement sets [code]velocity[/code], [code]position[/code], [code]heading[/code],
## [code]spin[/code] and [code]engines[/code] of a ship. For anything that still flies like a ship,
## extend [FcFlight] and override [code]cap_speed()[/code]; leave [code]cap[/code], [code]glide[/code],
## [code]burning[/code] and [code]slows[/code] to it. A movement that does not extend [FcFlight], or
## has its own [code]drive()[/code], must call [code]FcFlight.slow_arrival()[/code] while a ship
## [code]slows[/code], or ships keep their arrival speed after a jump.


## Moves these ships by one step, carries out their pilots' intents and applies their regeneration. See
## [FcFlight] for an example.
@abstract func move(sim: FcSimulation, ships: Array[FcLiveShip]) -> void


## Moves the shots of weapons with this movement by one step. By default, [method FcShots.fly] does it.
## To replace it, let that age and guide the shots, then set their motion.
func move_shots(sim: FcSimulation, shots: Array[FcShotState]) -> void:
	FcShots.fly(sim, shots)


## Moves asteroids with this movement by one step and returns those that still exist. By default,
## [method FcRocks.drift] does it.
func move_rocks(sim: FcSimulation, rocks: Array[FcRockState]) -> Array[FcRockState]:
	return FcRocks.drift(sim, rocks)


## Moves actors with this movement by one step. By default, [method FcActors.stand] does it. To replace
## it, set [code]velocity[/code], [code]position[/code] and [code]heading[/code] by the
## [code]intent[/code] of each.
func move_actors(sim: FcSimulation, actors: Array[FcActor]) -> void:
	FcActors.stand(sim, actors)


## Called once when a ship is fitted and its other stats are set. Sets the flags that follow from this
## movement: [code]is_direct[/code], [code]blown_to[/code], [code]cut_to[/code] and
## [code]inertialess[/code].
func fit(_ship: FcLiveShip) -> void:
	pass
