class_name FcSituation
extends RefCounted
## What the AI pilots know about the current visit to a system: which ships are on which side, who
## fights against which target, and how each faction regards the player.
##
## [method survey] sorts the ships by side a few times a second, so that a pilot can choose a target
## without looking at every other ship.
##
## By default, the faction of the player's ship decides how others regard the player. If your game
## has more to say about it, such as a saved reputation or a legal record, extend this class,
## override the methods below the line "The player" in the script, and return your class from
## [method FcNpcPilots._new_situation].

## Ticks between two surveys, and between two costly decisions of a pilot.
const SURVEY_TICKS := 8
## Ticks after a hit during which its attacker is listed in [member attackers].
const HURT_TICKS := 300

## How two factions regard each other.
enum Tie { NEUTRAL, ALLIED, ENEMY }


## All ships and actors of one faction that are here, without the player, and the strength on each
## side.
class FcForce:
	var ships: Array[FcActor] = []  ## Its ships and actors, disabled ones included.
	var enemies: Array[FcActor] = [] ## Ships and actors of all its enemies.
	## Combined strength of its ships and actors that are not disabled.
	var strength := 0.0
	var allied_strength := 0.0      ## Its strength and that of its allies.
	var enemy_strength := 0.0       ## Strength of its enemies.
	## Strength of it and its allies for [method FcSituation.side_power], or -1 until that is asked
	## for.
	var power := -1.0


var world: FcWorldState             ## The state of the visit.
var sim: FcSimApi:                  ## What the AI can ask of the simulation.
	get: return _sim.get_ref()
var host: FcSimHost                 ## What the simulation knows about your game.
var campaign: FcCampaignDb          ## The loaded campaign.
## The random numbers of the visit. Use only these for decisions, or a recorded game plays back
## differently.
var random: FcSimRng
var clock := 0                      ## Ticks since arrival.
## The player's last order to the escorts of each [enum FcShipRecord.Role].
var orders: Dictionary[int, StringName] = {}
## By system: ticks until the reserves called there arrive.
var help_due: Dictionary[StringName, float] = {}
## By system: days until reserves can be called there again. A game with a calendar counts them
## down.
var help_wait: Dictionary[StringName, int] = {}
## The player's fighters while they travel between two systems.
var crossing: FcPlayerEscorts.FcCompany
## The escort that will answer the player's last order, or [code]null[/code].
var answers: FcShipState
## The occasion of that answer: [code]order[/code] or [code]target[/code].
var answer := ""
## Every ship seen during the visit by its id, including those that are gone.
var known: Dictionary[int, FcShipState] = {}
var spawner: FcSpawner:             ## Brings ships into the system.
	get: return _spawner.get_ref() if _spawner else null
	set(to): _spawner = weakref(to)

## The forces here by faction. The empty id holds those without a faction. See [method side_of].
var sides: Dictionary[StringName, FcForce] = {}
## By the id of a leader: the ships that follow it directly.
var followers: Dictionary[int, Array] = {}
## By the id of a target: the ships that fight it or have hit it lately.
var attackers: Dictionary[int, Array] = {}
## By the id of a target: the combined strength of the ships that have chosen it.
var engaged: Dictionary[int, float] = {}

var _sim: WeakRef
var _spawner: WeakRef
var _counted: Dictionary[int, bool] = {}
var _ties: Dictionary[StringName, Dictionary] = {}
var _incoming: Dictionary[int, float] = {}
var _incoming_at := -1


func _init(the_world: FcWorldState, the_sim: FcSimApi) -> void:
	world = the_world
	_sim = weakref(the_sim)
	host = the_sim.host
	campaign = world.campaign
	random = world.random


## Returns [code]true[/code] when a pilot should make a costly decision, such as choosing a target.
## This is once every [constant SURVEY_TICKS] ticks, at a different tick for different ships, and at
## once while the pilot is idle.
func on_turn(ship: FcShipState) -> bool:
	var brain := brain_of(ship)
	if brain.state == FcBrain.State.IDLE and brain.hold <= 0.0:
		if not _counted.has(ship.id):
			survey()
		return true
	return clock % SURVEY_TICKS == 1 + ship.id % (SURVEY_TICKS - 1) and _counted.has(ship.id)


