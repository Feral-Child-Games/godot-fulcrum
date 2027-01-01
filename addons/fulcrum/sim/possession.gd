class_name FcPossession
extends Object
## Lets the player take over another actor, and gives that actor back later. See
## [method FcSimulation.drive].


## State of a borrowed actor, to return it as it was when the player leaves it. A borrowed actor is
## any that is not the player's own ship.
class FcLent:
	var brain: RefCounted           ## Its AI state.
	var leader := -1                ## Id of its leader.
	## If [code]true[/code], it follows the player's next actor when the player leaves it.
	var follows_player := false
	## Ids of its own followers. They do not follow the player to the next actor.
	var crew: Array[int] = []


## Gives the player control of an actor. Returns [code]false[/code] if that is not possible. See
## [method FcSimulation.drive].
static func drive(sim: FcSimulation, id: int) -> bool:
	var one := sim.world.actor(id)
	var left := sim.world.player_actor()
	if left and left.gone:          # lost in this very step
		left = null
	if not sim.is_visit or not _can_change(one) or left and not _can_change(left):
		return false
	var ship := one as FcLiveShip
	var is_own := ship != null and ship.is_own
	if one.disabled and not is_own:
		return false
	if one == left:
		sim.is_waiting = false      # the player had left the level and came back
		return true
	var before := sim.world.player
	sim.write_back()                # the own ship keeps what it has: its rounds are read anew once the player is back
	var was := sim.lent
	sim.lent = null if is_own else FcLent.new()
	for other in sim.world.everybody():
		var follows := before >= 0 and other.leader == before and not (was and other.id in was.crew) \
				and not (other is FcLiveShip and (other as FcLiveShip).carrier == before)
		if other == one and sim.lent:
			sim.lent.brain = one.brain
			sim.lent.leader = one.leader
			sim.lent.follows_player = follows
		elif other.leader == id and sim.lent:
			sim.lent.crew.append(other.id)
		elif follows:
			other.leader = id
	if left:
		left.is_player = false
		left.leader = id if not was or was.follows_player else was.leader
		left.brain = was.brain if was else null
		_let_go(left)
	sim.world.player = id
	sit_in(one)
	if left is FcLiveShip:
		sim.refit(left as FcLiveShip)
	if ship:
		sim.refit(ship)
	sim.is_waiting = false
	sim._regroup()
	if sim.driver:
		sim.driver.regroup()
	return true


## Marks an actor as controlled by the player and removes its AI state and leader.
static func sit_in(one: FcActor) -> void:
	one.is_player = true
	one.leader = -1
	one.brain = null
	_let_go(one)
	if one is FcLiveShip and (one as FcLiveShip).is_own:
		(one as FcLiveShip).was_ours = &""


## Clears all input of an actor.
static func _let_go(one: FcActor) -> void:
	one.intent = FcIntent.new()
	if one is FcLiveShip and (one as FcLiveShip).space:
		(one as FcLiveShip).space.let_go()


static func _can_change(one: FcActor) -> bool:
	return one and one.can_be_struck() and one.is_in_the_way()
