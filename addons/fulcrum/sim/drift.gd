class_name FcDrift
extends FcFlight
## Movement with full inertia: thrust adds speed along the nose, and nothing but thrust in another
## direction takes it away.
##
## AI ships keep to their top speed, or to their leader's speed if that is higher, so that they stay
## within sight. The player's ship has no limit other than [member max_speed].

const NO_END := 1.0e6               ## A speed in units per tick that nothing reaches, for no limit.

var max_speed := 0.0                ## Highest speed in units per tick. 0 for no limit.
var gathers := 30.0                 ## Ticks in which a missile reaches the speed of its weapon.


## Moves homing shots and rockets. They thrust along their nose and keep the speed they have, so
## they turn in wide curves and can overshoot. Other shots fly as usual.
func move_shots(sim: FcSimulation, shots: Array[FcShotState]) -> void:
	var had := shots.map(func(shot: FcShotState) -> Vector2: return shot.velocity)
	FcShots.fly(sim, shots)
	for i in shots.size():
		var shot: FcLiveShot = shots[i]
		if shot.spent or shot.way != FcLiveShot.Way.HOMING and shot.way != FcLiveShot.Way.ROCKET:
			continue
		var speed := shot.weapon.speed
		var before: Vector2 = had[i]
		shot.velocity = (before + FcBody.direction(shot.heading) * speed / gathers * STEP).limit_length(max_speed if max_speed > 0.0 else maxf(speed, before.length()))
		shot.position = shot.was_position + shot.velocity * STEP
		sim.widest_step = maxf(sim.widest_step, FcShots.step_of(shot))


func fit(ship: FcLiveShip) -> void:
	ship.blown_to = NO_END
	ship.cut_to = NO_END


## With its afterburner on, an AI ship also turns against its drift. Otherwise it would circle its
## target forever.
func steer(sim: FcSimulation, ship: FcLiveShip, most: float) -> void:
	if ship.intent.afterburner and not ship.is_player and ship.intent.turn == FcIntent.Turn.HEADING:
		var fastest := ship.top_speed * ship.rules.burner_cap
		var change := FcBody.direction(ship.intent.heading) * fastest - ship.velocity
		if change.length() > 0.2 * fastest:
			swing(ship, bearing(change), most)
			return
	super(sim, ship, most)


func thrust(sim: FcSimulation, ship: FcLiveShip, push: float, top: float) -> void:
	var rules := ship.rules
	var intent := ship.intent
	var burns := intent.afterburner and _light_burner(ship)
	var speed := ship.velocity.length()
	ship.engines = 1.0 if burns else clampf(intent.thrust, 0.0, 1.0)
	ship.velocity += ship.nose() * push * STEP * (rules.burner_push if burns else clampf(intent.thrust, 0.0, 1.5))
	if not ship.is_player:
		var leader := sim.world.ship(ship.leader)
		speed = maxf(speed, leader.velocity.length()) if leader else speed
		ship.velocity = ship.velocity.limit_length(maxf(speed, top * (rules.burner_cap if burns else intent.pace)))


func cap_speed(_rules: FcCampaignRules, ship: FcLiveShip) -> void:
	if max_speed > 0.0:
		ship.velocity = ship.velocity.limit_length(max_speed)
