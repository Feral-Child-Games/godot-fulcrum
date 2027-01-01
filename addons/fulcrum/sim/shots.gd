class_name FcShots
extends Object
## What shots do between firing and hitting: they move, home in on targets, split and expire.
## [FcContacts] finds what they hit.

const STEP := FcCampaignRules.TICKS_PER_STEP
## Degrees per tick that the nose of a bomb turns toward its motion.
const NOSE_SWING := 1.59
## Distance along each axis, in units, within which a decoy shot draws off a missile.
const LURE_BOX := 200.0
## Degrees off the nose within which a decoy shot draws off a missile.
const LURE_CONE := 11.0
## Chance per step that a missile follows a decoy shot.
const LURE_CHANCE := 1.0 - pow(1.0 - 1.0 / 15.0, STEP)
const MOST_GENERATIONS := 8         ## Submunitions split at most this many times.


## Returns a new shot with everything that depends on its weapon. The caller sets its owner,
## position and velocity, and passes it to [method release].
static func make(sim: FcSimulation, weapon: FcWeaponRecord, heading: float) -> FcLiveShot:
	var random := sim.world.random
	var rules := sim.rules
	var by := weapon.guidance
	var shot := FcLiveShot.new()
	shot.id = sim.world.new_id()
	shot.weapon = weapon
	shot.life = weapon.life
	shot.heading = wrapf(heading, 0.0, 360.0)
	shot.mass_damage = weapon.mass_damage
	shot.energy_damage = weapon.energy_damage
	shot.durability = weapon.durability
	shot.fuse = weapon.fuse_radius
	shot.radius = sim.shot_radius(weapon)
	shot.small_radius = rules.physics.small_radius(shot)
	shot.against_missiles = by == FcWeaponRecord.Guidance.POINT_DEFENSE
	match by:
		FcWeaponRecord.Guidance.HOMING:
			shot.way = FcLiveShot.Way.HOMING
			shot.delay = rules.homing_delay
			for i in 4:
				shot.jam_rolls[i] = random.below(weapon.jam_weakness[i] + 1)
			shot.weaves = weapon.has(&"confused_by_static") \
					and random.percent(sim.world.system.interference * rules.loop_ticks)
		FcWeaponRecord.Guidance.ROCKET:
			shot.way = FcLiveShot.Way.ROCKET
			shot.keeps = rules.rocket_keeps
		FcWeaponRecord.Guidance.BOMB: shot.way = FcLiveShot.Way.BOMB
	return shot


## Adds a shot to the world at the end of the step. Returns [code]false[/code] if there are too many
## shots and it is lost; see [member FcCampaignRules.most_shots].
static func release(sim: FcSimulation, shot: FcLiveShot) -> bool:
	if sim.world.shots.size() + sim.fresh.size() >= sim.rules.most_shots:
		return false
	sim.fresh.append(shot)
	return true


## Returns the greatest distance from its position at which a shot can hit in one step.
static func step_of(shot: FcLiveShot) -> float:
	var speed := shot.velocity.length() + (shot.weapon.speed if shot.way == FcLiveShot.Way.ROCKET else 0.0)
	return speed * STEP + shot.fuse + maxf(shot.radius, shot.small_radius)


## Moves all shots by one step. Shots of weapons with a movement of their own are passed to it.
static func move(sim: FcSimulation) -> void:
	sim.incoming.clear()
	sim.missiles.clear()
	sim.defense_shots = 0
	if not sim.other_shots:
		fly(sim, sim.world.shots)
		return
	var usual: Array[FcShotState] = []
	var others: Dictionary[FcMovement, Array] = {}
	for shot in sim.world.shots:
		if shot.weapon.movement:
			others.get_or_add(shot.weapon.movement, [] as Array[FcShotState]).append(shot)
		else:
			usual.append(shot)
	fly(sim, usual)
	for movement in others:
		movement.move_shots(sim, others[movement])


## Moves shots in the default way: they age, are guided and move on. An [FcMovement] can call it
## from [method FcMovement.move_shots].
static func fly(sim: FcSimulation, shots: Array[FcShotState]) -> void:
	for shot: FcLiveShot in shots:
		shot.was_position = shot.position
		shot.age += STEP
		shot.life -= STEP
		if shot.life < 0.0:
			_expire(sim, shot)
			continue
		if shot.way != FcLiveShot.Way.STRAIGHT:
			_steer(sim, shot)
		elif shot.against_missiles:
			sim.defense_shots += 1
		shot.position += shot.velocity * STEP


