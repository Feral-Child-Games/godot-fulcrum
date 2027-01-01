class_name FcSpawner
extends RefCounted
## Brings AI ships into a system: those that are there on arrival, those that arrive later, and
## reinforcements.
##
## Extend it and return your class from [method FcNpcPilots._new_spawner] to decide yourself which
## ships appear.

## Number of slots from which a roaming fleet is drawn. If the campaign has fewer fleets, the other
## slots are empty, and nothing comes.
const FLEET_SLOTS := 256
## Share of [member FcSystemRecord.jump_from] within which ships are placed at the start of a visit.
const SCATTER := 0.75
## Greatest distance of an escort from its leader along each axis when it is created, in units.
const ESCORT_SCATTER := 150
## Distance beyond [member FcSystemRecord.jump_from] at which ships arrive, in units.
const ARRIVAL_PAST := 1098.0
const ARRIVAL_SPEED := 50.0         ## Speed of ships that arrive by a jump, in units per tick.
const GATE_SPEED := 30.0            ## Speed of ships that arrive through a gate, in units per tick.

var s: FcSituation                  ## What the AI knows about the visit.


func _init(situation: FcSituation) -> void:
	s = situation


## Brings in the ships that are there at the start of a visit.
func populate() -> void:
	var wanted := s.world.system.average_ships
	while wanted > 0:
		wanted -= _add_someone(false)


## Brings in ships at random and the reinforcements that were called. Called once per tick.
func tick() -> void:
	if s.random.over_time(1.0 / s.campaign.rules.newcomers_after, 1.0) and _strangers_here() < s.world.system.average_ships \
			and (s.random.below(2) or not _add_system_fleet()):
		_add_someone(true)
	_bring_help()


# Placing ships

## Creates a ship with a pilot. [param at] is its position and [param speed] its speed in units per
## tick, or -1 for its top speed. A faster ship first slows down. Returns [code]null[/code] if the
## ship cannot be created.
func crew(hull: StringName, faction: StringName, ai: FcShipRecord.Ai, at: Vector2, heading: float,
		speed := -1.0) -> FcShipState:
	var ship: FcLiveShip = s.sim.spawn(hull, faction, at, heading)
	if not ship:
		return null
	ship.velocity = FcBody.direction(heading) * (ship.top_speed if speed < 0.0 else speed)
	ship.passes_until = s.world.step + FcCollisionPair.PASSES     # others may come from the same spot
	enlist(ship, ai, s)
	if speed > ship.top_speed:
		ship.slows = true
		if ship.inertialess:        # it flies where its nose points, so it starts with a glide
			ship.glide = speed
			ship.velocity = Vector2.ZERO
		s.brain_of(ship).change(FcBrain.State.ARRIVE)
	return ship


## Gives a ship a pilot and returns it. With [code]FcShipRecord.Ai.NONE[/code], the ship's entry
## says what kind of pilot it is.
static func enlist(ship: FcShipState, ai: FcShipRecord.Ai, s: FcSituation) -> FcBrain:
	var brain := FcBrain.new()
	if ai == FcShipRecord.Ai.NONE:
		ai = ship.record.ai
	match ai:
		FcShipRecord.Ai.TIMID_TRADER:
			brain.behaviour = FcBrain.Behaviour.TIMID_TRADER
		FcShipRecord.Ai.BRAVE_TRADER:
			brain.behaviour = FcBrain.Behaviour.BRAVE_TRADER
		FcShipRecord.Ai.INTERCEPTOR:
			brain.behaviour = FcBrain.Behaviour.INTERCEPTOR
	brain.faction = s.campaign.find(FcRecord.FACTION, ship.faction)
	brain.boldness = [2, 3, 0][s.random.below(3)]
	brain.miner = ship.record.has(&"mines")
	brain.scooper = ship.record.has(&"scoops")
	brain.burner = not ship.record.has(&"planet_class") and (ship.record.has(&"burner") \
			or ship.record.has(&"burner_when_rated") and s.random.below(1344) + 256 <= s.host.rating() / 2.0)
	ship.brain = brain
	s.known[ship.id] = ship
	FcWeaponChoice.take_stock(ship, brain, s.campaign.rules)
	return brain


