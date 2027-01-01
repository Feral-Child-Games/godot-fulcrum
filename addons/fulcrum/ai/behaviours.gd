class_name FcBehaviours
extends Object
## Decides what the AI ships without a leader do next: trade, attack, flee, patrol or leave.
## [FcNpcPilots] calls [method decide] for each of them.
##
## [method nearest] is also useful for a game, for example to select a target.

const S := FcBrain.State            ## Short for [enum FcBrain.State].
const B := FcBrain.Behaviour        ## Short for [enum FcBrain.Behaviour].


## Decides what a ship does next and sets [member FcBrain.state]. Ships with a leader follow it, see
## [FcGroups].
static func decide(ship: FcLiveShip, brain: FcBrain, s: FcSituation) -> void:
	if ship.leader >= 0:
		FcGroups.follow(ship, brain, s)
		return
	if brain.state in [S.ARRIVE, S.GATE_IN, S.ASSIST] \
			or brain.conduct == FcShipRecord.Conduct.ATTACK_STELLARS and _besiege(ship, brain, s):
		return
	if brain.behaviour == B.BRAVE_TRADER:
		_stand_or_run(ship, brain, s)
	var my_turn := s.on_turn(ship)
	if my_turn and _about_player(ship, brain, s) or brain.state in [S.RETREAT, S.BOARD, S.YIELD, S.COAST]:
		return
	if my_turn:
		FcWeaponChoice.check_ammunition(ship, brain, s.campaign.rules)
	if brain.behaviour == B.DEFENDER:
		if my_turn:
			_defend(ship, brain, s)
		return
	if my_turn and must_run(ship, brain, s):
		FcStates.retreat(ship, brain, brain.target, s)
		return
	if brain.state == S.ATTACK:
		if brain.behaviour == B.BRAVE_TRADER:
			return
		var target := s.foe(brain.target)
		if FcWeaponChoice.rounds_left(ship) == FcWeaponChoice.Left.NOTHING or target and target.disabled and not brain.can_kill \
				and not (raids(brain) and FcNpcBoarding.is_kind_robbed(target)):      # it uses missiles on those too
			brain.change(S.IDLE)
		return
	if brain.prospects:
		_prospect(ship, brain, s)
	elif brain.behaviour >= B.WARSHIP and my_turn and _hunt(ship, brain, s):
		pass
	elif brain.behaviour == B.INTERCEPTOR and my_turn and _inspect(ship, brain, s):
		pass
	elif brain.state == S.IDLE and my_turn:      # it looks for enemies before it leaves
		if brain.behaviour == B.WARSHIP and FcGroups.fighters_out(ship, s):
			brain.maneuver = FcBrain.Maneuver.BRAKE
		else:
			_errand(ship, brain, s)


## Settles what a pilot does about the player before it looks for other targets. One that was sent
## to attack the player never lets go. One whose faction always attacks the player does so whatever
## it is doing, and one whose faction never does breaks off. Returns [code]true[/code] if that
## settles it.
static func _about_player(ship: FcShipState, brain: FcBrain, s: FcSituation) -> bool:
	var player := s.world.player_actor()
	if not player or brain.behaviour not in [B.WARSHIP, B.INTERCEPTOR] and brain.conduct != FcShipRecord.Conduct.ATTACK_PLAYER:
		return false
	var hunts := brain.conduct == FcShipRecord.Conduct.ATTACK_PLAYER
	if hunts and player.disabled and not brain.can_kill:
		brain.change(S.LEAVE)
		return true
	if not hunts and (not brain.faction or raids(brain)):
		return false
	if hunts or brain.faction.has(&"always_attacks_player") and not brain.content and not brain.prospects:
		if not s.visible_player(ship) or s.is_after(ship, player) and not hunts:
			return false
		FcStates.attack(ship, brain, player, s)
		return true
	if brain.faction.has(&"never_attacks_player") and s.is_after(ship, player):
		brain.change(S.IDLE)
		return true
	return false


