class_name FcGroups
extends Object
## Decides what AI ships with a leader do: orders, formation, jumping together, and what happens
## when the leader is lost.
##
## Fleets, launched fighters and the player's escorts are all groups of this kind.

const S := FcBrain.State            ## Short for [enum FcBrain.State].
const FEWEST_SPACING := 24.0        ## Smallest spacing of a formation, in units.
const MOST_SPACING := 60.0          ## Largest spacing of a formation, in units.
## Least distance between two ships in a formation, as a share of the length of the longer one.
const ROOM := 0.98
## Places of the first two followers, in spacings to the right (x) and behind (y) the leader.
const FIRST: Array[Vector2] = [Vector2(-1, 1), Vector2(1, 1)]
## The next five places in a group with an even number of ships, the leader included.
const EVEN: Array[Vector2] = [Vector2(0, 2), Vector2(-2, 2), Vector2(2, 2), Vector2(-1, 3), Vector2(1, 3)]
## The next five places in a group with an odd number of ships.
const ODD: Array[Vector2] = [Vector2(-2, 2), Vector2(2, 2), Vector2(-1, 3), Vector2(1, 3), Vector2(0, 2)]
## The places after those, in every group.
const REST: Array[Vector2] = [
	Vector2(-3, 3), Vector2(3, 3), Vector2(0, 4), Vector2(-2, 4), Vector2(2, 4), Vector2(-4, 4),
	Vector2(4, 4), Vector2(-1, 5), Vector2(1, 5), Vector2(-3, 5), Vector2(3, 5), Vector2(-5, 5),
	Vector2(5, 5),
]


