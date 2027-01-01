class_name FcStates
extends Object
## Runs the current state of an AI ship, see [enum FcBrain.State]: chooses its maneuver and changes
## the state when the job is done.

const S := FcBrain.State            ## Short for [enum FcBrain.State].
const M := FcBrain.Maneuver         ## Short for [enum FcBrain.Maneuver].
const SIEGE_FROM := 0.75            ## Share of its weapon's range within which a ship stops to attack a stellar.
## Share of its weapon's range within which a ship moves away from the stellar it attacks.
const SIEGE_NEAR := 0.25


## Carries out the state of a pilot for one tick.
static func run(ship: FcLiveShip, brain: FcBrain, s: FcSituation) -> void:
	brain.timer -= 1.0
	match brain.state:
		S.TRAVEL:
			_travel(ship, brain, s)
		S.WAIT, S.YIELD:
			brain.maneuver = M.BRAKE
			_finish_when_due(brain)
		S.LEAVE:
			_leave(ship, brain, s)
		S.RETREAT:
			_run_away(ship, brain, s)
		S.ATTACK:
			_attack(ship, brain, s)
		S.PARK:
			brain.maneuver = M.BRAKE
			if brain.task == &"hold":
				brain.maneuver = M.FLY_TO
				brain.goal = brain.task_at
		S.SCAN:
			_scan(ship, brain, s)
		S.ARRIVE:
			if ship.velocity.length() <= ship.top_speed * 1.05:
				if ship.leader < 0:
					brain.hold = 30.0 + s.random.below(30)
				brain.change(S.IDLE)
		S.ASSIST:
			_assist(ship, brain, s)
		S.BOARD:
			FcNpcBoarding.run(ship, brain, s)
		S.COAST:
			_finish_when_due(brain)
		S.DOCK:
			brain.maneuver = M.CLOSE_IN
		S.STATION:
			brain.maneuver = M.STATION
		S.MINE:
			_mine(ship, brain, s)
		S.SCOOP:
			_scoop(ship, brain, s)
		S.ATTACK_STELLAR:
			_attack_stellar(ship, brain, s)
		S.GATE_IN:
			brain.maneuver = M.ENTER_GATE


## Makes a pilot attack a target. If it already does, nothing changes.
static func attack(ship: FcShipState, brain: FcBrain, target: FcActor, s: FcSituation) -> void:
	if brain.state == S.ATTACK and brain.target == target.id:
		return
	brain.change(S.ATTACK)
	brain.target = target.id
	brain.chosen_at = s.clock
	brain.maneuver = M.APPROACH
	brain.spares_victim = ship.leader < 0 and FcNpcBoarding.wants(brain, target)
	brain.mate = -1


## Makes a pilot flee. [param from] is the id of the actor it flees from.
static func retreat(ship: FcShipState, brain: FcBrain, from: int, s: FcSituation) -> void:
	if brain.state != S.RETREAT:
		brain.change(S.RETREAT)
	if s.foe(from):
		brain.attacker = from


