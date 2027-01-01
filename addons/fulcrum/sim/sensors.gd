class_name FcSensors
extends RefCounted
## What the player's ship can detect, as a list of [FcSighting]. Outfits, cloaks and interference
## decide what is in it.
##
## Get it from [member FcSimulation.sensors] to draw a radar or to select targets:
## [codeblock]
## for sighting in sim.sensors.list:
## 	if sighting.side == FcSighting.Side.HOSTILE:
## 		draw_blip(sighting.shown_at(blend))
## [/codeblock]
## The simulation updates the list ten times a second.

const S := FcSighting.Side          ## Short for [enum FcSighting.Side].
const LOOK_STEPS := 6               ## Steps between two updates of [member list].
const STATIC_STEPS := 15            ## Steps for which interference blocks the sensors, or does not.
const GOAL_STEPS := 60              ## Steps between two calls of [member goals].
## Steps after the last shot or hit during which [method is_fighting] is [code]true[/code].
const FIGHT_STEPS := 300
## Steps after its last shot at the player during which a ship counts as an attacker.
const ATTACK_STEPS := 240
## Distance in units within which an attacker sets [member under_attack] without hitting.
const ATTACK_RANGE := 2000.0
## Effects of outfits that improve [method scope], besides a static filter and a cloak scanner.
const GEAR: Array[StringName] = [&"iff", &"density_scanner", &"scanner"]
## Distance in units at which the player recognizes the ship of a mission without an
## [code]iff[/code] outfit.
const OBJECTIVE_RANGE := 6000.0

## Everything the player knows about: ships first, then actors, stellars, missiles aimed at the
## player, cargo boxes and asteroids. The last two only with a [code]mining_scoop[/code].
var list: Array[FcSighting] = []
## If [code]true[/code], the player was hit in the last 4 seconds or an attacker is near.
var under_attack := false
## Set this to a function without arguments that returns an [code]Array[StringName][/code]: the ids
## of the stellars to mark as [member FcSighting.is_objective].
var goals: Callable

## The simulation. A weak reference, because the simulation holds this object.
var _sim: FcSimulation:
	get: return _owner.get_ref()
var _owner: WeakRef
var _known: Dictionary[Variant, FcSighting] = {}
## The step in which each ship last shot at the player.
var _fired_on_player: Dictionary[int, int] = {}
var _last_fight: Dictionary[int, int] = {}
var _hit_at := -ATTACK_STEPS
var _goals: Array[StringName] = []


func _init(sim: FcSimulation) -> void:
	_owner = weakref(sim)


## Clears everything. Called by the simulation when a visit ends.
func forget() -> void:
	list.clear()
	_known.clear()
	_fired_on_player.clear()
	_last_fight.clear()
	_hit_at = -ATTACK_STEPS
	under_attack = false


## Makes the first list of a visit. Called by the simulation.
func arrive() -> void:
	_ask_goals()
	look()


## Updates everything from the events of a step. Called by the simulation at the end of the step.
func hear() -> void:
	var world := _sim.world
	for event in world.events:
		match event.kind:
			FcSimEvent.Kind.SHOT_FIRED, FcSimEvent.Kind.BEAM_FIRED:
				_last_fight[event.actor] = world.step
				var shooter := world.actor(event.actor)
				if shooter and shooter.target == world.player and not is_own(shooter):
					_fired_on_player[event.actor] = world.step
			FcSimEvent.Kind.SHIELD_HIT, FcSimEvent.Kind.ARMOR_HIT:
				_last_fight[event.subject] = world.step
				var culprit := world.actor(event.actor)
				if event.subject == world.player and culprit and culprit.target == world.player and not is_own(culprit):    # no stray shot
					_fired_on_player[event.actor] = world.step
					_hit_at = world.step
	under_attack = world.step - _hit_at < ATTACK_STEPS or _is_hunted()
	if world.step % GOAL_STEPS == 0:
		_ask_goals()
	if world.step % LOOK_STEPS == 0:
		look()


## Calls [member goals].
func _ask_goals() -> void:
	if goals.is_valid():
		_goals = goals.call()


func _is_hunted() -> bool:
	var player := _sim.world.player_actor()
	if not player:
		return false
	for id in _fired_on_player:
		var ship := _sim.world.actor(id)
		if ship and ship.target == player.id and is_attacker(ship) and ship.position.distance_to(player.position) < ATTACK_RANGE:
			return true
	return false


# ---------------------------------------------------------------- one ship

## Returns [code]true[/code] if a ship follows the player, directly or through another ship.
func is_own(ship: FcActor) -> bool:
	var above := ship
	for step in 8:
		if not above or above.leader < 0:
			return false
		if above.leader == _sim.world.player:
			return true
		above = _sim.world.actor(above.leader)
	return false


