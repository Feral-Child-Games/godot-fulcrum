class_name FcGunnery
extends RefCounted
## Decides which weapons can fire, where their shots go and when they are ready again. The
## simulation calls it; get it from [member FcSimulation.gunnery].
##
## For a target display, [method misses_by] and [method held_by] say why a weapon does not fire, and
## [method time_to] how far ahead of a target to aim.

const STEP := FcCampaignRules.TICKS_PER_STEP ## Ticks in one step.
const MOST_VOLLEYS := 64            ## Most shots of a bank in one step.
## Distance in units from the middle of a ship without marked bays at which a fighter docks.
const DOCKING := 75.0
## Distance in units from the mouth of a bay at which a fighter docks.
const MOUTH := 12.0
## Ticks after which a fighter that cannot reach the mouth docks anywhere over the hull.
const PATIENCE := 180.0
## Largest angle in degrees by which a fixed gun is turned toward the middle line.
const MOST_TOE_IN := 6.0
const AIM_SLACK := 0.5              ## Degrees by which a turret can aim beyond its arc.
## Ticks for which the gun of a stellar aims at a ship before it fires.
const TAKES_AIM := 30.0
## Ticks by which a turret lags that does not follow its target at all.
const BEHIND := 10.0

# A rocket starts slowly, so it needs more lead. Up to this many times its speed in
# distance it averages under a third of that speed.
## Distance over which a rocket gathers speed, as a multiple of its full speed in units per tick.
const ROCKET_NEAR := 19.59
## Average speed of a rocket over that distance, as a share of its full speed.
const ROCKET_SHARE := 0.316
const ROCKET_BONUS := 2.06667

const NO_POINTS: PackedVector3Array = []
const NO_TIME := 0.0001             ## Wait in ticks that counts as none.


## Fires all weapons whose triggers are pulled. Called once in every step.
func run(sim: FcSimulation) -> void:
	for ship in sim.fleet:
		tick(ship)
		if ship.has_bay and ship.target < 0 and not ship.is_player:
			for bank in ship.banks:
				if bank.weapon.guidance == FcWeaponRecord.Guidance.BAY:
					bank.wait = bank.weapon.reload / maxi(bank.count, 1)
	for i in sim.fleet.size():       # ships launched meanwhile wait for the next step
		fire(sim, sim.fleet[i])
	for one in sim.world.actors:
		tick(one)
		fire(sim, one)
	for body in sim.stellars:
		if body.weapon and not body.destroyed:
			fire_battery(sim, body)


# ---------------------------------------------------------------- timers and triggers

## Counts down the reload times of a ship or actor by one step.
static func tick(ship: FcActor) -> void:
	var looks_in := ship.guard_wait
	if looks_in != 0.0:
		ship.guard_wait = looks_in - STEP if looks_in > 0.0 else 0.0
	ship.trigger_wait = maxf(ship.trigger_wait - STEP, -STEP)
	var limited := not ship.in_flight.is_empty()
	for bank in ship.banks:
		if bank.wait > 0.0:
			if not limited or ship.in_flight.get(bank.weapon.id, 0) <= 0:
				bank.wait -= STEP
		elif bank.wait < 0.0:
			bank.wait = 0.0          # idle since an earlier step, so nothing is owed


## Fires the weapons that the [FcIntent] of a ship or actor asks for, and its point defense.
func fire(sim: FcSimulation, ship: FcActor) -> void:
	if not ship.is_able():
		return
	var rules := sim.rules
	var are_out := ship.record.unfold_time <= 0.0 or _bring_out(rules, ship)
	# Other pilots pull one trigger in a turn of the loop, and all their weapons are loaded with one.
	var by_turns := rules.whole_turns and not ship.is_player
	for bank in ship.banks:
		if by_turns and ship.trigger_wait > 0.0 or not are_out:
			break
		if bank.wait > NO_TIME or not _is_wanted(ship.intent, bank.weapon) or not is_ready(sim, ship, bank):
			continue
		var heading := line_of_fire(sim, ship, bank)
		if by_turns:
			bank.wait = ship.trigger_wait
		if not is_nan(heading):
			_shoot(sim, ship, bank, heading, ship.target, _aimed_at(sim, ship))
		elif rules.wastes_rounds and not ship.is_player:
			if not bank.weapon.has(&"ammo_per_burst"):
				_spend(ship, bank, mini(bank.count if bank.weapon.has(&"fires_together") else 1, affordable(ship, bank)))
		else:
			continue
		if by_turns:
			break
	if by_turns and ship.trigger_wait <= 0.0:
		ship.trigger_wait += rules.loop_ticks
	if not ship.guards.is_empty() and (ship.is_player or ship.intent.defends or rules.always_defended) and sim.has_threat(ship):
		_defend(sim, ship)


## Deploys or retracts folding guns. Returns [code]true[/code] if they are deployed.
static func _bring_out(rules: FcCampaignRules, ship: FcActor) -> bool:
	var is_wanted := ship.banks.any(func(bank: FcActor.FcBank) -> bool: return _is_wanted(ship.intent, bank.weapon))
	ship.guns_idle = 0.0 if is_wanted else ship.guns_idle + STEP
	if is_wanted or ship.guns_idle > rules.guns_stay:
		ship.guns_out = clampf(ship.guns_out + (STEP if is_wanted else -STEP), 0.0, ship.record.unfold_time)
	return ship.guns_out >= ship.record.unfold_time


