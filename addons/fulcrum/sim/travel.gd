class_name FcTravel
extends Object
## Jumps, arrivals, landing and gates: how ships move there, and what keeps them from it.

const STEP := FcCampaignRules.TICKS_PER_STEP
const LEAST_SPIN := 28.0            ## Shortest time a jump takes, in ticks.
## Shortest time a ship takes through a gate from bow to stern, in ticks.
const LEAST_PASS := 10.0


## Carries out the player's commands to jump and to land. If a jump is not possible, the player gets
## a message once.
static func obey(sim: FcSimulation, ship: FcLiveShip) -> void:
	var intent := ship.intent
	if intent.jump and ship.jump_time < 0.0 and sim.is_new_wish(&"jump"):
		var refusal := sim.jump_refusal()
		if refusal:
			sim.say(refusal)
		else:
			var here := sim.world.system.map_position
			var there: FcSystemRecord = sim.world.campaign.find(FcRecord.SYSTEM, sim.host.route()[0])
			begin_jump(sim, ship, FcFlight.bearing(there.map_position - here))
	# A ship cleared to land sets down once it is close and slow. FlightUi says what is missing.
	if intent.land_at and ship.jump_time < 0.0 and sim.landing_refusal(intent.land_at).is_empty():
		sim.end_visit(FcSimEvent.Kind.LANDED, intent.land_at)


## Returns why the player's ship cannot jump now, or an empty string. The text is shown to the
## player.
static func jump_refusal(sim: FcSimulation, ship: FcLiveShip) -> String:
	if sim.host.route().is_empty():
		return "No course is set."
	if ship.disabled or ship.dying > 0.0:
		return "Your ship is disabled."
	if ship.fuel < sim.rules.jump_fuel:
		return "Not enough fuel to jump."
	if sim.rules.jump_tank and ship.record.fuel < sim.rules.jump_fuel:
		return "Your ship's tank is too small for a jump."
	if ship.is_held():
		return "A tractor beam holds your ship."
	if ship.position.length() < jump_edge(sim, ship):
		return "Too close to the centre of the system to jump."
	return ""


## Returns the distance from the middle of the system at which a ship can jump, in units. It is 0 if
## the system has only gates.
static func jump_edge(sim: FcSimulation, ship: FcLiveShip) -> float:
	for body in sim.stellars:
		if body.record.gate == FcStellarRecord.Gate.NONE:
			return sim.world.system.jump_from + ship.figures.jump_distance
	return 0.0


## Returns why a ship cannot land on any stellar, or an empty string. Distance and speed are not
## checked.
static func cannot_land(ship: FcLiveShip) -> String:
	if ship.disabled or ship.dying > 0.0:
		return "Your ship is disabled."
	if ship.jump_time >= 0.0 or ship.passage:
		return "You are leaving the system."
	if ship.hidden:
		return "You cannot land while cloaked."
	return ""


## Returns why a ship cannot land on this stellar now, or an empty string.
static func landing_refusal(sim: FcSimulation, ship: FcLiveShip, stellar: StringName) -> String:
	var body := sim.stellar(stellar)
	if not body:
		return "There is nothing here by that name."
	var refusal := cannot_land(ship)
	if refusal:
		return refusal
	if not body.nearest_spot(ship.position).holds(ship.position):
		return "You are too far away to land."
	if ship.space and not ship.space.is_near(0.0, body.nearest_spot(ship.position).reach):
		return "You are too far away to land."
	if landing_pace(ship) > 1.0:
		return "You are moving too fast to land."
	return ""


## Returns the speed of a ship as a share of the highest speed for landing.
static func landing_pace(ship: FcLiveShip) -> float:
	var most := maxf(absf(ship.velocity.x), absf(ship.velocity.y))
	return (maxf(most, absf(ship.space.climb)) if ship.space else most) / ship.rules.landing_speed


## Sends an AI ship through the gate that it wants to land on, once it is close and slow enough.
## Does nothing at other stellars.
static func enter_gate(sim: FcSimulation, ship: FcLiveShip) -> void:
	var body := sim.stellar(ship.intent.land_at)
	if body and body.record.gate != FcStellarRecord.Gate.NONE and body.nearest_spot(ship.position).holds(ship.position) and landing_pace(ship) <= 1.0 \
			and not (ship.space and not ship.space.is_near(0.0, body.nearest_spot(ship.position).reach)) and not go_in(sim, ship, body):
		_leave(sim, ship)


