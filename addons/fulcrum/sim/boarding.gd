class_name FcBoarding
extends Object
## Checks whether a ship can board another one, and reports that it does. What boarding leads to is
## up to the game; see [method FcSimHost.on_player_boards].


## Returns why [param ship] cannot board [param other] now, or an empty string. The text is shown to
## the player.
static func refusal(sim: FcSimulation, ship: FcLiveShip, other: FcLiveShip) -> String:
	if not other or other == ship:
		return "Choose a ship to board first."
	if ship.disabled or ship.dying > 0.0:
		return "Your ship is disabled."
	if not other.disabled or other.dying > 0.0:
		return "That ship is not disabled."
	if other.is_away():
		return "That ship is going through the gate."
	if other.boarded and ship.is_player:         # other pilots mark it theirs as they come alongside
		return "That ship has already been boarded."
	# Somebody may be sent for a ship that has no crew.
	if other.record.crew < 1 and not other.is_objective:
		return "There is nobody aboard, and no way in."
	if ship.hidden:
		return "You cannot board while cloaked."
	var gap := (ship.position - other.position).abs()
	if maxf(gap.x, gap.y) > other.width * 0.5 or ship.space and FcInSpace.apart(ship, other).x > other.width * 0.5:
		return "You are too far away to board."
	var drift := (ship.velocity - other.velocity).abs()
	if maxf(drift.x, drift.y) > sim.rules.board_speed or ship.space and FcInSpace.apart(ship, other).y > sim.rules.board_speed:
		return "You are moving too fast to board."
	var off := absf(FcFlight.turn_between(ship.heading, other.heading))
	if minf(off, 180.0 - off) > sim.rules.board_angle:
		return "Line up with the ship before boarding."
	return ""


## Boards a ship. Call [method refusal] first.
static func go_aboard(sim: FcSimulation, ship: FcLiveShip, other: FcLiveShip) -> void:
	if ship.is_player and ship.is_own and sim.host.on_player_boards(ship, other, sim):
		return
	other.boarded = true
	var event := sim.world.emit(FcSimEvent.Kind.SHIP_BOARDED, other.position)
	event.actor = ship.id
	event.subject = other.id
	sim.report_crime(ship.id, other, "board")
