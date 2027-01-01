class_name FcSimulation
extends FcSimApi
## Simulates one star system or level, 60 steps a second. It knows nothing about drawing or input.
##
## Create it with a campaign, an [FcSimHost] for the player's data and an [FcNpcDriver] for the AI,
## then call [method enter_system]. For each step, write the player's input to
## [code]world.player_actor().intent[/code], call [method step], and read [member FcSimApi.world]
## and its events. To draw between two steps, use [method FcBody.drawn_position].
##
## A visit to a system ends with one of the events below. [method step] then does nothing until you
## call [method enter_system] again.[br]
## - [constant FcSimEvent.JUMPED]: the player's ship has left for the system [code]record[/code].[br]
## - [constant FcSimEvent.LANDED]: it has landed on the stellar [code]record[/code]. At a gate, the visit goes on.[br]
## - [constant FcSimEvent.GATE_PASSED]: it has gone through the gate [code]record[/code].[br]
## - [constant FcSimEvent.RESCUED]: the flight of its escape pod is over.[br]
## Taking the fuel for a jump, prices and permission to land are up to your game.
##
## [method step] also does nothing once the player has lost the ship or actor they control.
## [method drive] continues the visit with another one.

enum Arrival {
	LAUNCHED,                       ## Takes off from the stellar [code]from[/code], repaired.
	JUMPED,                         ## Jumps in from the system [code]from[/code].
	GATE,                           ## Comes out of the gate or wormhole [code]from[/code].
	PLACED,                         ## Stands still in the middle of the system, for a new game or a test.
}

const STEP := FcCampaignRules.TICKS_PER_STEP ## Ticks in one step.
## Reason given when only the player's own ship can do something and the player controls another
## one.
const NOT_OWN := "You are not in your own ship."


## The AI of all ships and actors except the player's, or [code]null[/code] for none.
var driver: FcNpcDriver
## What the player's own ship carries and can do. It comes from [method FcSimHost.figures], or the
## game sets it. In flight, call [method refit] after a change.
var figures := FcOutfitFigures.new()
## Returns how many tons the player can still take aboard, as an [code]int[/code]. Set it if that
## depends on more than the ship and [method FcSimHost.cargo].
var hold_room: Callable
## Size of the visible area in units, which is kept filled with asteroids. See
## [method FcWorldView.world_size].
var view_size := Vector2(1600, 900)
## If [code]true[/code], [method step] does nothing: no visit has begun, it is over, or the player
## has lost the ship or actor they controlled.
var is_waiting := true
## If [code]true[/code], a visit has begun and is not over. It is not over if the player is lost,
## because [method drive] can continue it.
var is_visit := false
## Number of empty boxes that the player's ship throws out in the next step, for show.
var thrown_out := 0
var sensors := FcSensors.new(self)    ## What the player can know about the system, by equipment and interference.
var modules: Array[FcSimModule] = []  ## The modules that [code]game.json[/code] enables, one instance of each.

# Shared by the files in sim/. Nobody else should touch these.
## The rules of the campaign. A ship can have rules of its own; see [member FcActor.rules].
var rules: FcCampaignRules
var fleet: Array[FcLiveShip] = []     ## [member FcWorldState.ships] as a list.
## The ships of each movement. The movement of the campaign comes first. While all ships use it, its
## list is [member fleet].
var movers: Dictionary[FcMovement, Array] = {}
var is_sorted := true               ## If [code]false[/code], [member movers] is out of date and is sorted again.
var other_shots := false            ## If [code]true[/code], some weapon has a movement of its own for its shots.
var other_rocks := false            ## If [code]true[/code], some asteroid has a movement of its own.
## Space for the bodies that Godot's physics moves, or [code]null[/code] while there are none.
var space: FcGodotSpace
var gunnery := FcGunnery.new()      ## Aims and fires the weapons.
## The hulls that shots can hit in 3D, or [code]null[/code] if nothing in the campaign fights in 3D.
var hulls: FcSpaceHulls
var pairs: Array[FcCollisionPair] = []             ## The pairs of layers that collide, from [code]collisions/[/code].
var small_craft: Array[FcLiveShip] = []            ## Ships that point defense can shoot at.
var stellars: Array[FcStellarBody] = [] ## The planets, stations and gates of the system.
var wells: Array[FcStellarBody] = []  ## Stellars with gravity.
## If [code]true[/code], a stellar here can be destroyed by weapons.
var has_fragile_stellar := false
## What to give back when the player leaves a ship or actor that is not their own. [code]null[/code]
## while they control their own ship or nothing.
var lent: FcPossession.FcLent
var fresh: Array[FcLiveShot] = []     ## Shots fired in this step. They move from the next step on.
var impacts: Array[FcImpact] = []     ## Hits found in this step and not applied yet.
var draws: Array[FcWaves.FcDraw] = []   ## Explosions that pull in what is near.
var incoming: Dictionary[int, Array] = {}        ## Homing missiles by the id of their target.
var missiles: Array[FcLiveShot] = []               ## All homing missiles.
var defense_shots := 0              ## Number of point defense shots in flight.
var widest_step := 0.0              ## Longest distance that any shot moves or reaches in one step.
var any_fuse := false               ## If [code]true[/code], some shot in flight has a proximity fuse.
var looks := 0                      ## Number of the last beam search. It is compared with [member FcActor.mark].
var ship_grid := FcGrid.new()       ## Finds ships by their position.
## Finds actors that are not ships by their position. Empty while there are none.
var actor_grid := FcGrid.new()
var rock_grid := FcGrid.new()       ## Finds asteroids by their position.
var missile_grid := FcGrid.new()    ## Finds homing missiles by their position.

