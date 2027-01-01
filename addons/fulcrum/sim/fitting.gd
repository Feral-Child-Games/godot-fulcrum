class_name FcFitting
extends Object
## Calculates the stats and weapons of a ship or actor from its entry, its outfits and the skill of
## its pilot.

## Multiplies the shield and armor of fighters launched from a bay.
const FIGHTER_TOUGHNESS := 1.33333


## Sets the stats, shape and weapons of a ship. A full shield or armor stays full, otherwise the
## points left stay the same. Called when a ship appears, and by [method FcSimApi.refit].
static func fit(sim: FcSimulation, ship: FcLiveShip) -> void:
	var campaign := sim.world.campaign
	var whole_shield := ship.shield >= ship.max_shield
	var whole_armor := ship.armor >= ship.max_armor
	ship.fitted_leader = ship.leader
	ship.fitted_faction = ship.faction
	var moved_by: Script = ship.rules.movement.get_script() if ship.rules else null
	ship.take_shape(campaign)
	var rules := ship.rules
	find_group(sim, ship)
	if ship.is_own:
		ship.figures = sim.figures
		ship.paint = sim.host.paint()
		sim.world.murk_change = sim.figures.murk
	else:
		ship.figures = FcOutfitFigures.of_stock(campaign, ship.record)
	var flag: FcFactionRecord = campaign.find(FcRecord.FACTION, ship.faction)
	ship.lets_player_pass = flag != null and (flag.has(&"player_shots_pass") or flag.has(&"never_attacks_player"))
	ship.is_derelict = flag != null and flag.has(&"derelict")
	var hull := ship.record
	var extra := ship.figures
	var tough := ship.toughness * ship.shield_scale

	# An NPC's `extra` holds abilities and no numbers, so one sum serves everybody.
	ship.top_speed = maxf((hull.top_speed + extra.top_speed) * ship.skill, 0.0)
	ship.thrust = maxf((hull.thrust + extra.thrust) * ship.skill, 0.0)
	ship.file_turn = maxf(hull.turn_rate + extra.turn_rate, rules.min_turn)
	ship.turn_share = FcShipClasses.turn_rate(campaign, hull, extra.turn_rate) / ship.file_turn if ship.file_turn > 0.0 else 1.0
	ship.turn_rate = FcFlight.turn_with(ship, 1.0, 0.0)
	ship.turn_time = FcShipClasses.turn_time(rules, hull)
	ship.jump_pace = maxf(hull.jump_rate * rules.jump_rate, 0.5)
	if hull.has(&"planet_class") and not ship.is_own:
		ship.top_speed = 0.0
		ship.thrust = 0.0
	if (ship.is_player or ship.leader == sim.world.player) and not sim.host.is_strict():
		ship.top_speed *= rules.relaxed_speed_bonus
	ship.max_shield = maxf(hull.shield * tough + extra.shield, 0.0)
	ship.shield_type = FcShieldLook.best_of(sim.host.outfits() if ship.is_own else hull.outfits, campaign)
	ship.max_armor = maxf(hull.armor * tough + extra.armor, 1.0)
	ship.shield_regen = hull.shield_regen * tough + extra.shield_regen
	ship.armor_regen = hull.armor_regen + extra.armor_regen
	if extra.shield_period != 0.0 and ship.shield_regen > 0.0:
		# Some campaigns sell a shorter wait for each percent, not more points.
		var share := 0.01 * ship.max_shield
		ship.shield_regen = share / maxf(share / ship.shield_regen + extra.shield_period, 1.0)
	if not ship.player_side:
		ship.shield_regen *= rules.npc_shield_regen
	ship.max_fuel = clampf(hull.fuel + extra.fuel, 0.0, 32000.0)
	ship.jamming = _jamming(campaign, ship)
	var movement := rules.movement
	if moved_by != movement.get_script():     # another way, not another class with the same: it goes on with the speed it has
		ship.glide = ship.velocity.length()
		ship.cap = 0.0
		ship.burning = false
		if movement is not FcSpaceFlight:
			ship.space = null
		ship.rigid = null
	ship.cap = maxf(ship.cap, ship.top_speed)
	ship.inertialess = false
	ship.is_direct = false
	ship.blown_to = hull.top_speed
	ship.cut_to = ship.top_speed
	movement.fit(ship)
	sim.sort_again(ship)
	ship.shield = ship.max_shield if whole_shield else minf(ship.shield, ship.max_shield)
	ship.armor = ship.max_armor if whole_armor else minf(ship.armor, ship.max_armor)
	ship.fuel = minf(ship.fuel, ship.max_fuel)
	_mount(sim, ship)


## Sets the stats, shape and weapons of an actor that is not a ship. They come from its entry alone.
static func fit_actor(sim: FcSimulation, one: FcActor) -> void:
	var campaign := sim.world.campaign
	var record := one.record
	one.take_shape(campaign)
	one.group = one.id
	var flag: FcFactionRecord = campaign.find(FcRecord.FACTION, one.faction)
	one.lets_player_pass = flag != null and (flag.has(&"player_shots_pass") or flag.has(&"never_attacks_player"))
	one.top_speed = record.top_speed
	one.thrust = record.thrust
	one.blown_to = record.top_speed
	one.turn_rate = record.turn_rate * record.turning
	one.turn_time = FcShipClasses.turn_time(one.rules, record)
	one.max_shield = record.shield
	one.max_armor = maxf(record.armor, 1.0)
	one.shield_regen = record.shield_regen * one.rules.npc_shield_regen
	one.armor_regen = record.armor_regen
	_arm_as_built(sim, one, record.mounts)


