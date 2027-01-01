class_name FcFlight
extends FcMovement
## The movement [code]arcade[/code], and the base class of most others. A ship turns, thrusts along
## its nose up to its top speed, and drifts in between.
##
## To make a movement of your own, extend this class and override what is different:[br]
## - [method thrust] and [method cap_speed]: how a ship gains and loses speed.[br]
## - [method steer]: where its nose turns.[br]
## - [method brake]: how it stops.[br]
## - [method drive]: all of this together. Call [method slow_arrival] in it while [member FcShipState.slows] is set.[br]
## Gates, gravity, tractor beams, jumps and disabled ships work the same for every movement.

const STEP := FcCampaignRules.TICKS_PER_STEP ## Ticks in one step.
## Speed difference on each axis up to which a ship takes over the speed of its leader in formation,
## in units per tick.
const MATCHED := 0.525
## Speed at which a ship slides to its place in the formation, as a multiple of its thrust.
const SLIDE := 10.0
## Distance in units from its place in the formation within which a ship stays where it is.
const DEAD_ZONE := 8.0
## Speed in units per tick below which a braking ship uses only half its thrust.
const BRAKE_SLOW := 1.75
## Speed in units per tick below which a braking ship stands still.
const BRAKE_STOP := 0.35
## Force that turns a ship back at the edge of the system, as a multiple of its thrust.
const EDGE_PUSH := 2.0
## Distance in units beyond the edge of the system that a ship can reach at most.
const EDGE_WALL := 256.0


## Returns the heading of a direction, in degrees clockwise from up, 0 to 360.
static func bearing(way: Vector2) -> float:
	return wrapf(rad_to_deg(Vector2.UP.angle_to(way)), 0.0, 360.0)


## Returns the shortest turn from one heading to another, -180 to 180 degrees.
static func turn_between(from: float, to: float) -> float:
	return wrapf(to - from, -180.0, 180.0)


## Turns a body toward the heading [param wanted] by at most [param most] degrees.
static func face(body: FcBody, wanted: float, most: float) -> void:
	body.heading = wrapf(body.heading + clampf(turn_between(body.heading, wanted), -most, most), 0.0, 360.0)


## Returns [param velocity] with [param amount] added in the direction [param way], up to
## [param limit]. The limit applies to each axis separately. Speed that is already above it stays,
## so ships drift.
static func accelerate(velocity: Vector2, way: Vector2, amount: float, limit: float) -> Vector2:
	var most := way * limit
	var add := way * amount
	if add.x > 0.0:
		if velocity.x < most.x:
			velocity.x = minf(velocity.x + add.x, most.x)
	elif velocity.x > most.x:
		velocity.x = maxf(velocity.x + add.x, most.x)
	if add.y > 0.0:
		if velocity.y < most.y:
			velocity.y = minf(velocity.y + add.y, most.y)
	elif velocity.y > most.y:
		velocity.y = maxf(velocity.y + add.y, most.y)
	return velocity


## Returns the share of its thrust and turn rate that a ship loses to ionization.
static func ion_share(ship: FcLiveShip) -> float:
	if ship.ion <= 0.0:
		return 0.0
	var capacity := FcFitting.ion_capacity(ship)
	return minf(ship.rules.ion_most, ship.ion / capacity) if capacity > 0.0 else 0.0


## Returns the shares of its thrust (x) and its turn rate (y) that ionization and a tractor beam
## leave a ship.
static func left_of(ship: FcLiveShip) -> Vector2:
	var ways := ship.rules.physics
	return (1.0 - ion_share(ship)) * Vector2(ways.thrust_left(ship), ways.speed_left(ship))


## Returns the turn rate of a ship in degrees per tick when a tractor beam leaves it the share
## [param hold] and ionization takes the share [param ionized].
static func turn_with(ship: FcLiveShip, hold: float, ionized: float) -> float:
	var whole := ship.is_player and ship.rules.whole_degrees
	var turn := ship.file_turn * hold
	if whole and turn > 0.0 or ship.record.turn_rate >= 1.0:
		turn = maxf(turn, 1.0)
	turn *= 1.0 - ionized
	return (floorf(turn + 0.0001) if whole else turn) * ship.turn_share


## Sets [member FcLiveShip.inertialess] and [member FcLiveShip.is_direct] from the tags and outfits
## of a ship.
func fit(ship: FcLiveShip) -> void:
	ship.inertialess = ship.record.has(&"inertialess") or ship.figures.has(&"inertialess")
	ship.is_direct = ship.inertialess