var _held_wishes: Dictionary[StringName, bool] = {}
var _ending: FcSimEvent               ## The event that ends the visit. It is emitted at the end of the step.
var _shot_radii: Dictionary[StringName, float] = {}
var _mark := FcBody.new()             ## Stands in for a target, to ask whether a gun can turn to a point.
var _has_modules := false           ## If [code]false[/code], all calls to modules are skipped.


func _init(campaign: FcCampaignDb, the_host: FcSimHost, npc_driver: FcNpcDriver = null, seed_value := 1) -> void:
	world.campaign = campaign
	world.random = FcSimRng.new(seed_value)
	rules = campaign.rules
	movers = {rules.movement: fleet}
	other_shots = campaign.all(FcRecord.WEAPON).any(func(weapon: FcWeaponRecord) -> bool: return weapon.movement != null)
	other_rocks = campaign.all(FcRecord.ASTEROID).any(func(kind: FcWorldRecords.FcAsteroid) -> bool: return kind.movement != null)
	if campaign.all(FcRecord.SHIP).any(func(ship: FcShipRecord) -> bool: return FcShipClasses.rules_of(campaign, ship).movement is FcSpaceFlight) \
			or campaign.all(FcRecord.ACTOR).any(func(one: FcActorRecord) -> bool: return one.movement is FcBodyMovement):
		hulls = FcSpaceHulls.new(campaign)
		world.has_space = true
	rules._apart_in_space = world.has_space
	rules._apart_is_plain = not rules.hull_to_hull and not world.has_space
	for said: FcWorldRecords.FcCollision in campaign.all(FcRecord.COLLISION):
		pairs.append(FcSpaceCollisionPair.new(campaign, said) if hulls else FcCollisionPair.new(campaign, said))
	host = the_host
	driver = npc_driver
	modules = FcModuleRegistry.create_sim_modules()
	_has_modules = not modules.is_empty()
	if _has_modules:
		for mod in modules:
			mod.on_attach(self)


## Ends a visit that is still running when the simulation is freed.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_visit:
		for mod in modules:
			mod.on_clear()


# ---------------------------------------------------------------- one visit

## Starts a visit to a system. It clears the previous one, places the player's ship and lets the AI
## bring in others. If the host names no ship, the visit starts without a player. The events of the
## arrival are in [member FcSimApi.world].
##
## [param from] is the system or stellar that the player comes from, and [param spot] the index of
## the landing place from which the ship takes off.
func enter_system(system: StringName, how := Arrival.PLACED, from: StringName = &"", spot := 0) -> void:
	var record: FcSystemRecord = world.campaign.find(FcRecord.SYSTEM, system)
	var hull: FcShipRecord = world.campaign.find(FcRecord.SHIP, host.ship_id())
	if not record or not hull and host.ship_id():
		world.campaign.report("simulation", "cannot enter system '%s' with ship '%s'" % [system, host.ship_id()])
		return
	var me := own_ship()
	if me and (me.pod_time >= 0.0 or me.dying > 0.0):
		me = null
	if is_visit:
		_clear_modules()
	_clear()
	world.player = -1
	world.system = record
	for id in record.stellars:
		_chart(id)
	if hull:
		_place_player(me, hull, how, from, spot)
	if how != Arrival.LAUNCHED:
		FcRocks.fill(self)            # after a take-off they drift in from the edges
	for placed in record.actors:
		spawn_actor(placed.actor, placed.faction, placed.at, placed.facing)
	is_waiting = false
	is_visit = true
	if driver:
		driver.enter_system(world, self)
	if not is_sorted:
		_sort_fleet()
	if hulls:
		hulls.arrive(system, fleet)
	sensors.arrive()
	if _has_modules:
		for mod in modules:
			mod.on_enter_system(self)


## Runs the simulation in a level built in Godot, where one unit is one meter. Call it after
## [method enter_system]. Walls stop shots, beams and sight. Every body with an [FcActorBody] takes
## part, also one that is added later. The campaign needs an actor with the movement
## [code]body[/code].
func enter_level(level: Node3D) -> void:
	if not hulls:
		world.campaign.report("simulation", "no entry of actors/ has the movement `body`, so nobody can fight in a level")
		return
	world.level = level
	solids = FcSolids.new(self, level)
	solids.fill()
	_sort_fleet()