static func _is_wanted(intent: FcIntent, weapon: FcWeaponRecord) -> bool:
	if is_defense(weapon):
		return false
	if not intent.weapons.is_empty():
		return weapon.id in intent.weapons
	if weapon.has(&"secondary"):
		return intent.fire_secondary and intent.secondary_weapon == weapon.id
	return intent.fire_primary and (intent.primary_weapon.is_empty() or intent.primary_weapon == weapon.id)


## Returns [code]true[/code] for point defense weapons, which fire by themselves.
static func is_defense(weapon: FcWeaponRecord) -> bool:
	return weapon.guidance == FcWeaponRecord.Guidance.POINT_DEFENSE \
			or weapon.guidance == FcWeaponRecord.Guidance.POINT_DEFENSE_BEAM


## Returns [code]true[/code] if a weapon could fire, apart from its reload time and its aim.
static func is_ready(sim: FcSimulation, ship: FcActor, bank: FcActor.FcBank) -> bool:
	if held_by(ship, bank):
		return false
	var weapon := bank.weapon
	return ship.is_player or weapon.guidance != FcWeaponRecord.Guidance.BOMB and not weapon.has(&"ai_never")


## Returns why a loaded weapon cannot fire: [code]empty[/code], [code]cloaked[/code],
## [code]ionized[/code], [code]no fighter[/code] or [code]in flight[/code]. Empty if nothing
## prevents it.
static func held_by(ship: FcActor, bank: FcActor.FcBank) -> StringName:
	var weapon := bank.weapon
	if bank.count <= 0 or affordable(ship, bank) <= 0:
		return &"empty"
	var word := ship.holds_fire(weapon)
	if not word and not ship.in_flight.is_empty() and ship.in_flight.get(weapon.id, 0) > 0:
		return &"in flight"
	return word


## Returns why a shot would not reach the target of the ship: [code]no target[/code],
## [code]out of arc[/code] or [code]too far[/code]. Empty if it would, and for weapons that need no
## target.
func misses_by(sim: FcSimulation, ship: FcActor, bank: FcActor.FcBank) -> StringName:
	var weapon := bank.weapon
	var target := _aimed_at(sim, ship)
	var is_turned := weapon.guidance in [FcWeaponRecord.Guidance.TURRET, FcWeaponRecord.Guidance.TURRET_BEAM, FcWeaponRecord.Guidance.REAR_ARC]
	if weapon.guidance == FcWeaponRecord.Guidance.BAY or not target and not is_turned:
		return &""
	if not target:
		return &"no target"
	if is_turned and is_nan(line_of_fire(sim, ship, bank)):
		return &"out of arc"
	return &"too far" if target.position.distance_to(ship.position) > range_of(weapon) + target.reach else &""


## Returns how many mounts of a bank can turn to the target of the ship now. For weapons that do not
## turn, returns all of them.
func bearing_count(sim: FcSimulation, ship: FcActor, bank: FcActor.FcBank) -> int:
	var target := _aimed_at(sim, ship)
	if not target or bank.mounts.is_empty() or not _turns_to(sim.rules, ship, bank.weapon, target):
		return bank.count
	var count := 0
	for i in bank.mounts:
		count += int(_reaches(ship, ship.mounts[i].slot, target))
	# Those without a place of their own fire from any that can.
	return count + (maxi(bank.count - bank.mounts.size(), 0) if _bears(ship, bank, target) else 0)


## Returns the ticks from the last shot of a bank to the next one, or to the next burst.
static func loading_time(sim: FcSimulation, ship: FcActor, bank: FcActor.FcBank) -> float:
	return _load(sim, ship, bank.weapon, bank.weapon.burst_reload) if bank.weapon.burst_count > 0 and bank.volleys == 0 \
			else interval_of(sim, ship, bank)


# ---------------------------------------------------------------- aim

## Returns the heading in degrees in which a weapon would fire now, or [constant @GDScript.NAN] if
## it holds its fire, for example because the target is out of its arc.
func line_of_fire(sim: FcSimulation, ship: FcActor, bank: FcActor.FcBank) -> float:
	var weapon := bank.weapon
	var rules := sim.rules
	var target := _aimed_at(sim, ship)
	# Other pilots' weapons that turn wait until the target is near enough, the player's do not.
	var gap := FcHullEdge.apart(rules, ship, target).abs() if target else Vector2.ZERO
	var is_near := ship.is_player or maxf(gap.x, gap.y) < range_of(weapon) + rules.reach_margin
	match weapon.guidance:
		FcWeaponRecord.Guidance.TURRET, FcWeaponRecord.Guidance.TURRET_BEAM:
			return lead(ship.position, ship.velocity, weapon, target) if target and is_near and bears(rules, ship, bank, target, _within(sim, ship, weapon, target)) else NAN
		FcWeaponRecord.Guidance.FRONT_ARC:
			if target and is_near and _turns_to(rules, ship, weapon, target):
				return lead(ship.position, ship.velocity, weapon, target)
			return ship.heading if ship.is_player or not target else NAN
		FcWeaponRecord.Guidance.REAR_ARC:
			return lead(ship.position, ship.velocity, weapon, target) if target and is_near and _turns_to(rules, ship, weapon, target) else NAN
		FcWeaponRecord.Guidance.HOMING:
			return ship.heading if ship.is_player or target else NAN
		FcWeaponRecord.Guidance.BAY:
			return ship.heading if ship.is_player else NAN      # other pilots let their fighters out without a trigger
	return ship.heading


