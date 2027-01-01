class_name FcPlayerEscorts
extends Object
## Brings the player's escorts into a system, gives them orders, and keeps their condition for the
## next system.

## Distance behind their place at which escorts appear when the player arrives by a jump, in units.
const BEHIND := 890.0
const GATE_SPEED := 15.0            ## Speed of escorts that come out of a gate, in units per tick.
const SPACING := 48.0               ## Spacing of the formation on arrival, in units.


## The player's fighters that travel with the player from one system to the next.
class FcCompany:
	## The fighters that come along, each with the id of the weapon that is its bay.
	var wing: Dictionary[FcEscortState, StringName] = {}
	var lost := 0                   ## Number of fighters that were left behind.


## Places all escorts and the fighters that came along beside the player. Called at the start of a
## visit.
static func place_all(s: FcSituation) -> void:
	var player := s.world.player_ship()
	var wing := s.crossing.wing.duplicate()
	var lost := s.crossing.lost
	s.crossing.wing.clear()
	s.crossing.lost = 0
	if not player:
		return
	if lost:
		s.say("One fighter was left behind." if lost == 1 else "%d fighters were left behind." % lost, null)
	var party: Array[FcEscortState] = s.host.escorts.duplicate()
	party.append_array(wing.keys())
	var moving := player.velocity.length() > 0.1
	var gate := _gate_at(player.position, s) if moving or player.passage else null
	var taken: Array[Vector2] = [Vector2.ZERO]
	var sizes: Array[float] = [s.sim.hull_size(player)]
	for i in party.size():
		var escort := party[i]
		var spot := FcGroups.place_in_line(i, party.size() + 1) * SPACING
		var place := player.position + spot.rotated(deg_to_rad(player.heading))
		var speed := 0.0
		if gate:
			place = player.position
			speed = GATE_SPEED
		elif moving:
			place -= FcBody.direction(player.heading) * BEHIND
			speed = FcSpawner.ARRIVAL_SPEED
		var ship := s.spawner.crew(escort.ship, &"", FcShipRecord.Ai.NONE, place, player.heading, speed)
		if ship:
			sizes.append(s.sim.hull_size(ship))
			taken.append(FcGroups.make_room(spot, taken, sizes, SPACING))
			if not gate:
				ship.appear_at(place + (taken[-1] - spot).rotated(deg_to_rad(player.heading)), ship.heading)
			if not wing.has(escort):
				_link(ship, escort, s)
			elif not _fly_on(ship, escort, wing[escort], s):
				s.sim.remove(ship)
				continue
			if gate:
				s.sim.come_out(ship, gate.id)
			ship.shield = escort.shield * ship.max_shield
			ship.armor = maxf(escort.armor, 0.01) * ship.max_armor
			ship.fuel = escort.fuel * ship.max_fuel
			for bank in ship.banks:
				bank.rounds = escort.rounds.get(bank.weapon.id, bank.rounds)
			FcWeaponChoice.take_stock(ship, s.brain_of(ship), s.campaign.rules)


## Puts a fighter that came along under the player's command again, as launched from this bay.
## Returns [code]false[/code] if the bay has none left.
static func _fly_on(ship: FcShipState, wingman: FcEscortState, bay: StringName, s: FcSituation) -> bool:
	var brain := s.brain_of(ship)
	brain.fighter = true
	brain.top = s.world.player
	brain.order = wingman.order
	ship.leader = s.world.player
	return s.sim.count_out(ship, s.world.player_ship(), bay)


## Makes a ship an escort of the player. Adds [param escort] to [member FcSimHost.escorts] and
## stores the condition of the ship in it.
static func add(ship: FcShipState, escort: FcEscortState, s: FcSituation) -> void:
	escort.ship = ship.record.id
	escort.name = ship.name
	s.host.escorts.append(escort)
	if not ship.brain:
		FcSpawner.enlist(ship, FcShipRecord.Ai.NONE, s)
	_link(ship, escort, s)
	s.brain_of(ship).change(FcBrain.State.IDLE)
	write_back(ship, escort)


