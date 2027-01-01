class_name FcWorldState
extends RefCounted
## Everything in the current system: ships, actors, shots, asteroids, and the events of this step.
## Reach it as [member FcSimApi.world]. Only the simulation changes it.

var campaign: FcCampaignDb          ## The campaign with all its records.
var system: FcSystemRecord          ## The system the player is in.
var murk_change := 0            ## Fog that the player's outfits add to that of the system, in percent.
## The Godot level that is played in, or [code]null[/code]. See [method FcSimulation.enter_level].
var level: Node3D
## Random numbers for everything in the simulation. Use it instead of [method @GlobalScope.randf],
## so that the same seed gives the same fight.
var random := FcSimRng.new()
var step := 0                       ## Steps since the simulation was created, 60 a second. A new visit does not reset it.
var player := -1                    ## Id of the actor the player controls, or -1.
var ships: Dictionary[int, FcShipState] = {}  ## All ships by id, in the order they were created.
var actors: Array[FcActor] = []       ## All actors that are not ships, in the order they were created.
var shots: Array[FcShotState] = []  ## Shots in flight.
var beams: Array[FcBeamState] = []  ## Beams that fire in this step.
## If [code]true[/code], the campaign has ships that fly in 3D, or actors with the movement
## [code]body[/code].
var has_space := false
var in_space := false               ## If [code]true[/code], something in the system moves in 3D now.
## Height and 3D motion of each shot by its id, while [member in_space] is [code]true[/code].
var space_shots: Dictionary[int, FcSpaceShot] = {}
var rocks: Array[FcRockState] = []  ## Asteroids.
var boxes: Array[FcBoxState] = []   ## Cargo adrift.
var pods: Array[FcShipState] = []     ## Escape pods of AI ships. They are only drawn.
## Id of the ship that the guns of a stellar aim at, by the id of the stellar.
var aims: Dictionary[StringName, int] = {}
## Damage to each stellar as a share of its strength, by its id. At 1 it is destroyed.
var harms: Dictionary[StringName, float] = {}
var events: Array[FcSimEvent] = []    ## The events of this step. Cleared when the next step begins.

var _next_id := 1
var _fighters: Dictionary[int, FcActor] = {}      ## All ships and other actors by id.


## Returns an id that has not been used.
func new_id() -> int:
	_next_id += 1
	return _next_id - 1


## Adds a ship under a new id. Use [method FcSimApi.spawn], which also equips it.
func add_ship(ship: FcShipState) -> FcShipState:
	ship.id = new_id()
	put_back(ship)
	return ship


## Puts a ship back that was here before and keeps its id.
func put_back(ship: FcShipState) -> void:
	ships[ship.id] = ship
	_fighters[ship.id] = ship


## Takes a ship out without a trace. Use [method FcSimApi.remove].
func take_out(ship: FcShipState) -> void:
	ships.erase(ship.id)
	_fighters.erase(ship.id)


## Adds an actor under a new id. Use [method FcSimApi.spawn_actor], which also equips it.
func add_actor(one: FcActor) -> void:
	one.id = new_id()
	put_back_actor(one)


## Puts an actor back that was here before and keeps its id.
func put_back_actor(one: FcActor) -> void:
	actors.append(one)
	_fighters[one.id] = one


## Takes an actor out without a trace. Use [method FcSimApi.remove_actor].
func take_out_actor(one: FcActor) -> void:
	actors.erase(one)
	_fighters.erase(one.id)


## Empties the world of ships and actors.
func clear_fighters() -> void:
	ships.clear()
	actors.clear()
	_fighters.clear()


## Returns the ship with this id, or [code]null[/code] if there is none.
func ship(id: int) -> FcShipState:
	return ships.get(id)


## Returns the ship or other actor with this id, or [code]null[/code] if there is none.
func actor(id: int) -> FcActor:
	return _fighters.get(id)


## Returns all ships and other actors.
func everybody() -> Array[FcActor]:
	return _fighters.values()


## Returns the ship the player controls, or [code]null[/code] if there is none or it is not a ship.
func player_ship() -> FcShipState:
	return ships.get(player)


## Returns what the player controls, a ship or another actor, or [code]null[/code].
func player_actor() -> FcActor:
	return _fighters.get(player)


## Adds an event to this step and returns it, to be filled in.
func emit(kind: FcSimEvent.Kind, where := Vector2.ZERO) -> FcSimEvent:
	var event := FcSimEvent.new(kind, step, where)
	events.append(event)
	return event