## Places the player's ship: [param me] from the last visit, or a new one if it is
## [code]null[/code].
func _place_player(me: FcLiveShip, hull: FcShipRecord, how: FcSimulation.Arrival, from: StringName, spot: int) -> void:
	var is_new := me == null
	if is_new:
		me = FcLiveShip.new()
		me.is_own = true
	if not me.is_player:
		FcPossession.sit_in(me)
	if is_new or me.record != hull:
		_take(hull)
	me.record = hull
	me.name = host.ship_name()
	world.player = world.add_ship(me).id
	fleet.append(me)
	for bank in me.banks:
		bank.guests.clear()         # the player's escorts among them arrive beside the ship
	FcFitting.fit(self, me)
	me.begin_visit()
	me.fuel = clampf(host.fuel(), 0.0, me.max_fuel)
	if is_new:
		me.shield = me.max_shield
		me.armor = me.max_armor
	FcTravel.arrive(self, me, how, from, spot)
	if me.bomb_time < 0.0 and (me.figures.has(&"bomb") or me.figures.has(&"lethal_bomb")):
		me.bomb_time = world.random.below(100)
	if _has_modules:
		for mod in modules:
			mod.on_spawn_actor(me)


func _take(hull: FcShipRecord) -> void:
	var brought := host.figures(hull, world.campaign)
	if brought:
		figures = brought


func _clear() -> void:
	world.clear_fighters()
	actor_grid.cells.clear()
	world.shots.clear()
	world.beams.clear()
	world.rocks.clear()
	world.boxes.clear()
	world.pods.clear()
	world.aims.clear()
	world.harms.clear()
	world.events.clear()
	fleet.clear()
	movers = {rules.movement: fleet}
	is_sorted = rules.movement is not FcSpaceFlight          # a sort finds out that ships fly in space
	if world.in_space:
		world.in_space = false
		world.space_shots.clear()
		gunnery = FcGunnery.new()
	small_craft.clear()
	stellars.clear()
	wells.clear()
	fresh.clear()
	impacts.clear()
	draws.clear()
	incoming.clear()
	missiles.clear()
	space = hulls.space if hulls else null
	lent = null
	solids = null
	world.level = null
	sensors.forget()
	widest_step = 0.0
	any_fuse = false
	has_fragile_stellar = false
	_held_wishes.clear()
	_ending = null


func _clear_modules() -> void:
	is_visit = false
	for mod in modules:
		mod.on_clear()


func _chart(id: StringName) -> void:
	var record: FcStellarRecord = world.campaign.find(FcRecord.STELLAR, id)
	if not record:
		return
	var body := FcStellarBody.new()
	body.id = world.new_id()
	body.record = record
	body.appear_at(record.position, 0.0)
	var look: FcWorldRecords.FcLook = world.campaign.find(FcRecord.SPRITE, record.look)
	if look and look.frame_size.x > 0:
		body.width = look.frame_size.x
	if record.play_size > 0:
		body.width = record.play_size
	body.take_spots()
	body.strength = record.strength
	body.weapon = world.campaign.find(FcRecord.WEAPON, record.weapon)
	stellars.append(body)
	if record.gravity != 0.0:
		wells.append(body)
	has_fragile_stellar = has_fragile_stellar or record.strength > 0


## Advances the simulation by one step, 1/60 second. Does nothing while [member is_waiting] is
## [code]true[/code].
func step() -> void:
	if is_waiting:
		return
	world.step += 1
	world.events.clear()
	for ship in fleet:
		ship.remember()
	if _has_modules:
		for mod in modules:
			mod.begin_step(self)
	var me := world.player_ship() as FcLiveShip
	if me:
		_obey(me)
	if thrown_out > 0:
		FcRocks.throw_out(self, thrown_out)
		thrown_out = 0

	if world.step % 2 == 0:
		_regroup()
		if driver:
			driver.think(world, self)
	if pairs:
		FcCollisionPair.settle(self)
	for ship in fleet:
		FcCondition.update(self, ship)
	for one in world.actors:
		one.remember()
		FcCondition.update_actor(self, one)
	if driver:
		driver.steer(world, self)
	for ship in fleet:
		ship.target = ship.intent.target
	for one in world.actors:
		one.target = one.intent.target
	if _has_modules:
		for mod in modules:
			mod.pre_step(self)

	if not is_sorted:
		_sort_fleet()
	gunnery.run(self)
	if not is_sorted:
		_sort_fleet()
	for movement in movers:
		movement.move(self, movers[movement])
	if not world.actors.is_empty():
		FcActors.move(self)
	FcShots.move(self)
	if world.in_space:
		FcSpaceShots.move(self)
		hulls.go_on(world.step)
		if solids:
			solids.stop_shots(self)
	FcRocks.move(self)
	FcPods.move(self)
	for pair in pairs:
		pair.run(self)
	if world.in_space:
		FcSpaceContacts.settle(self)
		if solids:
			solids.strike(self)
	else:
		FcContacts.settle(self)
	_burn_on_deadly_bodies()
	if world.in_space:
		FcSpaceBeams.run(self)
	else:
		FcBeams.run(self)
	if _has_modules:
		for mod in modules:
			mod.post_move(self)
	FcCondition.settle(self)
	FcWaves.run(self)
	FcRocks.break_up(self)
	if driver:
		driver.react(world, self)
	if solids:
		solids.tell(self)
	_tidy()
	_cross_over()
	_finish_visit()
	if _has_modules:
		for mod in modules:
			mod.post_step(self)
	if is_waiting and world.player_actor():
		_clear_modules()
	sensors.hear()


