class_name FcNpcPilots
extends FcNpcDriver
## The AI of every ship and actor except the player's. Create one per game and pass it to
## [FcSimulation].
##
## Every visit to a system starts with a new [FcSituation], which tells pilots who is here and who
## is an enemy, and a new [FcSpawner], which brings in ships. To change what they do, extend those
## classes and return yours from [method _new_situation] and [method _new_spawner].

const S := FcBrain.State            ## Short for [enum FcBrain.State].

var _now: FcSituation
var _spawner: FcSpawner               ## The only strong reference to the spawner. [FcSituation] refers to it weakly.
var _orders: Dictionary[int, StringName] = {}  ## Last order given to the escorts of each role, kept between systems.
var _help_due: Dictionary[StringName, float] = {}   ## By system: ticks until the reserves called there arrive.
var _help_wait: Dictionary[StringName, int] = {}    ## By system: days until reserves can be called there again.
var _crossing := FcPlayerEscorts.FcCompany.new()


## Starts a visit: creates the [FcSituation] and the [FcSpawner], and brings in the player's escorts
## and the first ships.
func enter_system(world: FcWorldState, sim: FcSimApi) -> void:
	_now = _new_situation(world, sim)
	_now.orders = _orders
	_now.help_due = _help_due
	_now.help_wait = _help_wait
	_now.crossing = _crossing
	_spawner = _new_spawner()
	_now.spawner = _spawner
	FcPlayerEscorts.place_all(_now)
	_now.spawner.populate()
	regroup()


## Surveys who is here and puts followers in formation again.
func regroup() -> void:
	_now.survey()
	FcGroups.form_up(_now)


## Creates the [FcSituation] of a visit. Override it to use a class of your own.
func _new_situation(world: FcWorldState, sim: FcSimApi) -> FcSituation:
	return FcSituation.new(world, sim)


## Creates the [FcSpawner] of a visit. Override it to use a class of your own.
func _new_spawner() -> FcSpawner:
	return FcSpawner.new(_now)


## Lets every pilot make its decisions. Also brings in ships.
func think(_world: FcWorldState, _sim: FcSimApi) -> void:
	var s := _now
	s.clock += 1
	FcChatter.pass_on(s)
	if s.clock % FcSituation.SURVEY_TICKS == 0:
		regroup()
	s.spawner.tick()
	for id: int in s.world.ships.keys():
		var ship: FcLiveShip = s.world.ship(id)
		if not ship or ship.is_player or ship.dying > 0.0:
			continue
		var brain := s.brain_of(ship)
		if not brain:
			brain = _adopt(ship)
		if brain.notes and ship.jump_time < 0.0:
			_think_notes(ship, brain)
		if ship.disabled or ship.jump_time >= 0.0:
			if ship.disabled and brain.state != S.IDLE:
				brain.change(S.IDLE)
			brain.hides = brain.hides or ship.record.has(&"cloaks_jumping")
			continue
		brain.hold = maxf(brain.hold - 1.0, 0.0)
		brain.annoyance = maxf(brain.annoyance - s.campaign.rules.stray_fades, 0.0)
		FcBehaviours.decide(ship, brain, s)
		FcStates.run(ship, brain, s)
		if ship.figures.has_cloak:
			FcCloaking.decide(ship, brain, s)
		if s.world.system.help_fleet and s.on_turn(ship) and FcBehaviours.calls_help(ship, brain, s):
			s.spawner.ask_for_reserves(ship)
	for one in s.world.actors:
		if one.record.pilot and not one.is_player and one.is_able():
			one.record.pilot.think(one, s)


## Called before a ship whose [member FcBrain.notes] are set thinks. Override it to act on those
## notes.
func _think_notes(_ship: FcShipState, _brain: FcBrain) -> void:
	pass


## Writes the [FcIntent] of every ship from what its pilot has decided.
func steer(world: FcWorldState, _sim: FcSimApi) -> void:
	if world.in_space:
		FcSpaceManeuvers.steer(_now)
		return
	for id in world.ships:
		var ship: FcLiveShip = world.ships[id]
		if ship.brain:
			FcManeuvers.fly(ship, ship.brain as FcBrain, _now)


## Lets the pilots react to the events of this step.
func react(_world: FcWorldState, _sim: FcSimApi) -> void:
	FcReactions.respond(_now)


## Ends a visit: stores the state of the player's escorts and fighters.
func leave_system(_world: FcWorldState, _sim: FcSimApi) -> void:
	FcPlayerEscorts.leave(_now)


