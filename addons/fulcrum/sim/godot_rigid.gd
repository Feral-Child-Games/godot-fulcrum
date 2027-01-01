class_name FcGodotRigid
extends FcDrift
## Movement by Godot's physics. Ships, asteroids and shots with it bounce off each other, roll and
## tumble, where an entry of [code]collisions/[/code] makes their layers collide. [FcCollisionPair]
## handles their collisions with everything else.
##
## Engines, hits, tractor beams and gravity work as in [FcDrift]. A ship with a turn rate of 0 keeps
## spinning as a hit has turned it.

## Share of the impact speed with which it bounces. The values of both bodies add up.
var bounce := 0.3
var friction := 0.5                 ## Friction. The lower value of both bodies counts.
## If [code]true[/code], it can turn around any axis. Otherwise only on the plane.
var tumbles := false


func move(sim: FcSimulation, ships: Array[FcLiveShip]) -> void:
	var space := _space_of(sim)
	for ship in ships:
		if ship.rigid:
			ship.spin += ship.rigid.take_over(ship)
	super(sim, ships)
	var is_new := false
	for ship in ships:
		if not ship.is_in_the_way():
			ship.rigid = null
			continue
		if not ship.rigid or ship.rigid.made_for != ship.record:
			ship.rigid = FcGodotBody.new(space, ship, ship.record, self, ship.spin)
			ship.rigid.be_hull(ship)
			ship.rigid.weigh(ship.record.mass)
			if FcCollisionPair.harms(sim, ship.record.layer_bits):
				ship.rigid.listen(ship)
		var layer := ship.record.layer_bits if sim.world.step >= ship.passes_until else 0
		if ship.rigid.layer != layer:
			ship.rigid.meet(layer, FcCollisionPair.partners(sim, layer))
		var ties := Vector3i(ship.group, ship.comes_to, ship.carrier)
		is_new = is_new or ship.rigid.ties != ties
		ship.rigid.ties = ties
		ship.rigid.hand_over(ship)
	if is_new and sim.pairs:
		_let_through(sim)


func move_shots(sim: FcSimulation, shots: Array[FcShotState]) -> void:
	var space := _space_of(sim)
	for shot in shots:
		if shot.rigid:
			shot.rigid.take_over(shot)
	FcShots.fly(sim, shots)
	for shot: FcLiveShot in shots:
		if shot.spent:
			continue
		var is_unsettled := not shot.rigid or shot.age - STEP < shot.weapon.arm_delay
		if not shot.rigid:
			shot.rigid = FcGodotBody.new(space, shot, shot.weapon, self)
			shot.rigid.be_ball(shot.radius)
			var owner := sim.world.actor(shot.owner)
			if owner and owner.rigid:
				shot.rigid.let_through([owner.rigid.rid])
		if is_unsettled:
			shot.rigid.meet(0, _off(shot))
		shot.rigid.hand_over(shot)
		sim.widest_step = maxf(sim.widest_step, FcShots.step_of(shot))


## Returns the layers that a shot bounces off, without pushing them: all except those it hits.
## Before its [code]arm_delay[/code] is over it hits no ship, so it bounces off all of them.
static func _off(shot: FcLiveShot) -> int:
	var weapon := shot.weapon
	var hits := weapon.mask_bits if shot.age >= weapon.arm_delay else weapon.mask_bits & FcCollisionLayers.ROCKS
	return ~(hits | (FcCollisionLayers.ROCKS if weapon.has(&"passes_rocks") else 0))


func move_rocks(sim: FcSimulation, rocks: Array[FcRockState]) -> Array[FcRockState]:
	var space := _space_of(sim)
	for rock in rocks:
		if rock.rigid:
			rock.spin += rock.rigid.take_over(rock)
	var kept := FcRocks.drift(sim, rocks)
	for rock: FcLiveRock in kept:
		if not rock.rigid:
			rock.rigid = FcGodotBody.new(space, rock, rock.record, self, rock.spin)
			rock.rigid.be_ball(rock.radius)
			rock.rigid.weigh(rock.record.mass)
			rock.rigid.meet(FcCollisionLayers.ROCKS, FcCollisionPair.partners(sim, FcCollisionLayers.ROCKS))
			if FcCollisionPair.harms(sim, FcCollisionLayers.ROCKS):
				rock.rigid.listen(rock)
		rock.rigid.hand_over(rock)
	return kept


## Moves a ship as [FcDrift] does. One without engines only keeps its motion.
func drive(sim: FcSimulation, ship: FcLiveShip) -> void:
	if ship.top_speed > 0.0 or ship.thrust > 0.0:
		super(sim, ship)
		return
	steer(sim, ship, ship.turn_rate)
	if ship.slows:
		slow_arrival(ship.rules, ship)
	else:
		cap_speed(ship.rules, ship)
	ship.position += ship.velocity * STEP


func steer(sim: FcSimulation, ship: FcLiveShip, most: float) -> void:
	if ship.file_turn > 0.0:
		super(sim, ship, most)
	else:
		_spin(ship, ship.spin)


func _hang(sim: FcSimulation, ship: FcLiveShip) -> void:
	var spin := ship.spin
	var heading := ship.heading
	super(sim, ship)
	if ship.intent.turn != FcIntent.Turn.FACE_TARGET:
		ship.heading = heading
		_spin(ship, spin)
		ship.spin = spin


## Updates which ships pass through each other in Godot's physics, by the same rule as elsewhere,
## see [method FcCollisionPair.belong]. Does so for all ships, but only when one of them has a new
## body, leader or destination.
static func _let_through(sim: FcSimulation) -> void:
	var circles: Dictionary[int, Array] = {}
	for ship in sim.fleet:
		if ship.rigid:
			for id: int in [ship.id, ship.group, ship.comes_to]:
				circles.get_or_add(id, []).append(ship)
	circles.erase(-1)
	for ship in sim.fleet:
		if not ship.rigid:
			continue
		var found: Array[RID] = []
		for id: int in [ship.group, ship.comes_to, ship.carrier]:
			for other: FcLiveShip in circles.get(id, []):
				if other != ship and other.rigid.rid not in found and FcCollisionPair.belong(ship, other):
					found.append(other.rigid.rid)
		ship.rigid.let_through(found)


static func _space_of(sim: FcSimulation) -> FcGodotSpace:
	if not sim.space:
		sim.space = FcGodotSpace.new()
	sim.space.begin_step(sim)
	return sim.space
