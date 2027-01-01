class_name FcPods
extends Object
## Escape pods that AI ships launch while they break up. They are only drawn: nothing can hit them
## or pick them up. The first one leaves halfway through the breakup, the others at intervals.

const STEP := FcCampaignRules.TICKS_PER_STEP


## Launches the pods that are due in this step. Called in every step of a breakup. [param before] is
## the value of [member FcActor.dying] in the last step.
static func leave(sim: FcSimulation, ship: FcLiveShip, before: float) -> void:
	var half := ship.record.death_delay * 0.5
	if ship.is_player or ship.dying > half or ship.dying <= 0.0:
		return
	var rules := sim.rules
	var count: int = ship.record.pod_count
	var each := maxf(rules.pods_every * ship.record.death_delay / maxi(count, 1), rules.pods_least)
	var due := mini(count, 1 + floori((half - ship.dying) / each))
	var were := 0 if before > half else mini(count, 1 + floori((half - before) / each))
	if before > half and _has_own(sim, ship):
		due += 1
	for i in due - were:
		_launch(sim, ship)


## Returns [code]true[/code] if the captain leaves in a pod too: the ship has one, and its faction
## does not have the tag [code]persons_return[/code].
static func _has_own(sim: FcSimulation, ship: FcLiveShip) -> bool:
	var people: FcFactionRecord = sim.world.campaign.find(FcRecord.FACTION, ship.faction) if ship.has_pod else null
	return ship.has_pod and not (people and people.has(&"persons_return"))


static func _launch(sim: FcSimulation, ship: FcLiveShip) -> void:
	var world := sim.world
	var hull: FcShipRecord = world.campaign.find(FcRecord.SHIP, sim.rules.escape_pod_ship)
	if not hull:
		return
	var pod := FcLiveShip.new()
	pod.id = world.new_id()
	pod.record = hull
	pod.take_shape(world.campaign)
	pod.velocity = ship.velocity + FcBody.direction(world.random.below(360)) * (10 + world.random.below(10)) * 0.1
	pod.pod_time = 150.0 + world.random.below(100)
	if ship.space:
		pod.space = FcInSpace.new()
	pod.appear_at(ship.position, FcFlight.bearing(pod.velocity))
	FcInSpace.lift(pod, FcInSpace.height_of(ship))
	world.pods.append(pod)
	var event := world.emit(FcSimEvent.Kind.EJECTED, ship.position)
	event.actor = ship.id
	event.subject = pod.id


## Moves the pods by one step and removes those whose time is over.
static func move(sim: FcSimulation) -> void:
	var pods := sim.world.pods
	for i in range(pods.size() - 1, -1, -1):
		var pod := pods[i] as FcLiveShip
		pod.remember()
		pod.position += pod.velocity * STEP
		pod.pod_time -= STEP
		if pod.pod_time <= 0.0:
			pods.remove_at(i)
