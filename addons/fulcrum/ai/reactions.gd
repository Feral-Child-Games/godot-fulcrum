class_name FcReactions
extends Object
## Decides how AI ships react to the events of a step, for example when they are hit.

const S := FcBrain.State            ## Short for [enum FcBrain.State].
const B := FcBrain.Behaviour        ## Short for [enum FcBrain.Behaviour].


## Lets the pilots react to the events of this step. Called once per step.
static func respond(s: FcSituation) -> void:
	# By index, because answers such as distress calls add events of their own.
	var events := s.world.events
	for i in events.size():
		var event := events[i]
		match event.kind:
			FcSimEvent.Kind.SHIELD_HIT, FcSimEvent.Kind.ARMOR_HIT, FcSimEvent.Kind.INCOMING:
				if event.direct:
					_struck(event, s)
			FcSimEvent.Kind.SHIP_DISABLED:
				var ship := s.world.ship(event.subject)
				if ship and not ship.is_player:
					FcGroups.pass_command(ship.id, s)
				if ship and ship.brain:
					s.on_ship_event(ship, event)
				FcPlayerEscorts.drop_out(ship, s)
			FcSimEvent.Kind.SHIP_REPAIRED:
				FcPlayerEscorts.fall_in(s.alive(event.subject), s)
			FcSimEvent.Kind.JUMP_STARTED:
				FcGroups.jump_with(s.alive(event.actor), event.record, s)
			FcSimEvent.Kind.SHIP_BOARDED:
				FcNpcBoarding.cast_off(event, s)
			FcSimEvent.Kind.LAUNCHED:
				var out := s.world.ship(event.subject)
				if out and out.brain and s.brain_of(out).escort:
					s.brain_of(out).order = s.brain_of(out).escort.order    # given while it was aboard
			FcSimEvent.Kind.SHIP_LEFT:
				var ship: FcShipState = s.known.get(event.actor)
				if ship and ship.brain and s.brain_of(ship).state == S.DOCK:
					s.brain_of(ship).change(S.IDLE)         # it is aboard, and may be sent out again
			FcSimEvent.Kind.SHIP_BREAKING_UP:
				FcPlayerEscorts.drop_out(s.known.get(event.subject), s)
				FcChatter.cheer(event.subject, s)
				if event.subject != s.world.player:
					FcGroups.pass_command(event.subject, s)
			FcSimEvent.Kind.SHIP_DESTROYED:
				_died(s.known.get(event.subject), event, s)
			FcSimEvent.Kind.ACTOR_BREAKING_UP:
				FcChatter.cheer(event.subject, s)


# When a ship is hit

## Decides how the pilot of a ship reacts to a hit. The checks depend on their order.
static func _struck(event: FcSimEvent, s: FcSituation) -> void:
	var victim := s.alive(event.subject)
	var shooter := s.foe(event.actor)
	if not victim and not s.world.actors.is_empty():
		_struck_actor(s.foe(event.subject), shooter, event, s)
	if not victim or not shooter or not victim.brain or victim.jump_time >= 0.0 or victim.passage \
			or s.same_group(victim, shooter):
		return
	var brain := s.brain_of(victim)
	var aimed := event.aimed
	var by_player := shooter.is_player
	var minds := _is_foreign(victim, shooter, s) and not _trusts_player(victim, brain, shooter, s) \
			and (aimed or _minds_stray(victim, brain, shooter, s))
	if by_player and not aimed:       # after the question, so that no hit counts for itself
		var weapon: FcWeaponRecord = s.campaign.find(FcRecord.WEAPON, event.record)
		brain.annoyance += s.campaign.rules.stray_weight * (weapon.reload if weapon else 0.0)
	if not minds or _lets_it_pass(aimed, victim, brain, shooter, s):
		return
	brain.annoyance = 0.0
	if not s.fights(victim, brain) or s.foe_of(victim) != shooter:
		FcCloaking.duck(victim, brain)
	if victim.garrison_of:
		if _is_near_home(victim, shooter, s):
			provoke(victim, shooter, s)
	elif not _keeps_target(victim, brain, shooter, s):
		provoke(victim, shooter, s)
		var leader := s.alive(victim.leader)
		if leader and leader.brain and not leader.garrison_of:
			provoke(leader, shooter, s, false)
		if by_player:
			s.struck_by_player(victim)
	if by_player and aimed:
		_rally(victim, shooter, s)


## Lets the pilot of an actor that is not a ship react to a hit. If the player aimed at the actor,
## the warships on its side react too.
static func _struck_actor(one: FcActor, shooter: FcActor, event: FcSimEvent, s: FcSituation) -> void:
	if not one or not shooter or s.same_group(one, shooter) or not _is_foreign(one, shooter, s):
		return
	if one.record.pilot and not one.is_player:
		one.record.pilot.struck(one, shooter, event.aimed, s)
	if shooter.is_player and event.aimed:
		_rally(one, shooter, s)


