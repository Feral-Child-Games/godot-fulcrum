class_name FcContacts
extends Object
## Finds what shots hit: ships, actors, asteroids, missiles and stellars. It tests the whole way of
## both sides during a step, so that fast shots do not skip a target.

## Range at which a point defense shot stops a missile, as a multiple of the sum of their radii.
const PICTURE := 2.0


## Finds what each shot hits in this step and applies its blast. Hits are added to
## [member FcSimulation.impacts].
static func settle(sim: FcSimulation) -> void:
	_file(sim)
	var ships := sim.ship_grid.cells
	var rocks := sim.rock_grid.cells
	var any_rocks := not rocks.is_empty()
	var share := sim.rules.fuse_share
	for shot: FcLiveShot in sim.world.shots:
		if shot.spent:
			continue
		var at := shot.position
		var cell := Vector2i((at * FcGrid.SHARE).floor())
		if ships.has(cell):
			var struck: FcLiveShip = null
			var earliest := INF
			var by_fuse := false
			for ship: FcLiveShip in ships[cell]:
				# Friends are turned away here because in a fight they are half of all calls.
				if at.distance_squared_to(ship.position) >= ship.danger or ship.group == shot.owner_group \
						or (ship.faction == shot.faction and not shot.faction.is_empty()):
					continue
				var when := _meets(shot, ship, at, share)
				if when < earliest:
					earliest = when
					struck = ship
					by_fuse = shot.by_fuse
			if struck:
				_strike(sim, shot, struck, shot.was_position.move_toward(at, sqrt(earliest)), by_fuse)
				continue
		if any_rocks and rocks.has(cell):
			_try_rocks(sim, shot, rocks[cell])
	if not sim.world.actors.is_empty():
		_try_actors(sim)
	if sim.defense_shots > 0:
		_try_missiles(sim)
	if sim.has_fragile_stellar:
		_try_stellars(sim)


## Files ships, actors and asteroids in their grids.
static func _file(sim: FcSimulation) -> void:
	sim.ship_grid.cells.clear()
	sim.rock_grid.cells.clear()
	if sim.world.shots.is_empty() and sim.world.beams.is_empty():
		return
	var grid := sim.ship_grid
	var step := sim.widest_step
	var fuses := sim.any_fuse
	var share := sim.rules.fuse_share
	for ship in sim.fleet:
		ship.axis = FcBody.direction(ship.heading) * ship.spine
		if not ship.is_away():          # one that breaks up is still in the way of beams; may_hit() keeps shots off it
			var out := ship.reach + step + (ship.position - ship.was_position).length()
			if fuses:
				out += ship.width * share
			ship.danger = out * out
			grid.add(ship, out)
	for rock: FcLiveRock in sim.world.rocks:
		sim.rock_grid.add(rock, rock.radius + sim.widest_step + sim.rules.rock_speed)
	if sim.world.actors.is_empty():
		return
	sim.actor_grid.cells.clear()
	for one in sim.world.actors:
		one.axis = FcBody.direction(one.heading) * one.spine
		if not one.is_away():
			sim.actor_grid.add(one, one.reach + one.width + step + (one.position - one.was_position).length())


## Finds hits on actors that are not ships. Called after ships are tested, so a shot that could hit
## both in one step hits the ship.
static func _try_actors(sim: FcSimulation) -> void:
	var cells := sim.actor_grid.cells
	var share := sim.rules.fuse_share
	for shot: FcLiveShot in sim.world.shots:
		if shot.spent:
			continue
		var at := shot.position
		var cell := Vector2i((at * FcGrid.SHARE).floor())
		if not cells.has(cell):
			continue
		var struck: FcActor = null
		var earliest := INF
		var by_fuse := false
		for one: FcActor in cells[cell]:
			var when := _meets(shot, one, at, share)
			if when < earliest:
				earliest = when
				struck = one
				by_fuse = shot.by_fuse
		if struck:
			_strike(sim, shot, struck, shot.was_position.move_toward(at, sqrt(earliest)), by_fuse)


## Returns the squared distance that a shot moves in this step before it meets a hull, or INF if it
## does not. [param at] is the new position of the shot. Sets [member FcLiveShot.by_fuse]. A point
## defense shot can only meet a hull by its fuse.
static func _meets(shot: FcLiveShot, ship: FcActor, at: Vector2, fuse_share: float) -> float:
	if shot.age < shot.weapon.arm_delay:
		return INF
	# Seen from the ship, the shot moves from a to b past a hull that stands still.
	var a := shot.was_position - ship.was_position
	var b := at - ship.position
	var near := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, b)
	var gap := near.length_squared()
	var touch := ship.reach + (shot.radius if ship.spine > 0.0 else shot.small_radius)
	var fuse := 0.0 if shot.fuse <= 0.0 else shot.fuse + ship.reach if ship.edge else floorf(shot.fuse + ship.width * fuse_share)
	var fused := gap <= fuse * fuse
	var hits := gap <= touch * touch and not shot.against_missiles
	if not hits and not fused or not may_hit(shot, ship):
		return INF
	if ship.edge:
		return _meets_edge(shot, ship, a, b)
	if hits and ship.spine > 0.0:
		var ends := Geometry2D.get_closest_points_between_segments(a, b, -ship.axis, ship.axis)
		var skin := ship.girth + shot.radius
		if ends[0].distance_squared_to(ends[1]) <= skin * skin:
			near = ends[0]
		elif not fused:
			return INF
		else:
			hits = false
	shot.by_fuse = not hits
	return a.distance_squared_to(near)


