class_name FcLiveShip
extends FcShipState
## An [FcShipState] with what only the simulation needs.
##
## Every ship in [member FcWorldState.ships] is one. Games and modules mostly read the members of
## [FcShipState] and [FcActor]; a movement of your own also uses the ones here.

## If [code]true[/code], this is the player's own ship, even while the player controls another one.
## The data of [FcSimHost] is about it.
var is_own := false
## What its outfits do. The player's own ship uses [member FcSimulation.figures].
var figures := FcOutfitFigures.new()
var has_bay := false                ## If [code]true[/code], it has a bay for fighters.
## Multiplies its top speed and thrust. Chosen at random within
## [member FcShipRecord.skill_variance].
var skill := 1.0
## Multiplies its shield and armor. Higher for fighters launched from a bay.
var toughness := 1.0
var was_in := -1                    ## Its [member FcActor.group] in the last step.
## Group of the ship that it, or its leader, flies to. The two do not collide. -1 for none.
var comes_to := -1
## If [code]true[/code], its faction has the tag [code]derelict[/code], so it stays disabled.
var is_derelict := false
var fitted_leader := -1             ## Its leader when [method FcSimulation.refit] was last called.
var fitted_faction: StringName      ## Its faction when [method FcSimulation.refit] was last called.
var carrier := -1                   ## Id of the ship that launched it, or -1.
var bay: StringName                 ## Id of the weapon that is the bay it was launched from.
var docking := 0.0                  ## Ticks for which it has been trying to dock.

# Flight
## Turn rate in degrees per tick from its file and outfits, without what its class changes.
var file_turn := 0.0
var turn_share := 1.0               ## Factor by which its class changes that turn rate.

# Flight's own, see Movement
## Highest speed allowed at this moment, in units per tick. The afterburner raises it for a while.
var cap := 0.0
## Speed along its nose that a ship without inertia keeps, in units per tick.
var glide := 0.0
var burning := false                ## If [code]true[/code], its afterburner is on.

# What follows from its way of moving: see FcMovement.fit
## If [code]true[/code], it has no inertia: its motion follows its nose. Set by
## [method FcMovement.fit].
var inertialess := false
## If [code]true[/code], it flies wherever its pilot wants without having to turn against its drift.
## Set by [method FcMovement.fit].
var is_direct := false
## Speed on each axis to which a hit slows it down, with the rule
## [member FcCampaignRules.each_axis]. Set by [method FcMovement.fit].
var cut_to := 0.0

# Jumps
var jump_pace := 1.0                ## How fast it enters a jump. 1 is ordinary.
var jump_bearing := 0.0             ## Direction of its jump, in degrees.
## If [code]true[/code], it is slowing down or turning before its jump.
var jump_braking := false
## Ticks for which its jump still waits until it has turned. Below 0 before that is worked out.
var jump_waits := -1.0
var jump_hops := 0                  ## Number of systems on the player's route that its jump covers.
## Ticks left of the flight of the player's escape pod. Below 0 if it is not an escape pod.
var pod_time := -1.0

# Condition
var was_disabled := false           ## If [code]true[/code], it was disabled in the last step.
var armor_pause := 0.0              ## Ticks until its armor regenerates again.
## Ticks for which the bomb aboard the player's ship has been running, or -1 if there is none.
var bomb_time := -1.0
## If [code]true[/code], a bomb destroys it and leaves no time for an escape pod.
var no_pod := false
## 1 while it cloaks, -1 while it decloaks, -2 while it decloaks because it is breaking up.
var cloak_way := 0


## Sets its rules, size and shape from its record.
func take_shape(campaign: FcCampaignDb) -> void:
	super(campaign)
	match record.role:
		FcShipRecord.Role.FIGHTER: size_rating = 80
		FcShipRecord.Role.MEDIUM: size_rating = 90
		_: size_rating = 100


