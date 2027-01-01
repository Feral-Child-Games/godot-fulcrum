class_name FcRocks
extends Object
## Asteroids, and the boxes of cargo that they leave behind. The simulation keeps as many asteroids
## around the player's view as the system has. One that drifts out of that area is removed, and
## another one comes in.

const STEP := FcCampaignRules.TICKS_PER_STEP
const MOST_BOXES := 64              ## Most boxes at once.
## How far the area with asteroids extends beyond the player's view, in units.
const MARGIN := 128.0
## Distance from the hull at which a ship picks up a box, in units.
const BOX_SIZE := 10.0


## Fills the area around the player's view with the asteroids of the system. Called at the start of
## a visit.
static func fill(sim: FcSimulation) -> void:
	var world := sim.world
	for i in mini(world.system.asteroid_count, sim.rules.most_rocks):
		var half := _half_view(sim)
		var where := Vector2(_between(sim, -half.x, half.x), _between(sim, -half.y, half.y))
		var drift := Vector2(world.random.spread(200), world.random.spread(200)) * 0.01
		_add(sim, _pick(sim), sim.view_centre() + where, drift * sim.rules.rock_speed * 0.5)


static func _half_view(sim: FcSimulation) -> Vector2:
	return sim.view_size * 0.5 + Vector2(MARGIN, MARGIN)


static func _between(sim: FcSimulation, low: float, high: float) -> float:
	return low + (high - low) * sim.world.random.below(1001) / 1000.0


static func _pick(sim: FcSimulation) -> FcWorldRecords.FcAsteroid:
	var kinds := sim.world.system.asteroid_types
	if not kinds.is_empty():
		return sim.world.campaign.find(FcRecord.ASTEROID, kinds[sim.world.random.below(kinds.size())])
	var all := sim.world.campaign.all(FcRecord.ASTEROID)
	return null if all.is_empty() else all[sim.world.random.below(all.size())]


## Adds an asteroid at the edge of the area if there are fewer than the system has. Fragments count
## too.
static func _bring_in(sim: FcSimulation) -> void:
	if sim.world.rocks.size() >= mini(sim.world.system.asteroid_count, sim.rules.most_rocks):
		return
	var random := sim.world.random
	var half := _half_view(sim)
	var where := Vector2(_between(sim, -half.x, half.x), _between(sim, -half.y, half.y))
	var side := -1.0 if random.below(2) == 0 else 1.0
	if random.below(2) == 0:
		where.x = side * half.x
	else:
		where.y = side * half.y
	var drift := Vector2(random.below(200) * -signf(where.x), random.below(200) * -signf(where.y)) * 0.01
	_add(sim, _pick(sim), sim.view_centre() + where, drift * sim.rules.rock_speed * 0.5)


static func _add(sim: FcSimulation, record: FcWorldRecords.FcAsteroid, where: Vector2, drift: Vector2) -> void:
	if not record:
		return
	var random := sim.world.random
	var rock := FcLiveRock.new()
	rock.id = sim.world.new_id()
	rock.record = record
	rock.strength = record.strength
	rock.spin = record.spin * (80 + random.below(41)) * 0.01 * (1.0 if random.below(2) == 0 else -1.0)
	rock.velocity = drift
	rock.radius = sim.world.campaign.width_of(record) * 0.5
	rock.appear_at(where, random.below(360))
	while sim.world.rocks.any(func(other: FcRockState) -> bool: return other.place == rock.place):
		rock.place += 1
	sim.world.rocks.append(rock)


## Moves asteroids and boxes by one step.
static func move(sim: FcSimulation) -> void:
	sim.world.rocks.assign(_by_ways(sim) if sim.other_rocks else drift(sim, sim.world.rocks))
	_bring_in(sim)
	_move_boxes(sim)


## Moves the asteroids whose kind has a movement of its own after all others.
static func _by_ways(sim: FcSimulation) -> Array[FcRockState]:
	var usual: Array[FcRockState] = []
	var others: Dictionary[FcMovement, Array] = {}
	for rock in sim.world.rocks:
		if rock.record.movement:
			others.get_or_add(rock.record.movement, [] as Array[FcRockState]).append(rock)
		else:
			usual.append(rock)
	var kept := drift(sim, usual)
	for movement in others:
		kept.append_array(movement.move_rocks(sim, others[movement]))
	return kept


## Moves asteroids in the default way: they drift and turn. Returns those that are still in the area
## around the player's view. An [FcMovement] can call it from [method FcMovement.move_rocks].
static func drift(sim: FcSimulation, rocks: Array[FcRockState]) -> Array[FcRockState]:
	var middle := sim.view_centre()
	var half := _half_view(sim)
	var kept: Array[FcRockState] = []
	for rock: FcLiveRock in rocks:
		rock.remember()
		rock.position += rock.velocity * STEP
		rock.heading = wrapf(rock.heading + rock.spin * STEP, 0.0, 360.0)
		var gap := rock.position - middle
		if absf(gap.x) <= half.x and absf(gap.y) <= half.y:
			kept.append(rock)
	return kept