## Starts the way of a ship into a gate. Returns [code]false[/code] if gates are instant; see
## [member FcCampaignRules.gate_pace].
static func go_in(sim: FcSimulation, ship: FcLiveShip, body: FcStellarBody) -> bool:
	var way := _passage(sim, ship, body, false)
	if way:
		way.from = ship.position
	return way != null


## Starts the way of a ship out of a gate. It stays hidden until its bow is at the mouth. Does
## nothing if gates are instant or [param body] is [code]null[/code].
static func come_out(sim: FcSimulation, ship: FcLiveShip, body: FcStellarBody) -> void:
	var way := _passage(sim, ship, body, true) if body else null
	if way:
		way.speed = minf(ship.velocity.length(), ship.top_speed)
		ship.velocity = Vector2.ZERO
		ship.hidden = true
		ship.appear_at(body.position, ship.heading)


## Creates the passage of a ship and emits [constant FcSimEvent.GATE_OPENS] if the gate was not
## open. AI ships wait for each other, the player's ship never waits. Returns [code]null[/code] if
## gates are instant.
static func _passage(sim: FcSimulation, ship: FcLiveShip, body: FcStellarBody, comes_out: bool) -> FcPassage:
	var rules := sim.rules
	if rules.gate_pace <= 0.0:
		return null
	var now := sim.world.step * STEP
	var way := FcPassage.new()
	way.gate = body.record.id
	way.middle = body.position
	way.comes_out = comes_out
	way.takes = maxf(ship.width / rules.gate_pace, LEAST_PASS)
	way.nears = maxf(rules.gate_rests if comes_out else rules.gate_dive + ship.width * rules.gate_dive_length, STEP)
	if not ship.is_player:
		way.waits = maxf(body.busy_until - now if body.busy_until > now else rules.gate_opens - way.nears, 0.0)
	if body.busy_until <= now:
		var event := sim.world.emit(FcSimEvent.Kind.GATE_OPENS, body.position)
		event.actor = ship.id
		event.record = body.record.id
	body.busy_until = now + way.meets() + way.takes
	ship.passage = way
	return way


## Moves a ship along its passage by one step; its pilot has no control. On the way in, it moves to
## the middle of the gate. On the way out, it gains speed as it comes through.
static func pass_gate(sim: FcSimulation, ship: FcLiveShip) -> void:
	var way := ship.passage
	way.time += STEP
	var share := way.share()
	if way.comes_out:
		ship.velocity = ship.nose() * way.speed * smoothstep(0.0, 1.0, share)
		ship.position += ship.velocity * STEP
		ship.hidden = share <= 0.0 or ship.cloak > 0.5
		if share >= 1.0:
			ship.glide = way.speed
			ship.passage = null
			ship.passes_until = sim.world.step + FcCollisionPair.PASSES       # those before and behind it have the same way
		return
	var was := ship.position
	ship.position = way.from.lerp(way.middle, smoothstep(way.waits, way.meets(), way.time))
	ship.velocity = (ship.position - was) / STEP
	if share < 1.0:
		return
	ship.hidden = true
	if not ship.is_player:
		_leave(sim, ship)
	elif way.time >= way.meets() + way.takes + sim.rules.gate_rests:
		sim.end_visit(FcSimEvent.Kind.GATE_PASSED, way.gate)


## Starts a jump toward a heading in degrees. The player's ship first slows down. Does nothing for a
## ship that is jumping already, disabled or breaking up.
static func begin_jump(sim: FcSimulation, ship: FcLiveShip, toward: float) -> void:
	if ship.jump_time >= 0.0 or ship.disabled or ship.dying > 0.0:
		return
	ship.jump_bearing = wrapf(roundf(toward), 0.0, 360.0)
	ship.jump_time = 0.0
	ship.jump_braking = ship.is_player
	ship.jump_waits = -1.0
	ship.jump_hops = clampi(ship.figures.multi_jump, 1, sim.host.route().size()) if ship.is_player else 0
	ship.burning = false
	if sim.hulls and ship.is_player and sim.host.route():
		sim.hulls.prepare(sim.host.route()[ship.jump_hops - 1])
	if not ship.jump_braking:
		_announce(sim, ship)