## Returns the ship's target, or [code]null[/code] if it is gone or breaking up.
func _aimed_at(sim: FcSimulation, ship: FcActor) -> FcActor:
	var target := sim.world.actor(ship.target)
	return target if target and target.dying <= 0.0 and target != ship else null


## Returns [code]true[/code] if a weapon aims at this body by itself.
func _turns_to(rules: FcCampaignRules, ship: FcActor, weapon: FcWeaponRecord, body: FcBody) -> bool:
	match weapon.guidance:
		FcWeaponRecord.Guidance.TURRET, FcWeaponRecord.Guidance.TURRET_BEAM, \
		FcWeaponRecord.Guidance.POINT_DEFENSE, FcWeaponRecord.Guidance.POINT_DEFENSE_BEAM:
			return body != null
		FcWeaponRecord.Guidance.FRONT_ARC:
			return body and _off_nose(ship, body.position) < rules.quarter
		FcWeaponRecord.Guidance.REAR_ARC:
			return body and _off_nose(ship, body.position) > 180.0 - rules.quarter
	return false


## Returns [code]true[/code] if a mount of this bank can turn to a body and stands within
## [param within] units of it.
func bears(rules: FcCampaignRules, ship: FcActor, bank: FcActor.FcBank, body: FcBody, within := INF) -> bool:
	return not is_blind(rules, ship, bank.weapon, body.position) and _bears(ship, bank, body, within)


## Returns [code]true[/code] if a mount of this bank can turn to a body, and always for a ship
## without slots.
func _bears(ship: FcActor, bank: FcActor.FcBank, body: FcBody, within := INF) -> bool:
	if bank.mounts.is_empty():
		return true
	for i in bank.mounts + bank.spare:
		if _reaches(ship, ship.mounts[i].slot, body, within):
			return true
	return false


## Returns [code]true[/code] if the weapon in a slot can turn to a body and stands within
## [param within] units of it.
func _reaches(ship: FcActor, slot: FcActorRecord.FcSlot, body: FcBody, within := INF) -> bool:
	var point := body.position
	if within < INF and (ship.position + stands_at(ship, slot, point)).distance_to(point) > within:
		return false
	if slot.arc >= 180.0 or not slot.type.turns and not slot.ring:
		return true
	var axis := on_hull(ship, slot.ring.at if slot.ring else slot.at)
	return absf(FcFlight.turn_between(base_way(ship, slot, point) + slot.facing,
			FcFlight.bearing(point - ship.position - axis))) <= slot.arc + AIM_SLACK


## Returns the largest distance from a gun to the middle of its target, for the rule
## [member FcCampaignRules.hull_to_hull]. The guns of the player have no limit.
static func _within(sim: FcSimulation, ship: FcActor, weapon: FcWeaponRecord, target: FcBody) -> float:
	var rules := sim.rules
	if not rules.hull_to_hull or ship.is_player:
		return INF
	var foe := target as FcActor
	return range_of(weapon) + rules.reach_margin + FcHullEdge.beyond(foe, foe.position - ship.position) if foe else INF


static func _off_nose(ship: FcActor, point: Vector2) -> float:
	return absf(FcFlight.turn_between(ship.heading, FcFlight.bearing(point - ship.position)))


## Returns [code]true[/code] if a point lies in a direction in which the ship or the weapon has a
## blind spot.
static func is_blind(rules: FcCampaignRules, ship: FcActor, weapon: FcWeaponRecord, point: Vector2) -> bool:
	var off := _off_nose(ship, point)
	var sector := &"blind_sides"
	if off < rules.quarter:
		sector = &"blind_front"
	elif off >= rules.blind_from:
		sector = &"blind_rear"
	return weapon.has(sector) or ship.record.has(sector)


## Returns the heading in degrees at which to fire at a moving target. [param from] and
## [param moving] are the position and velocity of the ship that fires. The lead is an estimate, so
## turrets can miss fast ships that cross their path.
static func lead(from: Vector2, moving: Vector2, weapon: FcWeaponRecord, target: FcBody) -> float:
	var gap := target.position - from
	var flies := weapon.speed > 0.0 and not weapon.is_beam()
	var time := time_to(weapon, gap.length() if flies else 0.0, target) if flies or weapon.follow_by_rank else 0.0
	return FcFlight.bearing(gap + (target.velocity - moving) * time)


## Returns how many ticks ahead of a target at this distance to aim. Multiply it by the velocity of
## the target relative to the ship that fires. Returns 0 if the target is not an [FcActor]. For a
## beam, pass a distance of 0.
static func time_to(weapon: FcWeaponRecord, distance: float, target: FcBody) -> float:
	var time := 0.0
	var foe := target as FcActor
	if not foe:
		return time
	if distance > 0.0:
		time = distance / weapon.speed
		if weapon.guidance == FcWeaponRecord.Guidance.ROCKET:
			if distance < ROCKET_NEAR * weapon.speed:
				time = distance / (ROCKET_SHARE * weapon.speed)
			else:
				time = distance / weapon.speed - ROCKET_NEAR + ROCKET_BONUS
	if weapon.follow_by_rank:
		var follows := FcWeaponRecord.share(weapon.follow_by_rank, foe.rank)
		time = time * follows - BEHIND * (1.0 - follows)
	return time


## Returns the range of a weapon in units.
static func range_of(weapon: FcWeaponRecord) -> float:
	if weapon.is_beam():
		return weapon.beam_length
	return weapon.reach if weapon.reach > 0.0 else weapon.life * weapon.speed


# ---------------------------------------------------------------- firing