## Hits an asteroid with a weapon. Only its energy damage counts. [param way] is the direction of
## the hit, and the asteroid is pushed that way.
static func hit(sim: FcSimulation, rock: FcLiveRock, weapon: FcWeaponRecord, way: Vector2) -> void:
	if rock.strength < 0.0:
		return
	rock.struck = way
	_tell(sim, FcSimEvent.Kind.ROCK_HIT, rock)
	rock.strength -= weapon.energy_damage * (sim.rules.mining if weapon.has(&"breaks_rocks") else 1.0)
	if rock.record.mass > 0.0:
		sim.rules.physics.blow_rock(sim.rules, rock, weapon.impact)


## Damages an asteroid in a collision, without pushing it.
static func wear(sim: FcSimulation, rock: FcLiveRock, amount: float, way: Vector2) -> void:
	if rock.strength < 0.0:
		return
	rock.struck = way
	_tell(sim, FcSimEvent.Kind.ROCK_HIT, rock)
	rock.strength -= amount


static func _tell(sim: FcSimulation, kind: FcSimEvent.Kind, rock: FcLiveRock) -> void:
	var event := sim.world.emit(kind, rock.position)
	event.record = rock.record.id
	event.subject = rock.id
	event.way = rock.struck
	event.drift = rock.velocity


## Breaks every asteroid that has no strength left into its fragments and cargo.
static func break_up(sim: FcSimulation) -> void:
	var broken: Array[FcLiveRock] = []
	for rock: FcLiveRock in sim.world.rocks:
		if rock.strength < 0.0:
			broken.append(rock)
	for rock in broken:
		_tell(sim, FcSimEvent.Kind.ROCK_BROKEN, rock)
		_spill(sim, rock)           # it still takes up its own room among them
		sim.world.rocks.erase(rock)


static func _spill(sim: FcSimulation, rock: FcLiveRock) -> void:
	var random := sim.world.random
	var record := rock.record
	if record.fragment_count > 0 and not record.fragments.is_empty():
		for i in random.below(record.fragment_count) + floori(record.fragment_count * 0.5):
			if sim.world.rocks.size() < sim.rules.most_rocks:
				var kind := record.fragments[random.below(record.fragments.size())]
				var drift := Vector2(random.spread(100), random.spread(100)) * 0.01
				_add(sim, sim.world.campaign.find(FcRecord.ASTEROID, kind), rock.position, drift * sim.rules.piece_speed)
	if record.yield_count <= 0 or record.yield_good.is_empty():
		return
	for i in floori(record.yield_count * (50 + random.below(101)) * 0.01):
		if sim.world.boxes.size() >= MOST_BOXES:
			return
		var box := FcBoxState.new()
		box.id = sim.world.new_id()
		box.good = record.yield_good
		box.rock = record.id
		box.life = 300 + random.below(200)
		box.velocity = rock.velocity + Vector2(random.spread(100), random.spread(100)) * 0.01
		box.appear_at(rock.position, random.below(360))
		sim.world.boxes.append(box)


## Drops up to [param count] empty boxes behind the player's ship and emits
## [constant FcSimEvent.CARGO_THROWN]. The boxes are only drawn.
static func throw_out(sim: FcSimulation, count: int) -> void:
	var ship := sim.own_ship()
	if not ship:
		return
	var random := sim.world.random
	sim.world.emit(FcSimEvent.Kind.CARGO_THROWN, ship.position).actor = ship.id
	for i in mini(count, MOST_BOXES - sim.world.boxes.size()):
		var box := FcBoxState.new()
		box.id = sim.world.new_id()
		box.life = 180 + random.below(90)
		var back := Vector2.DOWN.rotated(deg_to_rad(ship.heading))
		box.velocity = ship.velocity + back.rotated(deg_to_rad(random.below(30) - random.below(15))) * (30 + random.below(40)) * 0.01
		box.appear_at(ship.position + back * ship.width * 0.5, random.below(360))
		sim.world.boxes.append(box)


static func _move_boxes(sim: FcSimulation) -> void:
	if sim.world.boxes.is_empty():
		return
	var kept: Array[FcBoxState] = []
	for box in sim.world.boxes:
		box.remember()
		box.position += box.velocity * STEP
		box.life -= STEP
		if box.life > 0.0 and not (box.good and _is_scooped(sim, box)):
			kept.append(box)
	sim.world.boxes.assign(kept)


static func _is_scooped(sim: FcSimulation, box: FcBoxState) -> bool:
	for ship in sim.fleet:
		# Others do so only if it is their hull's trade and they work for themselves.
		if not ship.figures.has(&"mining_scoop") or not ship.is_own and (not ship.record.has(&"scoops") or ship.leader >= 0) \
				or ship.disabled or ship.dying > 0.0 or ship.is_away() \
				or ship.position.distance_to(box.position) > ship.reach + BOX_SIZE \
				or ship.space and not ship.space.is_near(0.0, ship.reach + BOX_SIZE):
			continue
		if ship.is_own:
			if sim.free_hold() < 1:
				continue
			var hold := sim.host.cargo()
			hold[box.good] = hold.get(box.good, 0) + 1
		else:
			var full := 0
			for good in ship.cargo:
				full += ship.cargo[good]
			if full >= ship.record.cargo:
				continue
			ship.cargo[box.good] = ship.cargo.get(box.good, 0) + 1
		var event := sim.world.emit(FcSimEvent.Kind.CARGO_COLLECTED, box.position)
		event.actor = ship.id
		event.record = box.good
		event.amount = 1.0
		return true
	return false