func _obey(me: FcLiveShip) -> void:
	me.target = me.intent.target     # boarding, below, needs it at once
	if not rules.choose_guns:
		me.intent.primary_weapon = &""
	if me.dying > 0.0 or me.pod_time >= 0.0 or me.passage:
		return
	FcTravel.obey(self, me)
	if me.intent.board and is_new_wish(&"board"):
		var refusal := boarding_refusal(me)
		if refusal:
			say(refusal)
		else:
			FcBoarding.go_aboard(self, me, world.ship(me.target) as FcLiveShip)


## Does what the intent of an AI ship asks besides flying and firing: boarding, docking and entering
## gates. A movement calls it for each of its ships.
func carry_out(ship: FcLiveShip) -> void:
	if ship.is_player:
		return
	var intent := ship.intent
	if intent.board:
		if ship.target == ship.leader:
			gunnery.fly_in(self, ship)
		elif boarding_refusal(ship).is_empty():
			FcBoarding.go_aboard(self, ship, world.ship(ship.target) as FcLiveShip)
	else:
		ship.docking = 0.0
	if not ship.passage and not intent.land_at.is_empty():
		FcTravel.enter_gate(self, ship)


## Marks [member movers] as out of date if the movement of this ship requires it. Call it when a
## ship comes, leaves or is refitted.
func sort_again(ship: FcLiveShip) -> void:
	if ship.rules.movement != rules.movement or movers.size() > 1:
		is_sorted = false


## Sorts the ships by movement, and switches between combat on the plane and in 3D.
func _sort_fleet() -> void:
	var flies := solids != null and not solids.bodies.is_empty()
	movers = {rules.movement: [] as Array[FcLiveShip]}
	for ship in fleet:
		flies = flies or ship.space != null
		if not movers.has(ship.rules.movement):
			movers[ship.rules.movement] = [] as Array[FcLiveShip]
		movers[ship.rules.movement].append(ship)
	if movers.size() == 1:
		movers[rules.movement] = fleet
	is_sorted = flies or world.space_shots.is_empty()      # else it goes on in space until the last shot is gone
	if world.in_space == (flies or not is_sorted):
		return
	world.in_space = flies
	gunnery = FcSpaceGunnery.new(world) if flies else FcGunnery.new()
	if flies:
		FcSpaceShots.take_over(self)


## Updates who belongs to which group, and refits ships whose leader or faction has changed.
func _regroup() -> void:
	for ship in fleet:
		if ship.fitted_leader != ship.leader or ship.fitted_faction != ship.faction:
			refit(ship)
		else:
			FcFitting.find_group(self, ship)
	for one in world.actors:
		FcFitting.find_group(self, one)
	for body in stellars:
		body.destroyed = host.is_destroyed(body.record)


func _burn_on_deadly_bodies() -> void:
	for body in stellars:
		if not body.record.has(&"deadly") or body.destroyed:
			continue
		for ship in fleet:
			if ship.is_away() or ship.record.has(&"ignores_deadly") or ship.figures.has(&"deadly_proof") \
					or ship.position.distance_to(body.position) > body.half_width() * 0.9 + ship.girth \
					or ship.space and not ship.space.is_near(0.0, body.half_width() * 0.9 + ship.girth):
				continue
			ship.gone = true
			if ship.is_player and lent:
				ship.brain = lent.brain
			var event := world.emit(FcSimEvent.Kind.SHIP_DESTROYED, ship.position)
			event.subject = ship.id
			event.record = ship.record.final_explosion


func _tidy() -> void:
	var shots := world.shots
	var kept := 0
	for i in shots.size():
		var shot: FcLiveShot = shots[i]
		if shot.spent:
			_forget(shot)
			continue
		if kept != i:
			shots[kept] = shot
		kept += 1
	shots.resize(kept)
	if shots.is_empty():
		widest_step = 0.0
		any_fuse = false
	if world.in_space:
		for shot in fresh:
			shots.append(shot)
			widest_step = maxf(widest_step, FcSpaceShots.step_of(self, shot))
			any_fuse = any_fuse or shot.fuse > 0.0
		fresh.clear()
		FcSpaceShots.forget_spent(self)
	else:
		for shot in fresh:
			shots.append(shot)
			widest_step = maxf(widest_step, FcShots.step_of(shot))
			any_fuse = any_fuse or shot.fuse > 0.0
		fresh.clear()
	for i in range(fleet.size() - 1, -1, -1):
		if fleet[i].gone:
			remove(fleet[i])
	for i in range(world.actors.size() - 1, -1, -1):
		if world.actors[i].gone:
			remove_actor(world.actors[i])


## Moves the player and everything nearby to the other side when the player crosses the edge of the
## map. Stellars stay where they are.
func _cross_over() -> void:
	if rules.wrap_by <= 0.0:
		return
	var ship := world.player_ship()
	var me: FcActor = ship if ship else world.player_actor()
	if not me or ship and ship.jump_time >= 0.0:
		return
	var at := me.position
	var by := Vector2(-signf(at.x) if absf(at.x) > rules.wrap_at else 0.0, -signf(at.y) if absf(at.y) > rules.wrap_at else 0.0) * rules.wrap_by
	if by == Vector2.ZERO:
		return
	for all: Array in [fleet, world.actors, world.shots, world.rocks, world.boxes, world.pods]:
		for body: FcBody in all:
			if absf(body.position.x - at.x) < rules.wrap_at and absf(body.position.y - at.y) < rules.wrap_at:
				body.carry(by)
	for beam in world.beams:
		beam.from += by
		beam.to += by
	world.emit(FcSimEvent.Kind.CROSSED_OVER, at).way = by
	if _has_modules:
		for mod in modules:
			mod.on_cross_over(by)