## Decides what a ship with a leader does next and sets [member FcBrain.state]. If the leader is
## gone or disabled, calls [method pass_command].
static func follow(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	if brain.state == S.ASSIST:     # follows again when that is done
		return
	var leader := s.alive(ship.leader)
	var whom: FcActor = leader if leader else s.foe(ship.leader)
	if not whom or whom.disabled and not whom.is_player:
		pass_command(ship.leader, s)
		return
	brain.top = s.top_leader(ship)
	var state := brain.state
	if state in [S.ARRIVE, S.GATE_IN, S.BOARD]:
		return
	if leader and leader.jump_time >= 0.0 and leader.is_player and brain.fighter and not s.can_jump(ship):
		_wait(ship, brain, leader, &"return", s)        # it has to be aboard before the leader is gone
		return
	if leader and leader.jump_time >= 0.0:
		# Hold the place while the leader brakes; jump_with() does the rest.
		if state != S.FOLLOW_JUMP:
			brain.change(S.FOLLOW_JUMP)
		brain.maneuver = FcBrain.Maneuver.STATION
		return
	if state == S.FOLLOW_JUMP:
		brain.change(S.IDLE)
		state = S.IDLE
	if not s.on_turn(ship) and state != S.IDLE:
		return
	if brain.escort and brain.escort not in s.host.escorts:
		dismiss(ship, s)
		return
	FcWeaponChoice.check_ammunition(ship, brain, s.campaign.rules)
	if whom.is_player and brain.task and _do_task(ship, brain, whom, s):
		return
	_obey(ship, brain, whom, brain.order if whom.is_player or not leader else _order_from(leader, ship, s), s)


## Carries out [member FcBrain.task]. Returns [code]false[/code] when it is over; the standing order
## then applies again.
static func _do_task(ship: FcShipState, brain: FcBrain, leader: FcActor, s: FcSituation) -> bool:
	if brain.task == &"hold":
		_wait(ship, brain, leader, &"hold", s)
		return true
	var other := s.foe(brain.task_ship)
	var flies := other as FcShipState
	if not other or flies and flies.jump_time >= 0.0 or s.unseen(other, ship) \
			or brain.task == &"attack" and other.disabled and s.campaign.rules.escorts_spare_disabled:
		brain.task = &""
		return false
	var target := _keeps(ship, brain, other, brain.task, s)
	if not target:
		target = other if brain.task == &"attack" else _worst_threat(ship, other, true, s)
		if target and target != other:
			FcChatter.call_out(ship, s)
	if target:
		FcStates.attack(ship, brain, target, s)
	else:
		_wait(ship, brain, other, brain.task, s)
	return true


## Takes a ship out of its group. It then acts on its own.
static func dismiss(ship: FcShipState, s: FcSituation) -> void:
	var brain := s.brain_of(ship)
	ship.leader = -1
	brain.escort = null
	brain.fighter = false
	brain.top = -1
	brain.change(S.IDLE)
	s.sim.refit(ship)


## Makes the followers of a ship jump with it. Called when [param leader] starts to jump.
## [param toward] is the next system of the player; followers of other ships jump straight outward.
static func jump_with(leader: FcShipState, toward: StringName, s: FcSituation) -> void:
	if not leader:
		return
	var bearing := FcManeuvers.bearing(leader.position)
	if leader.is_player:
		var there: FcSystemRecord = s.campaign.find(FcRecord.SYSTEM, toward)
		bearing = FcManeuvers.bearing(there.map_position - s.world.system.map_position) if there else leader.heading
	var stays: Array[FcShipState] = []
	for id in s.world.ships:
		var ship := s.world.ships[id]
		if ship.leader != leader.id or not ship.brain or s.brain_of(ship).state == S.ASSIST or ship.disabled \
				or s.brain_of(ship).fighter and s.with_player(leader) and not leader.is_player:  # stays with its escort
			continue
		if s.can_jump(ship):
			s.brain_of(ship).change(S.FOLLOW_JUMP)
			s.sim.start_jump(ship, bearing)
		elif s.brain_of(ship).fighter:
			stays.append(ship)
	if stays and leader.is_player:
		s.say("Take me along!" if stays.size() == 1 else "Take us along!", stays[0], leader.id)


## Returns [code]true[/code] if a ship has fighters out that are not disabled.
static func fighters_out(ship: FcShipState, s: FcSituation) -> bool:
	for follower: FcShipState in s.followers.get(ship.id, []):
		if s.brain_of(follower) and s.brain_of(follower).fighter and not follower.disabled:
			return true
	return false


## Gives every follower its place in the formation, [member FcBrain.spot]. Called after each survey.
static func form_up(s: FcSituation) -> void:
	for id in s.followers:
		var leader := s.world.actor(id)
		if not leader:
			continue
		var sizes: Array[float] = [s.sim.hull_size(leader)]
		var line: Array[FcBrain] = []
		for follower: FcShipState in s.followers[id]:
			if follower.disabled or not s.brain_of(follower):
				continue
			sizes.append(s.sim.hull_size(follower))
			line.append(s.brain_of(follower))
		var spacing := clampf(0.7 * sizes.max(), FEWEST_SPACING, MOST_SPACING)
		var taken: Array[Vector2] = [Vector2.ZERO]
		for i in line.size():
			line[i].spot = make_room(place_in_line(i, line.size() + 1) * spacing, taken, sizes, spacing)
			taken.append(line[i].spot)


## Returns [param place], moved outward until it is clear of the places in [param taken].
## [param sizes] holds the lengths of the ships at those places, in the same order, and then that of
## the new ship.
static func make_room(place: Vector2, taken: Array[Vector2], sizes: Array[float], spacing: float) -> Vector2:
	var way := place.normalized()
	var i := 0
	while i < taken.size():
		var room := maxf(spacing, ROOM * maxf(sizes[taken.size()], sizes[i]))
		if place.distance_to(taken[i]) > room - 0.01:
			i += 1
			continue
		var beside := way.cross(taken[i])
		place = way * (way.dot(taken[i]) + sqrt(room * room - beside * beside))
		i = 0
	return place


## Returns the place of a follower in the formation, in spacings to the right (x) and behind (y) the
## leader. [param index] starts at 0, and [param group_size] includes the leader.
static func place_in_line(index: int, group_size: int) -> Vector2:
	if index < 2:
		return FIRST[index]
	if index < 7:
		return (EVEN if group_size % 2 == 0 else ODD)[index - 2]
	if index < 20:
		return REST[index - 7]
	@warning_ignore("integer_division")
	return Vector2((index - 20) % 6 * 2 - 5, 6 + (index - 20) / 6)


## Carries out an order for a follower. It keeps its target until that is gone or another ship
## attacks the follower, and only then chooses the next one.
static func _obey(ship: FcShipState, brain: FcBrain, leader: FcActor, order: StringName, s: FcSituation) -> void:
	if order in [&"attack", &"defend"] and ship.record.has(&"leaves_when_empty"):
		var left := FcWeaponChoice.rounds_left(ship)
		if brain.fighter and left != FcWeaponChoice.Left.ENOUGH:
			order = &"return"
		elif left == FcWeaponChoice.Left.NOTHING:
			order = &"formation"
	var target: FcActor = null
	if order in [&"attack", &"defend"]:
		target = _keeps(ship, brain, leader, order, s)
		if not target:
			target = _worst_threat(ship, leader, order == &"defend", s)
			if target:
				FcChatter.call_out(ship, s)
	if not target:
		_wait(ship, brain, leader, order, s)
		return
	FcStates.attack(ship, brain, target, s)
	var boss := leader.brain as FcBrain
	brain.spares_victim = boss != null and boss.spares_victim and boss.target == target.id


## Lets a follower without a target keep formation, hold its position or return to its bay.
static func _wait(ship: FcShipState, brain: FcBrain, leader: FcActor, order: StringName, s: FcSituation) -> void:
	var wanted := S.STATION
	if order == &"hold":
		wanted = S.PARK
	elif order == &"return" and (brain.fighter or leader is FcShipState and s.sim.has_room_for(ship, leader as FcShipState)):
		wanted = S.DOCK
	if brain.state != wanted:
		brain.change(wanted)
	brain.other = leader.id
	if wanted == S.STATION and order in [&"formation", &"return"] \
			or wanted == S.PARK and s.campaign.rules.escorts_fire_holding:
		_aim_turrets(ship, brain, leader, s)
	else:
		brain.turret_target = -1


## Returns the target a follower already has, or [code]null[/code] if it is no longer worth
## attacking. If the order is to defend, the target must also be close to the actor it defends.
static func _keeps(ship: FcShipState, brain: FcBrain, whom: FcActor, order: StringName, s: FcSituation) -> FcActor:
	var target := s.foe(brain.target if brain.state == S.ATTACK else brain.turret_target)
	if not target or s.unseen(target, ship) or target.disabled and (order == &"defend" \
			or s.campaign.rules.escorts_spare_disabled and s.with_player(ship)):
		return null
	return target if order == &"attack" or FcHullEdge.apart(s.campaign.rules, target, whom).length() <= s.campaign.rules.defend_until else null


## Returns the order that an AI leader gives to a follower, by what the leader is doing, the state
## of its shield and the role of the follower. An escort of the player that is attacking passes on
## the order it has from the player.
static func _order_from(leader: FcShipState, ship: FcShipState, s: FcSituation) -> StringName:
	var boss := s.brain_of(leader)
	var role: FcShipRecord.Role = ship.record.role
	if leader.leader == s.world.player and boss.state == S.ATTACK:
		return &"defend" if (boss.task if boss.task else boss.order) == &"defend" else &"attack"
	if not boss or boss.state not in [S.ATTACK, S.RETREAT, S.BOARD] \
			or boss.state == S.RETREAT and boss.maneuver == FcBrain.Maneuver.BRAKE:
		return &"return"
	if role == FcShipRecord.Role.FREIGHTER:
		return &"formation"
	var is_light := role == FcShipRecord.Role.FIGHTER or role == FcShipRecord.Role.MEDIUM
	if boss.state == S.RETREAT and is_light:
		return &"defend"
	if boss.state == S.BOARD and not boss.berthed:
		return &"return"
	var rules := s.campaign.rules
	var shield := leader.shield / leader.max_shield if leader.max_shield > 0.0 else 1.0
	if boss.behaviour < FcBrain.Behaviour.WARSHIP:
		return &"attack" if role == FcShipRecord.Role.FIGHTER and shield >= rules.worn_below else &"defend"
	var target := s.foe_of(leader)
	if is_light and target and target.disabled:
		return &"attack"
	if role == FcShipRecord.Role.FIGHTER:
		var mind := target.brain as FcBrain if target else null
		var is_close := target and (not mind or s.fights(target as FcShipState, mind)) and s.foe_of(target) == leader \
				and FcHullEdge.apart(rules, target, leader).length() <= rules.guard_close
		return &"defend" if is_close or shield < rules.worn_below else &"attack"
	if role == FcShipRecord.Role.MEDIUM:
		return &"defend" if shield < rules.hurt_below else &"attack"
	if shield < rules.worn_below:
		return &"defend"
	return &"attack" if s.fight_score(leader) < rules.bold_below * 100.0 else &"formation"


## Returns the enemy that a follower attacks, or [code]null[/code]. The nearest comes first. When
## defending, the distance to the leader counts too. Enemies of another role than the follower's
## count as nearer, for a warship above all fighters, and those for which it has no suitable weapon
## as farther.
static func _worst_threat(ship: FcShipState, leader: FcActor, defending: bool, s: FcSituation) -> FcActor:
	var best: FcActor = null
	var best_rank := INF
	for threat in s.pressing(leader):
		if threat == ship or threat.leader == ship.leader \
				or defending and FcHullEdge.apart(s.campaign.rules, threat, leader).length() > s.campaign.rules.defend_within:
			continue
		var rank := ship.position.distance_squared_to(threat.position)
		if defending:
			rank += leader.position.distance_squared_to(threat.position)
		var hull := threat.record as FcShipRecord
		if ship.record.role == FcShipRecord.Role.WARSHIP and hull and hull.role == FcShipRecord.Role.FIGHTER:
			rank *= 0.25
		elif not hull or ship.record.role != hull.role:
			rank *= 0.5
		if not FcWeaponChoice.is_meant(ship, s.brain_of(ship), threat):
			rank *= 4.0
		if rank < best_rank:
			best_rank = rank
			best = threat
	return best


## Chooses a target in range for the turrets of a ship that keeps formation.
static func _aim_turrets(ship: FcShipState, brain: FcBrain, leader: FcActor, s: FcSituation) -> void:
	var target := s.foe(brain.turret_target)
	var reach := brain.reach + s.campaign.rules.reach_margin
	if not target or target.disabled or s.unseen(target, ship) or FcHullEdge.apart(s.campaign.rules, ship, target).length() > reach:
		brain.turret_target = -1
		brain.turrets.clear()
		var near: Array[FcActor] = []
		for threat in s.pressing(leader):
			if threat != ship and FcHullEdge.apart(s.campaign.rules, ship, threat).length() <= reach:
				near.append(threat)
		var meant := near.filter(func(threat: FcActor) -> bool: return FcWeaponChoice.is_meant(ship, brain, threat, true))
		if meant:
			near = meant
		target = near[s.random.below(near.size())] if near else null
	if target:
		brain.turret_target = target.id
		FcWeaponChoice.choose_turrets(ship, brain, target, s.campaign.rules)


## Called when the leader with the id [param old] is gone or disabled. The heaviest follower that is
## not disabled takes over and goes on with what the leader was doing. If the leader itself followed
## another ship, its followers join that ship instead, see [member FcCampaignRules.orphans_rejoin].
static func pass_command(old: int, s: FcSituation) -> void:
	var orphans: Array[FcShipState] = []
	var heir: FcShipState = null
	for id in s.world.ships:
		var ship := s.world.ships[id]
		if ship.leader != old or ship.dying > 0.0 or not s.brain_of(ship):
			continue
		orphans.append(ship)
		if not ship.disabled and (not heir or ship.record.mass > heir.record.mass):
			heir = ship
	for ship in orphans:
		var brain := s.brain_of(ship)
		var above := s.alive(brain.top) if brain.top != old and s.campaign.rules.orphans_rejoin else null
		if above:
			ship.leader = above.id
		else:
			brain.fighter = false
			ship.leader = heir.id if heir and heir != ship else -1
		if ship == heir and ship.leader < 0:
			_inherit(ship, brain, s.world.ship(old), s)
		elif brain.state not in [S.ASSIST, S.ATTACK]:
			brain.change(S.IDLE)
		s.sim.refit(ship)


## Lets a new leader of the same faction go on with what the old one was doing.
static func _inherit(ship: FcShipState, brain: FcBrain, old: FcShipState, s: FcSituation) -> void:
	var before := s.brain_of(old) if old and ship.faction and old.faction == ship.faction else null
	if brain.state == S.ASSIST:
		return
	if before:
		brain.visited = before.visited
		brain.place = before.place
		var target := before.target
		brain.change(before.state if before.state in [S.ATTACK, S.RETREAT, S.LEAVE, S.TRAVEL] else S.IDLE)
		brain.target = target
		brain.attacker = before.attacker
	elif brain.state != S.ATTACK:
		brain.change(S.LEAVE if brain.state == S.FOLLOW_JUMP else S.IDLE)