static func _steer(sim: FcSimulation, shot: FcLiveShot) -> void:
	var weapon := shot.weapon
	var before := shot.heading
	shot.was_heading = before
	if shot.way == FcLiveShot.Way.ROCKET:
		var keeps := shot.keeps
		shot.velocity = shot.velocity * keeps + FcBody.direction(before) * weapon.speed * (1.0 - keeps)
		return
	if shot.way == FcLiveShot.Way.BOMB:
		if shot.velocity.length_squared() > 0.0025:
			FcFlight.face(shot, FcFlight.bearing(shot.velocity), NOSE_SWING * STEP)
		return

	var turns := STEP / sim.rules.loop_ticks
	if shot.weaves:
		if shot.age > shot.delay:   # all of them to the same side, all the time
			var is_left := fmod(sim.world.step * turns, sim.rules.weave_turns * 2.0) < sim.rules.weave_turns
			shot.heading += weapon.turn_rate * turns * (-1.0 if is_left else 1.0)
		if weapon.has(&"may_turn_on_owner"):
			_turn_coat(sim, shot, sim.rules.treason_lost)
	elif shot.astray:
		var lure := _lure(sim, shot.target)
		if lure and shot.age > shot.delay:                   # once that is gone it flies straight on
			sim.rules.physics.turn_missile(shot, FcFlight.bearing(lure.position - shot.position), weapon.turn_rate, turns)
	else:
		_chase(sim, shot)
	if shot.heading != before or shot.age <= STEP:
		shot.velocity = FcBody.direction(shot.heading) * weapon.speed
	var noticed := sim.rules.missile_noticed
	if shot.from_player and shot.age >= noticed and shot.age - STEP < noticed and sim.world.actor(shot.target):
		var event := sim.world.emit(FcSimEvent.Kind.INCOMING, shot.position)
		event.actor = shot.owner
		event.subject = shot.target
		event.record = weapon.id
		event.direct = true
		event.aimed = true
	sim.missiles.append(shot)
	if shot.target >= 0 and not shot.astray and not weapon.has(&"ignored_by_point_defense"):
		var list: Array = sim.incoming.get_or_add(shot.target, [])
		list.append(shot)


## Turns a homing shot toward its target. It can lose the target or follow a decoy from the start,
## but turns only after its [member FcLiveShot.delay].
static func _chase(sim: FcSimulation, shot: FcLiveShot) -> void:
	var weapon := shot.weapon
	var rules := sim.rules
	if weapon.has(&"decoyed_by_shots") and shot.age > shot.delay and sim.world.random.percent(LURE_CHANCE * 100.0) \
			and _follow_decoy(sim, shot):
		return
	var target := sim.world.actor(shot.target)
	if target:
		var gap := target.position - shot.position
		var toward := FcFlight.bearing(gap)
		var most := weapon.turn_rate
		var treason := weapon.has(&"may_turn_on_owner")
		if target.confuses(shot):
			most = -most if weapon.has(&"flees_when_jammed") else 0.0
			if treason and _turn_coat(sim, shot, rules.treason_jammed):
				return
		if target.hidden and not sim.sees_through_cloak(shot.owner, target):
			most = 0.0
			if treason and _turn_coat(sim, shot, rules.treason_lost):
				return
		if weapon.has(&"needs_target_ahead") and absf(gap.x) < rules.lock_box and absf(gap.y) < rules.lock_box:
			var lost := absf(FcFlight.turn_between(shot.heading, toward)) > rules.lock_cone
			if sim.world.in_space:
				var up := FcSpaceShots.ahead_of(sim, shot, target)
				lost = up.x < rules.lock_box and up.y > rules.lock_cone
			if lost:
				shot.target = -1
		if most != 0.0 and shot.age > shot.delay:
			sim.rules.physics.turn_missile(shot, toward, most, STEP)
	elif shot.target >= 0:
		shot.inert = true           # what it was after is gone
		return
	if weapon.has(&"decoyed_by_rocks") and not sim.world.rocks.is_empty() \
			and sim.world.random.percent(rules.percent_a_step(rules.decoy_chance)):
		for rock in sim.world.rocks:
			var off := rock.position - shot.position
			if absf(off.x) < rules.decoy_box and absf(off.y) < rules.decoy_box \
					and (not sim.world.in_space or absf(sim.world.space_shots[shot.id].height) < rules.decoy_box) \
					and absf(FcFlight.turn_between(shot.heading, FcFlight.bearing(off))) < rules.decoy_cone:
				shot.target = rock.id
				shot.astray = true
				return


## Makes a shot turn on the ship that fired it, with this chance per turn of the game loop. Returns
## [code]true[/code] if it did. It then belongs to no faction.
static func _turn_coat(sim: FcSimulation, shot: FcLiveShot, chance: float) -> bool:
	if not sim.world.random.percent(sim.rules.percent_a_step(chance)):
		return false
	shot.weaves = false
	shot.target = shot.owner
	shot.owner_group = -1
	shot.faction = &""
	return true


## Returns the asteroid or shot that a shot has been drawn off to, or [code]null[/code].
static func _lure(sim: FcSimulation, id: int) -> FcBody:
	for rock in sim.world.rocks:
		if rock.id == id:
			return rock
	for other in sim.world.shots:
		if other.id == id and not other.spent:
			return other
	return null