## Returns [code]true[/code] if a ship has fired or was hit in the last 5 seconds.
func is_fighting(ship: FcActor) -> bool:
	return _sim.world.step - _last_fight.get(ship.id, -FIGHT_STEPS) < FIGHT_STEPS


## Returns [code]true[/code] if a ship has shot at the player and still targets the player, or did
## so in the last 4 seconds.
func is_attacker(ship: FcActor) -> bool:
	return _fired_on_player.has(ship.id) and not ship.disabled and ship.dying <= 0.0 \
			and (ship.target == _sim.world.player or _sim.world.step - _fired_on_player[ship.id] < ATTACK_STEPS)


## Returns [code]true[/code] if the player can tell how a ship regards the player: with an
## [code]iff[/code] outfit, after it has shot at the player, or if it is the player's own.
func is_known(ship: FcActor) -> bool:
	return _sim.figures.has(&"iff") or _fired_on_player.has(ship.id) or is_own(ship)


## Returns how a ship regards the player, whether or not the player can tell.
func attitude(ship: FcActor) -> FcSighting.Side:
	if is_own(ship):
		return S.OWN
	if is_attacker(ship):
		return S.HOSTILE
	return _sim.driver.regards(ship) if _sim.driver else S.NEUTRAL


## Returns [code]true[/code] if no cloak hides a ship from the player. [param on] is
## [code]radar[/code], [code]screen[/code] or [code]target[/code], since a cloak scanner can help
## with only one of them.
func can_see(ship: FcActor, on: StringName) -> bool:
	return not ship.hidden or _sim.figures.cloak_scanner.has(on) or is_own(ship) \
			or on == &"radar" and ship is FcLiveShip and (ship as FcLiveShip).figures.cloak.has(&"on_radar")


## Returns the share of its shield that a ship has left or, once that is down, of its armor, from 0
## to 1. -1 if the player cannot tell.
func left_of(ship: FcActor) -> float:
	var shield := shield_of(ship)
	return shield if shield > 0.0 else armor_of(ship)


## Returns the share of its shield that a ship has left, from 0 to 1. -1 if it has none, is disabled
## or hides its condition.
func shield_of(ship: FcActor) -> float:
	if ship.disabled or ship.record.has(&"hide_condition") or ship.max_shield <= 0.0:
		return -1.0
	return maxf(ship.shield, 0.0) / ship.max_shield


## Returns the share of its armor that a ship has left, from 0 to 1. -1 if it is disabled or does
## not show its armor. Ships that follow the player do, unless they
## have [code]hide_condition[/code].
func armor_of(ship: FcActor) -> float:
	if ship.disabled or ship.record.has(&"hide_condition") or not (ship.record.has(&"show_armor") or is_own(ship)):
		return -1.0
	return maxf(ship.armor, 0.0) / maxf(1.0, ship.max_armor)


## Returns [code]true[/code] if the player can select this ship or actor as a target.
func can_choose(ship: FcActor) -> bool:
	return ship != null and not ship.is_player and ship.dying <= 0.0 \
			and can_see(ship, &"target") and (not ship.record.has(&"untargetable") or _sim.figures.cloak_scanner.has(&"untargetable"))


# ---------------------------------------------------------------- the scope

## Returns the quality of the radar: the best of what the ship has built in, what its faction builds
## in, and what its outfits make of it. One suitable outfit makes it smooth and two make it fine.
func scope() -> FcShipRecord.Scope:
	var me := _sim.world.player_ship()
	if not me:
		return FcShipRecord.Scope.SWEPT
	var gear := int(_sim.figures.static_filter > 0) + int(not _sim.figures.cloak_scanner.is_empty())
	for effect in GEAR:
		gear += int(_sim.figures.has(effect))
	var record := me.record
	var people: FcFactionRecord = _sim.world.campaign.find(FcRecord.FACTION, record.makers())
	return maxi(maxi(record.scope, people.scope if people else 0), mini(gear, FcShipRecord.Scope.FINE)) as FcShipRecord.Scope

# ---------------------------------------------------------------- the list

## Returns [code]true[/code] if interference blocks the sensors at this moment. Objects on the
## screen are still seen.
func is_blind() -> bool:
	var system := _sim.world.system
	var murk := clampi(system.interference - _sim.figures.static_filter, 0, 100) if system else 0
	@warning_ignore("integer_division")
	return murk > 0 and posmod(hash(_sim.world.step / STATIC_STEPS), 100) < murk


## Returns what the player knows about a ship, actor or stellar with this id, or [code]null[/code]
## if it is not in the list.
func find(key: Variant) -> FcSighting:
	return _known.get(key)