## Gives an order to the player's followers with this role, launched fighters included, or to all of
## them if [param role] is [code]-1[/code]. An attack order is for the target the player has
## selected now. Selecting another one later does not change it.
static func order(what: StringName, role: int, s: FcSituation) -> void:
	var mark := s.foe_of(s.world.player_actor()) if what == &"attack" and s.world.player_actor() else null
	if mark and s.with_player(mark):
		mark = null
	var told: Array[FcShipState] = []
	for each: int in FcShipRecord.Role.values():
		if role < 0 or each == role:
			s.orders[each] = what
	for escort in s.host.escorts:
		var hull: FcShipRecord = s.campaign.find(FcRecord.SHIP, escort.ship)
		if hull and (role < 0 or hull.role == role):
			escort.order = what
	for id in s.world.ships:
		var ship := s.world.ships[id]
		if ship.leader == s.world.player and ship.brain and (role < 0 or ship.record.role == role):
			var brain := s.brain_of(ship)
			if brain.order != what or mark and brain.target != mark.id:
				told.append(ship)
			brain.order = what
			brain.task = &""
			_send(ship, mark, s)
	FcChatter.answer(told, mark, s)


## Gives an order to the escorts and fighters with these ids. See [method FcNpcPilots.tell_escorts].
##
## An order to return to formation, to defend the player or to hold without a position becomes their
## standing order, [member FcBrain.order]. All others become their [member FcBrain.task], which ends
## when it is done.
static func tell(ids: Array[int], what: StringName, on: int, at: Vector2, s: FcSituation) -> void:
	var told: Array[FcShipState] = []
	for id in ids:
		var ship := s.alive(id)
		if ship and ship.leader == s.world.player and ship.brain:
			told.append(ship)
	var is_standing := what == &"formation" or what == &"defend" and on == s.world.player or what == &"hold" and not at.is_finite()
	var middle := Vector2.ZERO
	for ship in told:
		middle += s.brain_of(ship).spot / told.size()
	for ship in told:
		var brain := s.brain_of(ship)
		brain.task = &"" if is_standing else what
		brain.task_ship = on
		# As far apart as in formation, which has room for each by its size.
		brain.task_at = at + brain.spot - middle if at.is_finite() else Vector2.ZERO
		brain.braking = false
		if what == &"attack":
			_send(ship, s.foe(on), s)
		if is_standing:
			brain.order = what
			if brain.escort:
				brain.escort.order = what
	FcChatter.answer(told, s.foe(on) if what == &"attack" else null, s)


## Lets an escort attack a ship or actor that does not belong to the player's group.
static func _send(ship: FcShipState, mark: FcActor, s: FcSituation) -> void:
	if mark and not s.with_player(mark) and not ship.disabled and ship.jump_time < 0.0 and not ship.passage:
		FcStates.attack(ship, s.brain_of(ship), mark, s)


## Called when the player loses an escort or a fighter.
static func lose(ship: FcShipState, s: FcSituation) -> void:
	var brain := s.brain_of(ship)
	if brain.escort:
		s.on_escort_lost(ship, brain.escort)
	brain.escort = null
	brain.fighter = false


## Called when an escort is disabled or breaks up. With the rule
## [member FcCampaignRules.cripples_drop_out], the player loses it until it has been repaired.
static func drop_out(ship: FcShipState, s: FcSituation) -> void:
	if not s.campaign.rules.cripples_drop_out or not ship or not ship.brain or ship.leader != s.world.player or ship.is_objective:
		return
	var brain := s.brain_of(ship)
	ship.was_ours = &"escort" if brain.escort else &"bay"
	brain.was_escort = brain.escort
	lose(ship, s)
	ship.leader = -1