## Returns the pilot of an AI ship, or [code]null[/code] for the player's ship.
func brain_of(ship: FcShipState) -> FcBrain:
	return ship.brain as FcBrain


## Returns the ship with this id, or [code]null[/code] if it is gone, is breaking up or is not a
## ship.
func alive(id: int) -> FcShipState:
	var ship := world.ship(id)
	return ship if ship and ship.dying <= 0.0 else null


## Returns the actor with this id, which need not be a ship, or [code]null[/code] if it is gone or
## breaking up.
func foe(id: int) -> FcActor:
	var one := world.actor(id)
	return one if one and one.dying <= 0.0 else null


## Returns the ship with this id, or [code]null[/code] if it is gone, breaking up or disabled.
func working(id: int) -> FcShipState:
	var ship := alive(id)
	return ship if ship and not ship.disabled else null


## Returns [code]true[/code] if a cloak, a gate or a wall hides [param other] from [param by].
func unseen(other: FcActor, by: FcActor) -> bool:
	return sim.hidden(other) and not sim.sees_through_cloak(by.id, other) or sim.solids != null and not sim.solids.sees(by, other)


## Returns [code]true[/code] if a cloak or a gate hides [param other] from [param by].
func is_cloaked(other: FcActor, by: FcActor) -> bool:
	return sim.hidden(other) and not sim.sees_through_cloak(by.id, other)


## Returns the player's actor if this pilot can see and attack it, or [code]null[/code]. A player
## who is jumping cannot be attacked.
func visible_player(by: FcShipState) -> FcActor:
	var ship := alive(world.player)
	if ship:
		return ship if ship.jump_time < 0.0 and not unseen(ship, by) else null
	var one := foe(world.player)
	return one if one and not unseen(one, by) else null


## Returns the id of the ship that leads the whole group of a ship, or its own id if it follows no
## one.
func top_leader(ship: FcActor) -> int:
	if ship.leader < 0:
		return ship.id
	var top := ship
	for depth in 4:
		var above := world.actor(top.leader)
		if not above or above == ship:
			break
		top = above
	return top.id


## Returns [code]true[/code] if two ships have the same [method top_leader].
func same_group(a: FcActor, b: FcActor) -> bool:
	return a.id == b.id or top_leader(a) == top_leader(b)


## Returns the actor that this one is fighting: its target, the ship it lies alongside to board, or
## the attacker it flees from. For the player, and for actors that are not ships, returns the
## selected target.
func foe_of(ship: FcActor) -> FcActor:
	var brain := ship.brain as FcBrain
	if not brain:
		return foe(ship.target)
	match brain.state:
		FcBrain.State.ATTACK: return foe(brain.target)
		FcBrain.State.RETREAT: return foe(brain.attacker)
		FcBrain.State.BOARD: return alive(brain.other) if brain.berthed else null
	return null


## Returns [code]true[/code] if a ship attacks another in order to disable and board it. Other ships
## do not join such an attack.
func presses(ship: FcShipState, brain: FcBrain) -> bool:
	return brain.state == FcBrain.State.ATTACK and brain.spares_victim and ship.leader < 0


## Returns [code]true[/code] if a ship is in a fight. An attack in order to board does not count
## until the ship lies alongside its target.
func fights(ship: FcShipState, brain: FcBrain) -> bool:
	return brain.berthed or brain.state == FcBrain.State.ATTACK and not presses(ship, brain)


## Returns [code]true[/code] if a ship is fighting another one or one of its direct followers. A
## ship on its way to board the player also counts, until it lies alongside. The player only counts
## as fighting those that fight the player, whatever the selected target, and never a faction that
## spares the player.
func is_after(ship: FcActor, whom: FcActor) -> bool:
	if ship.is_player:
		return not ship.disabled and is_after(whom, ship) and not spares_player(whom.faction)
	var brain := ship.brain as FcBrain
	var robs := brain != null and brain.state == FcBrain.State.BOARD
	if ship.leader == whom.id or ship.disabled or whom.is_player and brain and (brain.hold > 0.0 or robs and brain.timer > 0.0):
		return false
	var against: FcActor = alive(brain.other) if robs else foe_of(ship)
	return against != null and (against == whom or against.leader == whom.id)


