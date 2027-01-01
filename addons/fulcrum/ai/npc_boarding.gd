class_name FcNpcBoarding
extends Object
## How AI pilots board other ships: which ships they choose and how they come alongside. A pilot
## that lies alongside asks to board with [member FcIntent.board]. The simulation decides whether it
## may and emits [constant FcSimEvent.SHIP_BOARDED].

const S := FcBrain.State            ## Short for [enum FcBrain.State].
## Distance along each axis, in units, within which a ship lies alongside another.
const TOUCHING := 3.0
## Difference in velocity, in units per tick, below which a ship lies alongside another.
const MATCHED := 0.15


## Returns [code]true[/code] if a pilot would rather disable and board the target than destroy it.
## Only pilots who plunder do, see [method FcBehaviours.raids].
static func wants(brain: FcBrain, target: FcActor) -> bool:
	if not FcBehaviours.raids(brain):
		return false
	var ship := target as FcShipState
	return ship and not ship.boarded and _is_prize(ship)


static func _is_prize(ship: FcShipState) -> bool:
	return ship.record.crew > 0 and is_kind_robbed(ship)


## Returns [code]true[/code] for a ship that plunderers rob: the player's, a trader, or a disabled
## escort of the player.
static func is_kind_robbed(whom: FcActor) -> bool:
	var target := whom as FcShipState
	return target and (target.is_player or _is_trader(target) or target.disabled and target.brain and (target.brain as FcBrain).escort != null)


## Looks for the nearest disabled ship to board or, if there is nothing to rob, to destroy. Returns
## [code]false[/code] if there is none.
static func find_wreck(ship: FcShipState, brain: FcBrain, s: FcSituation) -> bool:
	var wrecks: Array[FcShipState] = []
	for id in s.world.ships:
		var other := s.world.ships[id]
		if other.disabled and other.dying <= 0.0 and not other.boarded and other.record.crew > 0 \
				and not other.is_objective and id != ship.id \
				and (other.is_player or _is_trader(other) or brain.can_kill and not other.is_player) \
				and other.leader != ship.id \
				and (other.leader == s.world.player or other.was_ours or s.tie(ship.faction, other.faction) != FcSituation.Tie.ALLIED):
			wrecks.append(other)
	var wreck := FcBehaviours.nearest(ship, wrecks) as FcShipState
	if not wreck:
		return false
	if wants(brain, wreck):
		begin(brain, wreck)
	else:
		FcStates.attack(ship, brain, wreck, s)        # nothing to rob, so it destroys the ship
	return true


## Sends a pilot to board a ship.
static func begin(brain: FcBrain, victim: FcActor) -> void:
	brain.change(S.BOARD)
	brain.other = victim.id


## Makes a pilot who is out for plunder give up a ship that is already taken, even by that pilot,
## when another pilot comes to board the same ship or shoots at it from a standstill. Returns
## [code]true[/code] if the pilot gives it up. The pilot then stays away from it for 120 ticks.
static func leaves_it(ship: FcShipState, brain: FcBrain, prize: FcShipState, s: FcSituation) -> bool:
	if not prize or ship.leader >= 0 or not prize.boarded or not FcBehaviours.raids(brain) or not _is_prize(prize):
		return false
	for id in s.world.ships:
		var other := s.world.ships[id]
		var mind := s.brain_of(other)
		if other == ship or other == prize or not mind or other.disabled or other.dying > 0.0 or other.leader == s.world.player:
			continue
		if mind.state == S.BOARD and mind.other == prize.id and not mind.berthed or mind.target == prize.id \
				and (s.presses(other, mind) or mind.maneuver == FcBrain.Maneuver.STOP_AND_SHOOT):
			brain.change(S.YIELD, 120.0)
			brain.other = prize.id
			return true
	return false


## Brings a pilot alongside the ship it wants to board. Several pilots may race for one ship, and
## the first one alongside marks it as taken. The others then leave it, see [method leaves_it], or
## attack it, unless they are already sliding alongside.
##
## A pilot alongside a taken ship counts as being in a fight, so allies with nothing else to do
## attack that ship.
static func run(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	var victim := s.alive(brain.other)
	if not victim or not victim.disabled:
		brain.change(S.IDLE)
		return
	if leaves_it(ship, brain, victim, s):
		return
	if victim.boarded and not brain.berthed:
		if brain.timer <= 0.0 and not is_closing(ship, victim, s):
			FcStates.attack(ship, brain, victim, s)
			return
		brain.berthed = true
	brain.maneuver = FcBrain.Maneuver.CLOSE_IN
	if not victim.boarded and alongside(ship, victim):
		victim.boarded = true
		brain.timer = 100.0 + s.random.below(80)


## Returns [code]true[/code] if a ship lies alongside another and moves with it.
static func alongside(ship: FcShipState, victim: FcShipState) -> bool:
	if FcManeuvers._box(ship, victim.position) > TOUCHING:
		return false
	if not ship.space:
		return ship.velocity.distance_to(victim.velocity) < MATCHED
	return FcInSpace.apart(ship, victim).x <= TOUCHING and FcInSpace.moving(ship).distance_to(FcInSpace.moving(victim)) < MATCHED


## Returns [code]true[/code] if a ship is so close to the one it wants to board that only shots of
## the player make it turn away.
static func is_closing(ship: FcShipState, victim: FcShipState, s: FcSituation) -> bool:
	return FcManeuvers._box(ship, victim.position) <= berth(ship, s)


## Returns the distance from which a ship slides alongside another, in units. Ships that turn faster
## come closer first.
static func berth(ship: FcShipState, s: FcSituation) -> float:
	var near := s.campaign.rules.boarding_calm * maxf(10.0 - ship.turn_rate, 0.0)
	return near * 4.0 if ship.record.has(&"inertialess") else near


## Makes a pilot who has boarded a ship drift away from it for a while, and calls
## [method FcSituation.on_ship_event].
static func cast_off(event: FcSimEvent, s: FcSituation) -> void:
	var ship := s.alive(event.actor)
	var victim := s.alive(event.subject)
	if not ship or not victim or not ship.brain or s.with_player(ship):
		return
	s.brain_of(ship).change(S.COAST, 60.0 + s.random.below(60))
	s.on_ship_event(victim, event)


static func _is_trader(ship: FcShipState) -> bool:
	return ship.was_ours or ship.record.ai in [FcShipRecord.Ai.TIMID_TRADER, FcShipRecord.Ai.BRAVE_TRADER]