## Returns [code]true[/code] if the guns of a stellar of this faction fire at a ship. They fire at
## the player and the player's escorts if the faction attacks the player, see
## [method FcSituation.attacks_player], and at other ships of its enemies.
func hostile(people: FcFactionRecord, ship: FcActor) -> bool:
	if not people or ship.garrison_of:
		return false
	return _now.attacks_player(people.id) if _now.with_player(ship) else _now.tie(people.id, ship.faction) == FcSituation.Tie.ENEMY


## Returns the id of the ship that this one flies to in order to board, help, guard or scan it, or
## -1.
func comes_to(ship: FcShipState) -> int:
	var brain := _now.brain_of(ship)
	return brain.other if brain and brain.state in [S.BOARD, S.COAST, S.YIELD, S.ASSIST, S.SCAN, S.STATION] else -1


## Returns [code]true[/code] if a ship or actor is after the player or one of the player's escorts.
## With the rule [member FcCampaignRules.foresees_attack], also if it would attack the player on
## sight.
func threatens_player(ship: FcActor) -> bool:
	var brain := ship.brain as FcBrain
	var player := _now.world.player_actor()
	if not brain and ship is FcShipState or not player or ship.disabled or ship.dying > 0.0 or _now.with_player(ship):
		return false
	if _now.is_after(ship, player):
		return true
	if not _now.campaign.rules.foresees_attack:
		return false
	if not brain:
		return ship.record.pilot and _now.attacks_player(ship.faction)
	return (ship.garrison_of or brain.conduct == FcShipRecord.Conduct.ATTACK_PLAYER \
			or brain.behaviour >= FcBrain.Behaviour.WARSHIP and brain.faction and _now.attacks_player(brain.faction.id))


## Returns how a ship regards the player: hostile, friendly or neutral.
func regards(ship: FcActor) -> FcSighting.Side:
	if threatens_player(ship):
		return FcSighting.Side.HOSTILE
	return FcSighting.Side.FRIENDLY if ship.spares_player or _now.spares_player(ship.faction) else FcSighting.Side.NEUTRAL


## Returns what a ship is doing: [code]attack[/code], [code]flee[/code], [code]leave[/code],
## [code]board[/code], [code]scan[/code], [code]mine[/code] or [code]wait[/code]. Empty for anything
## else.
func doing(ship: FcShipState) -> StringName:
	var brain := _now.brain_of(ship)
	if ship.waits:
		return &"wait"
	if not brain or ship.disabled:
		return &""
	match brain.state:
		FcBrain.State.ATTACK: return &"attack"
		FcBrain.State.RETREAT: return &"flee"
		FcBrain.State.LEAVE, FcBrain.State.FOLLOW_JUMP, FcBrain.State.GATE_IN: return &"leave"
		FcBrain.State.BOARD: return &"board"
		FcBrain.State.SCAN: return &"scan"
		FcBrain.State.MINE, FcBrain.State.SCOOP: return &"mine"
	return &""


## Gives an order to the player's escorts: [code]formation[/code], [code]defend[/code],
## [code]attack[/code], [code]hold[/code] or [code]return[/code]. [param role] is an
## [enum FcShipRecord.Role], or -1 for all of them. They attack the player's current target.
func order_escorts(order: StringName, role := -1) -> void:
	FcPlayerEscorts.order(order, role, _now)


## Gives an order to the escorts with these ids: [code]attack[/code] or [code]defend[/code] the ship
## with the id [param on], [code]hold[/code] the position [param at], or return to
## [code]formation[/code]. Without a position, pass [constant Vector2.INF].
func tell_escorts(ids: Array[int], what: StringName, on: int, at: Vector2) -> void:
	FcPlayerEscorts.tell(ids, what, on, at, _now)


## Makes a ship that is already in the system an escort of the player, for example after its
## capture. To dismiss an escort, remove it from [member FcSimHost.escorts].
func add_escort(ship: FcShipState, escort := FcEscortState.new()) -> void:
	FcPlayerEscorts.add(ship, escort, _now)


## Returns [code]true[/code] if a ship is fighting the player's group, or leads a ship that is.
func is_against_player(ship: FcShipState) -> bool:
	return _now.is_against_player(ship)


## Returns the saved state of an escort, or [code]null[/code] for launched fighters and for ships
## that do not belong to the player.
func escort_of(ship: FcShipState) -> FcEscortState:
	var brain := _now.brain_of(ship)
	return brain.escort if brain else null


## Gives a pilot to a ship that was created without one, for example with [method FcSimApi.spawn].
func _adopt(ship: FcLiveShip) -> FcBrain:
	var brain := FcSpawner.enlist(ship, FcShipRecord.Ai.NONE, _now)
	brain.fighter = ship.carrier >= 0
	brain.top = _now.top_leader(ship)
	brain.order = _orders.get(ship.record.role, brain.order)
	return brain