## Creates a ship near [param leader] that follows it. Returns [code]null[/code] if it cannot be
## created.
func add_follower(leader: FcShipState, hull: StringName) -> FcShipState:
	var place := leader.position + _scatter(ESCORT_SCATTER)
	var ship := crew(hull, leader.faction, FcShipRecord.Ai.NONE, place, leader.heading, leader.velocity.length())
	if ship:
		ship.leader = leader.id
		s.sim.refit(ship)
		if leader.passage:
			ship.velocity = FcBody.direction(ship.heading) * leader.passage.speed
			s.sim.come_out(ship, leader.passage.gate)
	return ship


## Returns the distance from the middle of the system at which ships arrive, in units.
static func arrival_distance(situation: FcSituation) -> float:
	return situation.world.system.jump_from + ARRIVAL_PAST


## Returns the greatest distance from the middle along each axis at which ships are placed at the
## start of a visit, in units.
static func wide_scatter(situation: FcSituation) -> int:
	return int(situation.world.system.jump_from * SCATTER)


## Creates a ship that arrives now, by a jump from a random direction or through a gate that suits
## its faction. Emits [constant FcSimEvent.SHIP_ARRIVED].
func crew_arrival(hull: StringName, faction: StringName, ai: FcShipRecord.Ai) -> FcShipState:
	var gate := FcBehaviours.choose_place(s.campaign.find(FcRecord.FACTION, faction), s)
	var ship: FcShipState
	if gate and gate.gate != FcStellarRecord.Gate.NONE:
		var angle := gate.gate_angle if gate.gate_angle >= 0.0 else float(s.random.below(360))
		ship = crew(hull, faction, ai, gate.position, angle, GATE_SPEED)
		if ship:
			s.sim.come_out(ship, gate.id)
	else:
		var bearing := float(s.random.below(360))
		ship = crew(hull, faction, ai, FcBody.direction(bearing) * arrival_distance(s), bearing + 180.0, ARRIVAL_SPEED)
	_announce(ship)
	return ship


## Creates a ship at a random place in the system. A ship that cannot move is placed near the first
## stellar.
func crew_resident(hull: StringName, faction: StringName, ai: FcShipRecord.Ai) -> FcShipState:
	var record: FcShipRecord = s.campaign.find(FcRecord.SHIP, hull)
	if not record:
		return null
	var place := _scatter(wide_scatter(s))
	if record.top_speed <= 0.0 and s.world.system.stellars:
		var first: FcStellarRecord = s.campaign.find(FcRecord.STELLAR, s.world.system.stellars[0])
		if first:
			place = first.position + FcBody.direction(s.random.below(360)) * 100.0
	return crew(hull, faction, ai, place, float(s.random.below(360)))


## Creates a ship or a fleet from an entry in [code]ship_groups/[/code] and returns it or its
## leader. With [param arriving], it arrives now; otherwise it is in the system already.
## [param hull] sets the type of the ship. Returns [code]null[/code] if none of the group can appear
## now.
func from_group(id: StringName, arriving: bool, hull := &"") -> FcShipState:
	var group: FcWorldRecords.FcShipGroup = s.campaign.find(FcRecord.SHIP_GROUP, id)
	if not group:
		return null
	if not hull:
		var fleet := _pick_fleet(group)
		if fleet:
			return add_fleet(fleet, arriving, group.ai, group)
		hull = _weighted(_open_hulls(group))
	var record: FcShipRecord = s.campaign.find(FcRecord.SHIP, hull) if hull else null
	if not record or arriving and record.fuel <= 0.0:
		return null                      # none can appear now, or it could not have jumped here
	var ship := crew_arrival(hull, group.faction, group.ai) if arriving \
			else crew_resident(hull, group.faction, group.ai)
	if ship:
		_stock(ship, group)
	return ship


## Returns the ships of a group that can appear now, by id, with their weights.
func _open_hulls(group: FcWorldRecords.FcShipGroup) -> Dictionary[StringName, int]:
	var open: Dictionary[StringName, int] = {}
	for hull in group.ships:
		if _flies_now(hull):
			open[hull] = group.ships[hull]
	for member in group.members:
		if member.ship and passes(member.appears_if) and _flies_now(member.ship):
			open[member.ship] = open.get(member.ship, 0) + member.weight
	return open


## Returns [code]true[/code] if ships of this type can appear now.
func _flies_now(hull: StringName) -> bool:
	var record: FcShipRecord = s.campaign.find(FcRecord.SHIP, hull)
	return record != null and passes(record.appears_if)