## Moves ships by one step: through gates and jumps, as wrecks, or with [method drive]. Gravity and
## tractor beams apply here too.
func move(sim: FcSimulation, ships: Array[FcLiveShip]) -> void:
	for ship in ships:
		sim.carry_out(ship)
		ship.engines = 0.0
		if ship.passage and not ship.passage.is_in_the_mouth() and (ship.disabled or ship.dying > 0.0):
			ship.passage = null         # it falls out of it and stays, as out of a jump
		if ship.passage and ship.dying <= 0.0:
			FcTravel.pass_gate(sim, ship)
		else:
			if not sim.wells.is_empty():
				_fall(sim, ship)
			if ship.dying > 0.0:
				_spin(ship, ship.spin)      # nobody is at the helm
				ship.position += ship.velocity * STEP
			else:
				if ship.held_for > 0.0:
					ship.rules.physics.draw(sim, ship)
				if ship.jump_time >= 0.0:
					FcTravel.fly_jump(sim, ship)
				elif ship.disabled:
					_hang(sim, ship)
				else:
					drive(sim, ship)
					if sim.rules.world_edge > 0.0:
						_turn_back(ship, sim.rules.world_edge)
		FcCondition.recover(ship)


## Lets a disabled ship drift, slower and slower.
func _hang(sim: FcSimulation, ship: FcLiveShip) -> void:
	ship.burning = false
	var keeps := ship.rules.crippled_glide if ship.is_player and ship.inertialess else ship.rules.crippled_drift
	ship.velocity *= keeps
	ship.glide *= keeps
	if ship.intent.turn == FcIntent.Turn.FACE_TARGET:
		steer(sim, ship, ship.turn_rate)
	else:
		_spin(ship, 0.0)
	ship.position += ship.velocity * STEP


## Flies one ship for one step, as its intent asks. Not called while the ship is disabled, jumping
## or in a gate.
func drive(sim: FcSimulation, ship: FcLiveShip) -> void:
	var rules := ship.rules
	var intent := ship.intent
	var ways := rules.physics
	var hold := ways.speed_left(ship)
	var ionized := ion_share(ship)
	var top := ship.top_speed * hold
	var push := ship.thrust * ((1.0 - ionized) * Vector2(ways.thrust_left(ship), hold)).x      # as in left_of, to the last digit
	# A burner alone leaves the player's ship as sluggish as one that coasts.
	var works := intent.thrust > 0.0 or intent.afterburner and not ship.is_player
	var turn := turn_with(ship, hold, 0.0 if works else ionized)

	if top <= 0.0 and push <= 0.0:
		steer(sim, ship, turn)
		ship.velocity = Vector2.ZERO
		ship.burning = false
		return
	if intent.brake:
		ship.burning = false
		ship.glide = 0.0
		brake(rules, ship, push, top, turn)
		if intent.calls:
			ship.velocity *= rules.call_keeps
	else:
		steer(sim, ship, turn)
		if intent.drift.is_finite():
			var most := push * intent.thrust * STEP
			ship.velocity += (intent.drift - ship.velocity).clamp(Vector2.ONE * -most, Vector2.ONE * most)
			ship.glide = ship.velocity.length()
		elif not (intent.station >= 0 and _keep_station(sim, ship, push)):
			if ship.cap != top:     # multiplied in this order, for in another the last digit is another
				ship.cap = maxf(top, ship.cap - push * rules.burner_fall * (STEP / rules.loop_ticks))
			thrust(sim, ship, push, top)
		if intent.settle:
			var keeps := rules.stand_keeps
			ship.velocity *= keeps
			ship.glide *= keeps

	if ship.slows:
		slow_arrival(rules, ship)
	else:
		cap_speed(rules, ship)
	if ship.burning and ship.is_player and not ship.inertialess:
		burn(rules, ship, push, top)
	if ionized > 0.0:
		var slow := Vector2.ONE * (1.0 - ionized) * top
		var less := Vector2.ONE * rules.ion_slows * STEP
		ship.velocity -= (ship.velocity - ship.velocity.clamp(-slow, slow)).clamp(-less, less)
	ship.position += ship.velocity * STEP


## Limits the speed of a ship. Called every step after the thrust. The player's ship is held to its
## top speed. An AI ship that is faster slows down gradually, or not at all with the rule
## [member FcCampaignRules.each_axis].
func cap_speed(rules: FcCampaignRules, ship: FcLiveShip) -> void:
	if ship.is_player and rules.each_axis:
		ship.velocity = ship.velocity.clamp(Vector2.ONE * -ship.cap, Vector2.ONE * ship.cap)
	elif not rules.each_axis:
		var speed := ship.velocity.length()
		if speed > ship.cap:
			ship.velocity *= (ship.cap if ship.is_player else maxf(speed - rules.arrival_slows * STEP, ship.cap)) / speed


