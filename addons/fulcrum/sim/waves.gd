class_name FcWaves
extends Object
## The final explosion of a heavy ship and its effect on what is near: ships and actors are damaged
## and pushed away, asteroids and cargo only pushed. Some explosions pull things in instead, for as
## long as they are visible. See [enum FcWorldRecords.FcExplosion.Wave].

const BOX := 1.0                    ## Mass of a cargo box, in tons.
## When an explosion pulls things in, by its kind: first and last step after the explosion, for a
## ship of 60 units. Longer ships take longer. The times match [code]breach[/code] and
## [code]fold[/code] in [code]view/look.json[/code]. Other kinds use the first entry.
const DRAWS: Dictionary[FcWorldRecords.FcExplosion.Nature, Vector2] = {
	FcWorldRecords.FcExplosion.Nature.BREACH: Vector2(13.4, 28.2), FcWorldRecords.FcExplosion.Nature.FOLD: Vector2(26.5, 52.0)}


## An explosion that pulls things in.
class FcDraw:
	var where := Vector2.ZERO       ## Position of the ship.
	var height := 0.0               ## Height of the ship, where ships fly in 3D.
	var reach := 0.0                ## Radius in units.
	var push := 0.0                 ## Total strength of the pull.
	var start := 0                  ## Step in which the pull begins.
	var stop := 0                   ## Last step of the pull.


## Returns the strength of a blast at a ship: 1 in the middle, 0 at the edge. [param reach] is its
## radius in units, and [param fades] the rule [member FcCampaignRules.blast_fades].
static func nearness(ship: FcActor, where: Vector2, reach: float, fades: bool) -> float:
	var gap := ship.position - where
	var edge := ship.edge
	if maxf(absf(gap.x), absf(gap.y)) > reach + (ship.reach if edge else 0.0):
		return 0.0
	if edge:
		gap = FcHullEdge.gap(ship, where)
		if maxf(absf(gap.x), absf(gap.y)) > reach:
			return 0.0
	return _left_at(gap, reach, fades)


## Applies the final explosion of a ship. Does nothing for ships below the mass
## [member FcCampaignRules.blast_from] and for those tagged [code]planet_class[/code].
static func rise(sim: FcSimulation, ship: FcActor) -> void:
	var record := ship.record
	var rules := ship.rules
	if record.mass < rules.blast_from or record.has(&"planet_class"):
		return
	var way := FcWorldRecords.FcExplosion.wave_of(sim.world.campaign, record)
	var reach := floorf(rules.blast_radius_per_ton * record.mass + rules.blast_reach)
	var harm := floorf(rules.blast_damage_per_ton * record.mass + rules.blast_harm)
	var push := rules.blast_push if way == FcWorldRecords.FcExplosion.Wave.OUT else 0.0
	var where := ship.position
	var fades := sim.rules.blast_fades
	var first := sim.impacts.size()
	for other in sim.fleet:
		if other == ship or other.is_away() or other.dying > 0.0 or not other.record.layer_bits & FcCollisionLayers.SHIPS:
			continue
		var near := nearness(other, where, reach, fades)
		if near > 0.0:
			sim.impacts.append(FcImpact.new().of_wave(other, where, harm * near, push * near))
	for one in sim.world.actors:
		if one == ship or one.is_away() or one.dying > 0.0 or not one.record.layer_bits & FcCollisionLayers.SHIPS:
			continue
		var near := nearness(one, where, reach, fades)
		if near > 0.0:
			sim.impacts.append(FcImpact.new().of_wave(one, where, harm * near, push * near))
	if sim.world.in_space:
		FcSpaceContacts.raise_blast(sim, first, FcInSpace.height_of(ship), reach)
	if way == FcWorldRecords.FcExplosion.Wave.OUT and (not sim.world.in_space or absf(FcInSpace.height_of(ship)) < reach):
		_move_loose(sim, where, reach, push)
	elif way == FcWorldRecords.FcExplosion.Wave.IN:
		var draw := FcDraw.new()
		draw.where = where
		draw.height = FcInSpace.height_of(ship)
		draw.reach = reach
		draw.push = rules.blast_push
		var stretch := clampf(sqrt(ship.width / 60.0), 0.7, 2.2)
		var when: Vector2 = DRAWS.get(FcWorldRecords.FcExplosion.of(sim.world.campaign, record).nature, DRAWS.values()[0])
		draw.start = sim.world.step + roundi(when.x * stretch)
		draw.stop = sim.world.step + roundi(when.y * stretch)
		sim.draws.append(draw)


## Applies the pull of all explosions that draw things in. Called once per step. The pull grows
## until it ends, and in total it is as strong as the push of an ordinary explosion.
static func run(sim: FcSimulation) -> void:
	for i in range(sim.draws.size() - 1, -1, -1):
		var draw := sim.draws[i]
		if sim.world.step > draw.stop:
			sim.draws.remove_at(i)
			continue
		if sim.world.step < draw.start:
			continue
		var many := draw.stop - draw.start + 1.0
		var done := (sim.world.step - draw.start + 1.0) / many
		var push := draw.push * 3.0 * done * done / many
		var where := draw.where
		var reach := draw.reach
		var fades := sim.rules.blast_fades
		if sim.world.in_space:
			FcSpaceContacts.draw_in(sim, draw, push)
		for ship in sim.fleet if not sim.world.in_space else []:
			var near := nearness(ship, where, reach, fades)
			if near > 0.0 and not ship.is_away() and ship.record.layer_bits & FcCollisionLayers.SHIPS:
				FcFlight.shove(ship, draw.where - ship.position, push * near)
		for one in sim.world.actors if not sim.world.in_space else [] as Array[FcActor]:
			if not one.is_away() and one.record.layer_bits & FcCollisionLayers.SHIPS:
				one.blown(draw.where - one.position, push * nearness(one, draw.where, reach, fades))
		if not sim.world.in_space or absf(draw.height) < draw.reach:
			_move_loose(sim, draw.where, draw.reach, -push)


## Pushes asteroids and cargo.
static func _move_loose(sim: FcSimulation, where: Vector2, reach: float, push: float) -> void:
	for rock in sim.world.rocks:
		_move(sim, rock, where, reach, push, rock.record.mass)
	for box in sim.world.boxes:
		_move(sim, box, where, reach, push, BOX)


static func _move(sim: FcSimulation, body: FcBody, where: Vector2, reach: float, push: float, mass: float) -> void:
	var gap := body.position - where
	var near := _left_at(gap, reach, sim.rules.blast_fades)
	if near > 0.0 and mass > 0.0:
		body.velocity += gap.normalized() * push * near / mass
		body.velocity = body.velocity.clampf(-sim.rules.rock_speed, sim.rules.rock_speed)


## Returns the strength of a blast at the distance [param gap] from its middle, from 0 to 1.
static func _left_at(gap: Vector2, reach: float, fades: bool) -> float:
	if not fades:
		return 1.0 if maxf(absf(gap.x), absf(gap.y)) <= reach else 0.0
	return maxf(1.0 - gap.length_squared() / (reach * reach), 0.0)