## Returns the ticks from one shot of a bank to the next. Several mounts that take turns fire more
## often.
static func interval_of(sim: FcSimulation, ship: FcActor, bank: FcActor.FcBank) -> float:
	var mounts := 1 if bank.weapon.has(&"fires_together") else maxi(bank.count, 1)
	var share := maxf(bank.weapon.reload, 0.0 if sim.rules.whole_turns else 1.0) / mounts
	# What point defence owes in part of a turn it carries on to the next shot.
	return maxf(share, sim.rules.wait_of(0.0)) if is_defense(bank.weapon) \
			else _load(sim, ship, bank.weapon, share * _mercy(sim, ship))


## Returns the ticks between two pulls of a trigger. With the rule
## [member FcCampaignRules.whole_turns], an AI ship takes one turn longer, except with bays, point
## defense and weapons with the tag [code]secondary[/code].
static func _load(sim: FcSimulation, ship: FcActor, weapon: FcWeaponRecord, ticks: float) -> float:
	var is_late := sim.rules.whole_turns and ticks > 0.0 and not ship.is_player \
			and not weapon.has(&"secondary") and not is_defense(weapon) and weapon.guidance != FcWeaponRecord.Guidance.BAY
	return sim.rules.wait_of(ticks) + (sim.rules.loop_ticks if is_late else 0.0)


## Returns the factor by which AI ships reload more slowly when they fire at a player with a low
## combat rating.
static func _mercy(sim: FcSimulation, ship: FcActor) -> float:
	if not ship.is_player and ship.target == sim.world.player and sim.rules.mercy:
		var rating := sim.host.rating()
		for i in range(0, sim.rules.mercy.size() - 1, 2):
			if rating < sim.rules.mercy[i]:
				return sim.rules.mercy[i + 1]
	return 1.0


## Fires a bank. In one step it can fire several times, if it reloads faster than that.
func _shoot(sim: FcSimulation, ship: FcActor, bank: FcActor.FcBank, heading: float, target: int, aimed_at: FcBody) -> void:
	var weapon := bank.weapon
	if weapon.guidance == FcWeaponRecord.Guidance.BAY:
		if ship is FcLiveShip:
			sim.launch_fighter(ship, bank)
		return
	var together := weapon.has(&"fires_together")
	var mounts := 1 if together else bank.count
	var interval := interval_of(sim, ship, bank)
	# Point defence pays for every round, whatever the weapon says.
	var per_burst := weapon.has(&"ammo_per_burst") and weapon.burst_count > 0 and not is_defense(weapon)
	for i in MOST_VOLLEYS:
		if bank.wait > 0.0 or (i > 0 and not is_ready(sim, ship, bank)):
			break
		var shots := mini(bank.count if together else 1, affordable(ship, bank))
		for n in shots:
			_launch(sim, ship, bank, heading, target, aimed_at, -bank.wait)
		_announce(sim, ship, weapon, target, shots)
		if not per_burst:
			_spend(ship, bank, shots)
		if weapon.recoil > 0.0 or weapon.recoil < 0.0 and not ship.is_player:
			ship.kicked(weapon.recoil)
		bank.volleys += 1
		if weapon.burst_count > 0:
			if per_burst and bank.volleys % weapon.burst_count == 0:
				_spend(ship, bank, shots)
			if bank.volleys >= weapon.burst_count * mounts:
				bank.volleys = 0
				bank.wait += _load(sim, ship, weapon, weapon.burst_reload) - interval
		bank.wait += interval
		if weapon.ammo == FcWeaponRecord.Ammo.SACRIFICE:
			ship.armor = 0.0
			ship.hit_by = ship.id    # nobody else earns this one
			break
	if weapon.has(&"exclusive"):
		for other in ship.banks:
			if other != bank:
				other.wait = maxf(other.wait, bank.wait + sim.rules.exclusive_wait)


static func _announce(sim: FcSimulation, ship: FcActor, weapon: FcWeaponRecord, target: int, shots: int) -> void:
	var event := sim.world.emit(FcSimEvent.Kind.BEAM_FIRED if weapon.is_beam() else FcSimEvent.Kind.SHOT_FIRED, ship.position)
	event.actor = ship.id
	event.subject = target
	event.record = weapon.id
	event.amount = shots


## Returns how many shots the rounds or the fuel aboard allow, or [constant MOST_VOLLEYS] if the
## weapon uses neither.
static func affordable(ship: FcActor, bank: FcActor.FcBank) -> int:
	var weapon := bank.weapon
	var ammo := weapon.ammo
	if ammo == FcWeaponRecord.Ammo.ROUNDS or weapon.guidance == FcWeaponRecord.Guidance.BAY:
		return bank.aboard()
	if ammo == FcWeaponRecord.Ammo.FUEL and weapon.fuel_per_shot > 0.0:
		var tanker := ship as FcLiveShip
		return int(tanker.fuel / weapon.fuel_per_shot) if tanker else 0
	return MOST_VOLLEYS


static func _spend(ship: FcActor, bank: FcActor.FcBank, shots: int) -> void:
	var weapon := bank.weapon
	if weapon.ammo == FcWeaponRecord.Ammo.ROUNDS:
		FcFitting.set_rounds(ship, bank, bank.rounds - shots)
	elif weapon.ammo == FcWeaponRecord.Ammo.FUEL:
		var burns := ship as FcLiveShip
		if burns:
			burns.fuel = maxf(burns.fuel - weapon.fuel_per_shot * shots, 0.0)