## Makes a missile follow the first decoy shot ahead of it that another ship fired. Returns
## [code]true[/code] if there is one.
static func _follow_decoy(sim: FcSimulation, shot: FcLiveShot) -> bool:
	for other in sim.world.shots:
		if not other.weapon.has(&"decoy") or other.owner == shot.owner or other.spent:
			continue
		var off := other.position - shot.position
		if absf(off.x) < LURE_BOX and absf(off.y) < LURE_BOX \
				and (not sim.world.in_space or absf(sim.world.space_shots[other.id].height - sim.world.space_shots[shot.id].height) < LURE_BOX) \
				and absf(FcFlight.turn_between(shot.heading, FcFlight.bearing(off))) < LURE_CONE:
			shot.target = other.id
			shot.astray = true
			return true
	return false


static func _expire(sim: FcSimulation, shot: FcLiveShot) -> void:
	shot.spent = true
	var weapon := shot.weapon
	if weapon.has(&"explodes_at_end") and not weapon.has(&"planet_class"):
		burst(sim, shot, shot.position, null)
	if not weapon.has(&"no_subs_at_end"):
		split(sim, shot, sim.world.actor(shot.target))


## Emits the explosion of a shot that hit no hull, and applies its blast. [param struck] is the ship
## that set off its fuse, which the blast spares, or [code]null[/code]. With [param at_rock], it
## exploded on an asteroid.
static func burst(sim: FcSimulation, shot: FcLiveShot, where: Vector2, struck: FcActor, at_rock := false) -> void:
	var world := sim.world
	var event := world.emit(FcSimEvent.Kind.SHOT_BURST, where)
	event.actor = shot.owner
	event.record = shot.weapon.id
	if world.in_space:
		event.rise.x = world.space_shots[shot.id].height
	# At an asteroid only what the player fired spreads to ships.
	if not at_rock or shot.from_player:
		FcContacts.blast(sim, shot, where, struck)


## Returns [param amount] of damage less what the shot has lost in flight.
static func faded(shot: FcLiveShot, amount: float) -> float:
	if shot.weapon.damage_decay <= 0.0:
		return amount
	return maxf(amount - floorf(shot.age / shot.weapon.damage_decay), 0.0)


## Releases the submunitions of a shot, after its fuse went off or its life ended. They aim at
## [param at], or at the target of the shot if it is [code]null[/code].
static func split(sim: FcSimulation, shot: FcLiveShot, at: FcActor) -> void:
	var weapon := shot.weapon
	if weapon.sub_count <= 0 or weapon.sub_weapon.is_empty() or shot.generation >= MOST_GENERATIONS:
		return
	if weapon.sub_limit > 0 and shot.generation >= weapon.sub_limit:
		return
	var kind: FcWeaponRecord = sim.world.campaign.find(FcRecord.WEAPON, weapon.sub_weapon)
	if not kind or kind.is_beam() or kind.guidance == FcWeaponRecord.Guidance.BAY:
		return
	var event := sim.world.emit(FcSimEvent.Kind.SHOT_FIRED, shot.position)
	event.record = kind.id
	event.amount = weapon.sub_count
	var target := at.id if at and not shot.against_missiles else shot.target
	var middle := shot.heading
	var first := sim.fresh.size()
	for i in weapon.sub_count:
		if i == 0 and weapon.has(&"subs_seek_nearest") and not shot.against_missiles:
			var found := FcContacts.nearest_victim(sim, _child(sim, shot, kind, middle),
					sim.world.space_shots[shot.id].height if sim.world.in_space else 0.0)
			at = found if found else at
			if at:
				target = at.id
				middle = FcFlight.bearing(at.position - shot.position)
		var heading := middle
		if weapon.sub_fan:
			heading += weapon.sub_spread * (i - (weapon.sub_count - 1) * 0.5)
		elif weapon.sub_spread >= 1.0:
			heading += sim.world.random.spread(int(weapon.sub_spread))
		var made := _child(sim, shot, kind, heading)
		made.target = target
		made.astray = shot.astray and target == shot.target
		if not release(sim, made):
			break
	if sim.world.in_space:
		FcSpaceShots.come_out(sim, shot, first)


## Returns a submunition of [param shot] at its position, without a target.
static func _child(sim: FcSimulation, shot: FcLiveShot, kind: FcWeaponRecord, heading: float) -> FcLiveShot:
	var made := make(sim, kind, heading)
	made.owner = shot.owner
	made.owner_group = shot.owner_group
	made.faction = shot.faction
	made.garrison_of = shot.garrison_of
	made.battery = shot.battery
	made.from_player = shot.from_player
	made.player_side = shot.player_side
	made.spares_player = shot.spares_player
	made.generation = shot.generation + 1
	made.velocity = shot.velocity if made.way == FcLiveShot.Way.ROCKET else FcBody.direction(made.heading) * kind.speed
	made.appear_at(shot.position, made.heading)
	return made
