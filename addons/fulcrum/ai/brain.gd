class_name FcBrain
extends RefCounted
## What the pilot of one AI ship knows and has decided. [FcNpcPilots] keeps it in
## [member FcActor.brain]. The player's ship has none.
##
## The AI works in three layers: [member behaviour] is the character of the pilot, [member state]
## what it is doing now, and [member maneuver] how it flies in this moment. [FcBehaviours] and
## [FcGroups] choose the state, [FcStates] the maneuver, and [FcManeuvers] flies it.

## Character of a pilot. It follows from the [code]ai[/code] of the ship or of its ship group.
## [constant DEFENDER] is for ships that defend a stellar. The framework never sets it, but a game
## can.
enum Behaviour { TIMID_TRADER, BRAVE_TRADER, WARSHIP, INTERCEPTOR, DEFENDER }
## What an AI ship is doing. Some need an explanation:
## [codeblock lang=text]
## PARK            Stays where it is.
## DOCK            Returns to the bay of its leader.
## STATION         Keeps formation with its leader.
## ASSIST          Repairs or refuels another ship. Only a game sets this state.
## FOLLOW_JUMP     Jumps with its leader.
## COAST           Drifts away from a ship it has boarded.
## YIELD           Waits after it has left a ship to another boarder.
## SCOOP           Collects cargo boxes.
## GATE_IN         Goes through a gate.
## [/codeblock]
enum State {
	IDLE, TRAVEL, WAIT, LEAVE, RETREAT, ATTACK, DOCK, PARK, SCAN, ARRIVE, ASSIST, STATION,
	FOLLOW_JUMP, BOARD, COAST, MINE, SCOOP, ATTACK_STELLAR, GATE_IN, YIELD,
}
## How an AI ship flies. Some need an explanation:
## [codeblock lang=text]
## HEAD_OUT        Flies in one direction, for example to leave the system.
## CALL_AT         Flies to a stellar to stop there.
## BREAK_AWAY      Turns away from an enemy that comes head-on.
## BOOST           Flies at its target with the afterburner.
## STATION         Keeps its place in the formation.
## CLOSE_IN        Flies to another ship to dock, board, help or scan.
## WORK_ROCK       Mines an asteroid.
## BOMBARD         Stops and fires at a stellar.
## [/codeblock]
enum Maneuver {
	DRIFT, BRAKE, FLY_TO, HEAD_OUT, APPROACH, PURSUE, BREAK_AWAY, BOOST, BACK_AWAY,
	STOP_AND_SHOOT, SWARM, STATION, CLOSE_IN, WORK_ROCK, BOMBARD, ENTER_GATE, CALL_AT,
}

# Its character
var behaviour := Behaviour.WARSHIP
var faction: FcFactionRecord        ## Its faction, or [code]null[/code] if it has none.
## Drawn at random for each ship: 0, 2 or 3. At 2, a warship flees once its shield is below
## [member FcCampaignRules.cowards_below].
var boldness := 0
## Share of its shield below which it flees. A game can set it. With [code]-INF[/code],
## [member boldness] decides.
var nerve := -INF
## If [code]true[/code], it attacks the player before any other target. Set by a game.
var resents_player := false
var needs_fuel := false             ## If [code]true[/code], it can only jump with fuel in its tank. Set by a game.
## Anything that a game wants to keep about this pilot. See [method FcNpcPilots._think_notes].
var notes: RefCounted
var burner := false                 ## If [code]true[/code], it can use an afterburner.
var fighter := false                ## If [code]true[/code], it was launched from a bay.
var miner := false                  ## If [code]true[/code], it mines asteroids.
var scooper := false                ## If [code]true[/code], it collects cargo boxes.
var prospects: bool:                ## If [code]true[/code], it is a miner or collects cargo.
	get: return miner or scooper
## The saved state of this ship if it is one of the player's escorts, or [code]null[/code].
var escort: FcEscortState
## The saved state of an escort that was disabled and has left the player's group. It is used again
## once the ship is repaired. See [member FcCampaignRules.cripples_drop_out].
var was_escort: FcEscortState
## If [code]true[/code], it does not start fights until it is hit. Set by a game.
var content := false
var conduct := FcShipRecord.Conduct.NORMAL ## Special orders from the game that brought it in.