func _launch(sim: FcSimulation, ship: FcActor, bank: FcActor.FcBank, heading: float,
		target: int, aimed_at: FcBody, head_start: float) -> void:
	var weapon := bank.weapon
	var rules := sim.rules
	var exit := _next_exit(ship, bank)
	var turns := _turns_to(rules, ship, weapon, aimed_at)
	var mount := _next_mount(ship, bank, exit, aimed_at, _within(sim, ship, weapon, aimed_at) if turns else INF)
	if mount >= 0:
		exit /= bank.mounts.size()              # its barrels take turns as well
	elif weapon.has(&"nearest_exit"):
		exit = _nearest_exit(ship, weapon, sim.world.actor(target))
	if weapon.is_beam():
		FcBeams.start(sim, ship, weapon, exit, mount, target)
		return
	var by := weapon.guidance
	var is_player := ship.is_player
	var side_of_player := ship.player_side
	var side := 0.0
	var toward := aimed_at.position if turns else Vector2.INF
	var slot: FcActorRecord.FcSlot = null
	var stands := Vector2.ZERO
	if mount >= 0:
		slot = ship.mounts[mount].slot
		side = slot.at.x
		stands = stands_at(ship, slot, toward)
		if turns:                    # from where it stands, not from the ship's middle
			heading = lead(ship.position + stands, ship.velocity, weapon, aimed_at)
		else:
			heading = base_way(ship, slot, toward) + slot.facing + toe_in(rules, ship, weapon, slot, aimed_at)
	elif weapon.side_angle != 0.0:
		side = exit_point(ship, weapon, exit).x
	heading += weapon.side_angle * signf(side)
	var spread := int(weapon.inaccuracy)
	if rules.whole_aim and not is_player:
		heading = _whole(heading, spread > 0 and not turns)
	if spread > 0 and by != FcWeaponRecord.Guidance.BOMB:
		heading += sim.world.random.below(2 * spread) - spread

	var shot := FcShots.make(sim, weapon, heading)
	shot.owner = ship.id
	shot.owner_group = ship.group
	shot.faction = ship.faction
	shot.garrison_of = ship.garrison_of
	shot.from_player = is_player
	shot.player_side = side_of_player
	shot.spares_player = ship.spares_player
	shot.target = target
	if not side_of_player:
		shot.life *= rules.npc_shot_life
	else:
		shot.delay = maxf(shot.delay - (rules.npc_shot_life - 1.0) * weapon.life, 0.0)
	if by == FcWeaponRecord.Guidance.TURRET or shot.against_missiles:
		shot.size_roll = sim.world.random.below(ship.size_rating) + 1
	match by:
		FcWeaponRecord.Guidance.BOMB:
			shot.velocity = ship.velocity * rules.bomb_carry
		FcWeaponRecord.Guidance.ROCKET when is_player:
			shot.velocity = ship.velocity
		_:
			shot.velocity = ship.velocity + FcBody.direction(heading) * weapon.speed
	shot.mount = mount
	shot.barrel = exit
	shot.appear_at(ship.position + (stands + _mouth(slot, exit, heading) if slot else muzzle(ship, weapon, exit)), heading)
	if head_start > 0.0:
		shot.position += shot.velocity * head_start
		shot.life -= head_start
		shot.age += head_start
	if FcShots.release(sim, shot) and weapon.has(&"one_in_flight"):
		ship.in_flight[weapon.id] = ship.in_flight.get(weapon.id, 0) + 1


## Returns a heading rounded down to whole degrees, for the rule [member FcCampaignRules.whole_aim].
## With [param twice], some headings lose another degree.
static func _whole(heading: float, twice: bool) -> float:
	var whole := floorf(wrapf(heading, 0.0, 360.0))
	return whole - 1.0 if twice and rad_to_deg(Vector2(deg_to_rad(whole), 0.0).x) < whole else whole


# ---------------------------------------------------------------- where it leaves the ship

## Returns the number of the next exit, so that all weapons which share exits take turns.
static func _next_exit(ship: FcActor, bank: FcActor.FcBank) -> int:
	var counts := bank
	for other in ship.banks if bank.mounts.is_empty() else [] as Array[FcActor.FcBank]:
		if other.mounts.is_empty() and other.weapon.exit == bank.weapon.exit:
			counts = other
			break
	counts.next_exit += 1
	return counts.next_exit - 1


## Returns the mount that fires next, or -1 for a ship without slots. It skips mounts that cannot
## turn to the target.
func _next_mount(ship: FcActor, bank: FcActor.FcBank, turn: int, aimed_at: FcBody, within := INF) -> int:
	var places := bank.mounts
	if places.is_empty():
		return -1
	var usual := places[turn % places.size()]
	if not aimed_at or _reaches(ship, ship.mounts[usual].slot, aimed_at, within):
		return usual
	for all: PackedInt32Array in [places, bank.spare]:
		for i in all.size():
			var mount := all[(turn + i) % all.size()]
			if mount != usual and _reaches(ship, ship.mounts[mount].slot, aimed_at, within):
				return mount
	return usual


## Returns a place on the hull, given as right and forward, as an offset from the position of the
## ship.
static func on_hull(ship: FcActor, place: Vector3) -> Vector2:
	return Vector2(place.x, -place.y).rotated(deg_to_rad(ship.heading))


