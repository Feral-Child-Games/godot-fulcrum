class_name FcSquadOrdersModule
extends FcSimModule
## Optional module that gives standing orders to the ships that follow a leader, such as the
## player's wingmen.
##
## Add [code]"modules": ["squad_orders"][/code] to [code]game.json[/code], then give an order with
## [method issue]:
## [codeblock]
## var squad := sim.get_module(&"squad_orders") as FcSquadOrdersModule
## squad.issue(sim, sim.world.player, &"attack", target_id)
## [/codeblock]
## The followers keep to an order until the leader gets another one or is gone:
## [codeblock lang=text]
## attack       Attack the target, or another one that the leader selects later.
## defend       Stay with the leader and attack enemies that come near it.
## formation    Stay in formation. Only the turrets fire.
## hold         Stop and stay there.
## [/codeblock]
## A leader that is an AI ship commands its followers itself. For them, only [code]attack[/code]
## with a target lasts.

## The orders that [method issue] accepts.
const ORDERS: Array[StringName] = [&"attack", &"defend", &"formation", &"hold"]

var _orders: Dictionary[int, StringName] = {} ## The order of each squad, by the id of its leader.
var _focus: Dictionary[int, int] = {} ## The target of each squad by the id of its leader, or -1.
var _leader_target: Dictionary[int, int] = {} ## The target that each leader had in the last step.

## Returns [code]squad_orders[/code].
func module_name() -> StringName:
	return &"squad_orders"


## Creates the module for a new simulation.
static func create_sim_module() -> FcSimModule:
	return FcSquadOrdersModule.new()


## Returns the order that the followers of this leader have, or an empty name if there is none.
func order_of(leader_id: int) -> StringName:
	return _orders.get(leader_id, &"")


## Returns the id of the target that the followers of this leader attack, or -1 if there is none.
func focus_of(leader_id: int) -> int:
	return _focus.get(leader_id, -1)


## Gives an order to all ships that follow the leader with the id [param leader_id], and returns how
## many got it. For [code]attack[/code], [param target_id] is the ship or actor to attack, or -1 for
## the current target of the leader. It must not belong to the leader's group. Returns 0 if there is
## no such leader or order.
func issue(sim: FcSimApi, leader_id: int, order: StringName, target_id := -1) -> int:
	var s := sim as FcSimulation
	var leader := s.world.actor(leader_id) if s and order in ORDERS else null
	if not leader or leader.dying > 0.0:
		return 0
	_orders[leader_id] = order
	_leader_target[leader_id] = leader.target
	var focus := target_id if target_id >= 0 else leader.target
	_focus[leader_id] = focus if order == &"attack" and _valid_target(s, leader, focus) else -1
	var count := 0
	for ship: FcShipState in s.world.ships.values():
		if ship.leader == leader_id and ship.dying <= 0.0 and ship.brain is FcBrain:
			_apply_to_wing(ship, ship.brain as FcBrain, leader_id, order, _focus[leader_id])
			count += 1
	return count


## Gives the order again to followers that no longer carry it out, and updates the target. The
## simulation calls it.
func pre_step(sim: FcSimApi) -> void:
	if _orders.is_empty():
		return
	var s := sim as FcSimulation
	for leader_id: int in _orders.keys():
		var leader := s.world.actor(leader_id)
		if not leader or leader.dying > 0.0:
			_orders.erase(leader_id)
			_focus.erase(leader_id)
			_leader_target.erase(leader_id)
			continue
		if _orders[leader_id] == &"attack":
			var switched: bool = leader.target != _leader_target.get(leader_id, -1)
			_leader_target[leader_id] = leader.target
			if switched and leader.target >= 0 and _valid_target(s, leader, leader.target):
				_focus[leader_id] = leader.target
			elif not _valid_target(s, leader, _focus.get(leader_id, -1)):
				_focus[leader_id] = leader.target if _valid_target(s, leader, leader.target) else -1
	for ship: FcShipState in s.world.ships.values():
		if ship.dying > 0.0 or not _orders.has(ship.leader) or ship.brain is not FcBrain:
			continue
		var order: StringName = _orders[ship.leader]
		var focus: int = _focus.get(ship.leader, -1)
		var brain := ship.brain as FcBrain
		if brain.order != order or order == &"attack" and focus >= 0 \
				and (brain.state != FcBrain.State.ATTACK or brain.target != focus):
			_apply_to_wing(ship, brain, ship.leader, order, focus)


## Forgets the order of a leader, or the target, that was removed. The simulation calls it.
func on_remove_actor(id: int) -> void:
	_orders.erase(id)
	_focus.erase(id)
	_leader_target.erase(id)
	for leader_id: int in _focus.keys():
		if _focus[leader_id] == id:
			_focus[leader_id] = -1


## Forgets all orders when a visit ends. The simulation calls it.
func on_clear() -> void:
	_orders.clear()
	_focus.clear()
	_leader_target.clear()


static func _apply_to_wing(ship: FcShipState, brain: FcBrain, leader_id: int, order: StringName, focus: int) -> void:
	brain.order = order
	brain.task = &""
	if brain.escort:
		brain.escort.order = order
	match order:
		&"attack":
			if focus >= 0:
				brain.change(FcBrain.State.ATTACK)
				brain.target = focus
				brain.maneuver = FcBrain.Maneuver.APPROACH
				ship.intent.target = focus
				ship.target = focus
		&"formation", &"hold":
			var wanted := FcBrain.State.PARK if order == &"hold" else FcBrain.State.STATION
			if brain.state != wanted:
				brain.change(wanted)
			brain.other = leader_id
		&"defend":
			if brain.state in [FcBrain.State.PARK, FcBrain.State.ATTACK]:
				brain.change(FcBrain.State.IDLE)


static func _valid_target(s: FcSimulation, leader: FcActor, target_id: int) -> bool:
	var target := s.world.actor(target_id) if target_id >= 0 and target_id != leader.id else null
	return target != null and target.dying <= 0.0 and not target.gone and target.group != leader.group