func _forget(shot: FcLiveShot) -> void:
	if shot.weapon.has(&"one_in_flight"):
		var owner := world.actor(shot.owner)
		if owner:
			owner.in_flight[shot.weapon.id] = maxi(owner.in_flight.get(shot.weapon.id, 0) - 1, 0)


# ---------------------------------------------------------------- the end of a visit

## Ends the visit with this event after the current step.
func end_visit(kind: FcSimEvent.Kind, record: StringName) -> void:
	if not _ending:
		_ending = FcSimEvent.new(kind, world.step)
		_ending.record = record


func _finish_visit() -> void:
	var me := world.player_ship() as FcLiveShip
	if not me:
		is_waiting = world.player >= 0 and world.player_actor() == null
		return
	_held_wishes[&"jump"] = me.intent.jump
	_held_wishes[&"board"] = me.intent.board
	_held_wishes[&"eject"] = me.intent.eject
	if not _ending:
		return
	_ending.actor = me.id
	_ending.position = me.position
	world.events.append(_ending)
	var place := stellar(_ending.record) if _ending.kind == FcSimEvent.Kind.LANDED else null
	if place and place.record.gate != FcStellarRecord.Gate.NONE:
		_ending = null              # at a gate the visit goes on until an exit is chosen
		return
	is_waiting = true
	if _ending.kind != FcSimEvent.Kind.RESCUED:
		if driver:
			driver.leave_system(world, self)
		write_back()


## Passes the fuel, rounds and fighters left on the player's own ship to
## [method FcSimHost.write_back]. This happens by itself when a visit ends. Call it before you save
## the game or change outfits in flight.
func write_back() -> void:
	var me := own_ship()
	if me and me.pod_time < 0.0:
		FcFitting.write_back(self, me)


## Returns [code]true[/code] if the player's intent did not ask for this in the last step.
## [param wish] is [code]jump[/code], [code]board[/code] or [code]eject[/code].
func is_new_wish(wish: StringName) -> bool:
	return not _held_wishes.get(wish, false)


## Emits a [constant FcSimEvent.MESSAGE] with this text for the player.
func say(line: String) -> void:
	world.emit(FcSimEvent.Kind.MESSAGE).text = line


# ---------------------------------------------------------------- what AI, story and app may ask

## Returns the module with this name, or [code]null[/code] if [code]game.json[/code] does not enable it.
func get_module(mod_name: StringName) -> FcSimModule:
	if not _has_modules:
		return null
	for mod in modules:
		if mod.module_name() == mod_name:
			return mod
	return null


## Creates a ship of the type [param ship] that fights for [param faction], and returns it. [param heading]
## is in degrees, clockwise from up.
func spawn(ship: StringName, faction: StringName, where: Vector2, heading: float) -> FcShipState:
	var record: FcShipRecord = world.campaign.find(FcRecord.SHIP, ship)
	if not record:
		world.campaign.report("simulation", "there is no ship '%s' to launch" % ship)
		return null
	return spawn_record(record, faction, where, heading)


## Creates a ship from a record of your own instead of one in the campaign.
func spawn_record(record: FcShipRecord, faction: StringName, where: Vector2, heading: float) -> FcLiveShip:
	var made := FcLiveShip.new()
	made.record = record
	made.name = record.name
	made.subtitle = record.subtitle
	made.faction = faction
	var spread := clampi(record.skill_variance, 1, 50)
	made.skill = (world.random.below(2 * spread + 1) + 100 - spread) * 0.01
	var flag: FcFactionRecord = world.campaign.find(FcRecord.FACTION, faction)
	if flag:
		made.skill *= flag.skill
	world.add_ship(made)
	fleet.append(made)
	FcFitting.fit(self, made)
	made.shield = made.max_shield
	made.armor = made.max_armor
	made.fuel = made.max_fuel
	made.appear_at(where, heading)
	if record.has(&"point_defense_target"):
		small_craft.append(made)
	if _has_modules:
		for mod in modules:
			mod.on_spawn_actor(made)
	return made


## Removes a ship without an explosion.
func remove(ship: FcShipState) -> void:
	var live := ship as FcLiveShip
	world.take_out(live)
	fleet.erase(live)
	small_craft.erase(live)
	live.gone = true
	live.rigid = null
	sort_again(live)
	if _has_modules:
		for mod in modules:
			mod.on_remove_actor(live.id)