## Returns the heading of what a slot stands on: the ship or, on a ring, the ring when it aims at
## [param toward]. With [constant Vector2.INF], the ring is at rest.
static func base_way(ship: FcActor, slot: FcActorRecord.FcSlot, toward: Vector2) -> float:
	if not slot.ring:
		return ship.heading
	var rest := ship.heading + slot.ring.facing
	if not toward.is_finite():
		return rest
	return rest + clampf(FcFlight.turn_between(rest, FcFlight.bearing(toward - ship.position - on_hull(ship, slot.ring.at))),
			-slot.ring.arc, slot.ring.arc)


## Returns where a weapon stands, as an offset from the position of the ship. For [param toward],
## see [method base_way].
static func stands_at(ship: FcActor, slot: FcActorRecord.FcSlot, toward: Vector2) -> Vector2:
	if not slot.ring:
		return on_hull(ship, slot.at)
	return on_hull(ship, slot.ring.at) + Vector2(slot.at.x, -slot.at.y).rotated(deg_to_rad(base_way(ship, slot, toward)))


## Returns the angle in degrees by which a fixed gun beside the middle line is turned inward, so
## that a pair of guns meets at the target or, without one ahead, at half its range.
static func toe_in(rules: FcCampaignRules, ship: FcActor, weapon: FcWeaponRecord, slot: FcActorRecord.FcSlot, target: FcBody) -> float:
	if absf(slot.facing) > MOST_TOE_IN or slot.ring or weapon.side_angle != 0.0 or slot.type.turns \
			or weapon.guidance in [FcWeaponRecord.Guidance.HOMING, FcWeaponRecord.Guidance.BOMB]:
		return 0.0
	var mouth := slot.at + slot.muzzle(0)
	var away := range_of(weapon) * 0.5
	if target and _off_nose(ship, target.position) < rules.quarter * 0.5:
		away = target.position.distance_to(ship.position)
	return clampf(-rad_to_deg(atan2(mouth.x, maxf(away - mouth.y, 1.0))), -MOST_TOE_IN, MOST_TOE_IN) - slot.facing


## Returns where shot number [param turn] leaves the ship, as an offset from its position.
## [param mount] is an index in [member FcActor.mounts], or -1 for a ship without slots.
static func leaves_at(ship: FcActor, weapon: FcWeaponRecord, turn: int, mount: int, heading: float, toward: Vector2) -> Vector2:
	if mount < 0 or mount >= ship.mounts.size():
		return muzzle(ship, weapon, turn)
	var slot := ship.mounts[mount].slot
	return stands_at(ship, slot, toward) + _mouth(slot, turn, heading)


## Returns where the barrel in a slot ends, as an offset from the slot.
static func _mouth(slot: FcActorRecord.FcSlot, turn: int, heading: float) -> Vector2:
	var mouth := slot.muzzle(turn)
	return Vector2(mouth.x, -mouth.y).rotated(deg_to_rad(heading))


## Returns the place on the hull from which a weapon fires on a ship without slots: right, forward
## and up, in the units of its sprite.
static func exit_point(ship: FcActor, weapon: FcWeaponRecord, index: int) -> Vector3:
	var points := NO_POINTS
	if ship.look:
		match weapon.exit:
			FcWeaponRecord.Exit.GUN: points = ship.look.exits.get(&"gun", NO_POINTS)
			FcWeaponRecord.Exit.TURRET: points = ship.look.exits.get(&"turret", NO_POINTS)
			FcWeaponRecord.Exit.GUIDED: points = ship.look.exits.get(&"guided", NO_POINTS)
			FcWeaponRecord.Exit.BEAM: points = ship.look.exits.get(&"beam", NO_POINTS)
	if not points.is_empty():
		return points[index % points.size()]
	# A hull that lists no gun positions fires guns and missiles from its nose.
	if weapon.exit == FcWeaponRecord.Exit.CENTER or weapon.exit == FcWeaponRecord.Exit.TURRET:
		return Vector3.ZERO
	return Vector3(0.0, ship.reach * 0.8, 0.0)


## Returns [method exit_point] as an offset from the position of the ship.
static func muzzle(ship: FcActor, weapon: FcWeaponRecord, index: int) -> Vector2:
	var point := exit_point(ship, weapon, index)
	if point == Vector3.ZERO:
		return Vector2.ZERO
	var place := Vector2(point.x, -point.y).rotated(deg_to_rad(ship.heading))
	if ship.look:
		var away := ship.heading > 90.0 and ship.heading < 270.0
		place *= ship.look.squash_down if away else ship.look.squash_up
	place.y -= point.z
	return place * ship.grown


static func _nearest_exit(ship: FcActor, weapon: FcWeaponRecord, target: FcActor) -> int:
	var best := 0
	var nearest := INF
	if target:
		for i in 4:
			var gap := (ship.position + muzzle(ship, weapon, i)).distance_squared_to(target.position)
			if gap < nearest:
				nearest = gap
				best = i
	return best


# ---------------------------------------------------------------- bays

