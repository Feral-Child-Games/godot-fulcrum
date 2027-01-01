class_name FcDirectional
extends FcFlight
## Movement as in a twin-stick shooter: the ship goes where the stick points and faces where it
## aims. [method FcIntent.go] sets the direction to go in, and [member FcIntent.turn] the way to
## face. If [member FcIntent.turn] is not set, the ship faces its target, or else the way it goes.
##
## A pilot who sets no direction, as AI pilots do, flies by heading and thrust. The player's ship
## stops when the stick is released. AI ships glide on until they brake.

var grip := 4.0                     ## How fast it changes its motion, as a multiple of its thrust.
var gathers := 7.5                  ## Ticks in which a missile reaches the speed of its weapon.


## Moves homing shots. One that can turn toward its target flies straight at it, whatever its
## direction was. One that is jammed or has lost its target keeps its velocity.
func move_shots(sim: FcSimulation, shots: Array[FcShotState]) -> void:
	var had := shots.map(func(shot: FcShotState) -> Vector2: return shot.velocity)
	FcShots.fly(sim, shots)
	for i in shots.size():
		var shot: FcLiveShot = shots[i]
		var target := sim.world.actor(shot.target)
		if shot.spent or shot.way != FcLiveShot.Way.HOMING or not target:
			continue
		var toward := bearing(target.position - shot.was_position)
		var before: Vector2 = had[i]
		if absf(turn_between(shot.heading, toward)) < maxf(absf(turn_between(shot.was_heading, toward)), 0.01):
			before = before.move_toward(FcBody.direction(toward) * shot.weapon.speed, shot.weapon.speed / gathers * STEP)
			shot.heading = bearing(before)
		shot.velocity = before
		shot.position = shot.was_position + shot.velocity * STEP


func fit(ship: FcLiveShip) -> void:
	ship.is_direct = true
	ship.cut_to = FcDrift.NO_END      # what it is too fast its own engines take off, and nothing cuts it


## Returns the direction and speed that the pilot wants. The length is from 0 to 1, as a share of
## the top speed.
static func wish(ship: FcLiveShip) -> Vector2:
	var intent := ship.intent
	if intent.way:
		return intent.way
	return (FcBody.direction(intent.heading) if intent.turn == FcIntent.Turn.HEADING else ship.nose()) * minf(intent.thrust, 1.0)


func steer(sim: FcSimulation, ship: FcLiveShip, most: float) -> void:
	if ship.intent.turn != FcIntent.Turn.NONE:
		super(sim, ship, most)
		return
	var target := sim.world.actor(ship.target)
	var way := target.position - ship.position if target else wish(ship)
	if target and target.disabled and way.length() < ship.reach + target.reach:
		var off := turn_between(ship.heading, target.heading)       # in line with a hulk, or it could not be boarded
		swing(ship, target.heading if absf(off) <= 90.0 else target.heading + 180.0, most)
	elif way:
		swing(ship, bearing(way), most)
	else:
		_spin(ship, 0.0)


func thrust(_sim: FcSimulation, ship: FcLiveShip, push: float, top: float) -> void:
	var way := wish(ship)
	var burns := ship.intent.afterburner and way and _light_burner(ship)
	ship.engines = way.length()
	if way or ship.is_player and ship.held_for <= 0.0:      # who lets go in a tractor beam is drawn along
		var fastest := top * (ship.rules.burner_cap if burns else 1.0) * ship.intent.pace
		ship.velocity = ship.velocity.move_toward(way * fastest, _force(ship, push) * (ship.rules.burner_push if burns else 1.0))


## Returns how much a ship can change its velocity in a step, in units per tick. While a tractor
## beam holds it, [member grip] does not count.
func _force(ship: FcLiveShip, push: float) -> float:
	return push * STEP * (1.0 if ship.held_for > 0.0 else grip)


## Does nothing. [method thrust] already slows a ship down to the speed that its pilot wants.
func cap_speed(_rules: FcCampaignRules, _ship: FcLiveShip) -> void:
	pass


func brake(_rules: FcCampaignRules, ship: FcLiveShip, push: float, _top: float, _turn: float) -> void:
	ship.engines = 0.5 if ship.velocity else 0.0
	ship.velocity = ship.velocity.move_toward(Vector2.ZERO, _force(ship, push))
	_spin(ship, 0.0)
