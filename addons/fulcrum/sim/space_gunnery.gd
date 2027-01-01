class_name FcSpaceGunnery
extends FcGunnery
## [FcGunnery] for systems where ships fly in 3D. It decides where a weapon stands and points, on
## the axes of its ship. Turrets also turn up and down. When a weapon fires, and how often, is up to
## [FcGunnery]. Ships that stay on the plane are level at height 0, but their turrets turn up and
## down too.

## Height of a slot above or below the middle, as a share of the ship's length, up to which it
## counts as being on the side.
const FLANK := 0.05
## Lowest and highest angle in degrees for a turret on top of the hull.
const ON_DECK := Vector2(-10.0, 88.0)
## Lowest and highest angle in degrees for a turret under the hull.
const BENEATH := Vector2(-88.0, 10.0)
## Lowest and highest angle in degrees for a turret on the side of the hull.
const IN_FLANK := Vector2(-85.0, 85.0)

var _world: FcWorldState
var _mark := FcActor.new()            ## Stands at the point that a ship without a target aims at.


func _init(world: FcWorldState) -> void:
	_world = world
	_mark.id = -1
	_mark.space = FcInSpace.new()
	_mark.girth = 0.0
	_mark.reach = 0.0


func _aimed_at(sim: FcSimulation, ship: FcActor) -> FcActor:
	var target := super(sim, ship)
	return target if target or not ship.intent.aim.is_finite() else aim_of(ship)


## Returns an actor at the point [member FcIntent.aim] of a ship. It is always the same object, so
## its position is only valid until the next call.
func aim_of(ship: FcActor) -> FcActor:
	var at := ship.intent.aim
	_mark.position = Vector2(at.x, at.z)
	_mark.space.height = at.y
	return _mark


# What it can point at

func _turns_to(rules: FcCampaignRules, ship: FcActor, weapon: FcWeaponRecord, body: FcBody) -> bool:
	match weapon.guidance:
		FcWeaponRecord.Guidance.FRONT_ARC:
			return body and _off_its_nose(ship, body) < rules.quarter
		FcWeaponRecord.Guidance.REAR_ARC:
			return body and _off_its_nose(ship, body) > 180.0 - rules.quarter
	return super(rules, ship, weapon, body)


## AI ships also hold their fire until the target is close enough in height.
func line_of_fire(sim: FcSimulation, ship: FcActor, bank: FcActor.FcBank) -> float:
	var target := _aimed_at(sim, ship)
	if target and not ship.is_player and absf(_gap(ship, target).y) >= range_of(bank.weapon) + sim.rules.reach_margin:
		return NAN
	return super(sim, ship, bank)


func misses_by(sim: FcSimulation, ship: FcActor, bank: FcActor.FcBank) -> StringName:
	var why := super(sim, ship, bank)
	var target := _aimed_at(sim, ship)
	if why or not target or bank.weapon.guidance == FcWeaponRecord.Guidance.BAY:
		return why
	return &"too far" if _gap(ship, target).length() > range_of(bank.weapon) + target.reach else &""


func bears(rules: FcCampaignRules, ship: FcActor, bank: FcActor.FcBank, body: FcBody, within := INF) -> bool:
	if is_defense(bank.weapon):     # found near on the sheet
		var reach := range_of(bank.weapon) * (rules.defense_reach if not bank.weapon.is_beam() else 1.0)
		if _gap(ship, body).length() > reach + ship.reach:
			return false
	var at := ship.position + FcBody.direction(ship.heading + _off_its_nose(ship, body))
	return not is_blind(rules, ship, bank.weapon, at) and _bears(ship, bank, body, within)


func _gap(ship: FcActor, body: FcBody) -> Vector3:
	if body.id == 0:                # Simulation's mark for a 2D bearing: in the ship's own deck plane
		var flat := body.position - ship.position
		return FcInSpace.attitude_of(ship) * (Basis(Vector3.UP, deg_to_rad(ship.heading)) * Vector3(flat.x, 0.0, flat.y))
	return FcSpaceShots.place_of(_world, body) - FcInSpace.place_of(ship)


## Returns the angle between the nose of a ship and a body, in degrees.
func _off_its_nose(ship: FcActor, body: FcBody) -> float:
	return rad_to_deg((-FcInSpace.attitude_of(ship).z).angle_to(_gap(ship, body)))


## Returns [code]true[/code] if a slot can point at a body: a turret within its arc and its range up
## and down, and a slot on a ring within those of the ring.
func _reaches(ship: FcActor, slot: FcActorRecord.FcSlot, body: FcBody, within := INF) -> bool:
	var to := _own(ship, _gap(ship, body)) - (slot.ring.at if slot.ring else slot.at)
	if to.length() > within:
		return false
	if not slot.type.turns and not slot.ring:
		return true
	var up := rad_to_deg(atan2(to.z, Vector2(to.x, to.y).length()))
	var most := rises(slot, ship.width, ship.record.movement is FcBodyMovement)
	if up < most.x - AIM_SLACK or up > most.y + AIM_SLACK:
		return false
	return slot.arc >= 180.0 or absf(FcFlight.turn_between(_ring_way(slot, to) + slot.facing, _bearing(to))) <= slot.arc + AIM_SLACK