## Returns a random fleet of a group, or [code]null[/code] if it is the turn of a single ship. The
## [code]where[/code] of the fleet must allow this system. Its own [code]appears_if[/code] does not
## count.
func _pick_fleet(group: FcWorldRecords.FcShipGroup) -> FcWorldRecords.FcFleet:
	var fleets: Dictionary[StringName, int] = {}
	for member in group.members:
		var fleet: FcWorldRecords.FcFleet = s.campaign.find(FcRecord.FLEET, member.fleet) if member.fleet else null
		if fleet and passes(member.appears_if) and is_here(fleet.where):
			fleets[member.fleet] = fleets.get(member.fleet, 0) + member.weight
	if fleets.is_empty():
		return null
	var hulls := 0
	for weight: int in _open_hulls(group).values():
		hulls += weight
	fleets[&""] = hulls              # the share of single ships
	return s.campaign.find(FcRecord.FLEET, _weighted(fleets))


## Calls [method load_up]. If the group is tagged [code]repels_boarders[/code], also sets
## [member FcShipState.boarded], so that the ship cannot be boarded.
func _stock(ship: FcShipState, group: FcWorldRecords.FcShipGroup) -> void:
	load_up(ship, group)
	ship.boarded = group.has(&"repels_boarders")


## Gives a ship the cargo of its group and sets [member FcActor.spares_player]. A game can call it
## for ships of a group that it creates itself.
func load_up(ship: FcShipState, group: FcWorldRecords.FcShipGroup) -> void:
	ship.spares_player = group.has(&"no_friendly_fire")
	if group.loot and ship.record.cargo > 0:
		_fill_hold(ship, group.loot[s.random.below(group.loot.size())])


## Brings in a fleet and returns its leader, or [code]null[/code] if the fleet cannot appear. It
## always arrives from outside, even at the start of a visit, and only with ships that can appear
## now.
##
## With [param speaks], the leader says one of its [code]quotes[/code]. [param ai] is the kind of
## the leader's pilot. If the fleet comes from a ship group, pass it as [param group]: its cargo and
## tags then apply, and the [code]appears_if[/code] of the fleet does not.
func add_fleet(fleet: FcWorldRecords.FcFleet, speaks: bool, ai := FcShipRecord.Ai.NONE,
		group: FcWorldRecords.FcShipGroup = null) -> FcShipState:
	if not fleet or not group and not passes(fleet.appears_if):
		return null
	var leader := crew_arrival(fleet.leader, fleet.faction, ai)
	if not leader:
		return null
	var ships: Array[FcShipState] = [leader]
	for entry in fleet.escorts:
		var least: int = entry.get("min", 0)
		var most := maxi(least, entry.get("max", least))
		var count := least + s.random.below(most - least + 1)
		for i in count if _flies_now(entry["ship"]) else 0:
			var ship := add_follower(leader, entry["ship"]) if s.world.ships.size() < s.campaign.rules.ship_limit else null
			if ship:
				ships.append(ship)
				_announce(ship)
	if group:
		for ship in ships:
			_stock(ship, group)
	if s.campaign.rules.fleets_carry and fleet.has(&"traders_carry_cargo"):
		for ship in ships:
			if ship.record.ai in [FcShipRecord.Ai.TIMID_TRADER, FcShipRecord.Ai.BRAVE_TRADER]:
				_fill_hold(ship, _common_good())
	if fleet.quotes and speaks:
		var line := fleet.quotes[s.random.below(fleet.quotes.size())]
		while "#" in line:               # a number, without a nought in front
			var at := line.find("#")
			var is_first := at == 0 or not line[at - 1].is_valid_int()
			line = line.substr(0, at) + str(s.random.below(9) + 1 if is_first else s.random.below(10)) + line.substr(at + 1)
		s.say(line, leader)
	return leader


## Returns [code]true[/code] if a rule for choosing systems, such as the [code]where[/code] of a
## fleet, includes this system.
func is_here(place: FcWorldRecords.FcPlace) -> bool:
	const Rule := FcWorldRecords.FcPlace.Rule
	var here: FcFactionRecord = s.campaign.find(FcRecord.FACTION, s.world.system.faction)
	var named: FcFactionRecord = s.campaign.find(FcRecord.FACTION, place.id)
	match place.rule:
		Rule.EXACT:
			return place.id == s.world.system.id
		Rule.NEXT_TO:
			return place.id in s.world.system.links
		Rule.INDEPENDENT:
			return here == null
		Rule.OWNED_BY:
			return here != null and here == named
		Rule.NOT_OWNED_BY:
			return here != null and here != named
		Rule.ALLY_OF:
			return FcRelations.allied(here, named)
		Rule.ENEMY_OF:
			return FcRelations.enemies(here, named)
		Rule.CLASS_OF, Rule.NOT_CLASS_OF:
			var shares := here != null and named != null and (here == named \
					or here.classes.any(func(name: StringName) -> bool: return name in named.classes))
			return shares == (place.rule == Rule.CLASS_OF)
		Rule.NEVER:
			return false
	return true


