class_name FcActors
extends Object
## Movement of actors that are not ships.

const STEP := FcCampaignRules.TICKS_PER_STEP


## Moves all actors by one step. Each uses the movement of its entry, or else that of the campaign.
static func move(sim: FcSimulation) -> void:
	var ways: Dictionary[FcMovement, Array] = {}
	for one in sim.world.actors:
		var way := one.record.movement if one.record.movement else sim.rules.movement
		ways.get_or_add(way, [] as Array[FcActor]).append(one)
	for way in ways:
		way.move_actors(sim, ways[way])


## Moves actors in the default way: they turn as their pilots want and stay in place. A push sets
## one drifting until its thrust has stopped it.
static func stand(sim: FcSimulation, actors: Array[FcActor]) -> void:
	for one in actors:
		if one.is_able():
			turn(sim, one)
			one.velocity = one.velocity.move_toward(Vector2.ZERO, one.thrust * STEP)
		one.position += one.velocity * STEP


## Turns an actor as its [member FcActor.intent] says, by its turn rate at most.
static func turn(sim: FcSimulation, one: FcActor) -> void:
	var intent := one.intent
	var most := one.turn_rate * STEP
	var wanted := one.heading
	match intent.turn:
		FcIntent.Turn.LEFT: wanted -= most
		FcIntent.Turn.RIGHT: wanted += most
		FcIntent.Turn.HEADING: wanted = intent.heading
		FcIntent.Turn.FACE_TARGET:
			var target := sim.world.actor(one.target)
			if target:
				wanted = FcFlight.bearing(target.position - one.position)
	FcFlight.face(one, wanted, most)