static func _travel(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	if not brain.place:
		brain.change(S.IDLE)
		return
	brain.maneuver = M.CALL_AT
	brain.goal = s.sim.landing_point(brain.place.id, ship.position)
	if FcManeuvers._box(ship, brain.goal) > (9.0 - minf(ship.turn_rate, 8.0)) * 8.0 + 32.0:
		return
	brain.maneuver = M.BRAKE
	if maxf(absf(ship.velocity.x), absf(ship.velocity.y)) >= FcManeuvers.STOPPED:
		return
	brain.visited = true
	if brain.place.gate != FcStellarRecord.Gate.NONE:
		brain.change(S.GATE_IN)
	elif brain.scooper:
		brain.change(S.WAIT, 100.0 + s.random.below(75))
	else:
		brain.change(S.WAIT, 300.0 + s.random.below(200))


static func _leave(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	var outward := FcManeuvers.bearing(ship.position) if ship.position.length() > 1.0 else ship.heading
	if maxf(absf(ship.position.x), absf(ship.position.y)) < s.world.system.jump_from:
		brain.maneuver = M.HEAD_OUT
		brain.heading = outward
		return
	brain.maneuver = M.BRAKE
	if ship.velocity.length() <= FcManeuvers.STOPPED:
		s.sim.start_jump(ship, outward)


## Lets a ship flee to where it can jump. While its chaser is close, it turns its back on it and
## fires its turrets. Ends when the chaser is gone.
static func _run_away(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	var chaser := s.foe(brain.attacker)
	if not chaser:
		brain.change(S.IDLE)
	elif FcManeuvers.gap(ship, chaser, s) < s.campaign.rules.chased_within:
		if s.bears_with(ship, chaser):
			brain.change(S.IDLE)
			return
		_back_off(ship, brain, chaser, s.campaign.rules)
		if (s.clock + ship.id) % 4 == 0:
			FcWeaponChoice.choose_turrets(ship, brain, chaser, s.campaign.rules)
	elif s.can_jump(ship):
		_leave(ship, brain, s)
	else:
		brain.maneuver = M.HEAD_OUT
		brain.heading = FcManeuvers.bearing(ship.position)


## Chooses the maneuver of a ship that attacks. Also launches fighters.
static func _attack(ship: FcLiveShip, brain: FcBrain, s: FcSituation) -> void:
	var target := s.foe(brain.target)
	if target:
		brain.spares_victim = FcNpcBoarding.wants(brain, target) if ship.leader < 0 else brain.spares_victim and target is FcShipState and not (target as FcShipState).boarded
	if not target or not s.presses(ship, brain) and s.bears_with(ship, target):
		brain.change(S.IDLE)
		return
	if s.unseen(target, ship):
		_lost_sight(brain, s)
		return
	if FcBehaviours.raids(brain) and FcNpcBoarding.leaves_it(ship, brain, target as FcShipState, s):
		return
	if target.disabled and brain.spares_victim:
		if ship.leader < 0:
			FcNpcBoarding.begin(brain, target)
		else:
			brain.change(S.IDLE)
		return
	if (s.clock + ship.id) % 4 == 0 or not brain.guns and not brain.missile and not brain.turrets:
		FcWeaponChoice.choose(ship, brain, target, s)
		if ship.record.has(&"swarms"):
			brain.mate = _find_mate(ship, s)
	var presses := s.presses(ship, brain)
	if (not presses or brain.maneuver == M.STOP_AND_SHOOT) and not s.sim.hidden(ship):
		for bank in brain.bays:              # one bay after another, also against a disabled ship
			if bank.aboard() > 0:
				if bank.wait <= 0.0 and s.sim.can_fire(ship, bank, true):
					brain.trigger = bank.weapon if bank.weapon.has(&"secondary") else null   # and stays in use
					s.sim.launch_fighter(ship, bank)
				break
	if brain.maneuver == M.BREAK_AWAY:
		return
	if brain.maneuver == M.BOOST and (presses or not ship.record.has(&"keeps_distance")):
		if FcManeuvers.gap(ship, target, s) > s.campaign.rules.close_fight and not s.random.over_time(s.campaign.rules.burner_ends, 1.0):
			return
		brain.maneuver = M.APPROACH
	if FcManeuvers.gap(ship, target, s) > s.campaign.rules.close_fight:
		_attack_from_afar(ship, brain, target, s)
	else:
		_attack_close(ship, brain, target, s)


## Chooses the maneuver outside [member FcCampaignRules.close_fight].
static func _attack_from_afar(ship: FcShipState, brain: FcBrain, target: FcActor, s: FcSituation) -> void:
	brain.maneuver = M.APPROACH
	var presses := s.presses(ship, brain)
	if ship.record.has(&"keeps_distance") and not presses:
		if FcManeuvers.gap(ship, target, s) <= brain.stand_off * (0.5 if target.disabled else 1.0):
			brain.maneuver = M.STOP_AND_SHOOT
	elif _cannot_catch(ship, brain, target, s):
		if brain.behaviour == FcBrain.Behaviour.BRAVE_TRADER:
			_back_off(ship, brain, target, s.campaign.rules)
		else:
			brain.maneuver = M.STOP_AND_SHOOT
	elif not presses and ship.record.has(&"swarms") and brain.mate != ship.leader and not ship.garrison_of and s.working(brain.mate):
		brain.maneuver = M.SWARM
	elif _boosts(ship, brain, target, s.campaign.rules):
		brain.maneuver = M.BOOST


## Turns a ship away from another one while its turrets fire. If it has an afterburner and the other
## is close, it flies past instead.
static func _back_off(ship: FcShipState, brain: FcBrain, other: FcActor, rules: FcCampaignRules) -> void:
	var offset := (other.position - ship.position).abs()
	brain.maneuver = M.BOOST if brain.burner and minf(offset.x, offset.y) < rules.close_fight else M.BACK_AWAY


## Returns [code]true[/code] if a ship approaches its target with the afterburner.
static func _boosts(ship: FcShipState, brain: FcBrain, target: FcActor, rules: FcCampaignRules) -> bool:
	var offset := (target.position - ship.position).abs()
	return brain.burner and minf(offset.x, offset.y) > rules.burner_beyond \
			and FcManeuvers.off_nose(ship, FcManeuvers.bearing(target.position - ship.position)) < rules.dodge_angle


## Chooses the maneuver within [member FcCampaignRules.close_fight].
static func _attack_close(ship: FcShipState, brain: FcBrain, target: FcActor, s: FcSituation) -> void:
	var rules := s.campaign.rules
	if ship.record.has(&"keeps_distance") and not s.presses(ship, brain):
		_back_off(ship, brain, target, rules)
		return
	brain.maneuver = M.BOOST if _boosts(ship, brain, target, rules) else M.PURSUE
	if ship.record.ai < FcShipRecord.Ai.WARSHIP or ship.record.mass >= rules.dodge_mass \
			or FcManeuvers.gap(ship, target, s) >= rules.dodge_within:
		return
	if target.is_player and not s.random.over_time(clampf((s.host.rating() - rules.dodge_rating) / rules.dodge_rating_span, 0.0, 1.0), 1.0):
		return
	var line := FcManeuvers.bearing(target.position - ship.position)
	if FcManeuvers.off_nose(ship, line) < rules.dodge_angle and absf(FcFlight.turn_between(target.heading, line + 180.0)) < rules.dodge_angle \
			and (ship.id > target.id or ship.record.mass < target.record.mass):
		brain.maneuver = M.BREAK_AWAY
		brain.heading = ship.heading + (rules.dodge_turn if ship.id % 2 == 0 else -rules.dodge_turn)


## Returns [code]true[/code] if a heavy ship does not follow a fleeing target because it cannot
## catch up. A ship that can fire a missile only gives up on targets that are faster.
static func _cannot_catch(ship: FcShipState, brain: FcBrain, target: FcActor, s: FcSituation) -> bool:
	if ship.record.mass < s.campaign.rules.chase_mass:
		return false
	var other := target.brain as FcBrain
	if not target.is_player and not (other and other.state == S.RETREAT):
		return false
	var parting := target.velocity - ship.velocity
	if maxf(absf(parting.x), absf(parting.y)) <= FcManeuvers.STOPPED or parting.dot(target.position - ship.position) < 0.0:
		return false
	if brain.missile and s.sim.can_fire(ship, brain.missile):
		return ship.record.top_speed < target.record.top_speed
	return ship.record.top_speed <= target.record.top_speed


## Called while the target cannot be seen. Traders leave. Others wait 100 to 200 ticks, then give
## up.
static func _lost_sight(brain: FcBrain, s: FcSituation) -> void:
	if brain.behaviour in [FcBrain.Behaviour.TIMID_TRADER, FcBrain.Behaviour.BRAVE_TRADER]:
		brain.change(S.LEAVE)
	elif brain.maneuver != M.BRAKE:
		brain.maneuver = M.BRAKE
		brain.timer = 100.0 + s.random.below(100)
	elif brain.timer <= 0.0:
		brain.change(S.IDLE)


## Flies close past a ship to scan it. If it is the player's, calls
## [method FcSituation.scan_player].
static func _scan(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	var mark := s.alive(brain.other)
	if mark and not s.unseen(mark, ship) and FcManeuvers.gap(ship, mark, s) > s.campaign.rules.scan_range:
		brain.maneuver = M.CLOSE_IN
		return
	brain.change(S.IDLE)
	if mark:                        # it passes over all other ships nearby
		ship.passes_until = s.world.step + FcCollisionPair.PASSES
	if mark and mark.is_player and not s.unseen(mark, ship) and mark.jump_time < 0.0:
		s.scan_player(ship, true)


## Repairs or refuels another ship until it can fly on. For a repair, the ship must lie alongside
## until [member FcBrain.timer] runs out. It refuels from a short distance.
static func _assist(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	var friend := s.alive(brain.other)
	var is_empty := friend and friend.fuel < minf(s.campaign.rules.jump_fuel, friend.max_fuel)
	if not friend or friend.jump_time >= 0.0 or not friend.disabled and not is_empty:
		brain.change(S.IDLE)
		return
	var has_begun := brain.maneuver == M.BRAKE
	brain.maneuver = M.CLOSE_IN
	var is_there := false
	if friend.disabled:
		if not FcNpcBoarding.alongside(ship, friend):
			brain.timer += 1.0            # the clock runs only while alongside
		is_there = brain.timer <= 0.0
	else:
		var near := maxf(FcNpcBoarding.berth(ship, s) * 0.5, s.sim.hull_size(friend) * 0.5 + s.sim.hull_size(ship))
		if FcManeuvers._box(ship, friend.position) <= near and (not ship.space or FcInSpace.apart(ship, friend).x <= near):
			brain.maneuver = M.BRAKE
			is_there = true           # also next to a ship that drifts, or it would wait forever
	if not is_there:
		return
	if not has_begun:
		s.on_help_arrived(ship)
	if friend.disabled:
		friend.armor = maxf(friend.armor, friend.disable_line() + 1.0)
	else:
		friend.fuel = minf(friend.fuel + 1.0, friend.max_fuel)


static func _mine(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	brain.maneuver = M.WORK_ROCK
	brain.rock = null
	for rock in s.world.rocks:
		if rock.place == 0:
			brain.rock = rock
	var gun := FcWeaponChoice.rock_gun(ship, brain, s)
	brain.gun = gun if gun else brain.gun


static func _scoop(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	var box := FcBehaviours.nearest(ship, s.world.boxes)
	if box:
		brain.maneuver = M.HEAD_OUT
		brain.heading = FcManeuvers.bearing(box.position + box.velocity * 10.0 - ship.position)


static func _attack_stellar(ship: FcShipState, brain: FcBrain, _s: FcSituation) -> void:
	var off := ship.position.distance_to(brain.place.position) / brain.gun.reach if brain.gun else 0.0
	brain.goal = brain.place.position
	brain.heading = FcManeuvers.bearing(ship.position - brain.goal)
	brain.maneuver = M.FLY_TO if off > SIEGE_FROM else M.HEAD_OUT if off < SIEGE_NEAR else M.BOMBARD


static func _finish_when_due(brain: FcBrain) -> void:
	if brain.timer <= 0.0:
		brain.change(S.IDLE)


## Returns the id of the ship that leads the swarm of this one, or -1 if it leads or has none. A
## swarm consists of ships tagged [code]swarms[/code] that attack the same target for the same
## faction or leader. The one with the lowest id leads.
static func _find_mate(ship: FcShipState, s: FcSituation) -> int:
	var first := ship.id
	for other: FcShipState in s.attackers.get(s.brain_of(ship).target, []):
		if other.id < first and other.brain and other.record.has(&"swarms") and (ship.faction and other.faction == ship.faction \
				or ship.leader >= 0 and other.leader == ship.leader):
			first = other.id
	return first if first != ship.id else -1
