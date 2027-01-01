class_name FcSpaceBeams
extends Object
## Beams in systems where ships fly in 3D. They stop at the first hull in their way. How long they
## last, what they damage and which ships they spare is the same as in [FcBeams].


## Moves all beams by one step, applies their damage and removes those that have ended. Called
## instead of [method FcBeams.run].
static func run(sim: FcSimulation) -> void:
	var kept: Array[FcBeamState] = []
	for beam: FcLiveBeam in sim.world.beams:
		if beam.life > 0.0 and _shine(sim, beam):
			beam.life -= FcBeams.STEP
			kept.append(beam)
	sim.world.beams.assign(kept)


## Moves one beam by a step. Returns [code]false[/code] if its ship is disabled or gone, or its
## target is.
static func _shine(sim: FcSimulation, beam: FcLiveBeam) -> bool:
	var ship := sim.world.actor(beam.owner)
	if not ship or not ship.is_able():
		return false
	var weapon := beam.weapon
	var mark := sim.world.actor(beam.target)
	if beam.target < 0 and ship.intent.aim.is_finite():
		mark = (sim.gunnery as FcSpaceGunnery).aim_of(ship)
	var toward: FcBody = null
	var missile: FcLiveShot = null
	if weapon.guidance != FcWeaponRecord.Guidance.FIXED_BEAM:
		toward = mark
		if weapon.guidance == FcWeaponRecord.Guidance.POINT_DEFENSE_BEAM and not mark:
			missile = FcBeams._missile(sim, ship, beam.target)
			toward = missile
		if not toward or toward is FcActor and (toward as FcActor).is_away():
			return false
	var gun := (sim.gunnery as FcSpaceGunnery).line(sim, ship, weapon, beam.mount, beam.muzzle, toward, mark)
	var strikes := beam.next_harm <= 0.0
	if strikes:
		beam.next_harm += sim.rules.beam_ticks()
	beam.next_harm -= FcBeams.STEP
	if missile:
		_lay(beam, gun.origin, FcSpaceShots.place_of(sim.world, missile))
		beam.hit = -1
		beam.is_stopped = true
		if gun.origin.distance_to(FcSpaceShots.place_of(sim.world, missile)) > weapon.beam_length:
			return false
		if strikes:
			FcContacts.wear_down(sim, missile, weapon)
		return true
	var spread := int(weapon.inaccuracy)
	if strikes and spread > 0:
		beam.jitter = sim.world.random.below(2 * spread) - spread
	var way := -gun.basis.z.rotated(gun.basis.y, -deg_to_rad(beam.jitter))
	var struck := _first(sim, ship, weapon, gun.origin, way)
	var to: Vector3 = gun.origin + way * struck[1]
	_lay(beam, gun.origin, to)
	var other := struck[0] as FcActor
	beam.hit = other.id if other else -1
	beam.is_stopped = struck[1] < weapon.beam_length
	if strikes and struck[0] is FcLiveRock:
		FcRocks.hit(sim, struck[0], weapon, Vector2(way.x, way.z).normalized())
	elif strikes and other:
		FcBeams._strike(sim, ship, other, beam)
		var hit := sim.impacts[-1]
		var apart := FcInSpace.place_of(other) - FcInSpace.place_of(ship)
		if weapon.impact < 0.0:
			var holder := ship as FcLiveShip
			var held := other as FcLiveShip
			if holder and held:
				hit.push = _pull(holder, held, weapon.impact, apart)
		FcSpaceContacts.point(hit, to, way)
		FcSpaceContacts.throw(hit, apart)
	return true


## Returns how strongly a tractor beam pulls the other ship, by their distance in 3D.
## [method FcPhysics.pull] has already decided which of the two is held. If it is the ship that
## fires the beam, this pulls that ship up or down instead.
static func _pull(ship: FcLiveShip, other: FcLiveShip, strength: float, apart: Vector3) -> float:
	var from := ship.rules.pull_from
	if other.held_by == ship.id:
		return strength if apart.length() >= from else 0.0
	if ship.space and ship.held_by == ship.id and absf(apart.y) >= from and ship.record.mass > 0:
		var most := ship.cut_to * ship.rules.physics.speed_left(ship)
		ship.space.climb = clampf(ship.space.climb - signf(apart.y) * strength / ship.record.mass, -most, most)
	return 0.0


## Sets both ends of a beam.
static func _lay(beam: FcLiveBeam, from: Vector3, to: Vector3) -> void:
	beam.from = Vector2(from.x, from.z)
	beam.to = Vector2(to.x, to.z)
	beam.heights = Vector2(from.y, to.y)


## Returns the first body on the line of a beam, or [code]null[/code], and its distance in units.
static func _first(sim: FcSimulation, ship: FcActor, weapon: FcWeaponRecord, from: Vector3, way: Vector3) -> Array:
	var best: FcBody = null
	var nearest := weapon.beam_length
	var start := Vector2(from.x, from.z)
	var end := start + Vector2(way.x, way.z) * nearest
	if sim.solids:
		var found := sim.solids.first_from(ship, from, from + way * nearest, func(other: FcActor) -> bool: return not FcBeams._may_touch(ship, weapon, other))
		if found:
			nearest = maxf(way.dot(found["position"] - from), 0.0)
			best = found["actor"]
	for all: Array in [sim.fleet, sim.solids.others if sim.solids else sim.world.actors]:
		for other: FcActor in all:
			if Geometry2D.get_closest_point_to_segment(other.position, start, end).distance_squared_to(other.position) > other.danger:
				continue
			var middle := FcInSpace.place_of(other)
			var off := Geometry3D.get_closest_point_to_segment(middle, from, from + way * nearest).distance_to(middle)
			if off > sim.hulls.of(other).reach or not FcBeams._may_touch(ship, weapon, other):
				continue
			var far := sim.hulls.meets(other, from - middle, from - middle + way * nearest)
			if far < nearest:
				nearest = far
				best = other
	for rock: FcLiveRock in sim.world.rocks if weapon.mask_bits & FcCollisionLayers.ROCKS else []:
		var middle := Vector3(rock.position.x, 0.0, rock.position.y)
		var at := Geometry3D.get_closest_point_to_segment(middle, from, from + way * nearest)
		var off := at.distance_to(middle)
		if off <= rock.radius:      # on its face, not in its middle
			nearest = maxf(from.distance_to(at) - sqrt(rock.radius * rock.radius - off * off), 0.0)
			best = rock
	return [best, nearest]
