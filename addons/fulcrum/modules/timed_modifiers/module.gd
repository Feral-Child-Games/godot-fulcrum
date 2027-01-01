class_name FcTimedModifiersModule
extends FcSimModule
## Optional module that changes a stat of a ship or actor for a limited time, such as its speed
## during a boost.
##
## Add [code]"modules": ["timed_modifiers"][/code] to [code]game.json[/code], then call
## [method apply]:
## [codeblock]
## var boosts := sim.get_module(&"timed_modifiers") as FcTimedModifiersModule
## boosts.apply(sim, ship.id, &"overdrive", &"top_speed", 1.5, 300)    # 1.5 times for 300 steps, 5 seconds
## [/codeblock]
## When a modifier ends, the stat returns to its normal value. If the ship is refitted meanwhile,
## the modifier applies to the new value.

const STATS: Array[StringName] = [  ## The members of [FcActor] that can be changed.
	&"top_speed", &"thrust", &"turn_rate", &"max_shield", &"max_armor", &"shield_regen", &"armor_regen",
]

## A modifier that is in effect.
class FcEntry:
	var source: StringName          ## The name it was applied under.
	## The stat it changes, one of [constant FcTimedModifiersModule.STATS].
	var stat: StringName
	var op: StringName              ## [code]times[/code] or [code]add[/code].
	var amount: float               ## The factor, or the value that is added.
	var expires_step: int           ## The [member FcWorldState.step] at which it ends.
	func _init(s: StringName, st: StringName, o: StringName, a: float, e: int) -> void:
		source = s
		stat = st
		op = o
		amount = a
		expires_step = e

var _entries: Dictionary[int, Array] = {} ## The modifiers in force, by the id of the actor.
var _base: Dictionary[int, Dictionary] = {} ## The stats without modifiers, by the id of the actor.
## [member FcLiveShip.file_turn] without modifiers, by the id of the ship.
var _base_turn: Dictionary[int, float] = {}


## Returns [code]timed_modifiers[/code].
func module_name() -> StringName:
	return &"timed_modifiers"


## Creates the module for a new simulation.
static func create_sim_module() -> FcSimModule:
	return FcTimedModifiersModule.new()


## Changes [param stat] of an actor for [param duration_steps] steps, 60 a second. Returns
## [code]false[/code] if nothing was changed, for example because the actor is gone.
##
## [param source] is a name of your choice, for [method remove_source] and
## [method remaining_seconds]. [param stat] is one of [constant STATS].
##
## [param op] is [code]times[/code] to multiply the stat by [param amount], or [code]add[/code] to
## add it, in the unit of the stat. Values are added before the result is multiplied.
##
## [param stack_mode] applies if the same source already changes this stat in the same way:
## [code]renew[/code] replaces the amount and starts the time again, [code]stack[/code] adds a
## second modifier, and [code]ignore[/code] leaves the first as it is and returns
## [code]false[/code].
func apply(sim: FcSimApi, actor_id: int, source: StringName, stat: StringName,
		amount: float, duration_steps: int, op: StringName = &"times", stack_mode: StringName = &"renew") -> bool:
	var s := sim as FcSimulation
	if not s or duration_steps <= 0 or stat not in STATS or op not in [&"add", &"times"]:
		return false
	var actor := s.world.actor(actor_id)
	if not actor or actor.gone:
		return false
	var saved: Dictionary = _base.get(actor_id, {})
	if not saved.has(stat):
		saved[stat] = float(actor.get(stat))
		_base[actor_id] = saved
		if stat == &"turn_rate" and actor is FcLiveShip:
			_base_turn[actor_id] = (actor as FcLiveShip).file_turn
	var list: Array = _entries.get(actor_id, [])
	var expires := s.world.step + duration_steps
	if stack_mode != &"stack":
		for e: FcEntry in list:
			if e.source == source and e.stat == stat and e.op == op:
				if stack_mode == &"ignore":
					return false
				e.amount = amount
				e.expires_step = expires
				_reapply(actor, stat)
				return true
	list.append(FcEntry.new(source, stat, op, amount, expires))
	_entries[actor_id] = list
	_reapply(actor, stat)
	return true