## Returns [code]true[/code] if the ship can start a jump without slowing down, by the tag
## [code]quick_jump[/code].
static func _jumps_moving(ship: FcLiveShip) -> bool:
	return ship.record.has(&"quick_jump") or ship.figures.has(&"quick_jump")


static func _announce(sim: FcSimulation, ship: FcLiveShip) -> void:
	var event := sim.world.emit(FcSimEvent.Kind.JUMP_STARTED, ship.position)
	event.actor = ship.id
	if ship.is_player:
		event.record = sim.host.route()[0]
		event.amount = maxf(ship.rules.jump_lasts / ship.jump_pace / 60.0, LEAST_SPIN / 30.0)


## Moves a jumping ship by one step: it turns onto its course, accelerates and leaves the system. A
## ship that jumps with the player follows the timing of the player's ship.
static func fly_jump(sim: FcSimulation, ship: FcLiveShip) -> void:
	var rules := ship.rules
	var pace := ship.jump_pace
	var wait := rules.jump_holds
	var follows := ship.leader == sim.world.player and not ship.is_player
	var stopped := ship.disabled
	if follows:
		# The group leaves as one: its members keep their leader's clock and stay
		# in the world until the leader is gone.
		var lead := sim.world.player_ship() as FcLiveShip
		stopped = stopped or not lead or lead.jump_time < 0.0
		if not stopped:
			ship.jump_time = -STEP if lead.jump_braking else lead.jump_time - STEP
			pace = lead.jump_pace
			wait = rules.jump_holds_followers
	if stopped:
		_collapse(ship, _ramp(rules, pace, ship.jump_time, wait))
		return
	var turn := maxf(ship.turn_rate, ship.turn_share)
	if ship.jump_braking:
		_slow_down(sim, ship, turn)
		return

	ship.jump_time += STEP
	if not ship.is_player:
		ship.velocity *= rules.jump_settles_others
	elif not _jumps_moving(ship):
		ship.velocity *= rules.jump_settles
	FcFlight.swing(ship, ship.jump_bearing, turn)
	if ship.inertialess:
		FcFlight.bend(ship, ship.thrust * FcFlight.left_of(ship).x)
	var is_on_its_way := absf(FcFlight.turn_between(ship.heading, ship.jump_bearing)) \
			<= (maxf(turn, rules.jump_aligned) if ship.is_player else turn * rules.loop_ticks)
	if not is_on_its_way and not ship.is_player and not follows:
		ship.jump_time = 0.0        # other pilots' drives begin once they point where they go
	var ramp := _ramp(rules, pace, ship.jump_time, wait)
	if ramp > 0.0 and is_on_its_way:
		ship.position += ship.nose() * minf(ramp, rules.jump_fastest) * STEP
	ship.position += ship.velocity * STEP

	var sixtieths := ship.jump_time * 2.0
	if ship.is_player:
		if sixtieths >= rules.jump_lasts / pace and ship.jump_time >= LEAST_SPIN:
			sim.end_visit(FcSimEvent.Kind.JUMPED, sim.host.route()[ship.jump_hops - 1])
	elif sixtieths >= rules.jump_spin_up / pace and not follows:
		_leave(sim, ship)


## Returns the speed that the jump drive adds, in units per tick. Negative until the drive starts to
## move the ship.
static func _ramp(rules: FcCampaignRules, pace: float, time: float, wait: float) -> float:
	return time * 2.0 * pace / rules.jump_ramp_divisor - wait / pace


## Returns the ticks that the jump drive waits for a ship that turns slowly because of its class. It
## does not wait for the time the ship would need without the class.
static func _late_by(rules: FcCampaignRules, ship: FcLiveShip, turn: float) -> float:
	var off := absf(FcFlight.turn_between(ship.heading, ship.jump_bearing)) - rules.jump_aligned
	if off <= 0.0 or rules.jump_lines_up <= 0.0:
		return 0.0
	var in_time := rules.jump_lasts / ship.jump_pace * 0.5 * rules.jump_lines_up
	return maxf(off / turn + ship.turn_time - maxf(off / turn * ship.turn_share, in_time), 0.0)