## Returns [code]true[/code] if the two ships belong to allied factions and neither follows the
## player. Such ships do not stay in a fight with each other after a stray hit.
func bears_with(ship: FcShipState, other: FcActor) -> bool:
	return ship.faction and other.faction and ship.leader != world.player and other.leader != world.player \
			and tie(ship.faction, other.faction) == Tie.ALLIED


## Returns the ships and actors that the followers of [param leader] can attack in its defense:
## those that fight it or its direct followers. For the player, those in [method is_against_player]
## count too.
func pressing(leader: FcActor) -> Array[FcActor]:
	var found: Array[FcActor] = []
	for id in world.ships:
		var ship := world.ships[id]
		if ship == leader or ship.dying > 0.0 or ship.disabled or unseen(ship, leader):
			continue
		if is_after(ship, leader) or leader.is_player and is_against_player(ship):
			found.append(ship)
	for one in world.actors:
		if one != leader and one.is_able() and not unseen(one, leader) and is_after(one, leader):
			found.append(one)
	return found


## Returns [code]true[/code] if a ship is in a fight, and it or one of its direct followers fights
## the player, or it defends a stellar.
func is_against_player(ship: FcActor) -> bool:
	var player := world.player_actor()
	if not player or ship.disabled or with_player(ship) or not foe_of(ship):
		return false
	return ship.garrison_of or is_after(ship, player) or followers.get(ship.id, []).any(is_after.bind(player))


## Returns [code]true[/code] for the player and for everyone who follows the player, directly or
## through another ship.
func with_player(ship: FcActor) -> bool:
	return world.player >= 0 and top_leader(ship) == world.player


## Returns how two factions regard each other. An empty id stands for no faction.
func tie(a: StringName, b: StringName) -> FcSituation.Tie:
	var row: Dictionary = _ties.get_or_add(a, {})
	if not row.has(b):
		var first: FcFactionRecord = campaign.find(FcRecord.FACTION, a)
		var second: FcFactionRecord = campaign.find(FcRecord.FACTION, b)
		row[b] = Tie.ALLIED if FcRelations.allied(first, second) else \
				Tie.ENEMY if FcRelations.enemies(first, second) else Tie.NEUTRAL
	return row[b]


## Sorts everyone here by side and notes who fights whom. The AI calls it every
## [constant SURVEY_TICKS] ticks.
func survey() -> void:
	sides.clear()
	followers.clear()
	attackers.clear()
	engaged.clear()
	_counted.clear()
	for id in world.ships:
		_place(world.ships[id])
	for one in world.actors:
		if one.dying <= 0.0 and not one.is_player:
			var side := side_of(one.faction)
			side.ships.append(one)
			side.strength += one.record.strength if not one.disabled else 0.0
	for name in sides:
		var side := sides[name]
		for other_name in sides:
			var other := sides[other_name]
			var between := _between(name, other_name)
			if between == Tie.ALLIED:
				side.allied_strength += other.strength
			elif between == Tie.ENEMY:
				side.enemies.append_array(other.ships)
			if between != Tie.ALLIED and tie(name, other_name) == Tie.ENEMY:
				side.enemy_strength += other.strength       # xenophobic factions also count for ships without a faction


## Returns [code]true[/code] if a target is not too strong for a ship, by the [code]max_odds[/code]
## of its faction and [method side_power].
func odds_pass(ship: FcShipState, target: FcActor) -> bool:
	var brain := brain_of(ship)
	var limit := brain.faction.max_odds if brain.faction else 100
	return limit <= 0 or side_power(target) <= side_power(ship) * limit / 100.0