## Clears what refers to the last visit, such as its target. Called by the simulation.
func begin_visit() -> void:
	boarded = false
	target = -1
	hit_by = -1
	held_by = -1
	held_for = 0.0
	in_flight.clear()
	passage = null
	rigid = null
	burning = false
	intent.target = -1
	intent.station = -1
	if not figures.has(&"bomb") and not figures.has(&"lethal_bomb"):
		bomb_time = -1.0


## Returns [code]true[/code] if nothing in the system can reach it, because it has left or is still
## inside a gate.
func is_away() -> bool:
	return gone or passage != null and passage.is_in_the_mouth()


## Returns [code]true[/code] if shots, beams and blasts can hit it.
func can_be_struck() -> bool:
	return dying <= 0.0 and pod_time < 0.0 and not is_away()


## Returns [code]true[/code] if others can collide with it. [code]false[/code] while it breaks up,
## uses a gate or speeds off into a jump.
func is_in_the_way() -> bool:
	return dying <= 0.0 and not passage and (jump_time < 0.0 or jump_braking)


## Returns [code]true[/code] if it can act: it is here, not disabled or breaking up, and not in a
## jump or gate.
func is_able() -> bool:
	return not gone and not disabled and dying <= 0.0 and jump_time < 0.0 and not passage


## Returns why it cannot fire a weapon now: [code]cloaked[/code], [code]ionized[/code],
## [code]no fighter[/code], or empty if nothing prevents it.
func holds_fire(weapon: FcWeaponRecord) -> StringName:
	if hidden and not passage and not weapon.has(&"fires_cloaked"):
		return &"cloaked"
	# Others hold such a weapon back only when they are full of ions, the player at any.
	if ion > 0.0 and weapon.has(&"blocked_by_ion"):
		if is_player or ion >= FcFitting.ion_capacity(self):
			return &"ionized"
	if weapon.has(&"needs_key_fighter") and not _has_key_fighter():
		return &"no fighter"
	return &""


func _has_key_fighter() -> bool:
	for bank in banks:
		if bank.weapon.guidance == FcWeaponRecord.Guidance.BAY and bank.rounds > 0 and bank.weapon.carried_ship == record.key_fighter:
			return true
	return false


## Applies what a hit does besides damage and push: ionization, and the end of a cloak that drops
## when it is hit.
func struck(hit: FcImpact, is_direct: bool) -> void:
	if FcFitting.ion_capacity(self) > 0.0:
		ion += hit.ion
	if is_direct and cloak_way >= 0 and figures.cloak.has(&"drops_when_hit"):
		FcCondition.uncloak(self)


## Pushes it in the direction [param way]. [param push] is in tons times units per tick.
func blown(way: Vector2, push: float) -> void:
	rules.physics.blow(self, way, push)


## Pushes it back by the recoil of its own weapon. [param push] is in tons times units per tick.
func kicked(push: float) -> void:
	rules.physics.recoil(self, push)


## Returns [code]true[/code] if it should be disabled now. [param players_too] is [code]false[/code]
## if the player's ship can never be.
func lies_still(players_too: bool) -> bool:
	if is_player and not players_too:
		return false
	if not garrison_of.is_empty() or pod_time > 0.0:
		return false
	return crippled or waits or is_derelict or armor < disable_line()


## Returns [code]true[/code] if it is cloaked or cloaks right now.
func is_cloaking() -> bool:
	return cloak_way > 0 or cloak_way == 0 and cloak > 0.0


## Returns [code]true[/code] if a tractor beam of another ship holds it.
func is_held() -> bool:
	return held_for > 0.0 and held_by != id


## Places it at once, so that it is not drawn on its way there. A ship that flies in 3D lies level
## afterwards.
func appear_at(where: Vector2, facing: float) -> void:
	super(where, facing)
	if space:
		space.lie(facing)


## Returns the direction in which it points on the plane, as a unit vector.
func nose() -> Vector2:
	return FcBody.direction(heading)