## Slows down a ship that has arrived faster than its top speed. Call it every step while
## [member FcShipState.slows] is [code]true[/code].
static func slow_arrival(rules: FcCampaignRules, ship: FcLiveShip) -> void:
	if ship.inertialess:
		ship.glide = maxf(ship.glide - rules.arrival_slows * STEP, ship.cap)
		ship.slows = ship.glide > ship.cap
		ship.velocity *= 1.0 if ship.slows else 0.0        # it stops, and sets out from there
		return
	var speed := ship.velocity.length()
	ship.slows = speed > ship.cap
	if ship.slows:
		var left := maxf(speed - rules.arrival_slows * STEP, ship.cap)
		ship.velocity *= left / speed
		# It is over then. For `arcade` that hangs on how the speed rounds, as ever: a ship may be slowed again when it is blown past
		# its best. One that moves otherwise may be faster by its own engines, and would be held back for good.
		ship.slows = left > ship.cap or ship.rules.movement.get_script() == FcFlight


## Applies the afterburner of the player's ship. It pushes the ship even without thrust.
func burn(rules: FcCampaignRules, ship: FcLiveShip, push: float, top: float) -> void:
	var nose := ship.nose()
	var most := nose * top * rules.burner_cap
	var add := nose * push * rules.burner_push * (STEP / rules.loop_ticks)
	for axis in 2:
		if ship.velocity[axis] < most[axis] if add[axis] > 0.0 else ship.velocity[axis] > most[axis]:
			ship.velocity[axis] += add[axis]
		else:
			ship.velocity[axis] *= rules.burner_keeps


## Turns a ship as [member FcIntent.turn] asks, by at most [param most] degrees per tick.
func steer(sim: FcSimulation, ship: FcLiveShip, most: float) -> void:
	match ship.intent.turn:
		FcIntent.Turn.LEFT:
			_spin(ship, -most)
			return
		FcIntent.Turn.RIGHT:
			_spin(ship, most)
			return
		FcIntent.Turn.HEADING:
			swing(ship, ship.intent.heading, most)
			return
		FcIntent.Turn.REVERSE:
			# Without inertia there is nothing to turn against; the same key slows the ship.
			if not ship.inertialess and (absf(ship.velocity.x) > 0.05 or absf(ship.velocity.y) > 0.05):
				swing(ship, bearing(-ship.velocity), most)
				return
		FcIntent.Turn.FACE_TARGET:
			var target := sim.world.actor(ship.target)
			if target:
				swing(ship, bearing(target.position - ship.position), most)
				return
	_spin(ship, 0.0)


## Turns a ship toward the heading [param wanted] and stops it there, by at most [param most]
## degrees per tick. A ship with a [member FcActor.turn_time] gathers and loses its turn gradually.
static func swing(ship: FcLiveShip, wanted: float, most: float) -> void:
	var off := turn_between(ship.heading, wanted)
	if ship.turn_time <= 0.0:
		ship.spin = 0.0
		face(ship, wanted, most * STEP)
		return
	var gain := ship.turn_rate / ship.turn_time
	# With the turn it has, going on past half way round may be sooner than coming back.
	if off * ship.spin < 0.0 and 360.0 - absf(off) < absf(off) + ship.spin * ship.spin / gain:
		off -= 360.0 * signf(off)
	var stops := gain * (sqrt(STEP * STEP * 0.25 + 2.0 * absf(off) / gain) - STEP * 0.5)
	_spin(ship, signf(off) * minf(minf(most, stops), absf(off) / STEP))


## Brings the turn rate of a ship closer to [param rate], in degrees per tick, as fast as its turn
## time allows.
static func _spin(ship: FcLiveShip, rate: float) -> void:
	ship.spin = rate if ship.turn_time <= 0.0 else move_toward(ship.spin, rate, ship.turn_rate / ship.turn_time * STEP)
	ship.heading = wrapf(ship.heading + ship.spin * STEP, 0.0, 360.0)


## Accelerates a ship as its intent asks. [param push] is the speed it can gain per tick,
## [param top] its top speed.
func thrust(sim: FcSimulation, ship: FcLiveShip, push: float, top: float) -> void:
	var rules := ship.rules
	var intent := ship.intent
	ship.burning = intent.afterburner and _light_burner(ship)
	var limit := top * intent.pace
	if ship.burning and (sim.wells.is_empty() or not ship.is_player):
		limit = top * rules.burner_cap
		ship.cap = limit
	ship.engines = 1.0 if ship.burning else clampf(intent.thrust, 0.0, 1.0)
	var amount := push * STEP * (rules.burner_push if ship.burning and not ship.is_player else clampf(intent.thrust, 0.0, 1.5))
	if ship.inertialess:
		if intent.turn == FcIntent.Turn.REVERSE:
			amount = -push * STEP
		if ship.burning and ship.is_player:
			amount += push * rules.burner_push * (STEP / rules.loop_ticks)
		var most := ship.cap if ship.is_player or not (rules.each_axis or ship.slows) else maxf(limit, ship.glide)
		ship.glide = clampf(ship.glide + amount, 0.0, limit if amount > 0.0 and not ship.is_player else most)
		bend(ship, push)
	elif amount > 0.0:
		ship.velocity = accelerate(ship.velocity, ship.nose(), amount, limit)


