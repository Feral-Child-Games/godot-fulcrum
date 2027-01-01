class_name FcBeams
extends Object
## Beams. A beam follows its ship, stops at the first hull or asteroid and does its damage once per
## tick, or once per turn with the rule [member FcCampaignRules.whole_turns].

const STEP := FcCampaignRules.TICKS_PER_STEP
## Least half width of a beam for hits, in units, so that thin beams do not pass between hulls.
const WIDER := 2.0
## Time that a beam with [code]damage_decay[/code] stays visible, in ticks or turns, less its
## [code]beam_falloff[/code].
const FADES := 15.0


## Starts a beam from a barrel of a mount. [param mount] is -1 if the hull has no slots, and
## [param target] is -1 for none.
static func start(sim: FcSimulation, ship: FcActor, weapon: FcWeaponRecord, muzzle: int, mount: int, target: int) -> void:
	var world := sim.world
	if world.beams.size() >= sim.rules.most_beams:
		return
	var owner := ship.id
	var on := ship.mounts[mount] if mount >= 0 else null
	var beam := FcLiveBeam.new()
	beam.id = world.new_id()
	beam.weapon = weapon
	beam.owner = owner
	beam.target = target
	beam.muzzle = muzzle
	beam.mount = mount
	beam.size = on.slot.size if on else FcActorRecord.size_for(ship.width)
	beam.group = hash([owner, weapon.id, on.battery if on else -1, target])
	beam.life = weapon.life
	if weapon.damage_decay > 0.0:
		beam.life += maxf(FADES - (weapon.beam_falloff if weapon.lightning_density <= 0 else 0.0), 0.0)
	beam.life *= sim.rules.beam_ticks()
	world.beams.append(beam)


## Moves all beams by one step, applies their damage and removes those that have ended.
static func run(sim: FcSimulation) -> void:
	var kept: Array[FcBeamState] = []
	for beam: FcLiveBeam in sim.world.beams:
		if beam.life > 0.0 and _shine(sim, beam):
			beam.life -= STEP
			kept.append(beam)
	sim.world.beams.assign(kept)


## Moves one beam by a step. Returns [code]false[/code] if its ship is disabled or gone, or its
## target is.
static func _shine(sim: FcSimulation, beam: FcLiveBeam) -> bool:
	var ship := sim.world.actor(beam.owner)
	if not ship or not ship.is_able():
		return false
	var weapon := beam.weapon
	var mount := beam.mount
	var is_mounted := mount >= 0 and mount < ship.mounts.size()
	var toward := Vector2.INF
	var from := ship.position + (FcGunnery.stands_at(ship, ship.mounts[mount].slot, toward) if is_mounted \
			else _without_mount(ship, weapon, beam.muzzle))
	var heading := ship.heading
	var guidance := weapon.guidance
	var is_fixed := guidance == FcWeaponRecord.Guidance.FIXED_BEAM
	var aimed_at: FcBody = null if is_fixed and not is_mounted else sim.world.actor(beam.target)
	if is_mounted:
		var slot := ship.mounts[mount].slot
		heading = FcGunnery.base_way(ship, slot, toward) + slot.facing + FcGunnery.toe_in(sim.rules, ship, weapon, slot, aimed_at)
	var missile: FcLiveShot = null
	if not is_fixed:
		if guidance == FcWeaponRecord.Guidance.POINT_DEFENSE_BEAM and not aimed_at:
			missile = _missile(sim, ship, beam.target)
			aimed_at = missile
		if not aimed_at or aimed_at is FcActor and (aimed_at as FcActor).is_away():
			return false
		if missile and missile.position.distance_to(from) > weapon.beam_length:
			return false
		toward = aimed_at.position
		if is_mounted:
			from = ship.position + FcGunnery.stands_at(ship, ship.mounts[mount].slot, toward)
		heading = FcGunnery.lead(from, ship.velocity, weapon, aimed_at)
	if is_mounted:                  # aimed about where it turns, but it shines from its mouth
		from = ship.position + FcGunnery.leaves_at(ship, weapon, beam.muzzle, mount, heading, toward)
	var strikes := beam.next_harm <= 0.0
	if strikes:
		beam.next_harm += sim.rules.beam_ticks()
	beam.next_harm -= STEP
	if guidance != FcWeaponRecord.Guidance.POINT_DEFENSE_BEAM:
		var spread := int(weapon.inaccuracy)
		if strikes and spread > 0:
			beam.jitter = sim.world.random.below(2 * spread) - spread
		heading += beam.jitter
	beam.bearing = heading
	beam.from = from
	beam.to = from + FcBody.direction(heading) * weapon.beam_length
	beam.hit = -1
	beam.is_stopped = missile != null
	if missile:
		beam.to = missile.position
		if strikes:
			FcContacts.wear_down(sim, missile, weapon)
		return true

	var struck := _first_hull(sim, ship, beam, sim.ship_grid.cells)
	if not sim.world.actors.is_empty():             # the ships have cut it short, so what it finds here stands before them
		var nearer := _first_hull(sim, ship, beam, sim.actor_grid.cells)
		struck = nearer if nearer else struck
	var rock := _first_rock(sim, beam)
	beam.is_stopped = rock != null or struck != null
	if rock:
		if strikes:
			FcRocks.hit(sim, rock, weapon, FcBody.direction(heading))
	elif struck:
		beam.hit = struck.id
		if strikes:
			_strike(sim, ship, struck, beam)
	return true