## Returns [code]true[/code] if a ship, fleet or group member with this [code]appears_if[/code] can
## appear now. Always [code]true[/code] by default. Override it to check conditions of your game.
func passes(_condition: String) -> bool:
	return true


# Reinforcements

## Returns [code]true[/code] if reinforcements allied with this faction have been called and are on
## the way.
func help_is_coming(faction: StringName) -> bool:
	return s.help_due.has(s.world.system.id) and _is_friend_of_help(faction)


## Calls the reinforcements of the system, [member FcSystemRecord.help_fleet], for a ship. They only
## come if they are allied with its faction and the odds are bad enough, see
## [member FcCampaignRules.calls_from]. With [param whatever_the_odds], any enemy is enough.
func ask_for_reserves(ship: FcShipState, whatever_the_odds := false) -> void:
	var system := s.world.system
	var fleet: FcWorldRecords.FcFleet = s.campaign.find(FcRecord.FLEET, system.help_fleet)
	if not fleet or s.help_due.has(system.id) or s.help_wait.get(system.id, 0) > 0 \
			or not _is_friend_of_help(ship.faction):
		return
	var owner: FcFactionRecord = s.campaign.find(FcRecord.FACTION, fleet.faction)
	if s.fight_score(ship) <= (0.0 if whatever_the_odds else s.campaign.rules.calls_from * (owner.max_odds if owner else 100)):
		return
	if _is_blocked(ship, owner):
		s.help_wait[system.id] = 1
	else:
		s.help_due[system.id] = maxf(system.help_delay, 1.0)


## Returns [code]true[/code] if the system's reinforcements are allied with this faction.
func _is_friend_of_help(faction: StringName) -> bool:
	var fleet: FcWorldRecords.FcFleet = s.campaign.find(FcRecord.FLEET, s.world.system.help_fleet)
	return fleet != null and faction and s.tie(fleet.faction, faction) == FcSituation.Tie.ALLIED


## Returns [code]true[/code] if the player has an outfit that blocks this call for reinforcements.
## Such an outfit blocks all calls, or those of one class of factions, which can be the faction of
## the caller or of the fleet.
func _is_blocked(ship: FcShipState, owner: FcFactionRecord) -> bool:
	var callers: FcFactionRecord = s.campaign.find(FcRecord.FACTION, ship.faction)
	var aboard := s.host.outfits()
	for id in aboard:
		var outfit: FcOutfitRecord = s.campaign.find(FcRecord.OUTFIT, id)
		if outfit and aboard[id] > 0:
			for effect in outfit.effects:
				if effect.type == &"block_reinforcements" \
						and (not effect.target or owner and effect.target in owner.classes or callers and effect.target in callers.classes):
					return true
	return false


## Counts down to the arrival of the reinforcements and brings them in. They are announced when a
## quarter of the time is left. From then on, the days count until they can be called again.
func _bring_help() -> void:
	var system := s.world.system
	if not s.help_due.has(system.id):
		return
	s.help_due[system.id] -= 1.0
	var is_here := s.help_due[system.id] <= 0.0
	if not is_here and (s.help_due[system.id] >= system.help_delay * 0.25 or s.help_wait.get(system.id, 0) > 0):
		return
	s.help_wait[system.id] = maxi(1, system.help_restock_days)
	var fleet: FcWorldRecords.FcFleet = s.campaign.find(FcRecord.FLEET, system.help_fleet)
	if is_here:
		s.help_due.erase(system.id)
		add_fleet(fleet, true, FcShipRecord.Ai.INTERCEPTOR)
	else:
		var owner: FcFactionRecord = s.campaign.find(FcRecord.FACTION, fleet.faction)
		s.say("Reinforcements%s are close." % (" from %s" % owner.medium_name if owner and owner.medium_name else ""), null)


# Ships that arrive