## Turns the motion of a ship without inertia toward its nose. [param push] is the speed it can gain
## per tick.
static func bend(ship: FcLiveShip, push: float) -> void:
	var wanted := ship.nose() * ship.glide
	var most := 4.0 * push * STEP
	ship.velocity.x = move_toward(ship.velocity.x, wanted.x, most)
	ship.velocity.y = move_toward(ship.velocity.y, wanted.y, most)


## Uses fuel for the afterburner of the player's ship. Returns [code]false[/code] if it has none, or
## too little fuel. AI ships need no fuel.
static func _light_burner(ship: FcLiveShip) -> bool:
	if not ship.is_player:
		return true
	var cost := ship.figures.afterburner
	if cost < 0.0 or ship.fuel <= 0.0 or ship.fuel < cost:
		return false
	ship.fuel -= cost * STEP
	return true


## Stops a ship: turns it against its motion and thrusts until it stands still. [param turn] is its
## turn rate in degrees per tick.
func brake(rules: FcCampaignRules, ship: FcLiveShip, push: float, top: float, turn: float) -> void:
	var speed := ship.velocity.length()
	if speed < BRAKE_STOP:
		ship.velocity = Vector2.ZERO
		_spin(ship, 0.0)
		return
	var back := bearing(-ship.velocity)
	swing(ship, back, turn)
	if absf(turn_between(ship.heading, back)) <= turn + 1.0:
		ship.engines = 0.5 if speed < BRAKE_SLOW else 1.0
		ship.velocity = accelerate(ship.velocity, ship.nose(), push * STEP * ship.engines, top)
	if speed < BRAKE_SLOW:
		ship.velocity *= rules.brake_keeps


## Moves a ship with its leader and slides it to its place in the formation. Returns
## [code]false[/code] if their speeds still differ too much.
static func _keep_station(sim: FcSimulation, ship: FcLiveShip, push: float) -> bool:
	var leader := sim.world.actor(ship.intent.station)
	if not leader:
		return false
	var off := leader.velocity - ship.velocity
	if absf(off.x) > MATCHED or absf(off.y) > MATCHED:
		return false
	ship.burning = false
	ship.velocity = leader.velocity
	ship.glide = ship.velocity.length()
	ship.cap = maxf(ship.cap, ship.glide)
	var gap := ship.intent.station_at - ship.position
	var distance := gap.length()
	if distance > (1.0 if ship.intent.slide > 0.0 else DEAD_ZONE):
		var pace := ship.intent.slide if ship.intent.slide > 0.0 else SLIDE * push
		ship.position += gap * (minf(pace * STEP, distance) / distance)
	return true


static func _fall(sim: FcSimulation, ship: FcLiveShip) -> void:
	var record := ship.record
	if record.has(&"ignores_gravity") or record.has(&"ignores_deadly") \
			or ship.inertialess or ship.figures.has(&"gravity_proof"):
		return
	for well in sim.wells:
		var gap := well.position - ship.position
		var pull := well.record.gravity / maxf(gap.length_squared() / 10000.0, ship.rules.gravity_near)
		ship.velocity += gap.normalized() * pull * STEP


## Pushes a ship in the direction [param way], or pulls it with a negative [param push]. Heavy ships
## move less, and none goes beyond [member FcActor.blown_to].
##
## With [param is_blow] and the rule [member FcCampaignRules.each_axis], the ship also loses speed
## above [member FcLiveShip.cut_to].
static func shove(ship: FcLiveShip, way: Vector2, push: float, is_blow := false) -> void:
	if ship.record.mass > 0 and ship.jump_time < 0.0 and not ship.record.has(&"planet_class"):
		ship.velocity = accelerate(ship.velocity, way.normalized() * signf(push), absf(push) / ship.record.mass, ship.blown_to)
		# Where each axis has its own limit, a blow also takes off any speed above it. The player keeps the speed of
		# a lit afterburner, and AI ships keep what is left of their speed after a jump.
		if is_blow and ship.rules.each_axis and (ship.is_player or not ship.slows):
			var most := Vector2.ONE * (ship.cap if ship.is_player and ship.burning else ship.cut_to)
			ship.velocity = ship.velocity.clamp(-most, most)


static func _turn_back(ship: FcLiveShip, edge: float) -> void:
	if absf(ship.position.x) > edge or absf(ship.position.y) > edge:
		var home := -ship.position.normalized()
		ship.velocity = accelerate(ship.velocity, home, ship.thrust * EDGE_PUSH * STEP, ship.top_speed * 0.1)
		ship.position = ship.position.clampf(-edge - EDGE_WALL, edge + EDGE_WALL)