## Ends all modifiers that were applied to an actor under this name.
func remove_source(sim: FcSimApi, actor_id: int, source: StringName) -> void:
	if sim is FcSimulation and _entries.has(actor_id):
		_prune(sim as FcSimulation, actor_id, func(e: FcEntry) -> bool: return e.source == source)


## Returns the seconds until the last modifier applied to an actor under this name ends, or 0 if
## there is none.
func remaining_seconds(sim: FcSimApi, actor_id: int, source: StringName) -> float:
	var s := sim as FcSimulation
	if not s or not _entries.has(actor_id):
		return 0.0
	var left := 0
	for e: FcEntry in _entries[actor_id]:
		if e.source == source:
			left = maxi(left, e.expires_step - s.world.step)
	return float(left) / FcCampaignRules.STEPS_PER_SECOND


## Ends the modifiers whose time is over. The simulation calls it.
func post_step(sim: FcSimApi) -> void:
	if _entries.is_empty():
		return
	var s := sim as FcSimulation
	var now := s.world.step
	for actor_id: int in _entries.keys():
		_prune(s, actor_id, func(e: FcEntry) -> bool: return e.expires_step <= now)


## Applies the modifiers to the new stats of an actor. The simulation calls it.
func on_refit_actor(actor: FcActor) -> void:
	if not _entries.has(actor.id):
		return
	var saved: Dictionary = _base.get(actor.id, {})
	var seen: Dictionary[StringName, bool] = {}
	for e: FcEntry in _entries[actor.id]:
		if not seen.has(e.stat):
			seen[e.stat] = true
			saved[e.stat] = float(actor.get(e.stat))
			if e.stat == &"turn_rate" and actor is FcLiveShip:
				_base_turn[actor.id] = (actor as FcLiveShip).file_turn
	_base[actor.id] = saved
	for stat in seen:
		_reapply(actor, stat)


## Forgets the modifiers of an actor that was removed. The simulation calls it.
func on_remove_actor(id: int) -> void:
	_entries.erase(id)
	_base.erase(id)
	_base_turn.erase(id)


## Forgets all modifiers when a visit ends. The simulation calls it.
func on_clear() -> void:
	_entries.clear()
	_base.clear()
	_base_turn.clear()


func _prune(s: FcSimulation, actor_id: int, pred: Callable) -> void:
	var list: Array = _entries[actor_id]
	var dirty: Array[StringName] = []
	for i in range(list.size() - 1, -1, -1):
		if pred.call(list[i]):
			var st: StringName = (list[i] as FcEntry).stat
			if st not in dirty:
				dirty.append(st)
			list.remove_at(i)
	if dirty.is_empty():
		return
	var actor := s.world.actor(actor_id)
	for stat in dirty:
		if actor:
			_reapply(actor, stat)
		if not list.any(func(e: FcEntry) -> bool: return e.stat == stat):
			if _base.has(actor_id):
				_base[actor_id].erase(stat)
			if stat == &"turn_rate":
				_base_turn.erase(actor_id)
	if list.is_empty():
		on_remove_actor(actor_id)


func _reapply(actor: FcActor, stat: StringName) -> void:
	var saved: Dictionary = _base.get(actor.id, {})
	if not saved.has(stat):
		return
	var base: float = saved[stat]
	var add_sum := 0.0
	var mul_prod := 1.0
	var has_any := false
	for e: FcEntry in _entries.get(actor.id, []):
		if e.stat == stat:
			has_any = true
			if e.op == &"add":
				add_sum += e.amount
			else:
				mul_prod *= e.amount
	var val := base if not has_any else maxf((base + add_sum) * mul_prod, 1.0 if stat == &"max_armor" else 0.0)
	actor.set(stat, val)
	if stat == &"max_shield":
		actor.shield = minf(actor.shield, actor.max_shield)
	elif stat == &"max_armor":
		actor.armor = minf(actor.armor, actor.max_armor)
	elif stat == &"turn_rate" and actor is FcLiveShip and _base_turn.has(actor.id):
		var ship := actor as FcLiveShip
		if not has_any:
			ship.file_turn = _base_turn[actor.id]
		else:
			var share := maxf(ship.turn_share, 0.001)
			ship.file_turn = maxf((_base_turn[actor.id] + add_sum / share) * mul_prod, ship.rules.min_turn)