# What it is doing
var state := State.IDLE
var timer := 0.0                    ## Ticks left in the current state, for states with a limit.
var target := -1                    ## Id of the ship or actor it attacks, or -1.
var chosen_at := -10000             ## Value of [member FcSituation.clock] when it chose [member target].
var hold := 0.0                     ## Ticks left in which it does not steer but coasts.
var place: FcStellarRecord          ## The stellar it flies to or attacks, or the gate it uses.
var visited := false                ## If [code]true[/code], it has stopped at a stellar and can leave the system.
var last_scanned := -1              ## Id of the ship it scanned last, or -1.
var other := -1                     ## Id of the ship it scans, helps, boards or follows, or -1.
var attacker := -1                  ## Id of the last attacker, or -1.
var hurt_at := -10000               ## Value of [member FcSituation.clock] at the last hit.
var cried := false                  ## If [code]true[/code], it has already called for help.
## Grows with stray hits by the player and fades with time. See
## [member FcCampaignRules.stray_patience].
var annoyance := 0.0
## If [code]true[/code], it wants to disable and board its target, not destroy it.
var spares_victim := false
## If [code]true[/code], it is about to board a ship that is already marked as taken, by it or by
## another pilot.
var berthed := false
## The player's standing order to this escort, see [method FcNpcPilots.order_escorts].
var order := &"formation"
## An order to this escort alone: [code]attack[/code], [code]hold[/code] or [code]defend[/code].
## Empty for none. While it lasts, [member order] does not apply.
var task: StringName
var task_ship := -1                 ## Id of the ship to attack or defend in [member task].
var task_at := Vector2.ZERO         ## Position to hold in [member task].
var top := -1                       ## Id of the ship that led the whole group at the last check, or -1.
## Its place in the formation from its leader, to the right (x) and behind (y), in units.
var spot := Vector2.ZERO
## Id of the ship that leads its swarm, or -1. See the ship tag [code]swarms[/code].
var mate := -1

# How it flies and fights
var maneuver := Maneuver.DRIFT
var goal := Vector2.ZERO            ## Position to fly to.
var rock: FcRockState               ## The asteroid it mines, or [code]null[/code].
var heading := 0.0                  ## Heading for [constant BREAK_AWAY] and [constant HEAD_OUT], in degrees.
var braking := false                ## If [code]true[/code], it is stopping at [member goal].
var ducks := false                  ## If [code]true[/code], it cloaks at its next decision because it was hit.
var hides := false                  ## If [code]true[/code], it wants to be cloaked.
var gun: FcWeaponRecord             ## The weapon it aims with, or [code]null[/code].
var guns: Array[FcShipState.FcBank] = [] ## Weapons without a turret that reach the target, best first.
var missile: FcShipState.FcBank     ## The homing weapon to use on the target, or [code]null[/code].
## Weapons that turn to the target by themselves and reach it, best first.
var turrets: Array[FcShipState.FcBank] = []
var last_gun: FcWeaponRecord        ## The gun or rocket launcher it fired last, or [code]null[/code].
## The weapon it fired last if that is tagged [code]secondary[/code], or [code]null[/code].
var trigger: FcWeaponRecord
var turret_target := -1             ## Id of the target of its turrets while it keeps formation, or -1.
## If [code]true[/code], some of its turrets cannot turn all the way round. See [FcBroadside].
var is_held := false
var side := 0.0                     ## Bearing at which it keeps its target, in degrees clockwise from its nose.
var side_for: FcWeaponRecord        ## The weapon for which it keeps the target at that bearing.
var side_backs := false             ## If [code]true[/code], [member side] was chosen for backing away.
var reach := 0.0                    ## Longest range of its loaded weapons, in units.
## Distance from its target at which it stops if its ship is tagged [code]keeps_distance[/code], in
## units.
var stand_off := 0.0
## If [code]true[/code], it has a loaded weapon that can destroy a disabled ship.
var can_kill := false
var kit: Array[FcShipState.FcBank] = [] ## The weapons this pilot can use, without bays, bombs and point defense.
var bays: Array[FcShipState.FcBank] = [] ## Its bays with fighters.


## Changes the state, with a limit in ticks if the state has one. The maneuver starts again with
## [constant DRIFT]. Unless the new state is [constant ATTACK], the target is cleared.
func change(to: FcBrain.State, for_ticks := 0.0) -> void:
	state = to
	timer = for_ticks
	braking = false
	berthed = false
	maneuver = Maneuver.DRIFT
	if to != State.ATTACK:
		target = -1
		spares_victim = false