## Returns [code]true[/code] if a hit counts as an attack. Hits by a ship of the same faction do
## not. A hit on a ship without a faction by another ship without one only counts if the first has a
## leader or the second belongs to the player.
static func _is_foreign(victim: FcActor, shooter: FcActor, s: FcSituation) -> bool:
	if victim.faction:
		return victim.faction != shooter.faction
	return shooter.faction or victim.leader >= 0 or shooter.is_player or shooter.leader == s.world.player


## Returns [code]true[/code] if a hit by the player or one of the player's followers counts as an
## accident. It does if the faction of the ship that was hit forgives the player and the player has
## not selected that ship.
static func _trusts_player(victim: FcShipState, brain: FcBrain, shooter: FcActor, s: FcSituation) -> bool:
	var player := s.world.player_actor()
	return player and (shooter == player or shooter.leader == player.id) and player.target != victim.id \
			and brain.faction and s.forgives_player(brain.faction)


## Returns [code]true[/code] if a pilot does not accept a hit that was not aimed at its ship. The
## player's stray hits have to add up first, see [member FcCampaignRules.stray_patience], and do not
## count while the player fights an enemy of the ship. Those of others only count if the ship is
## their target.
static func _minds_stray(victim: FcShipState, brain: FcBrain, shooter: FcActor, s: FcSituation) -> bool:
	if not shooter.is_player:
		return shooter.target == victim.id
	var rules := s.campaign.rules
	var mark := s.foe(shooter.target)
	if mark and mark != victim and victim.faction and mark.faction \
			and s.tie(victim.faction, mark.faction) == FcSituation.Tie.ENEMY:
		return false                # the player is helping
	if brain.annoyance < rules.stray_patience:
		return false
	return not brain.faction or brain.faction.shoot_penalty >= 1 or s.random.percent(rules.stray_chance * 100.0)


## Returns [code]true[/code] if a pilot does not react to a hit although it was an attack, for
## example because it is about to board a ship.
static func _lets_it_pass(aimed: bool, victim: FcShipState, brain: FcBrain, shooter: FcActor, s: FcSituation) -> bool:
	var wing := shooter.brain as FcBrain
	if wing and wing.fighter and shooter.leader == s.world.player and brain.target == s.world.player \
			and FcManeuvers._box(victim, s.world.player_actor().position) <= s.campaign.rules.fighter_cover:
		return true
	if not aimed and shooter.faction and s.with_player(shooter) and s.spares_player(shooter.faction):
		return true
	var leader := s.world.ship(victim.leader)
	if leader and not leader.is_player and leader.jump_time >= 0.0:
		return true
	var prize := s.alive(brain.other) if brain.state == S.BOARD else null
	if prize and not shooter.is_player and FcNpcBoarding.is_closing(victim, prize, s):
		return true
	# A large ship that is fighting already does not turn away for a fighter.
	var hull := shooter.record as FcShipRecord
	return hull and hull.role == FcShipRecord.Role.FIGHTER and victim.record.role != FcShipRecord.Role.FIGHTER \
			and s.fights(victim, brain)


## Returns [code]true[/code] if a pilot who is hit keeps its present target. It does if it chose
## that target only recently, or if its ship points nearly where it wants and the attacker is not
## much nearer. A pilot who is out to board turns on any attacker.
static func _keeps_target(ship: FcShipState, brain: FcBrain, by: FcActor, s: FcSituation) -> bool:
	var target := s.foe_of(ship) if s.fights(ship, brain) else null
	if not target:
		return false
	var rules := s.campaign.rules
	if s.clock - brain.chosen_at < rules.keep_ticks:
		return true
	return _off_course(ship) < rules.keep_angle \
			and ship.position.distance_to(target.position) < rules.keep_distance * ship.position.distance_to(by.position)


## Returns the angle between the nose and the heading that the pilot wants, in degrees.
static func _off_course(ship: FcShipState) -> float:
	if ship.intent.brake and ship.velocity.length() > FcManeuvers.STOPPED:
		return FcManeuvers.off_nose(ship, FcManeuvers.bearing(-ship.velocity))
	return FcManeuvers.off_nose(ship, ship.intent.heading) if ship.intent.turn == FcIntent.Turn.HEADING else 0.0


## Returns [code]true[/code] if an attacker is near enough for a defender of a stellar to react. See
## [member FcCampaignRules.garrison_reach].
static func _is_near_home(ship: FcShipState, by: FcActor, s: FcSituation) -> bool:
	var home: FcStellarRecord = s.campaign.find(FcRecord.STELLAR, ship.garrison_of)
	return home and ship.position.distance_to(by.position) < s.campaign.rules.garrison_reach * ship.position.distance_to(home.position)