## Lets a brave trader fight an enemy that is near and flee from one that is not.
static func _stand_or_run(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	var foe := s.foe_of(ship)
	if not foe:
		return
	var is_near := FcManeuvers._box(ship, foe.position) < s.campaign.rules.brave_range
	if brain.state == S.ATTACK and not is_near:
		FcStates.retreat(ship, brain, foe.id, s)
	elif brain.state == S.RETREAT and is_near:
		FcStates.attack(ship, brain, foe, s)


## Returns [code]true[/code] for a warship of a faction with the tag [code]plunders[/code]. It looks
## for disabled ships to rob first and never flees.
static func raids(brain: FcBrain) -> bool:
	return brain.behaviour == B.WARSHIP and brain.faction != null and brain.faction.has(&"plunders")


## Returns the body in [param bodies] that is nearest to a ship, or [code]null[/code] if the array
## is empty.
static func nearest(ship: FcShipState, bodies: Array) -> FcBody:
	var best: FcBody = null
	var best_distance := INF
	var here := ship.position
	for body: FcBody in bodies:
		var distance := here.distance_squared_to(body.position)
		if distance < best_distance:
			best_distance = distance
			best = body
	return best


## Gives a ship without an enemy something to do: visit a stellar, then leave. An interceptor visits
## one after another. A ship that cannot jump stays.
static func _errand(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	var patrols := brain.behaviour == B.INTERCEPTOR
	if (patrols or not brain.visited and not raids(brain)) and ship.top_speed > 0.0:
		brain.place = choose_place(brain.faction, s, patrols)
		if brain.place:
			brain.change(S.TRAVEL)
			return
	brain.change(S.LEAVE if s.can_jump(ship) and ship.top_speed > 0.0 else S.PARK)


## Returns a random stellar that a ship of this faction visits, or [code]null[/code] if there is
## none. Factions can prefer gates or wormholes, or avoid gates. With [param patrols], it is never a
## gate or wormhole, but can be uninhabited if there is a port too.
static func choose_place(faction: FcFactionRecord, s: FcSituation, patrols := false) -> FcStellarRecord:
	var ports: Array[FcStellarRecord] = []
	var bare: Array[FcStellarRecord] = []
	var gates: Array[FcStellarRecord] = []
	var holes: Array[FcStellarRecord] = []
	for id in s.world.system.stellars:
		var stellar: FcStellarRecord = s.campaign.find(FcRecord.STELLAR, id)
		if not stellar or not (stellar.has(&"landable") or stellar.gate_links) or stellar.has(&"passed_by") \
				or s.host.is_destroyed(stellar) != stellar.has(&"landable_when_destroyed") \
				or s.tie(faction.id if faction else &"", stellar.faction) == FcSituation.Tie.ENEMY:
			continue
		match stellar.gate:
			FcStellarRecord.Gate.WORMHOLE: holes.append(stellar)
			FcStellarRecord.Gate.HYPERGATE: gates.append(stellar)
			_: (bare if stellar.has(&"uninhabited") else ports).append(stellar)
	var open := ports
	if patrols:
		open = ports + bare if ports else ports
	elif holes and faction and faction.has(&"prefers_wormholes"):
		open = holes
	elif gates and faction and faction.has(&"prefers_gates"):
		open = gates
	elif not faction or not faction.has(&"avoids_gates"):
		open = ports + gates
	return open[s.random.below(open.size())] if open else null


## Lets an interceptor scan a ship at random, but not the one it scanned last. Returns
## [code]true[/code] if it found one.
static func _inspect(ship: FcShipState, brain: FcBrain, s: FcSituation) -> bool:
	if brain.state != S.IDLE and brain.state != S.TRAVEL:
		return false
	var marks: Array[FcShipState] = []
	for id in s.world.ships:
		var mark := s.world.ships[id]
		var other := s.brain_of(mark)
		if id != ship.id and id != brain.last_scanned and mark.dying <= 0.0 and not s.unseen(mark, ship) \
				and not (other and other.behaviour == B.INTERCEPTOR and mark.leader < 0):
			marks.append(mark)
	if not marks:
		return false
	brain.change(S.SCAN)
	brain.other = marks[s.random.below(marks.size())].id
	brain.last_scanned = brain.other
	if brain.other == s.world.player:
		s.scan_player(ship, false)
	return true


## Lets a defender of a stellar attack the nearest ship of the player's side, or fly back to its
## stellar if there is none.
static func _defend(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	var is_intruder := func(other: FcActor) -> bool:
		return (other.is_player or other.leader == s.world.player) and other.dying <= 0.0 and not s.unseen(other, ship)
	var target := s.foe(brain.target) if brain.state == S.ATTACK else null
	if target and is_intruder.call(target):
		return
	target = nearest(ship, (s.world.ships.values() + s.world.actors).filter(is_intruder)) as FcActor
	if target:
		FcStates.attack(ship, brain, target, s)
	elif brain.state != S.TRAVEL and brain.state != S.WAIT:
		brain.place = s.campaign.find(FcRecord.STELLAR, ship.garrison_of)
		brain.change(S.TRAVEL)


## Lets a ship attack a stellar of its enemies. Returns [code]true[/code] while there is one that it
## can destroy.
static func _besiege(ship: FcShipState, brain: FcBrain, s: FcSituation) -> bool:
	brain.gun = FcWeaponChoice.siege_gun(ship, brain)
	for id in s.world.system.stellars if brain.gun else []:
		var stellar: FcStellarRecord = s.campaign.find(FcRecord.STELLAR, id)
		if stellar and stellar.strength > 0 and not s.host.is_destroyed(stellar) \
				and s.tie(ship.faction, stellar.faction) == FcSituation.Tie.ENEMY:
			brain.place = stellar
			if brain.state != S.ATTACK_STELLAR:
				brain.change(S.ATTACK_STELLAR)
			return true
	if brain.state == S.ATTACK_STELLAR:
		brain.change(S.IDLE)
	return false


## Lets a miner collect cargo boxes, mine asteroids or, if it can do neither, fly from stellar to
## stellar.
static func _prospect(ship: FcLiveShip, brain: FcBrain, s: FcSituation) -> void:
	var scoops := brain.scooper and ship.figures.has(&"mining_scoop")
	var does := brain.state
	if scoops and _is_full(ship):
		does = S.LEAVE
	elif scoops and s.world.boxes:
		does = S.SCOOP
	elif brain.miner and (scoops or not brain.scooper):
		does = S.MINE
	elif brain.state in [S.IDLE, S.MINE, S.SCOOP]:
		brain.place = _next_place(ship, brain, s)
		does = S.TRAVEL if brain.place else S.LEAVE if s.can_jump(ship) else S.PARK
	if does != brain.state:
		brain.change(does)


static func _is_full(ship: FcShipState) -> bool:
	var tons := 0
	for good in ship.cargo:
		tons += ship.cargo[good]
	return tons >= ship.record.cargo


## Returns the nearest stellar that does not belong to an enemy and is not the last one visited, or
## [code]null[/code].
static func _next_place(ship: FcShipState, brain: FcBrain, s: FcSituation) -> FcStellarRecord:
	var best: FcStellarRecord = null
	for id in s.world.system.stellars:
		var stellar: FcStellarRecord = s.campaign.find(FcRecord.STELLAR, id)
		if stellar and stellar != brain.place and stellar.gate == FcStellarRecord.Gate.NONE \
				and s.tie(ship.faction, stellar.faction) != FcSituation.Tie.ENEMY \
				and (not best or ship.position.distance_to(stellar.position) < ship.position.distance_to(best.position)):
			best = stellar
	return best


## Lets a warship or interceptor look for an enemy. Returns [code]true[/code] if it attacks one.
static func _hunt(ship: FcShipState, brain: FcBrain, s: FcSituation) -> bool:
	var looks: Array[S] = [S.IDLE, S.TRAVEL, S.SCAN]
	if brain.behaviour == B.WARSHIP:
		looks.append_array([S.WAIT, S.LEAVE, S.PARK])
	if brain.state not in looks or brain.content:
		return false
	var target := s.visible_player(ship) if brain.resents_player else null
	if not target and raids(brain) and FcNpcBoarding.find_wreck(ship, brain, s):
		return true
	if not target:
		target = choose_target(ship, brain, s)
	if not target:
		return false
	FcReactions.wait_out(ship, brain)
	FcStates.attack(ship, brain, target, s)
	return true


## Returns the target that a pilot chooses without an order, or [code]null[/code]. It is the enemy
## of an ally who is already in a fight, else the nearest enemy, which can be the player, see
## [method FcSituation.notices_player], else the nearest ship that is fighting this one. Of the
## first two, it only takes a target that is not too strong, see [method FcSituation.odds_pass]. A
## pilot without a faction chooses none.
static func choose_target(ship: FcShipState, brain: FcBrain, s: FcSituation) -> FcActor:
	var own := brain.faction
	if not own or FcWeaponChoice.rounds_left(ship) == FcWeaponChoice.Left.NOTHING:
		return null
	if not own.has(&"xenophobic"):
		var quarrel := _quarrel_of_friends(ship, s)
		if quarrel:
			return quarrel
	var enemies: Array[FcActor] = []
	var player := s.visible_player(ship)
	if player and s.notices_player(ship, brain, player):
		enemies.append(player)
	enemies.append_array(s.side_of(ship.faction).enemies)
	var target := _best(ship, brain, enemies, s)
	if target:
		return target
	return nearest(ship, s.world.ships.values().filter(func(other: FcShipState) -> bool:
		return other.dying <= 0.0 and s.is_after(other, ship) and not s.unseen(other, ship))) as FcShipState


static func _quarrel_of_friends(ship: FcShipState, s: FcSituation) -> FcActor:
	var spares := s.spares_player(ship.faction)
	for id in s.world.ships:
		var friend := s.world.ships[id]
		var foe := s.foe_of(friend) if friend != ship and friend.brain and friend.faction and not s.presses(friend, s.brain_of(friend)) \
				and s.tie(ship.faction, friend.faction) == FcSituation.Tie.ALLIED else null
		if foe and foe != ship and not (spares and (foe.is_player or foe.leader == s.world.player)) \
				and not s.unseen(foe, ship) and s.odds_pass(ship, foe):
			return foe
	return null


## Returns the nearest of these ships that is worth an attack, or [code]null[/code]. A ship that
## leads others takes the heaviest. A target that many ships attack already, or for which the ship
## has no suitable weapon, counts as twice as far away.
static func _best(ship: FcShipState, brain: FcBrain, ships: Array[FcActor], s: FcSituation) -> FcActor:
	var best: FcActor = null
	var best_rank := INF
	var leads := s.followers.has(ship.id)
	var crowd := s.campaign.rules.crowded_victim
	for other in ships:
		var rank := ship.position.distance_squared_to(other.position)
		if leads:
			rank -= other.record.mass * 1.0e12
		# Distance first: all the rest can only rule a ship out or make it farther.
		if rank >= best_rank or other.dying > 0.0 or other.id == ship.id or other.disabled and not brain.can_kill:
			continue
		if crowd > 0.0 and s.engaged.get(other.id, 0.0) > crowd * other.record.strength:
			rank += 3.0 * ship.position.distance_squared_to(other.position)
		if rank < best_rank and not FcWeaponChoice.is_meant(ship, brain, other):
			rank += 3.0 * ship.position.distance_squared_to(other.position)
		if rank < best_rank and s.world.actor(other.id) and not s.unseen(other, ship) and s.odds_pass(ship, other):
			best_rank = rank
			best = other
	return best


## Returns [code]true[/code] if an attacking ship should give up and flee, because its shield is
## low, the odds are bad or its weapons are empty.
static func must_run(ship: FcShipState, brain: FcBrain, s: FcSituation) -> bool:
	if brain.state != S.ATTACK:
		return false
	if brain.prospects:        # whatever its behaviour
		return true
	if brain.behaviour not in [B.WARSHIP, B.INTERCEPTOR] or raids(brain):
		return false
	if ship.record.has(&"leaves_when_empty") and FcWeaponChoice.rounds_left(ship) != FcWeaponChoice.Left.ENOUGH:
		return true
	if not brain.faction or ship.max_shield <= 0.0:
		return false
	var rules := s.campaign.rules
	var is_warship := brain.behaviour == B.WARSHIP
	if not brain.faction.has(&"retreats" if is_warship else &"persons_return"):
		return false
	var nerve := brain.nerve if brain.nerve > -INF else rules.cowards_below if brain.boldness == 2 else -INF
	if is_warship and ship.shield < floorf(ship.max_shield * nerve):        # a shield can be below 0
		return true
	var limit := brain.faction.max_odds * (rules.help_counts if s.spawner and s.spawner.help_is_coming(ship.faction) else 1.0)
	return ship.shield < ship.max_shield * rules.losers_below and limit > 0.0 and s.fight_score(ship) > limit


## Returns [code]true[/code] if a ship should call the reserves of its faction: while it attacks, or
## while it flees with its attacker close behind.
static func calls_help(ship: FcShipState, brain: FcBrain, s: FcSituation) -> bool:
	if brain.state == S.RETREAT and brain.behaviour != B.BRAVE_TRADER:
		var chaser := s.foe(brain.attacker)
		return chaser and FcManeuvers._box(ship, chaser.position) < s.campaign.rules.chased_within
	return brain.state == S.RETREAT or brain.state == S.ATTACK and not s.presses(ship, brain)