## Returns the lowest and highest angle in degrees to which a turret in this slot can turn.
## [param length] is the length of the ship. On a body in a level ([param is_body]), no deck is in
## the way.
static func rises(slot: FcActorRecord.FcSlot, length: float, is_body := false) -> Vector2:
	return IN_FLANK if is_body or absf(slot.at.z) <= FLANK * length else ON_DECK if slot.at.z > 0.0 else BENEATH


# Where it stands. A place on a ship is in the form of its slots: right, forward, up

static func _own(ship: FcActor, way: Vector3) -> Vector3:
	var own := way * FcInSpace.attitude_of(ship)
	return Vector3(own.x, -own.z, own.y)


static func _in_world(ship: FcActor, own: Vector3) -> Vector3:
	return FcInSpace.attitude_of(ship) * Vector3(own.x, own.z, -own.y)


## Returns a bearing in degrees clockwise from the nose.
static func _bearing(own: Vector3) -> float:
	return rad_to_deg(atan2(own.x, own.y))


## Returns the direction of the ring under a slot when it turns toward [param to], or at rest if
## that is zero, in degrees clockwise from the nose. Returns 0 without a ring.
static func _ring_way(slot: FcActorRecord.FcSlot, to: Vector3) -> float:
	if not slot.ring:
		return 0.0
	var rest := slot.ring.facing
	return rest + clampf(FcFlight.turn_between(rest, _bearing(to)), -slot.ring.arc, slot.ring.arc) if to else rest


## Returns the position and orientation of a barrel, with -Z in the direction in which it fires now.
## [param mount] is the index of its mount, or -1 on a hull without slots. [param toward] is the
## body that a turret turns to, or [code]null[/code] for a weapon that does not turn. [param mark]
## is the target of the ship.
func line(sim: FcSimulation, ship: FcActor, weapon: FcWeaponRecord, mount: int, barrel: int, toward: FcBody, mark: FcBody) -> Transform3D:
	var lies := FcInSpace.attitude_of(ship)
	var slot := ship.mounts[mount].slot if mount >= 0 and mount < ship.mounts.size() else null
	var own := exit_point(ship, weapon, barrel) * ship.grown
	if slot:
		own = slot.at
		if slot.ring:
			var turned := _ring_way(slot, _own(ship, _gap(ship, toward)) - slot.ring.at if toward else Vector3.ZERO)
			own = slot.ring.at + slot.at.rotated(Vector3.BACK, -deg_to_rad(turned))
	var from := FcInSpace.place_of(ship) + _in_world(ship, own)
	var way := -lies.z
	if toward:
		way = aim(from, FcInSpace.moving(ship), weapon, toward)
	elif slot:
		way = _in_world(ship, _fixed(sim.rules, ship, weapon, slot, mark))
	var gun := _pointing(way, lies)
	if slot:
		var mouth := slot.muzzle(barrel)
		if sim.solids and toward:   # a man is no larger than what lies between a barrel and the pivot of its turret
			gun = _pointing(aim(from + gun * Vector3(mouth.x, mouth.z, 0.0), FcInSpace.moving(ship), weapon, toward), lies)
		from += gun * Vector3(mouth.x, mouth.z, -mouth.y)
	return Transform3D(gun, from)


## Returns an orientation with -Z along [param way] and the top toward that of the ship.
static func _pointing(way: Vector3, lies: Basis) -> Basis:
	return Basis.looking_at(way, lies.y if absf(way.dot(lies.y)) < 0.999 else lies.z)


## Returns the direction from a point to a target, leading it by its motion. [param moving] is the
## velocity of the shooter.
func aim(from: Vector3, moving: Vector3, weapon: FcWeaponRecord, target: FcBody) -> Vector3:
	var gap := FcSpaceShots.place_of(_world, target) - from
	var foe := target as FcActor
	if foe:
		var flies := weapon.speed > 0.0 and not weapon.is_beam()
		gap += (FcInSpace.moving(foe) - moving) * time_to(weapon, gap.length() if flies else 0.0, target)
	return gap.normalized() if gap else Vector3.FORWARD


## Returns the direction of a weapon that does not turn, relative to its ship. A gun beside, above
## or below the middle line points slightly inward, so that its shots meet that line at the distance
## of the target ahead, or at half their range.
func _fixed(rules: FcCampaignRules, ship: FcActor, weapon: FcWeaponRecord, slot: FcActorRecord.FcSlot, mark: FcBody) -> Vector3:
	var facing := deg_to_rad(_ring_way(slot, Vector3.ZERO) + slot.facing)
	var up := 0.0
	if absf(slot.facing) <= MOST_TOE_IN and not slot.ring and weapon.side_angle == 0.0 and not slot.type.turns \
			and not weapon.guidance in [FcWeaponRecord.Guidance.HOMING, FcWeaponRecord.Guidance.BOMB]:
		var most := deg_to_rad(MOST_TOE_IN)
		var mouth := slot.at + slot.muzzle(0)
		var away := _gap(ship, mark).length() if mark and _off_its_nose(ship, mark) < rules.quarter * 0.5 else range_of(weapon) * 0.5
		away = maxf(away - mouth.y, 1.0)
		facing = clampf(-atan2(mouth.x, away), -most, most)
		up = clampf(-atan2(mouth.z, away), -most, most)
	return Vector3(sin(facing) * cos(up), cos(facing) * cos(up), sin(up))


