class_name FcPhysics
extends RefCounted
## How hits, recoil and tractor beams move ships and asteroids, how missiles turn, and how wide
## shots are to small ships. To change this, extend the class and set
## [member FcCampaignRules.physics].

const STEP := FcFlight.STEP


## Pushes a ship that was hit in the direction [param way]. A negative [param push] pulls it.
func blow(ship: FcLiveShip, way: Vector2, push: float) -> void:
	FcFlight.shove(ship, way, push, true)


## Pushes an actor that is not a ship, up to its [member FcActor.blown_to]. One without a top speed
## does not move.
func blow_actor(one: FcActor, way: Vector2, push: float) -> void:
	if one.record.mass > 0:
		one.velocity = FcFlight.accelerate(one.velocity, way.normalized() * signf(push), absf(push) / one.record.mass, one.blown_to)


## Pushes a ship that flies in 3D.
func blow_in_space(ship: FcLiveShip, way: Vector3, push: float) -> void:
	if ship.record.mass <= 0 or ship.jump_time >= 0.0 or ship.record.has(&"planet_class"):
		return
	var motion := ship.space.motion_of(ship)
	var most := maxf(motion.length(), ship.blown_to)
	if ship.rules.each_axis and (ship.is_player or not ship.slows):     # as in FcFlight.shove; of one another holds all but a part
		most = minf(most, ship.cap if ship.is_player and ship.burning else ship.cut_to * speed_left(ship))
	ship.space.set_motion(ship, (motion + way.normalized() * push / ship.record.mass).limit_length(most))


## Pushes a ship back by the recoil of its own weapon.
func recoil(ship: FcLiveShip, push: float) -> void:
	FcFlight.shove(ship, -ship.nose(), push)


## Pushes an asteroid that was hit in the direction of the hit.
func blow_rock(rules: FcCampaignRules, rock: FcLiveRock, push: float) -> void:
	rock.velocity += rock.struck * push / rock.record.mass
	rock.velocity = rock.velocity.clampf(-rules.rock_speed, rules.rock_speed)


## Applies a hit of the tractor beam of [param ship] on [param other]. Returns the push for
## [param other], or 0.
##
## A ship that is light enough for the rule [member FcCampaignRules.held_mass] is held, and pulled
## in from a distance. If it is heavier, [param ship] is pulled toward it instead.
func pull(rules: FcCampaignRules, ship: FcLiveShip, other: FcLiveShip, strength: float) -> float:
	if other.record.mass < 1 or other.record.has(&"planet_class"):
		return 0.0
	var gap := (other.position - ship.position).abs()
	if other.record.mass <= ship.record.mass * rules.held_mass:
		other.held_by = ship.id
		other.held_for = rules.hold_ticks
		return strength if minf(gap.x, gap.y) >= rules.pull_from else 0.0
	if ship.held_for <= 0.0:
		ship.held_by = ship.id
	ship.held_for = rules.hold_ticks
	if maxf(gap.x, gap.y) >= rules.pull_from:
		FcFlight.shove(ship, other.position - ship.position, -strength, true)
	return 0.0


## Applies a tractor beam to a ship: brings the velocity of a held ship closer to that of its
## holder, and stops a ship that hangs on its own beam, unless it is the player's. How fast depends
## on the thrust of the player's ship, whichever ships are involved.
func draw(sim: FcSimulation, ship: FcLiveShip) -> void:
	ship.held_for -= STEP
	var holder := sim.world.ship(ship.held_by)
	if ship.held_for <= 0.0 or not holder or ship.is_held() and (holder.disabled or holder.dying > 0.0):
		ship.held_for = 0.0
		ship.held_by = -1
		return
	var me := sim.world.player_ship() as FcLiveShip
	var most := (me if me else holder).thrust * (1.0 - (FcFlight.ion_share(me) if me else 0.0)) * ship.rules.held_tug * (STEP / ship.rules.loop_ticks)
	var toward := holder.velocity if ship.is_held() else Vector2.ZERO
	if ship.is_held() or not ship.is_player:
		ship.velocity.x = move_toward(ship.velocity.x, toward.x, most)
		ship.velocity.y = move_toward(ship.velocity.y, toward.y, most)
		if ship.space:
			ship.space.climb = move_toward(ship.space.climb, FcInSpace.moving(holder).y if ship.is_held() else 0.0, most)


## Returns the share of its top speed and turn rate that a tractor beam leaves a ship.
func speed_left(ship: FcLiveShip) -> float:
	return ship.rules.held_speed if ship.is_held() else 1.0


## Returns the share of its thrust that a tractor beam leaves a ship.
func thrust_left(ship: FcLiveShip) -> float:
	return ship.rules.held_thrust if ship.is_held() else 1.0


## Turns a missile toward a bearing for this many ticks. With a negative [param rate], it turns
## away.
func turn_missile(shot: FcLiveShot, toward: float, rate: float, ticks: float) -> void:
	FcFlight.face(shot, toward if rate > 0.0 else toward + 180.0, absf(rate) * ticks)


## Returns the radius of a shot for hits on ships up to 32 units long.
func small_radius(shot: FcLiveShot) -> float:
	return shot.radius