## Called when an escort that has dropped out is repaired, see [method drop_out]. It follows the
## player again.
static func fall_in(ship: FcShipState, s: FcSituation) -> void:
	if not ship or not ship.was_ours:
		return
	ship.shield = 0.0
	var brain := s.brain_of(ship)
	if brain.was_escort:
		brain.was_escort.order = &"formation"
		add(ship, brain.was_escort, s)
		brain.was_escort = null
	else:
		brain.fighter = true
		brain.top = s.world.player
		brain.order = s.orders.get(ship.record.role, brain.order)
		ship.leader = s.world.player
		s.sim.refit(ship)
	ship.was_ours = &""
	s.say("%s can fly again." % (ship.name if ship.name else ship.record.name), null)


## Stores the condition of all escorts at the end of a visit, and takes the player's fighters along.
##
## If the player leaves by a jump or a gate, escorts that are disabled or cannot jump are lost.
## Fighters that cannot jump stay behind only if the player jumps. Other fighters return to their
## bays from any distance.
static func leave(s: FcSituation) -> void:
	var player := s.world.player_ship()
	var by_drive := player == null or player.jump_time >= 0.0
	var jumping := by_drive or _gate_at(player.position, s) != null
	for id in s.known:
		var ship: FcLiveShip = s.known[id]
		var brain := s.brain_of(ship)
		if brain and brain.fighter and s.with_player(ship) and s.working(id):
			var is_his := player != null and ship.leader == player.id and ship.carrier == player.id
			if by_drive and not s.can_jump(ship):
				s.crossing.lost += int(is_his)
				continue
			if jumping and is_his:
				var wingman := FcEscortState.new()
				wingman.ship = ship.record.id
				wingman.order = brain.order
				write_back(ship, wingman)
				s.crossing.wing[wingman] = ship.bay
			for id_of_bay: int in [ship.leader, s.world.player]:
				# An escort may have jumped ahead of the player and still be listed only here.
				var carrier := player if id_of_bay == s.world.player else s.known.get(id_of_bay) as FcShipState
				if carrier and carrier.dying <= 0.0 and s.sim.dock(ship, carrier):
					break
	for id in s.known:
		var ship := s.known[id]
		var escort := s.brain_of(ship).escort if ship.brain else null       # the ship the player flies has none
		if not escort:
			continue
		var stranded := s.world.ship(id) != null and ship.jump_time < 0.0 \
				and (ship.disabled or not s.can_jump(ship))
		if jumping and stranded:
			lose(ship, s)
		else:
			write_back(ship, escort)


## Stores the shield, armor, fuel and rounds of a ship in [param escort].
static func write_back(ship: FcShipState, escort: FcEscortState) -> void:
	escort.shield = clampf(ship.shield / ship.max_shield, 0.0, 1.0) if ship.max_shield > 0.0 else 1.0
	escort.armor = clampf(ship.armor / ship.max_armor, 0.0, 1.0) if ship.max_armor > 0.0 else 1.0
	escort.fuel = clampf(ship.fuel / ship.max_fuel, 0.0, 1.0) if ship.max_fuel > 0.0 else 1.0
	escort.rounds.clear()
	for bank in ship.banks:
		escort.rounds[bank.weapon.id] = bank.rounds


## Makes a ship follow the player as this escort.
static func _link(ship: FcShipState, escort: FcEscortState, s: FcSituation) -> void:
	var brain := s.brain_of(ship)
	brain.escort = escort
	brain.order = escort.order
	brain.fighter = false
	brain.top = s.world.player
	brain.faction = null
	ship.faction = &""
	ship.leader = s.world.player
	ship.name = escort.name
	s.sim.refit(ship)


## Returns the gate or wormhole at a position, or [code]null[/code].
static func _gate_at(where: Vector2, s: FcSituation) -> FcStellarRecord:
	for id in s.world.system.stellars:
		var stellar: FcStellarRecord = s.campaign.find(FcRecord.STELLAR, id)
		if stellar and stellar.gate != FcStellarRecord.Gate.NONE \
				and stellar.position.distance_to(where) < FcManeuvers.DOCKING * 2.0:
			return stellar
	return null