## Updates [member list] at once. Call it before you select a target from the list, which can
## otherwise be up to 5 steps old.
func look() -> void:
	list.clear()
	var me := _sim.world.player_actor()
	if not me:
		return
	var is_dim := is_blind()
	var view := Rect2(me.position - _sim.view_size / 2.0, _sim.view_size)
	for ship in _sim.fleet:
		if ship.is_player or ship.gone or ship.dying > 0.0:
			continue
		var is_plain := not ship.hidden
		var on_scope := is_plain or can_see(ship, &"radar")
		var on_screen := is_plain or can_see(ship, &"screen")
		var is_choosable := can_choose(ship)
		if not (on_scope or on_screen or is_choosable):
			continue
		var found := _sighting(FcSighting.Kind.SHIP, ship.id, ship)
		found.is_on_scope = on_scope
		found.is_on_screen = on_screen
		found.is_choosable = is_choosable
		# An enemy that is crippled is still a crippled enemy, though it can harm nobody now.
		var is_out := ship.disabled
		if not is_out or not found.is_placed or is_own(ship):
			found.side = attitude(ship) if is_known(ship) else S.UNKNOWN
		found.is_disabled = is_out
		found.is_objective = ship.is_objective and (_sim.figures.has(&"iff") \
				or ship.position.distance_to(me.position) < OBJECTIVE_RANGE)
		found.is_attacker = is_attacker(ship)
		found.left = left_of(ship)
		_place(found, ship.position, is_dim, view)
	for one in _sim.world.actors:
		if one.is_player or one.gone or one.dying > 0.0:
			continue
		var found := _sighting(FcSighting.Kind.ACTOR, one.id, one)
		found.is_choosable = can_choose(one)
		found.side = attitude(one) if is_known(one) else S.UNKNOWN
		found.is_disabled = one.disabled
		found.is_attacker = is_attacker(one)
		found.left = left_of(one)
		_place(found, one.position, is_dim, view)
	for body in _sim.stellars:
		var is_gate := body.record.gate != FcStellarRecord.Gate.NONE
		var found := _sighting(FcSighting.Kind.GATE if is_gate else FcSighting.Kind.PLACE, body.record.id, body)
		found.is_objective = body.record.id in _goals
		_place(found, body.nearest_spot(me.position).at, is_dim, view)
	_note_missiles(me, is_dim, view)
	if _sim.figures.has(&"mining_scoop") and me is FcShipState:
		_note_cargo(me, is_dim, view)
	if _known.size() > list.size():
		_drop_the_gone()


func _sighting(kind: FcSighting.Kind, key: Variant, body: FcBody) -> FcSighting:
	var found: FcSighting = _known.get(key)
	if not found:
		found = FcSighting.new()
		found.kind = kind
		found.key = key
		_known[key] = found
	found.body = body
	list.append(found)
	return found


func _place(found: FcSighting, where: Vector2, is_dim: bool, view: Rect2) -> void:
	found.is_sharp = not is_dim or view.has_point(where)
	if found.is_sharp:
		found.at = where
		found.is_placed = true


func _note_missiles(me: FcActor, is_dim: bool, view: Rect2) -> void:
	var chasing: Array = _sim.incoming.get(me.id, [])
	if chasing:
		var found := _sighting(FcSighting.Kind.MISSILE, &"missiles at me", _nearest(chasing, me.position))
		found.count = chasing.size()
		found.all.assign(chasing)
		found.side = S.HOSTILE
		_place(found, found.body.position, is_dim, view)


## Adds the cargo boxes and asteroids that the ship can use, one entry for each good.
func _note_cargo(me: FcActor, is_dim: bool, view: Rect2) -> void:
	var boxes: Dictionary[StringName, Array] = {}
	for box in _sim.world.boxes:
		if box.good:
			boxes.get_or_add(box.good, []).append(box)
	var rocks: Dictionary[StringName, Array] = {}
	for rock in _sim.world.rocks:
		if rock.record.yield_good and rock.record.yield_count > 0:
			rocks.get_or_add(rock.record.yield_good, []).append(rock)
	for kinds: Array in [[boxes, FcSighting.Kind.BOX], [rocks, FcSighting.Kind.ROCK]]:
		for good: StringName in kinds[0]:
			var alike: Array = kinds[0][good]
			var found := _sighting(kinds[1], "%d %s" % [kinds[1], good], _nearest(alike, me.position))
			found.count = alike.size()
			found.all.assign(alike)
			found.good = good
			_place(found, found.body.position, is_dim, view)


static func _nearest(bodies: Array, to: Vector2) -> FcBody:
	var best: FcBody
	var least := INF
	for body: FcBody in bodies:
		var away := body.position.distance_squared_to(to)
		if away < least:
			best = body
			least = away
	return best


func _drop_the_gone() -> void:
	var here: Dictionary[Variant, bool] = {}
	for found in list:
		here[found.key] = true
	for key: Variant in _known.keys():
		if not here.has(key):
			_known.erase(key)