## Like [method _meets], for a ship with an outline.
static func _meets_edge(shot: FcLiveShot, ship: FcActor, a: Vector2, b: Vector2) -> float:
	var share := FcHullEdge.enters(ship, a, b) if not shot.against_missiles else INF
	shot.by_fuse = share == INF
	if share < INF:
		return a.distance_squared_to(b) * share * share
	if shot.fuse <= 0.0 or FcHullEdge.gap(ship, ship.position + b).length() > shot.fuse:
		return INF
	return a.distance_squared_to(b)


## Returns [code]true[/code] if a shot can hit this ship or actor at all. Checks its target, size,
## side and collision layers, not the distance.
static func may_hit(shot: FcLiveShot, ship: FcActor) -> bool:
	if shot.inert:
		return false
	if shot.way == FcLiveShot.Way.HOMING and ship.id != shot.target and not shot.weapon.has(&"fuse_any_ship"):
		return false
	# Turrets of big ships pass through small undamaged ones: a fighter's only defence.
	if shot.size_roll > ship.size_rating and not ship.disabled:
		return false
	# From here on whose side it is on.
	if ship.dying > 0.0 or ship.is_away():
		return false
	if ship.id == shot.owner and shot.target != shot.owner:
		return false
	if ship.group == shot.owner_group:
		return false
	if not shot.faction.is_empty() and ship.faction == shot.faction:
		return false
	if not shot.garrison_of.is_empty() and ship.garrison_of == shot.garrison_of:
		return false
	if not shot.battery.is_empty() and ship.id != shot.target:
		return false
	if shot.player_side:
		if ship.lets_player_pass or ship.spares_player:
			return false
	elif shot.spares_player and ship.player_side:
		return false
	return shot.weapon.mask_bits & ship.record.layer_bits != 0


## Returns the nearest ship or actor that a shot can hit, or [code]null[/code]. Cloaked ships count
## too. [param height] is the height of the shot, where ships fly in 3D.
static func nearest_victim(sim: FcSimulation, shot: FcLiveShot, height := 0.0) -> FcActor:
	var best: FcActor = null
	var nearest := INF
	var at := Vector3(shot.position.x, height, shot.position.y)
	for ship in sim.fleet:
		var gap := FcInSpace.place_of(ship).distance_squared_to(at) if sim.world.in_space else ship.position.distance_squared_to(shot.position)
		if gap < nearest and may_hit(shot, ship):
			nearest = gap
			best = ship
	for one in sim.world.actors:
		var gap := FcInSpace.place_of(one).distance_squared_to(at) if sim.world.in_space else one.position.distance_squared_to(shot.position)
		if gap < nearest and may_hit(shot, one):
			nearest = gap
			best = one
	return best


static func _strike(sim: FcSimulation, shot: FcLiveShot, ship: FcActor, where: Vector2, by_fuse: bool) -> void:
	shot.spent = true
	shot.position = where
	sim.impacts.append(_impact(sim, shot, ship, where, 1.0))
	if by_fuse:
		FcShots.burst(sim, shot, where, ship)
		FcShots.split(sim, shot, ship)
	else:
		blast(sim, shot, where, ship)


## Creates the [FcImpact] of a shot on a ship. [param share] is 1 for a direct hit, and below 1 for
## a blast.
static func _impact(sim: FcSimulation, shot: FcLiveShot, ship: FcActor, where: Vector2, share: float) -> FcImpact:
	var weapon := shot.weapon
	var hit := FcImpact.new()
	hit.ship = ship
	hit.weapon = weapon
	hit.by = shot.owner
	hit.aimed = shot.target == ship.id
	var way := Vector2.ZERO
	if share < 1.0:
		hit.by_blast = true
		hit.mass = shot.mass_damage * share
		hit.energy = shot.energy_damage * share
	else:
		hit.mass = FcShots.faded(shot, shot.mass_damage)
		hit.energy = FcShots.faded(shot, shot.energy_damage)
		way = shot.velocity.normalized()
	hit.ion = weapon.ion_damage * share
	hit.push = weapon.impact * share
	hit.pierces = weapon.has(&"pierces_shield")
	hit.spares = weapon.has(&"cannot_kill") or sim.wants_prize(shot.owner, ship)
	hit.where = where
	# A blast beside the ship comes from its own middle, a direct hit the way the shot flew.
	hit.way = way if way != Vector2.ZERO else (ship.position - where).normalized()
	return hit