## Returns where a beam leaves a hull without slots: at the exit point of the weapon, or at the bow
## if that is close to the middle.
static func _without_mount(ship: FcActor, weapon: FcWeaponRecord, turn: int) -> Vector2:
	var place := FcGunnery.muzzle(ship, weapon, turn)
	return place if place.length() > ship.reach * 0.1 else FcBody.direction(ship.heading) * ship.reach * 0.8


static func _missile(sim: FcSimulation, ship: FcActor, id: int) -> FcLiveShot:
	for aimed_at: int in [ship.id, ship.leader]:
		for shot: FcLiveShot in sim.incoming.get(aimed_at, []):
			if shot.id == id and not shot.spent:
				return shot
	return null


## Shortens the beam to the nearest hull on its line and returns that ship or actor, or
## [code]null[/code].
static func _first_hull(sim: FcSimulation, ship: FcActor, beam: FcLiveBeam, cells: Dictionary[Vector2i, Array]) -> FcActor:
	var weapon := beam.weapon
	var from := beam.from
	var to := beam.to
	var way := to - from
	var thick := maxf(WIDER, weapon.beam_width * 0.5)
	var low := Vector2i((from.min(to) * FcGrid.SHARE).floor())
	var high := Vector2i((from.max(to) * FcGrid.SHARE).floor())
	var best: FcActor = null
	var nearest := way.length()
	var look := sim.looks + 1
	sim.looks = look
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var key := Vector2i(x, y)
			if not cells.has(key):
				continue
			for other: FcActor in cells[key]:
				if other.mark == look:
					continue
				other.mark = look
				if not _may_touch(ship, weapon, other):
					continue
				var where := other.position
				if other.edge:
					var at := Geometry2D.get_closest_point_to_segment(where, from, to)
					if at.distance_squared_to(where) < other.reach * other.reach:
						var cut := FcHullEdge.cuts(other.edge, FcHullEdge.turned(other, from - where, to - where))
						if cut < nearest:
							nearest = cut
							best = other
					continue
				var axis := other.axis
				var ends := Geometry2D.get_closest_points_between_segments(from, to, where - axis, where + axis)
				var skin := other.girth + thick
				var gap := ends[0].distance_squared_to(ends[1])
				if gap > skin * skin:
					continue
				var along := from.distance_to(ends[0]) - sqrt(skin * skin - gap)
				if along < nearest:
					nearest = maxf(along, 0.0)
					best = other
	if best:
		beam.to = from + way.normalized() * nearest
	return best


## Returns [code]true[/code] if a beam of [param ship] can hit [param other]. Beams only spare the
## ship's leader and followers. The player's group never hits its own members. A ship that is
## breaking up still stops beams.
static func _may_touch(ship: FcActor, weapon: FcWeaponRecord, other: FcActor) -> bool:
	if other == ship or other.leader == ship.id or ship.leader == other.id or other.is_away():
		return false
	if ship.player_side and (other.player_side or other.spares_player):
		return false
	if ship.spares_player and other.player_side:
		return false
	return weapon.mask_bits & other.record.layer_bits != 0


## Shortens the beam to the nearest asteroid on its line and returns it, or [code]null[/code].
static func _first_rock(sim: FcSimulation, beam: FcLiveBeam) -> FcLiveRock:
	if sim.world.rocks.is_empty() or not beam.weapon.mask_bits & FcCollisionLayers.ROCKS:
		return null
	var best: FcLiveRock = null
	var nearest := beam.from.distance_to(beam.to)
	for rock: FcLiveRock in sim.world.rocks:
		var at := Geometry2D.get_closest_point_to_segment(rock.position, beam.from, beam.to)
		var off := at.distance_to(rock.position)
		if off <= rock.radius:
			var along := maxf(beam.from.distance_to(at) - sqrt(rock.radius * rock.radius - off * off), 0.0)       # on its face, not in its middle
			if along < nearest:
				nearest = along
				best = rock
	if best:
		beam.to = beam.from.move_toward(beam.to, nearest)
	return best


static func _strike(sim: FcSimulation, ship: FcActor, other: FcActor, beam: FcLiveBeam) -> void:
	var weapon := beam.weapon
	var hit := FcImpact.new()
	hit.ship = other
	hit.weapon = weapon
	hit.by = ship.id
	hit.aimed = other.id == (beam.target if beam.target >= 0 else ship.target)
	hit.mass = weapon.mass_damage
	hit.energy = weapon.energy_damage
	hit.ion = weapon.ion_damage
	hit.push = weapon.impact
	hit.pierces = weapon.has(&"pierces_shield")
	hit.spares = weapon.has(&"cannot_kill") or sim.wants_prize(ship.id, other)
	hit.where = beam.to
	hit.from = ship.position        # it pushes from the ship, not from where it strikes
	hit.way = FcBody.direction(beam.bearing)
	if weapon.impact < 0.0:
		var holder := ship as FcLiveShip
		var held := other as FcLiveShip   # what is no ship no tractor beam holds, and has none itself
		hit.push = ship.rules.physics.pull(ship.rules, holder, held, weapon.impact) if holder and held else 0.0
	sim.impacts.append(hit)