## Creates an actor from [code]actors/[/code], undamaged and fully loaded, and returns it. Returns
## [code]null[/code] if there is no such entry.
func spawn_actor(actor: StringName, faction: StringName, where: Vector2, heading: float) -> FcActor:
	var record: FcActorRecord = world.campaign.find(FcRecord.ACTOR, actor)
	if not record:
		world.campaign.report("simulation", "there is no actor '%s' to put here" % actor)
		return null
	var made := FcActor.new()
	made.record = record
	made.name = record.name
	made.faction = faction
	world.add_actor(made)
	FcFitting.fit_actor(self, made)
	made.shield = made.max_shield
	made.armor = made.max_armor
	made.appear_at(where, heading)
	if _has_modules:
		for mod in modules:
			mod.on_spawn_actor(made)
	return made


## Puts an actor back that was removed, in the state it had.
func put_back(actor: FcActor) -> void:
	actor.gone = false
	world.put_back_actor(actor)
	if _has_modules:
		for mod in modules:
			mod.on_spawn_actor(actor)


## Removes an actor without an explosion.
func remove_actor(actor: FcActor) -> void:
	world.take_out_actor(actor)
	actor.gone = true
	if solids:
		solids.leave(actor)
	if _has_modules:
		for mod in modules:
			mod.on_remove_actor(actor.id)


## Gives the player control of the ship or actor with this id. Write the input to
## [code]world.player_actor().intent[/code] from then on.
##
## The wingmen follow the player, and so does the player's own ship. What the player leaves gets its
## AI back. A ship or actor taken over keeps its faction, weapons and followers. Only the player's
## own ship can jump, land, pass gates and eject.
##
## Returns [code]false[/code] if there is no such ship or actor, or if it is disabled and not the
## player's own ship. Also if it, or what the player controls now, is breaking up, jumping, or
## inside a gate or an escape pod.
func drive(id: int) -> bool:
	return FcPossession.drive(self, id)


## Returns the player's own ship, also while the player controls another one, or [code]null[/code]
## if it is lost.
func own_ship() -> FcLiveShip:
	for ship in fleet:
		if ship.is_own:
			return ship
	return null


## Puts a ship back that was inside another one, such as in a bay, in the state it had.
func let_out(ship: FcLiveShip, where: Vector2, heading: float) -> void:
	ship.gone = false
	ship.intent.board = false
	world.put_back(ship)
	fleet.append(ship)
	sort_again(ship)
	if ship.record.has(&"point_defense_target"):
		small_craft.append(ship)
	ship.appear_at(where, heading)
	if _has_modules:
		for mod in modules:
			mod.on_spawn_actor(ship)


## Recalculates the stats and weapons of a ship. For the player's own ship, first set
## [member figures] and the ship that the host returns.
func refit(ship: FcShipState) -> void:
	if (ship as FcLiveShip).is_own and ship.record.id != host.ship_id():
		var hull: FcShipRecord = world.campaign.find(FcRecord.SHIP, host.ship_id())
		if hull:
			ship.record = hull
			_take(hull)
	FcFitting.fit(self, ship as FcLiveShip)
	if _has_modules:
		for mod in modules:
			mod.on_refit_actor(ship)


## Launches a ship from a bay. Returns [code]null[/code] if the bay is empty or the carrier cannot
## act.
func launch_fighter(carrier: FcShipState, bank: FcShipState.FcBank) -> FcShipState:
	return gunnery.launch_fighter(self, carrier as FcLiveShip, bank)


## Counts a ship as one of the launched fighters of this bay. Returns [code]false[/code] if the bay
## has none left.
func count_out(fighter: FcShipState, carrier: FcShipState, bay: StringName) -> bool:
	for bank in carrier.banks:
		if bank.weapon.id == bay and bank.rounds > 0:
			FcGunnery.count_out(self, fighter as FcLiveShip, carrier as FcLiveShip, bank)
			return true
	return false


## Puts a fighter into a matching bay from any distance. Returns [code]false[/code] if the carrier
## has none.
func dock(fighter: FcShipState, carrier: FcShipState) -> bool:
	return FcGunnery.dock(self, fighter as FcLiveShip, carrier as FcLiveShip)


## Returns where a fighter flies to dock: the mouth of the nearest bay that takes it. Returns the
## middle of the ship if it has no marked bay, or if the fighter has tried for too long.
func berth(fighter: FcShipState, carrier: FcShipState) -> Vector2:
	var mouth := gunnery.berth(fighter as FcLiveShip, carrier as FcLiveShip)
	return mouth if mouth.is_finite() and carrier.jump_time < 0.0 and (fighter as FcLiveShip).docking <= FcGunnery.PATIENCE else carrier.position


## Returns [code]true[/code] if a bay of this carrier takes ships of this type and has room.
func has_room_for(ship: FcShipState, carrier: FcShipState) -> bool:
	return FcGunnery.bay_for(ship as FcLiveShip, carrier as FcLiveShip) != null


## Returns the heading, in degrees, that leads [param target] with this weapon.
func aim(ship: FcActor, weapon: FcWeaponRecord, target: FcBody) -> float:
	return FcGunnery.lead(ship.position, ship.velocity, weapon, target)