## Applies the blast of a shot to all ships and actors around it except [param struck], also to
## those of its own side, but not to asteroids. The area is a square with sides of twice the
## [code]blast_radius[/code].
static func blast(sim: FcSimulation, shot: FcLiveShot, where: Vector2, struck: FcActor) -> void:
	var out := shot.weapon.blast_radius
	if out <= 0.0:
		return
	var first := sim.impacts.size()
	_blast_among(sim, shot, where, out, struck, sim.fleet)
	if not sim.world.actors.is_empty():
		_blast_among(sim, shot, where, out, struck, sim.world.actors)
	if sim.world.in_space:
		FcSpaceContacts.raise_blast(sim, first, sim.world.space_shots[shot.id].height, out)


static func _blast_among(sim: FcSimulation, shot: FcLiveShot, where: Vector2, out: float, struck: FcActor, all: Array) -> void:
	var weapon := shot.weapon
	var mask := weapon.mask_bits
	var owner := shot.owner
	var fades := sim.rules.blast_fades
	var wx := where.x
	var wy := where.y
	for ship: FcActor in all:
		var pos := ship.position
		var limit := out + (ship.reach if ship.edge else 0.0)
		if absf(pos.x - wx) > limit or absf(pos.y - wy) > limit:
			continue
		if ship == struck or ship.dying > 0.0 or ship.is_away():
			continue
		if ship.id == owner and (not ship.is_player or weapon.has(&"blast_spares_player")):
			continue
		if not mask & ship.record.layer_bits:
			continue
		var share := FcWaves.nearness(ship, where, out, fades)
		if share > 0.0:
			sim.impacts.append(_impact(sim, shot, ship, where, minf(share, 0.9999)))


static func _try_rocks(sim: FcSimulation, shot: FcLiveShot, near: Array) -> void:
	var weapon := shot.weapon
	if not weapon.mask_bits & FcCollisionLayers.ROCKS:
		return
	var fuse := shot.fuse if shot.age >= weapon.arm_delay and not weapon.has(&"fuse_ignores_rocks") else 0.0
	for rock: FcLiveRock in near:
		if rock.strength < 0.0:
			continue
		var a := shot.was_position - rock.was_position
		var b := shot.position - rock.position
		var gap := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, b).length()
		if gap <= rock.radius + shot.radius or fuse > 0.0 and gap <= fuse:
			shot.spent = true
			FcRocks.hit(sim, rock, weapon, FcBody.direction(shot.heading))
			FcShots.burst(sim, shot, shot.position, null, true)
			return


## Finds the missiles that point defense shots hit. They hit any missile in their way, also one of
## their own side.
static func _try_missiles(sim: FcSimulation) -> void:
	sim.missile_grid.cells.clear()
	for missile in sim.missiles:
		if not missile.spent:
			sim.missile_grid.add(missile, sim.widest_step * 2.0)
	var cells := sim.missile_grid.cells
	for shot: FcLiveShot in sim.world.shots:
		if not shot.against_missiles or shot.spent:
			continue
		for missile: FcLiveShot in cells.get(Vector2i((shot.position * FcGrid.SHARE).floor()), []):
			if missile.spent:
				continue
			var a := shot.was_position - missile.was_position
			var b := shot.position - missile.position
			var gap := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, b).abs()
			if maxf(gap.x, gap.y) <= PICTURE * (shot.radius + missile.radius):
				shot.spent = true
				wear_down(sim, missile, shot.weapon)
				FcShots.burst(sim, shot, shot.position, null)
				break


## Damages a missile with a point defense weapon. It is destroyed if it has no
## [member FcShotState.durability] left.
static func wear_down(sim: FcSimulation, missile: FcLiveShot, weapon: FcWeaponRecord) -> void:
	if missile.durability < 1.0:
		missile.spent = true
		var event := sim.world.emit(FcSimEvent.Kind.SHOT_BURST, missile.position)
		event.record = missile.weapon.id
		if sim.world.in_space:
			event.rise.x = sim.world.space_shots[missile.id].height
	else:
		missile.durability -= weapon.mass_damage + floorf(weapon.energy_damage * 0.5)


## Finds hits on stellars by weapons that can destroy them.
static func _try_stellars(sim: FcSimulation) -> void:
	for shot: FcLiveShot in sim.world.shots:
		if shot.spent or not shot.weapon.has(&"planet_class"):
			continue
		for body in sim.stellars:
			if body.record.strength > 0 and not body.destroyed \
					and shot.position.distance_to(body.position) <= body.half_width():
				shot.spent = true
				FcShots.burst(sim, shot, shot.position, null)
				sim.hurt_stellar(body, shot.mass_damage + shot.energy_damage, shot.owner)
				break