## Makes a pilot react to an attack: it fights or flees. A pilot that follows a leader takes the
## attacker as its next target, as far as its orders allow. Pass [code]true[/code] for
## [param at_once] if the ship itself was hit; then a hit by the player interrupts whatever it is
## doing.
static func provoke(ship: FcShipState, by: FcActor, s: FcSituation, at_once := true) -> void:
	var brain := s.brain_of(ship)
	var rules := s.campaign.rules
	brain.attacker = by.id
	brain.hurt_at = s.clock
	brain.content = false
	if ship.disabled or ship.passage or ship.jump_time >= 0.0 or brain.state == S.ATTACK_STELLAR:
		return
	wait_out(ship, brain, rules.hit_pause if at_once else INF)
	if ship.leader >= 0:            # its next target, if its orders allow it
		if brain.state == S.ATTACK:
			FcStates.attack(ship, brain, by, s)
			return
		if brain.state == S.ASSIST and at_once and by.is_player:
			brain.change(S.IDLE)
		brain.turret_target = by.id
		brain.turrets.clear()
		return
	if not (at_once and by.is_player):
		match brain.state:
			S.COAST:
				brain.timer = minf(brain.timer, brain.hold)
				return
			S.ASSIST, S.ARRIVE, S.YIELD:
				return
			S.SCAN:
				brain.other = by.id     # it flies up to that one first
				return
			S.RETREAT:
				FcStates.retreat(ship, brain, by.id, s)
				return
	if brain.behaviour == B.TIMID_TRADER or brain.prospects \
			or brain.behaviour == B.BRAVE_TRADER and FcManeuvers._box(ship, by.position) >= rules.brave_range:
		if not s.with_player(by):
			_cry_for_help(ship, brain, s)
		FcStates.retreat(ship, brain, by.id, s)
	else:
		_fight(ship, brain, by, s)


## Lets a ship that waits or coasts go on with that for at most [param most] ticks before it does
## something else.
static func wait_out(ship: FcShipState, brain: FcBrain, most := INF) -> void:
	if not ship.garrison_of:
		brain.hold = minf(maxf(brain.hold, brain.timer if brain.state in [S.WAIT, S.COAST] else 0.0), most)


## Lets a pilot attack or, if it should not fight, flee. See [method FcBehaviours.must_run].
static func _fight(ship: FcShipState, brain: FcBrain, target: FcActor, s: FcSituation) -> void:
	FcStates.attack(ship, brain, target, s)
	if FcBehaviours.must_run(ship, brain, s):
		FcStates.retreat(ship, brain, target.id, s)


## Called when the player attacks a ship or actor. All warships and interceptors in the system that
## take its side attack the player, at any distance.
static func _rally(victim: FcActor, player: FcActor, s: FcSituation) -> void:
	var theirs: FcFactionRecord = s.campaign.find(FcRecord.FACTION, victim.faction)
	if theirs and (theirs.has(&"unmourned") or theirs.has(&"derelict")):
		return
	for id in s.world.ships:
		var ship := s.world.ships[id]
		var brain := s.brain_of(ship)
		if not brain or ship.leader >= 0 or ship.disabled or ship.dying > 0.0 or ship.jump_time >= 0.0 or ship.passage \
				or brain.behaviour < B.WARSHIP or s.fights(ship, brain) or brain.state == S.ATTACK_STELLAR:
			continue
		if _takes_side(brain.faction, theirs, s):
			wait_out(ship, brain)
			_fight(ship, brain, player, s)


## Returns [code]true[/code] if a faction helps another one against the player. Either can be
## [code]null[/code] for ships without a faction.
static func _takes_side(own: FcFactionRecord, theirs: FcFactionRecord, s: FcSituation) -> bool:
	if not own:
		return theirs != null and not theirs.has(&"xenophobic")
	if own.has(&"never_attacks_player"):
		return false
	if not theirs:
		return own.has(&"nosy")
	if theirs.has(&"xenophobic") and own != theirs:
		return false
	var tie := s.tie(own.id, theirs.id)
	return (tie == FcSituation.Tie.ALLIED or tie == FcSituation.Tie.NEUTRAL and own.has(&"nosy")) and not s.spares_player(own.id)


## Emits a call for help, once for each ship.
static func _cry_for_help(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	if brain.cried or not brain.faction or brain.faction.has(&"no_distress_calls") \
			or brain.faction.has(&"silent"):
		return
	brain.cried = true
	s.say("%s: We are under attack! Any ship, please help." % (ship.name if ship.name else ship.record.name), ship)


## Reports that a ship and the fighters in its bays are destroyed.
static func _died(ship: FcShipState, event: FcSimEvent, s: FcSituation) -> void:
	if not ship:
		return
	for bank in ship.banks:
		for guest in bank.guests:
			_died(guest, event, s)
	if not ship.brain:
		return
	s.on_ship_event(ship, event)
	if s.brain_of(ship).escort:
		FcPlayerEscorts.lose(ship, s)