## Returns [code]true[/code] if the weapon can fire now: it is loaded and allowed to fire, and its
## target is in its arc. With [param anywhere], the target does not matter.
func can_fire(ship: FcActor, bank: FcActor.FcBank, anywhere := false) -> bool:
	var soon := FcCampaignRules.TICKS_PER_STEP if rules.whole_turns or bank.weapon.has(&"secondary") else 0.0
	return bank.wait <= soon + FcGunnery.NO_TIME and ship.trigger_wait <= soon and ship.is_able() and FcGunnery.is_ready(self, ship, bank) \
			and (anywhere or not is_nan(gunnery.line_of_fire(self, ship, bank)))


## Returns [code]true[/code] if a turret of this bank can turn to [param point] from the ship's
## current heading, at any distance.
func bears(ship: FcActor, bank: FcActor.FcBank, point: Vector2) -> bool:
	_mark.position = point
	return gunnery.bears(rules, ship, bank, _mark)


## Starts a jump in the direction [param bearing], in degrees. Does nothing if the ship is disabled,
## breaking up or already jumping.
func start_jump(ship: FcShipState, bearing: float) -> void:
	FcTravel.begin_jump(self, ship as FcLiveShip, bearing)


## Damages a ship or actor, together with the other hits of this step. [param by] is the id of the
## attacker, or -1.
func damage(ship: FcActor, mass: float, energy: float, by: int) -> void:
	var hit := FcImpact.new()
	hit.ship = ship
	hit.mass = mass
	hit.energy = energy
	hit.by = by
	hit.where = ship.position
	impacts.append(hit)


## Sets the shield, armor and fuel of a ship to random shares, as for a fighter in which the player
## escapes. The shares lie between the rules [member FcCampaignRules.lifeboat_least] and
## [member FcCampaignRules.lifeboat_most].
func hurry_out(ship: FcShipState) -> void:
	FcCondition.hurry_out(self, ship as FcLiveShip)


## Makes a ship that was created at a gate or wormhole come out of it, at the speed it was given.
func come_out(ship: FcShipState, gate: StringName) -> void:
	FcTravel.come_out(self, ship as FcLiveShip, stellar(gate))


## Sends the player's own ship through a gate or wormhole. Call it when the ship is close to the
## gate, right after [method step], so that the view sees the gate open.
## [constant FcSimEvent.GATE_PASSED] ends the visit once it is through. Returns [code]false[/code]
## if gates take no time, see the rule [member FcCampaignRules.gate_pace], if the ship is already in
## a gate, or if the player controls something else.
func go_through(gate: StringName) -> bool:
	var me := world.player_ship() as FcLiveShip
	return me != null and me.is_own and not me.passage and FcTravel.go_in(self, me, stellar(gate))


## Returns [code]true[/code] if others cannot see the ship because it is cloaked or still inside a
## gate.
func hidden(ship: FcActor) -> bool:
	return ship.hidden


## Returns the length of a ship in units. Contact, spacing and boarding use it.
func hull_size(ship: FcActor) -> float:
	return ship.width


## Returns why the player cannot land on this stellar now, or an empty string.
func landing_refusal(stellar_id: StringName) -> String:
	var me := world.player_ship() as FcLiveShip
	return FcTravel.landing_refusal(self, me, stellar_id) if me and me.is_own else NOT_OWN


## Returns why the player cannot land anywhere now, or an empty string. Distance and speed are not
## checked.
func cannot_land() -> String:
	var me := world.player_ship() as FcLiveShip
	return FcTravel.cannot_land(me) if me and me.is_own else NOT_OWN


## Returns how many systems of the route the current jump covers, or 0 if the ship is not jumping.
func hops_under_way() -> int:
	var me := world.player_ship() as FcLiveShip
	return me.jump_hops if me and me.jump_time >= 0.0 and not is_waiting else 0


## Returns why the player cannot jump now, or an empty string.
func jump_refusal() -> String:
	var me := world.player_ship() as FcLiveShip
	return FcTravel.jump_refusal(self, me) if me and me.is_own else NOT_OWN


## Returns how far from the middle of the system the player must be to jump, in units.
func jump_edge() -> float:
	var me := world.player_ship() as FcLiveShip
	return FcTravel.jump_edge(self, me) if me else 0.0


## Returns the player's speed as a share of the highest speed for landing. Above 1, the ship is too
## fast.
func landing_pace() -> float:
	var me := world.player_ship() as FcLiveShip
	return FcTravel.landing_pace(me) if me else 0.0


## Returns all landing places of a stellar.
func landing_spots(stellar_id: StringName) -> Array[FcStellarBody.FcSpot]:
	var body := stellar(stellar_id)
	if body:
		return body.spots
	return []


## Returns the landing place of a stellar that is nearest to [param from], or [code]null[/code].
func landing_spot(stellar_id: StringName, from: Vector2) -> FcStellarBody.FcSpot:
	var body := stellar(stellar_id)
	return body.nearest_spot(from) if body else null


## Returns the position of the landing place that is nearest to [param from].
func landing_point(stellar_id: StringName, from: Vector2) -> Vector2:
	var spot := landing_spot(stellar_id, from)
	return spot.at if spot else from


## Returns why this ship cannot board its target now, or an empty string.
func boarding_refusal(ship: FcShipState) -> String:
	return FcBoarding.refusal(self, ship as FcLiveShip, world.ship(ship.target) as FcLiveShip)


# ---------------------------------------------------------------- shared by the files in sim/