## Returns the strength a ship can count on in a fight: its own, reduced along with its shield, and
## that of its followers and of all ships here of its faction or its allies. Ships that are fighting
## enemies of its faction count twice. For the player, the faction is the one in
## [member FcShipRecord.fights_for].
func side_power(ship: FcActor) -> float:
	var people := ship.faction
	if ship.is_player and ship.record is FcShipRecord:
		people = (ship.record as FcShipRecord).fights_for
	var side := side_of(people)
	var power := side.power if side.power >= 0.0 and not ship.is_player else _strength_of(people, ship.faction)
	if not ship.is_player:
		side.power = power
	if _between(people, ship.faction) == Tie.ALLIED:
		power -= _weight(ship, ship.faction)
	for follower: FcShipState in followers.get(ship.id, []):
		if _between(people, follower.faction) != Tie.ALLIED:
			power += _weight(follower, ship.faction)
	return power + _worn(ship)


## Returns the strength of a ship's enemies here, in percent of the strength of its own side.
## Neutral ships that attack it count as well, and so does the player if they are fighting it, twice
## from a rating of 25,600.
func fight_score(ship: FcShipState) -> float:
	var side := side_of(ship.faction)
	var against := side.enemy_strength
	for other: FcShipState in attackers.get(ship.id, []):
		if not other.is_player and brain_of(other).target == ship.id and fights(other, brain_of(other)) \
				and not other.disabled and ship.faction != other.faction and tie(ship.faction, other.faction) == Tie.NEUTRAL:
			against += other.record.strength
	var player := world.player_actor()
	if player and is_after(player, ship):
		against += player.record.strength * clampf(floorf(host.rating() / 12800.0), 1.0, 2.0)
	return 100.0 * against / maxf(side.allied_strength, 1.0)


## Returns [code]true[/code] if a ship can jump. AI ships use no fuel, so only the size of the tank
## matters. A ship that has run dry also needs the fuel.
func can_jump(ship: FcShipState) -> bool:
	return ship.record.fuel >= campaign.rules.jump_fuel \
			and (not (ship.brain as FcBrain).needs_fuel or ship.fuel >= campaign.rules.jump_fuel)


## Returns half the damage of all homing missiles that are flying at a target.
func incoming(target: FcActor) -> float:
	if _incoming_at != clock:
		_incoming_at = clock
		_incoming.clear()
		for shot in world.shots:
			if shot.target >= 0 and shot.weapon.guidance == FcWeaponRecord.Guidance.HOMING:
				_incoming[shot.target] = _incoming.get(shot.target, 0.0) \
						+ (shot.mass_damage + shot.energy_damage) * 0.5
	return _incoming.get(target.id, 0.0)


## Emits a [constant FcSimEvent.MESSAGE] with this text. [param to] is the id of the ship it is
## meant for, or -1 for everyone. [param from] can be [code]null[/code].
func say(text: String, from: FcShipState, to := -1) -> void:
	var event := world.emit(FcSimEvent.Kind.MESSAGE, from.position if from else Vector2.ZERO)
	event.actor = from.id if from else -1
	event.subject = to
	event.text = text


# The player

## Returns [code]true[/code] if this faction and the player keep out of each other's fights. By
## default, allies of the player's faction do.
func spares_player(people: StringName) -> bool:
	var player := world.player_actor()
	return player and people and tie(people, player.faction) == Tie.ALLIED


## Returns [code]true[/code] if this faction attacks the player on sight. By default, enemies of the
## player's faction do, and factions with the tag [code]always_attacks_player[/code].
func attacks_player(people: StringName) -> bool:
	var record: FcFactionRecord = campaign.find(FcRecord.FACTION, people)
	var player := world.player_actor()
	return record and not record.has(&"never_attacks_player") \
			and (record.has(&"always_attacks_player") or player and tie(people, player.faction) == Tie.ENEMY)


## Returns [code]true[/code] if a pilot who is looking for a fight and can see the player counts the
## player as an enemy.
func notices_player(ship: FcShipState, _brain: FcBrain, _player: FcActor) -> bool:
	return attacks_player(ship.faction)


## Returns [code]true[/code] if pilots of this faction take a hit by the player's side for an
## accident. A hit on the ship that the player has selected is never one.
func forgives_player(people: FcFactionRecord) -> bool:
	return spares_player(people.id)


## Called when an interceptor sets out to scan the player's ship, and again with [param _is_close]
## when it is near enough to see what is on board. Does nothing by default.
func scan_player(_ship: FcShipState, _is_close: bool) -> void:
	pass