# What leaves it

## Fires a shot as [FcGunnery] does, then moves it to the barrel in 3D.
func _launch(sim: FcSimulation, ship: FcActor, bank: FcActor.FcBank, heading: float,
		target: int, aimed_at: FcBody, head_start: float) -> void:
	var before := sim.fresh.size()
	super(sim, ship, bank, heading, target, aimed_at, head_start)
	if sim.fresh.size() == before:
		return                      # a beam, or one shot too many
	var weapon := bank.weapon
	var shot := sim.fresh[-1]
	var gun := line(sim, ship, weapon, shot.mount, shot.barrel, aimed_at if _turns_to(sim.rules, ship, weapon, aimed_at) else null, aimed_at)
	var side := ship.mounts[shot.mount].slot.at.x if shot.mount >= 0 else exit_point(ship, weapon, shot.barrel).x
	var way := _spread(sim, weapon, gun.basis.rotated(gun.basis.y, -deg_to_rad(weapon.side_angle * signf(side))))
	var motion := FcInSpace.moving(ship)
	if shot.way == FcLiveShot.Way.BOMB:
		motion *= sim.rules.bomb_carry
	elif shot.way != FcLiveShot.Way.ROCKET or not ship.is_player:
		motion += way * weapon.speed
	FcSpaceShots.put(sim, shot, gun.origin + motion * head_start, way, motion)


## Returns the direction of a shot with the random error of its weapon, to any side.
static func _spread(sim: FcSimulation, weapon: FcWeaponRecord, gun: Basis) -> Vector3:
	var most := int(weapon.inaccuracy)
	if most <= 0 or weapon.guidance == FcWeaponRecord.Guidance.BOMB:
		return -gun.z
	var off := deg_to_rad(sim.world.random.below(2 * most) - most)
	return -gun.z.rotated(gun.y.rotated(gun.z, sim.world.random.below(180) * PI / 180.0), off)


## Fires a weapon as [FcGunnery] does, and applies the recoil against the nose in 3D.
func _shoot(sim: FcSimulation, ship: FcActor, bank: FcActor.FcBank, heading: float, target: int, aimed_at: FcBody) -> void:
	var was := ship.velocity
	super(sim, ship, bank, heading, target, aimed_at)
	if ship.velocity == was:
		return
	var flies := ship as FcLiveShip
	if flies and flies.space:
		var thrown := (ship.velocity - was).length() * signf(bank.weapon.recoil)
		ship.velocity = was
		flies.space.set_motion(flies, flies.space.motion_of(flies) - flies.space.nose() * thrown)


func fire_battery(sim: FcSimulation, body: FcStellarBody) -> void:
	var before := sim.fresh.size()
	super(sim, body)
	if sim.fresh.size() == before:
		return
	var shot := sim.fresh[-1]
	var from := FcSpaceShots.place_of(_world, body)
	var way := _spread(sim, shot.weapon, _pointing(aim(from, Vector3.ZERO, shot.weapon, sim.world.actor(shot.target)), Basis.IDENTITY))
	FcSpaceShots.put(sim, shot, from, way, way * shot.weapon.speed)


# Bays

## Launches a ship from a bay as [FcGunnery] does. It gets the orientation of its carrier, turned by
## the direction of the bay.
func launch_fighter(sim: FcSimulation, carrier: FcLiveShip, bank: FcShipState.FcBank) -> FcShipState:
	var made := super(sim, carrier, bank) as FcLiveShip
	if not made or not made.space:
		return made
	var mount := sim.world.events[-1].mount
	var turned := deg_to_rad(FcFlight.turn_between(carrier.heading, made.heading))
	var own := carrier.mounts[mount].slot.place() if mount >= 0 else Vector3.ZERO
	made.space.stand(made, FcInSpace.place_of(carrier) + _in_world(carrier, own), FcInSpace.attitude_of(carrier) * Basis(Vector3.UP, -turned))
	made.space.set_motion(made, FcInSpace.moving(carrier) + made.space.nose() * minf(bank.weapon.speed, made.top_speed))
	return made


func fly_in(sim: FcSimulation, fighter: FcLiveShip) -> void:
	var carrier := sim.world.ship(fighter.leader) as FcLiveShip
	if carrier and (not fighter.space or absf(FcInSpace.height_of(carrier) - fighter.space.height) <= DOCKING):
		super(sim, fighter)