static func _slow_down(sim: FcSimulation, ship: FcLiveShip, turn: float) -> void:
	var rules := ship.rules
	if absf(ship.velocity.x) < rules.jump_stopped and absf(ship.velocity.y) < rules.jump_stopped or _jumps_moving(ship):
		if ship.jump_waits < 0.0:
			ship.jump_waits = _late_by(rules, ship, turn)
		ship.jump_waits -= STEP
		if ship.jump_waits <= 0.0:
			ship.jump_braking = false
			_announce(sim, ship)
			return
		FcFlight.swing(ship, ship.jump_bearing, turn)
		ship.velocity *= 1.0 if _jumps_moving(ship) else rules.jump_settles
		ship.position += ship.velocity * STEP
		return
	var push := ship.thrust * FcFlight.left_of(ship).x
	if ship.inertialess:
		ship.glide = maxf(ship.glide - push * STEP, 0.0)
		FcFlight.bend(ship, push)
	else:
		var back := FcFlight.bearing(-ship.velocity)
		FcFlight.swing(ship, back, turn)
		ship.velocity *= rules.jump_brakes
		if absf(FcFlight.turn_between(ship.heading, back)) <= maxf(turn + 1.0, 20.0):
			ship.engines = 1.0
			ship.velocity = FcFlight.accelerate(ship.velocity, ship.nose(), push * STEP, ship.top_speed)
	ship.position += ship.velocity * STEP


## Ends the jump of a ship that was disabled or lost its leader. It keeps the speed it had gained,
## up to its top speed.
static func _collapse(ship: FcLiveShip, ramp: float) -> void:
	if ramp > 0.0 and not ship.jump_braking:
		ship.velocity = ship.nose() * minf(ramp, ship.top_speed)
	ship.jump_time = -1.0
	ship.jump_braking = false


static func _leave(sim: FcSimulation, ship: FcLiveShip) -> void:
	var event := sim.world.emit(FcSimEvent.Kind.SHIP_LEFT, ship.position)
	event.actor = ship.id
	ship.gone = true


## Places the player's ship at the start of a visit, depending on how it arrives. [param from] is
## the system, gate or stellar it comes from, and [param spot] the index of the landing place at
## which it takes off.
static func arrive(sim: FcSimulation, ship: FcLiveShip, how: FcSimulation.Arrival, from: StringName, spot: int) -> void:
	var campaign := sim.world.campaign
	var was_jumping := ship.jump_time >= 0.0
	ship.jump_time = -1.0
	ship.jump_braking = false
	ship.burning = false
	ship.cap = ship.top_speed
	ship.velocity = Vector2.ZERO
	var where := Vector2.ZERO
	var facing := float(sim.world.random.below(360))
	match how:
		FcSimulation.Arrival.JUMPED:
			var origin: FcSystemRecord = campaign.find(FcRecord.SYSTEM, from)
			if origin:
				facing = FcFlight.bearing(sim.world.system.map_position - origin.map_position)
			where = FcBody.direction(facing) * -(sim.world.system.jump_from + sim.rules.jump_arrives)
			facing = ship.heading if was_jumping else facing        # not quite there, if it turns too slowly
			ship.velocity = FcBody.direction(facing) * ship.top_speed
		FcSimulation.Arrival.GATE:
			var gate := sim.stellar(from)
			if gate:
				where = gate.position
				if gate.record.gate_angle >= 0.0:
					facing = gate.record.gate_angle
			ship.velocity = FcBody.direction(facing) * ship.top_speed * 0.5
			ship.heading = facing
			come_out(sim, ship, gate)
		FcSimulation.Arrival.LAUNCHED:
			var port := sim.stellar(from)
			var record: FcStellarRecord = campaign.find(FcRecord.STELLAR, from)
			if port:
				where = port.spots[mini(spot, port.spots.size() - 1)].at
			elif record:                # moved to another system while in port, to the same place there
				where = record.position
			ship.shield = ship.max_shield
			ship.armor = ship.max_armor
			ship.ion = 0.0
			ship.armor_pause = 0.0
			ship.bomb_time = -1.0
			var event := sim.world.emit(FcSimEvent.Kind.LAUNCHED, where)
			event.actor = ship.id
			event.record = from
	if how == FcSimulation.Arrival.JUMPED or how == FcSimulation.Arrival.GATE:
		var event := sim.world.emit(FcSimEvent.Kind.CAME_IN, where)
		event.actor = ship.id
		event.record = from if how == FcSimulation.Arrival.GATE else &""
	ship.glide = ship.velocity.length()
	ship.appear_at(where, facing)