## Returns how much ion charge a ship can take. With 0 it cannot be ionized.
static func ion_capacity(ship: FcLiveShip) -> float:
	return maxf(ship.record.ion_capacity + ship.figures.ion_capacity, 0.0)


## Sets [member FcActor.group] and [member FcActor.player_side] from the chain of leaders above an
## actor.
static func find_group(sim: FcSimulation, ship: FcActor) -> void:
	var world := sim.world
	var top := ship
	for i in 8:
		var above := world.actor(top.leader)
		if not above or above == ship:
			break
		top = above
	ship.group = top.id
	ship.player_side = ship.is_player or top.id == world.player


## Returns the jamming of a ship on each channel: that of its outfits and of the faction that it
## behaves as.
static func _jamming(campaign: FcCampaignDb, ship: FcLiveShip) -> PackedInt32Array:
	var lender: FcFactionRecord = campaign.find(FcRecord.FACTION, ship.record.behaves_as)
	var own: FcFactionRecord = campaign.find(FcRecord.FACTION, ship.faction)
	var weak := not ship.is_player and own and own.has(&"weak_jamming")
	var total := PackedInt32Array([0, 0, 0, 0])
	for i in 4:
		total[i] = ship.figures.jamming[i] + (lender.jamming[i] if lender else 0)
		if weak:
			total[i] = floori(total[i] * 0.5)
		total[i] = clampi(total[i], 0, 100)
	return total


static func _mount(sim: FcSimulation, ship: FcLiveShip) -> void:
	var before := ship.banks
	if ship.is_own:
		_arm(sim, ship, ship.figures.mounts, ship.figures.rounds)
	else:
		_arm_as_built(sim, ship, ship.record.mounts + ship.own_mounts)
	ship.has_bay = false
	for bank in ship.banks:
		ship.has_bay = ship.has_bay or bank.weapon.guidance == FcWeaponRecord.Guidance.BAY
		if ship.is_own and ship.is_player:
			bank.rounds = ship.figures.rounds.get(bank.weapon.pool(), 0)
	for bank in before:
		if bank not in ship.banks:
			_let_out(sim, ship, bank)


static func _arm_as_built(sim: FcSimulation, one: FcActor, mounts: Array[FcActorRecord.FcMount]) -> void:
	var counts: Dictionary[StringName, int] = {}
	var rounds: Dictionary[StringName, int] = {}
	for mount in mounts:
		counts[mount.weapon] = counts.get(mount.weapon, 0) + mount.count
		rounds[mount.weapon] = rounds.get(mount.weapon, 0) + mount.rounds
	_arm(sim, one, counts, rounds)


## Sets the weapons of an actor. A weapon that it had before keeps its rounds and its reload time.
static func _arm(sim: FcSimulation, one: FcActor, counts: Dictionary[StringName, int], rounds: Dictionary[StringName, int]) -> void:
	var campaign := sim.world.campaign
	var before: Dictionary[StringName, FcActor.FcBank] = {}
	for bank in one.banks:
		before[bank.weapon.id] = bank
	one.banks = []
	one.guards = []
	for id in counts:
		var weapon: FcWeaponRecord = campaign.find(FcRecord.WEAPON, id)
		if not weapon or counts[id] <= 0:
			continue
		var bank: FcActor.FcBank = before.get(id)
		if not bank:
			bank = FcActor.FcBank.new()
			bank.weapon = weapon
			bank.rounds = rounds.get(id, 0)
			bank.next_exit = sim.world.random.below(4)
			if weapon.burst_count > 0:
				bank.wait = weapon.burst_reload
		bank.count = counts[id]
		one.banks.append(bank)
		if weapon.guidance in [FcWeaponRecord.Guidance.POINT_DEFENSE, FcWeaponRecord.Guidance.POINT_DEFENSE_BEAM]:
			one.guards.append(bank)
	one.mounts = FcShipMount.fit(one.record, counts, campaign)
	for bank in one.banks:
		bank.mounts = FcShipMount.places_of(one.mounts, bank.weapon)
		bank.spare = FcShipMount.shared_by(one.mounts, bank.weapon) if bank.mounts.size() < bank.count else PackedInt32Array()


## Launches the ships that were in a bay when the bay is removed.
static func _let_out(sim: FcSimulation, ship: FcLiveShip, bay: FcShipState.FcBank) -> void:
	for guest: FcLiveShip in bay.guests:
		sim.let_out(guest, ship.position, ship.heading)
		guest.velocity = ship.velocity
		FcInSpace.lift(guest, FcInSpace.height_of(ship), FcInSpace.moving(ship).y)
		var event := sim.world.emit(FcSimEvent.Kind.LAUNCHED, ship.position)
		event.actor = ship.id
		event.subject = guest.id
		event.record = bay.weapon.id


## Sets the rounds of a weapon. On the player's own ship, all weapons that use the same rounds get
## this number.
static func set_rounds(ship: FcActor, bank: FcActor.FcBank, rounds: int) -> void:
	bank.rounds = maxi(rounds, 0)
	if ship is FcLiveShip and (ship as FcLiveShip).is_own:
		for other in ship.banks:
			if other.weapon.pool() == bank.weapon.pool():
				other.rounds = bank.rounds


## Passes the fuel, rounds and fighters that are left to the host.
static func write_back(sim: FcSimulation, ship: FcLiveShip) -> void:
	var left: Dictionary[StringName, int] = {}
	for bank in ship.banks:
		if bank.weapon.ammo == FcWeaponRecord.Ammo.ROUNDS or bank.weapon.guidance == FcWeaponRecord.Guidance.BAY:
			left[bank.weapon.pool()] = bank.rounds
	sim.figures.rounds.merge(left, true)
	sim.host.write_back(ship.fuel, left, sim)
