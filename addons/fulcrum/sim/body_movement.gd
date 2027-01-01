class_name FcBodyMovement
extends FcMovement
## Movement of an actor whose body in the Godot level moves by its own script. It only reads where
## the body is. See [FcActorBody].


func move(_sim: FcSimulation, _ships: Array[FcLiveShip]) -> void:
	pass


func move_actors(sim: FcSimulation, actors: Array[FcActor]) -> void:
	for one in actors:
		var body: FcActorBody = sim.solids.bodies.get(one.id) if sim.solids else null
		if body:
			body.read()