## Called when a hit by the player has made this pilot attack the player. Does nothing by default.
func struck_by_player(_ship: FcShipState) -> void:
	pass


## Called when an AI ship is disabled or destroyed, with [constant FcSimEvent.SHIP_DISABLED] or
## [constant FcSimEvent.SHIP_DESTROYED], and when an AI pilot has boarded any ship, the player's
## included, with [constant FcSimEvent.SHIP_BOARDED] and the boarder in [code]event.actor[/code]. A
## fighter destroyed inside a bay gets the event of its carrier. Does nothing by default.
func on_ship_event(_ship: FcShipState, _event: FcSimEvent) -> void:
	pass


## Called when an AI ship that was sent to repair or refuel another one reaches it, and again if the
## two have drifted apart. Does nothing by default.
func on_help_arrived(_ship: FcShipState) -> void:
	pass


## Called when the player loses an escort. Removes it from the player's escorts by default.
func on_escort_lost(_ship: FcShipState, escort: FcEscortState) -> void:
	host.escorts.erase(escort)


# The survey

func _place(ship: FcShipState) -> void:
	if ship.dying > 0.0:
		return
	_counted[ship.id] = true
	if ship.leader >= 0 and world.actor(ship.leader):
		followers.get_or_add(ship.leader, []).append(ship)
	if not ship.is_player:
		var side := side_of(ship.faction)
		side.ships.append(ship)
		if not ship.disabled:
			side.strength += ship.record.strength
	var brain := brain_of(ship)
	if not brain:
		return
	if brain.target >= 0:
		_note_fight(ship, foe(brain.target))
	if brain.attacker >= 0 and clock - brain.hurt_at < HURT_TICKS:
		var attacker := alive(brain.attacker)
		if attacker and not attacker.disabled:
			var list: Array = attackers.get_or_add(ship.id, [])
			if attacker not in list:
				list.append(attacker)


func _note_fight(ship: FcShipState, target: FcActor) -> void:
	if not target:
		return
	var list: Array = attackers.get_or_add(target.id, [])
	if ship not in list:
		list.append(ship)
	engaged[target.id] = engaged.get(target.id, 0.0) + ship.record.strength


## Returns the forces of a faction that are here. Adds an empty entry to [member sides] if there are
## none.
func side_of(people: StringName) -> FcForce:
	var side: FcForce = sides.get(people)
	if not side:
		side = FcForce.new()
		sides[people] = side
	return side


## Returns how the ships of two factions regard each other. Those without a faction are allied with
## each other and neutral to all others.
func _between(a: StringName, b: StringName) -> FcSituation.Tie:
	return Tie.ALLIED if a == b else tie(a, b) if a and b else Tie.NEUTRAL


func _worn(ship: FcActor) -> float:
	return ship.record.strength * (clampf(ship.shield / ship.max_shield, 0.25, 1.0) if ship.max_shield > 0.0 else 1.0)


## Returns the strength of all ships and actors here of a faction and its allies. Those that fight
## enemies of [param own] count twice.
func _strength_of(people: StringName, own: StringName) -> float:
	var power := 0.0
	for id in world.ships:
		var other := world.ships[id]
		if other.dying <= 0.0 and _between(people, other.faction) == Tie.ALLIED:
			power += _weight(other, own)
	for one in world.actors:
		if one.dying <= 0.0 and _between(people, one.faction) == Tie.ALLIED:
			power += _weight(one, own)
	return power


func _weight(ship: FcActor, people: StringName) -> float:
	return _worn(ship) * (2.0 if _is_fighting_enemies_of(ship, people) else 1.0)


func _is_fighting_enemies_of(ship: FcActor, people: StringName) -> bool:
	if ship.is_player:
		return people and side_of(people).enemies.any(is_against_player)
	if is_against_player(ship):
		return true
	var against := foe_of(ship)
	if not against:
		return false
	var lead := foe(against.leader)
	return _between(people, against.faction) == Tie.ENEMY \
			or lead != null and lead.id != ship.leader and _between(people, lead.faction) == Tie.ENEMY
