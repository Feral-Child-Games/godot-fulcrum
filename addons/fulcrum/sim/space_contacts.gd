class_name FcSpaceContacts
extends Object
## Hits by shots and blasts in systems where ships fly in 3D. Which side a shot is on, and what its
## damage, fuse and blast do, is the same as in [FcContacts] and [FcShots]. Asteroids and stellars
## are at height 0.


## Finds what each shot hits in this step and applies its blast. Called instead of
## [method FcContacts.settle].
static func settle(sim: FcSimulation) -> void:
	_file(sim)
	var hulls: Array[Dictionary] = [sim.ship_grid.cells]
	if not sim.world.actors.is_empty():
		hulls.append(sim.actor_grid.cells)
	var rocks := sim.rock_grid.cells
	for shot: FcLiveShot in sim.world.shots:
		if shot.spent:
			continue
		var it := sim.world.space_shots[shot.id]
		var at := it.place()
		var cell := Vector2i((shot.position * FcGrid.SHARE).floor())
		var struck: FcActor = null
		var nearest := INF
		var by_fuse := false
		for cells: Dictionary[Vector2i, Array] in hulls:
			if struck:              # between a ship and what is none it takes the ship, as on the sheet
				break
			for ship: FcActor in cells.get(cell, []):
				var over := it.height - FcInSpace.height_of(ship)
				if shot.position.distance_squared_to(ship.position) + over * over >= ship.danger or ship.group == shot.owner_group \
						or ship.faction == shot.faction and shot.faction:
					continue
				var far := _meets(sim, it, ship)
				if far < nearest:
					nearest = far
					struck = ship
					by_fuse = shot.by_fuse
		if struck:
			_strike(sim, it, struck, it.was().move_toward(at, nearest), by_fuse)
		elif rocks.has(cell):
			var nearest_y := 0.0 if it.was_height * it.height <= 0.0 else minf(absf(it.was_height), absf(it.height))
			FcContacts._try_rocks(sim, shot, rocks[cell].filter(func(rock: FcLiveRock) -> bool: return nearest_y <= maxf(rock.radius + shot.radius, shot.fuse)))
	if sim.defense_shots > 0:
		_try_missiles(sim)
	if sim.has_fragile_stellar:
		FcContacts._try_stellars(sim)


## Files ships and actors in the grid by the full reach of their hulls, and asteroids by their
## radius.
static func _file(sim: FcSimulation) -> void:
	sim.ship_grid.cells.clear()
	sim.rock_grid.cells.clear()
	if sim.world.shots.is_empty() and sim.world.beams.is_empty():
		return
	_file_hulls(sim, sim.fleet, sim.ship_grid)
	if not sim.world.actors.is_empty():
		sim.actor_grid.cells.clear()
		_file_hulls(sim, sim.solids.others if sim.solids else sim.world.actors, sim.actor_grid)
	for rock: FcLiveRock in sim.world.rocks:
		sim.rock_grid.add(rock, rock.radius + sim.widest_step + sim.rules.rock_speed)


static func _file_hulls(sim: FcSimulation, all: Array, grid: FcGrid) -> void:
	for ship: FcActor in all:
		if ship.is_away():
			continue
		var out := sim.hulls.of(ship).reach + sim.widest_step + (FcInSpace.place_of(ship) - _was_at(ship)).length()
		ship.danger = out * out
		if ship.dying <= 0.0:       # one that breaks up is still in the way of beams
			grid.add(ship, out)


## Returns the position of an actor in 3D before the last step.
static func _was_at(who: FcActor) -> Vector3:
	return Vector3(who.was_position.x, who.space.was_height if who.space else 0.0, who.was_position.y)


## Returns how far a shot moves in this step before it meets a ship, in units, or INF. Sets
## [member FcLiveShot.by_fuse].
static func _meets(sim: FcSimulation, it: FcSpaceShot, ship: FcActor) -> float:
	var shot := it.shot as FcLiveShot
	if shot.age < shot.weapon.arm_delay:
		return INF
	# Seen from the ship, the shot moves from a to b past a hull that stands still.
	var a := it.was() - _was_at(ship)
	var b := it.place() - FcInSpace.place_of(ship)
	var near := Geometry3D.get_closest_point_to_segment(Vector3.ZERO, a, b).length() - sim.hulls.of(ship).reach
	var thick := 0.0 if ship.edge else shot.radius          # as on the sheet: against its own outline only the middle of a shot counts
	if near > maxf(thick, shot.fuse) or not FcContacts.may_hit(shot, ship):
		return INF
	var far := sim.hulls.meets(ship, a, b, thick) if near <= thick and not shot.against_missiles else INF
	shot.by_fuse = far == INF
	if shot.by_fuse and shot.fuse > 0.0 and near <= shot.fuse and sim.hulls.is_near(ship, it.place(), shot.fuse):
		return a.distance_to(b)
	return far