## Launches a ship from a bay. Returns [code]null[/code] if the bay is empty or the carrier cannot
## act.
func launch_fighter(sim: FcSimulation, carrier: FcLiveShip, bank: FcShipState.FcBank) -> FcShipState:
	var weapon := bank.weapon
	if bank.aboard() <= 0 or not carrier.is_able():
		return null
	var spread := int(weapon.inaccuracy)
	var heading := carrier.heading + (sim.world.random.spread(spread) if spread > 0 else 0)
	var exit := _next_exit(carrier, bank)
	var mount := _next_mount(carrier, bank, exit, null)
	var where := carrier.position
	if mount >= 0:
		heading += carrier.mounts[mount].slot.facing
		where += on_hull(carrier, carrier.mounts[mount].slot.place())
	elif weapon.exit != FcWeaponRecord.Exit.CENTER:
		where += muzzle(carrier, weapon, exit)
	var guest := bank.guests.pop_back() as FcLiveShip
	var made := guest if guest else sim.spawn(weapon.carried_ship, carrier.faction, where, wrapf(heading, 0.0, 360.0)) as FcLiveShip
	if not made:
		return null
	bank.wait = maxf(bank.wait, 0.0) + interval_of(sim, carrier, bank)
	made.leader = carrier.id
	if guest:
		sim.let_out(guest, where, wrapf(heading, 0.0, 360.0))
	else:
		count_out(sim, made, carrier, bank)
	# It moves with the ship it leaves, or that ship would run over it.
	made.velocity = carrier.velocity + made.nose() * minf(weapon.speed, made.top_speed)
	made.glide = made.velocity.length()
	made.cap = maxf(made.cap, made.glide)
	var event := sim.world.emit(FcSimEvent.Kind.LAUNCHED, where)
	event.actor = carrier.id
	event.subject = made.id
	event.record = weapon.id
	event.mount = mount
	return made


## Makes a ship one of the launched fighters of a bay, which has one less aboard.
static func count_out(sim: FcSimulation, made: FcLiveShip, carrier: FcLiveShip, bank: FcShipState.FcBank) -> void:
	FcFitting.set_rounds(carrier, bank, bank.rounds - 1)
	made.carrier = carrier.id
	made.bay = bank.weapon.id
	made.toughness = FcFitting.FIGHTER_TOUGHNESS
	FcFitting.fit(sim, made)
	made.shield = made.max_shield
	made.armor = made.max_armor


## Docks a fighter if it has reached its carrier. Call it in every step in which it tries to.
func fly_in(sim: FcSimulation, fighter: FcLiveShip) -> void:
	var carrier := sim.world.ship(fighter.leader) as FcLiveShip
	if not carrier or carrier.dying > 0.0 or fighter.disabled or fighter.dying > 0.0:
		return
	fighter.docking += STEP
	var mouth := berth(fighter, carrier)
	var is_leaving := carrier.jump_time >= 0.0          # no time to line up with a mouth: whoever is beside it is aboard
	var is_marked := mouth.is_finite() and not is_leaving
	var gap := ((mouth if is_marked else carrier.position) - fighter.position).abs()
	if maxf(gap.x, gap.y) <= (MOUTH if is_marked else DOCKING + carrier.width * 0.5 if is_leaving else DOCKING) or is_marked and fighter.docking > PATIENCE \
			and FcHullEdge.covers(carrier, fighter.position):
		dock(sim, fighter, carrier)


## Returns the position of the nearest mouth of a bay that takes a fighter, or
## [constant Vector2.INF] if the hull marks none.
func berth(fighter: FcLiveShip, carrier: FcLiveShip) -> Vector2:
	var best := Vector2.INF
	var other := bay_for(fighter, carrier)
	for bank in carrier.banks:
		if bank == other or bank.weapon.guidance == FcWeaponRecord.Guidance.BAY and bank.weapon.carried_ship == fighter.record.id:
			for mount in bank.mounts:
				var mouth := carrier.position + on_hull(carrier, carrier.mounts[mount].slot.place())
				if mouth.distance_squared_to(fighter.position) < best.distance_squared_to(fighter.position):
					best = mouth
	return best


## Puts a ship into a bay of its carrier from any distance. Returns [code]false[/code] if the
## carrier has no bay for it.
static func dock(sim: FcSimulation, fighter: FcLiveShip, carrier: FcLiveShip) -> bool:
	var own: FcShipState.FcBank = null
	for bank in carrier.banks:
		if not own and bank.weapon.guidance == FcWeaponRecord.Guidance.BAY and bank.weapon.carried_ship == fighter.record.id:
			own = bank
	var other := bay_for(fighter, carrier) if fighter.carrier < 0 or not own else null
	if other:
		other.guests.append(fighter)
	elif own:
		take_in(sim, fighter, carrier, own)
		return true
	else:
		return false
	_go_inside(sim, fighter, carrier)
	return true


## Puts a ship into a bay as one more of its own fighters.
static func take_in(sim: FcSimulation, fighter: FcLiveShip, carrier: FcLiveShip, bay: FcShipState.FcBank) -> void:
	if bay.rounds <= 0:
		bay.wait = interval_of(sim, carrier, bay)
	FcFitting.set_rounds(carrier, bay, bay.rounds + 1)
	_go_inside(sim, fighter, carrier)


static func _go_inside(sim: FcSimulation, ship: FcLiveShip, carrier: FcLiveShip) -> void:
	var event := sim.world.emit(FcSimEvent.Kind.SHIP_LEFT, ship.position)
	event.actor = ship.id
	event.subject = carrier.id
	ship.gone = true


## Returns a bay of the carrier that takes other ships and has room for this one, or
## [code]null[/code]. Ships that a mission is about never fit.
static func bay_for(ship: FcLiveShip, carrier: FcLiveShip) -> FcShipState.FcBank:
	if ship.rank < 1 or ship.is_objective:
		return null
	for bank in carrier.banks:
		if ship.rank <= bank.weapon.takes_rank and bank.aboard() < bank.count * bank.weapon.max_rounds:
			return bank
	return null


# ---------------------------------------------------------------- guns that fire by themselves