## Tries to bring in a ship or fleet: one of your game, see [method _add_guest], a roaming fleet, or
## one of the system's [code]traffic[/code]. It may bring none. Returns how many ships this counts
## for: 1, or all ships of a fleet from the traffic.
##
## With [param arriving], a system without traffic gets no ships.
func _add_someone(arriving: bool) -> int:
	var rules := s.campaign.rules
	var lines := s.world.system.traffic.filter(func(line: FcSystemRecord.FcTraffic) -> bool:
		var fleet: FcWorldRecords.FcFleet = s.campaign.find(FcRecord.FLEET, line.fleet) if line.fleet else null
		return line.group or fleet and passes(fleet.appears_if))
	var there := s.world.ships.size()
	if there >= rules.ship_limit or arriving and lines.is_empty():
		return 1
	if _add_guest(arriving):
		pass
	elif s.random.percent(rules.fleets_among):
		var fleet: FcWorldRecords.FcFleet = _draw(FcRecord.FLEET, FLEET_SLOTS)
		if fleet and is_here(fleet.where):
			add_fleet(fleet, arriving)
	else:
		var at := _draw_by(lines.map(func(one: FcSystemRecord.FcTraffic) -> int: return one.weight))
		var line: FcSystemRecord.FcTraffic = lines[at] if at >= 0 else null
		if line and line.group:
			from_group(line.group, arriving)
		elif line:
			add_fleet(s.campaign.find(FcRecord.FLEET, line.fleet), arriving)
			return maxi(1, s.world.ships.size() - there)
	return 1


## Called for each random arrival. Override it to bring in a ship of your own, and return
## [code]true[/code] to use up the arrival, even if you add none.
func _add_guest(_arriving: bool) -> bool:
	return false


## Brings in one of the system's own fleets, at random. Returns [code]false[/code] if none comes.
func _add_system_fleet() -> bool:
	var fleets: Dictionary[StringName, int] = {}
	var chance := 0
	for id in s.world.system.fleets:
		var fleet: FcWorldRecords.FcFleet = s.campaign.find(FcRecord.FLEET, id)
		if fleet:
			chance += s.world.system.fleets[id]
			if passes(fleet.appears_if):
				fleets[id] = s.world.system.fleets[id]
	if chance == 0 or not s.random.percent(chance) or s.world.ships.size() >= s.campaign.rules.ship_limit:
		return false
	return add_fleet(s.campaign.find(FcRecord.FLEET, _weighted(fleets)), true) != null


## Returns the number of ships here that neither are the player's nor follow the player directly.
## Wrecks and the fighters of escorts count.
func _strangers_here() -> int:
	return s.world.ships.values().filter(func(ship: FcShipState) -> bool:
		return not ship.is_player and ship.leader != s.world.player).size()


## Returns a random entry of a kind, or [code]null[/code] if the draw hits an empty slot. See
## [constant FLEET_SLOTS].
func _draw(kind: StringName, slots: int) -> FcRecord:
	var entries := s.campaign.all(kind)
	var slot := s.random.below(maxi(slots, entries.size()))
	return entries[slot] if slot < entries.size() else null


## Returns a random key by weight, or an empty id.
func _weighted(options: Dictionary[StringName, int]) -> StringName:
	var at := _draw_by(options.values())
	return options.keys()[at] if at >= 0 else &""


## Returns a random index by weight, or -1 if all weights are 0.
func _draw_by(weights: Array) -> int:
	var total := 0
	for weight: int in weights:
		total += maxi(weight, 0)
	var roll := s.random.below(total)
	for i in weights.size():
		roll -= maxi(weights[i], 0)
		if roll < 0:
			return i
	return -1


## Returns a random position, at most [param most] units from the middle along each axis.
func _scatter(most: int) -> Vector2:
	return Vector2(s.random.spread(most), s.random.spread(most))


## Puts an amount of a good into the hold of a ship. It is random, but at least
## [member FcCampaignRules.loot_hold] of the hold.
func _fill_hold(ship: FcShipState, good: StringName) -> void:
	var least := int(ship.record.cargo * s.campaign.rules.loot_hold)
	var tons := least + s.random.below(maxi(1, mini(least, ship.record.cargo - least)))
	if good and tons > 0:
		ship.cargo[good] = tons


## Returns a random good tagged [code]common[/code], or an empty id.
func _common_good() -> StringName:
	var goods := s.campaign.all(FcRecord.GOOD).filter(
			func(good: FcWorldRecords.FcGood) -> bool: return good.has(&"common"))
	return goods[s.random.below(goods.size())].id if goods else &""


## Emits [constant FcSimEvent.SHIP_ARRIVED].
func _announce(ship: FcShipState) -> void:
	if ship:
		var event := s.world.emit(FcSimEvent.Kind.SHIP_ARRIVED, ship.position)
		event.actor = ship.id