static func _strike(sim: FcSimulation, it: FcSpaceShot, ship: FcActor, where: Vector3, by_fuse: bool) -> void:
	var at := sim.impacts.size()
	it.height = where.y
	FcContacts._strike(sim, it.shot as FcLiveShot, ship, Vector2(where.x, where.z), by_fuse)
	var hit := sim.impacts[at]
	point(hit, where, it.motion())
	throw(hit, FcInSpace.place_of(ship) - where)


## Finds the missiles that point defense shots hit.
static func _try_missiles(sim: FcSimulation) -> void:
	sim.missile_grid.cells.clear()
	for missile in sim.missiles:
		if not missile.spent:
			sim.missile_grid.add(missile, sim.widest_step * 2.0)
	for shot: FcLiveShot in sim.world.shots:
		if not shot.against_missiles or shot.spent:
			continue
		var it := sim.world.space_shots[shot.id]
		for missile: FcLiveShot in sim.missile_grid.cells.get(Vector2i((shot.position * FcGrid.SHARE).floor()), []):
			var its := sim.world.space_shots[missile.id]
			if not missile.spent and Geometry3D.get_closest_point_to_segment(Vector3.ZERO, it.was() - its.was(), it.place() - its.place()).length() \
					<= FcContacts.PICTURE * (shot.radius + missile.radius):
				shot.spent = true
				FcContacts.wear_down(sim, missile, shot.weapon)
				FcShots.burst(sim, shot, shot.position, null)
				break


# The height of a hit

## Sets the direction of a hit and its height.
static func point(hit: FcImpact, where: Vector3, way: Vector3) -> void:
	way = way.normalized()
	hit.way = Vector2(way.x, way.z)
	hit.rise = Vector2(where.y, way.y)


## Reduces the hits of a blast, from index [param first] of [code]sim.impacts[/code] on, by how far
## the ships are above or below it, and removes those that are out of reach.
static func raise_blast(sim: FcSimulation, first: int, height: float, reach: float) -> void:
	for i in range(sim.impacts.size() - 1, first - 1, -1):
		var hit := sim.impacts[i]
		var where := Vector3(hit.where.x, height, hit.where.y)
		var share := nearness(sim, hit.ship, where, reach) / FcWaves.nearness(hit.ship, hit.where, reach, sim.rules.blast_fades)
		if share <= 0.0 or sim.solids and not sim.solids.reaches(where, hit.ship):
			sim.impacts.remove_at(i)
			continue
		hit.mass *= share
		hit.energy *= share
		hit.ion *= share
		hit.push *= share
		var way := FcInSpace.place_of(hit.ship) - where
		point(hit, where, way)
		throw(hit, way)


## Applies the push of a hit to a ship that flies in 3D, away from the point of the hit. Other
## actors are pushed on the plane, by [FcCondition].
static func throw(hit: FcImpact, way: Vector3) -> void:
	var ship := hit.ship as FcLiveShip
	if ship and ship.space and hit.push != 0.0:
		ship.rules.physics.blow_in_space(ship, way if way else Vector3.UP, hit.push)
		hit.push = 0.0


## Returns the strength of a blast at a ship, as [method FcWaves.nearness] does: 1 in the middle, 0
## at the edge. The nearest part of the hull counts.
static func nearness(sim: FcSimulation, ship: FcActor, where: Vector3, reach: float) -> float:
	if not sim.hulls.is_near(ship, where, reach):
		return 0.0
	return 1.0 - pow(sim.hulls.gap(ship, where) / reach, 2.0) if sim.rules.blast_fades else 1.0


## Pulls in what is near an explosion that draws things in, as [method FcWaves.run] does on the
## plane.
static func draw_in(sim: FcSimulation, draw: FcWaves.FcDraw, push: float) -> void:
	var where := Vector3(draw.where.x, draw.height, draw.where.y)
	for ship in sim.fleet:
		if ship.is_away() or not ship.record.layer_bits & FcCollisionLayers.SHIPS:
			continue
		var near := nearness(sim, ship, where, draw.reach)
		if near > 0.0 and ship.space:
			ship.rules.physics.blow_in_space(ship, where - FcInSpace.place_of(ship), push * near)
		elif near > 0.0:
			FcFlight.shove(ship, draw.where - ship.position, push * near)
	for one in sim.world.actors:
		if not one.is_away() and one.record.layer_bits & FcCollisionLayers.SHIPS:
			one.blown(draw.where - one.position, push * nearness(sim, one, where, draw.reach))