## Returns the planet, station or gate with this id in the current system, or [code]null[/code].
func stellar(id: StringName) -> FcStellarBody:
	for body in stellars:
		if body.record.id == id:
			return body
	return null


## Returns [code]true[/code] if the point defense of this ship may have something to shoot at.
func has_threat(ship: FcActor) -> bool:
	return incoming.has(ship.id) or incoming.has(ship.leader) or not small_craft.is_empty()


## Returns the middle of what the player sees, on the plane.
func view_centre() -> Vector2:
	var me := world.player_actor()
	return me.position if me else Vector2.ZERO


## Returns how close a shot of this weapon must come to hit.
func shot_radius(weapon: FcWeaponRecord) -> float:
	if not _shot_radii.has(weapon.id):
		var look: FcWorldRecords.FcLook = world.campaign.find(FcRecord.SPRITE, weapon.look)
		_shot_radii[weapon.id] = clampf(look.frame_size.x * 0.25, 1.0, 40.0) if look and look.frame_size.x > 0 else 2.0
	return _shot_radii[weapon.id]


## Returns the tons the player can still take aboard.
func free_hold() -> int:
	if hold_room.is_valid():
		return hold_room.call()
	var me := own_ship()
	var room: int = (me.record as FcShipRecord).cargo + figures.cargo if me else 0
	var hold := host.cargo()
	for good in hold:
		room -= hold[good]
	return room


## Returns [code]true[/code] if the scanner of the ship with the id [param watcher] shows the
## cloaked [param other]. It reaches 200 units.
func sees_through_cloak(watcher: int, other: FcActor) -> bool:
	var ship := world.ship(watcher) as FcLiveShip
	if not ship:
		return false
	var gap := (other.position - ship.position).abs()
	return ship.figures.cloak_scanner.has(&"screen") and maxf(gap.x, gap.y) <= 200.0


## Returns [code]true[/code] if the ship with the id [param shooter], or its leader, wants to board
## [param target] and must not destroy it.
func wants_prize(shooter: int, target: FcActor) -> bool:
	var ship := world.ship(shooter)
	if not ship or ship.is_player:
		return false
	var leader := world.ship(ship.leader)
	return (ship.intent.board and ship.target == target.id) \
			or (leader != null and not leader.is_player and leader.intent.board and leader.target == target.id)


## Returns [code]true[/code] if this is the player or one of the player's group.
func is_players_doing(culprit: int) -> bool:
	var one := world.actor(culprit)
	return one != null and (one.id == world.player or one.leader == world.player)


## Emits a [constant FcSimEvent.CRIME] if the player's group did this to a ship. Whether it has
## consequences is up to your game.
func report_crime(culprit: int, victim: FcLiveShip, act: String) -> void:
	if not is_players_doing(culprit) or victim.player_side or victim.is_derelict \
			or victim.is_objective or not victim.garrison_of.is_empty():
		return
	var event := world.emit(FcSimEvent.Kind.CRIME, victim.position)
	event.actor = culprit
	event.subject = victim.id
	event.record = victim.faction
	event.text = act


## Raises the player's combat rating for a kill, if the player's group did it.
func credit_kill(culprit: int, victim: FcLiveShip) -> void:
	if not is_players_doing(culprit) or victim.player_side or victim.is_derelict or not victim.garrison_of.is_empty():
		return
	var gain: int = victim.record.crew if rules.rating_from_crew else maxi(floori(victim.record.strength / 5.0), 1)
	host.add_rating(gain, 31999 if rules.rating_from_crew else 10000000)


## Lets the guns of a stellar fire that wait for an attack, once the player's group has hit one of
## its defenders.
func provoke(culprit: int, victim: FcActor) -> void:
	if victim.garrison_of.is_empty():
		return
	var one := world.actor(culprit)
	var body := stellar(victim.garrison_of)
	if body and one and one.player_side:
		body.provoked = true


## Damages a planet or station that can be destroyed. [param by] is the id of the attacker, or -1.
func hurt_stellar(body: FcStellarBody, harm: float, by: int) -> void:
	body.provoked = true
	body.strength -= harm
	world.harms[body.record.id] = clampf(1.0 - body.strength / maxf(body.record.strength, 1.0), 0.0, 1.0)
	if body.strength >= 0.0:
		return
	body.destroyed = true
	var event := world.emit(FcSimEvent.Kind.STELLAR_DESTROYED, body.position)
	event.actor = by
	event.record = body.record.id


## Removes the outfit of a bomb that has gone off. If it was [param lethal], shows its last message
## instead.
func use_up_bomb(lethal: bool) -> void:
	var aboard := host.outfits()
	for id: StringName in aboard.keys():
		var outfit: FcOutfitRecord = world.campaign.find(FcRecord.OUTFIT, id)
		if not outfit:
			continue
		for effect in outfit.effects:
			if lethal and effect.type == &"lethal_bomb":
				var words: FcWorldRecords.FcText = world.campaign.find(FcRecord.TEXT, effect.target)
				if words:
					say(words.body)
			elif not lethal and effect.type == &"bomb":
				aboard.erase(id)
	if not lethal:
		figures.switches.erase(&"bomb")