## Fires the point defense of a ship at the nearest threat.
func _defend(sim: FcSimulation, ship: FcActor) -> void:
	if ship.guard_wait > 0.0:
		return
	for bank in ship.guards:
		if bank.wait > 0.0 or not is_ready(sim, ship, bank):
			continue
		var threat := _threat(sim, ship, bank)
		if threat:
			_shoot(sim, ship, bank, lead(ship.position, ship.velocity, bank.weapon, threat), threat.id, threat)
		if sim.rules.whole_turns:
			ship.guard_wait += sim.rules.loop_ticks
			return


## Returns the nearest missile that flies at a ship or its leader, else the nearest small ship that
## attacks one of them, or [code]null[/code].
func _threat(sim: FcSimulation, ship: FcActor, bank: FcActor.FcBank) -> FcBody:
	var weapon := bank.weapon
	var reach := range_of(weapon)
	if weapon.guidance == FcWeaponRecord.Guidance.POINT_DEFENSE:
		reach *= sim.rules.defense_reach
	var within := INF
	if sim.rules.hull_to_hull:                              # from the gun, wherever that stands
		within = reach
		reach += ship.reach
	var nearest := reach * reach
	var best: FcBody = null
	var ship_id := ship.id
	var leader := ship.leader
	var ship_pos := ship.position
	var rules := sim.rules
	var incoming := sim.incoming
	if incoming.has(ship_id):
		for shot: FcLiveShot in incoming[ship_id]:
			var gap := shot.position.distance_squared_to(ship_pos)
			if gap <= nearest and not shot.spent and not shot.weaves and bears(rules, ship, bank, shot, within):
				nearest = gap
				best = shot
	if leader >= 0 and leader != ship_id and incoming.has(leader):
		for shot: FcLiveShot in incoming[leader]:
			var gap := shot.position.distance_squared_to(ship_pos)
			if gap <= nearest and not shot.spent and not shot.weaves and bears(rules, ship, bank, shot, within):
				nearest = gap
				best = shot
	if not best:
		var ship_group := ship.group
		var ship_gov := ship.faction
		var ship_target := ship.target
		for other in sim.small_craft:
			var gap := other.position.distance_squared_to(ship_pos)
			if gap <= nearest and other.group != ship_group and other.dying <= 0.0 and not other.disabled \
					and (not other.hidden or sim.sees_through_cloak(ship_id, other)) \
					and (ship_target == other.id if other.is_player else other.intent.attacks and other.target >= 0 and (other.target == ship_id or other.target == leader)) \
					and (other.faction.is_empty() or other.faction != ship_gov) \
					and bears(rules, ship, bank, other, within):
				nearest = gap
				best = other
	return best


## Fires the gun of a stellar at the nearest enemy in range.
func fire_battery(sim: FcSimulation, body: FcStellarBody) -> void:
	body.wait = maxf(body.wait - STEP, 0.0)
	if body.wait > TAKES_AIM:
		return
	var weapon := body.weapon
	var edge := maxf(body.width * 0.5, body.record.outer_radius())
	var best := _nearest_enemy(sim, body, range_of(weapon) + edge)
	if not best:
		sim.world.aims.erase(body.record.id)
		return
	if sim.world.aims.get(body.record.id, -1) != best.id:
		sim.world.aims[body.record.id] = best.id
		body.wait = TAKES_AIM
	if body.wait > 0.0:
		return
	var spread := int(weapon.inaccuracy)
	var heading := lead(body.position, Vector2.ZERO, weapon, best) \
			+ (sim.world.random.below(2 * spread) - spread if spread > 0 else 0)
	var shot := FcShots.make(sim, weapon, heading)
	shot.life += edge / maxf(weapon.speed, 1.0)
	shot.faction = body.record.faction
	shot.garrison_of = body.record.id
	shot.battery = body.record.id
	shot.target = best.id
	shot.velocity = FcBody.direction(heading) * weapon.speed
	shot.appear_at(body.position, heading)
	FcShots.release(sim, shot)
	var event := sim.world.emit(FcSimEvent.Kind.SHOT_FIRED, body.position)
	event.subject = best.id
	event.record = weapon.id
	event.amount = 1.0
	body.volleys += 1
	var interval := sim.rules.wait_of(maxf(weapon.reload, 0.0 if sim.rules.whole_turns else 1.0))
	body.wait += interval
	if weapon.burst_count > 0 and body.volleys >= weapon.burst_count:
		body.volleys = 0
		body.wait += sim.rules.wait_of(weapon.burst_reload) - interval


static func _nearest_enemy(sim: FcSimulation, body: FcStellarBody, reach: float) -> FcActor:
	var place := body.record
	if not sim.driver or (place.has(&"fires_if_provoked") and not body.provoked):
		return null
	var is_players := sim.host.owns(place)      # its guns never fire at the player's side
	var harmless := body.weapon.has(&"cannot_kill") or body.weapon.mass_damage <= 0.0
	var people: FcFactionRecord = sim.world.campaign.find(FcRecord.FACTION, place.faction)
	var at := body.position
	var nearest := reach * reach
	var best: FcActor = null
	for all: Array in [sim.fleet, sim.world.actors]:
		for ship: FcActor in all:
			var gap := ship.position.distance_squared_to(at)
			if gap <= nearest and not ship.hidden and ship.dying <= 0.0 and not ship.is_away() and not (harmless and ship.disabled) \
					and ship.garrison_of != place.id and not (is_players and ship.player_side) \
					and sim.driver.hostile(people, ship):
				nearest = gap
				best = ship
	return best
