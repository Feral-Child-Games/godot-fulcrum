class_name FcCondition
extends Object
## Damage and recovery of ships and other actors: hits, disabling, repair, cloaks, destruction and
## escape pods.

const STEP := FcCampaignRules.TICKS_PER_STEP
## Turns of the game loop left before a ship explodes when an automatic pod ejects.
const POD_LEFT := 30.0
## Top speed in units per tick of a pod that the campaign does not describe.
const POD_SPEED := 3.0


# ---------------------------------------------------------------- each step, before firing

## Updates the condition of a ship. Called in every step before weapons fire.
static func update(sim: FcSimulation, ship: FcLiveShip) -> void:
	if ship.pod_time > 0.0:
		ship.pod_time -= STEP
		if ship.pod_time <= 0.0:
			sim.end_visit(FcSimEvent.Kind.RESCUED, ship.record.id)
		return
	if ship.is_player and ship.intent.eject and sim.is_new_wish(&"eject"):
		if not ship.disabled and ship.dying <= 0.0 and not sim.rules.eject_when_whole:
			sim.say("Your ship still works.")
		elif not eject(sim, ship):
			sim.say("You have no escape pod.")
	if ship.dying > 0.0:
		var before := ship.dying
		ship.dying -= STEP
		if ship.is_player and ship.figures.has(&"auto_eject"):
			var left := maxf(ship.record.death_delay * 0.5, POD_LEFT * sim.rules.loop_ticks)
			if before > left and ship.dying <= left:
				eject(sim, ship)
		FcPods.leave(sim, ship, before)
		if ship.cloak > 0.0:
			ship.cloak_way = -2
			_fade(ship)
		if ship.dying <= 0.0:
			_explode(sim, ship, FcSimEvent.Kind.SHIP_DESTROYED)
		return
	ship.armor_pause = maxf(ship.armor_pause - STEP, 0.0)
	if ship.disabled:
		if ship.figures.has(&"repair") and ship.armor_pause <= 0.0 and sim.world.random.over_time(ship.rules.repair_chance, STEP):
			mend(ship)
	if ship.is_player and ship.bomb_time >= 0.0:
		_burn_fuse(sim, ship)
	var is_covered := ship.leader >= 0 and ship.intent.in_formation and _covers(sim.world.ship(ship.leader) as FcLiveShip)
	if ship.figures.has_cloak or ship.cloak > 0.0 or is_covered:
		_veil(ship, is_covered)


## Updates the condition of an actor that is not a ship: it breaks up, or its shield and armor
## regenerate.
static func update_actor(sim: FcSimulation, one: FcActor) -> void:
	if one.dying > 0.0:
		one.dying -= STEP
		if one.dying <= 0.0:
			_explode(sim, one, FcSimEvent.Kind.ACTOR_DESTROYED)
	elif not one.disabled:
		if one.shield < one.max_shield:
			one.shield = minf(one.shield + one.shield_regen * STEP, one.max_shield)
		if one.armor < one.max_armor:
			one.armor = minf(one.armor + one.armor_regen * STEP, one.max_armor)


## Repairs a disabled ship just enough to fly.
static func mend(ship: FcLiveShip) -> void:
	ship.armor = minf(ship.disable_line() + 1.0, ship.max_armor)
	ship.crippled = false


## Returns [code]true[/code] if the cloak of a leader also hides ships in its formation.
static func _covers(lead: FcLiveShip) -> bool:
	return lead != null and lead.hidden and lead.figures.cloak.has(&"covers_formation")


## Updates the cloak of a ship. Once a ship begins to fade, it goes on until it is hidden, or visible
## again. Changes of [member FcIntent.cloak] in between are ignored.
static func _veil(ship: FcLiveShip, is_covered: bool) -> void:
	var intent := ship.intent
	var figures := ship.figures
	var holds := _can_hide(ship, is_covered)
	if ship.is_player:
		if intent.cloak != ship.is_cloaking():
			if ship.cloak > 0.0 or ship.cloak_way > 0:
				uncloak(ship)
			elif holds:
				_cloak(ship)
	elif (is_covered or intent.cloak and figures.has_cloak) and not ship.disabled and (figures.cloak_shield <= 0.0 or ship.shield > 0.0):
		_cloak(ship)
	else:
		uncloak(ship)
	if _is_veiled(ship):
		if not holds:
			uncloak(ship)
		# Only the player's cloak uses fuel; and what it takes of the shield in a second it takes only while there is as much.
		if ship.is_player:
			ship.fuel = maxf(ship.fuel - figures.cloak_fuel * STEP, 0.0)
		if ship.is_player and figures.cloak.has(&"drops_shield"):
			ship.shield = minf(ship.shield, 0.0)
		elif not ship.rules.cloak_needs_fuel or ship.shield >= figures.cloak_shield * FcCampaignRules.TICKS_PER_SECOND:
			ship.shield = maxf(ship.shield - figures.cloak_shield * STEP, minf(ship.shield, 0.0))
	_fade(ship)
	if ship.is_player:
		intent.cloak = ship.is_cloaking()


## Returns [code]true[/code] if the ship can start or keep up a cloak.
static func _can_hide(ship: FcLiveShip, is_covered: bool) -> bool:
	var figures := ship.figures
	if ship.disabled or not (figures.has_cloak or is_covered) \
			or ship.is_player and ship.jump_time >= 0.0 and not ship.record.has(&"cloaks_jumping"):
		return false
	if ship.rules.cloak_needs_fuel:
		return ship.fuel > 0.0
	return (figures.cloak_fuel <= 0.0 or ship.fuel > 0.0) and (figures.cloak_shield <= 0.0 or ship.shield > 0.0)


## Returns [code]true[/code] if the ship has faded enough to be hidden.
static func _is_veiled(ship: FcLiveShip) -> bool:
	return ship.cloak > (ship.rules.cloak_shows if ship.cloak_way < 0 else ship.rules.cloak_hides)


static func _cloak(ship: FcLiveShip) -> void:
	if _is_veiled(ship):
		return
	ship.cloak_way = 1 if ship.cloak <= 0.0 else maxi(ship.cloak_way, 0)
	if ship.figures.cloak.has(&"drops_shield"):
		ship.shield = minf(ship.shield, 0.0)


## Makes a hidden ship reappear.
static func uncloak(ship: FcLiveShip) -> void:
	if _is_veiled(ship):
		ship.cloak_way = -1


static func _fade(ship: FcLiveShip) -> void:
	var rules := ship.rules
	if ship.cloak_way != 0:
		var is_quick := ship.record.has(&"quick_fade") or ship.figures.cloak.has(&"quick_fade")
		ship.cloak = clampf(ship.cloak + ship.cloak_way * rules.cloak_fades * (2.0 if is_quick else 1.0) * STEP, 0.0, 1.0)
		if ship.cloak == (1.0 if ship.cloak_way > 0 else 0.0):
			ship.cloak_way = 0
	elif ship.cloak < 1.0:
		ship.cloak = maxf(ship.cloak - rules.cloak_slips * STEP, 0.0)
	ship.hidden = _is_veiled(ship)


## Counts down a bomb in the player's ship and sets it off.
static func _burn_fuse(sim: FcSimulation, ship: FcLiveShip) -> void:
	ship.bomb_time += STEP
	if ship.bomb_time <= sim.rules.bomb_ticks:
		return
	ship.bomb_time = -1.0
	var lethal := ship.figures.has(&"lethal_bomb")
	ship.no_pod = lethal
	sim.use_up_bomb(lethal)
	var hit := FcImpact.new()
	hit.ship = ship
	hit.pierces = true
	hit.kills = lethal
	hit.gentle = not lethal         # that leaves it a little more than the armor at which it stops working
	hit.mass = ship.max_armor * 10.0
	hit.where = ship.position
	sim.impacts.append(hit)


# ---------------------------------------------------------------- each step, after flying

## Restores the fuel, shield and armor of a ship and reduces its ionization. Called in every step
## after it has moved.
static func recover(ship: FcLiveShip) -> void:
	if ship.dying > 0.0:
		return
	if ship.ion > 0.0:
		ship.ion = maxf(ship.ion - (ship.record.ion_decay + ship.figures.ion_decay) * STEP, 0.0)
	var fuel := ship.figures.fuel_scoop
	if ship.record.fuel_regen > 0.0 and (not ship.is_player or ship.record.has(&"player_fuel_regen")):
		fuel += ship.record.fuel_regen
	if fuel != 0.0:
		ship.fuel = clampf(ship.fuel + fuel * STEP, 0.0, maxf(ship.max_fuel, 0.0))
	if ship.disabled:
		return
	if ship.shield < ship.max_shield and not (ship.is_player and ship.hidden and ship.figures.cloak.has(&"drops_shield")):
		ship.shield = minf(ship.shield + ship.shield_regen * STEP, ship.max_shield)
	if ship.armor < ship.max_armor and ship.armor_pause <= 0.0:
		ship.armor = minf(ship.armor + ship.armor_regen * STEP, ship.max_armor)


# ---------------------------------------------------------------- damage

## Applies all hits of this step in the order in which they were found, then disables and destroys
## ships. Two ships can destroy each other.
static func settle(sim: FcSimulation) -> void:
	for hit in sim.impacts:
		if hit.ship.can_be_struck():
			_take(sim, hit)
	sim.impacts.clear()              # a wreck that goes off below hurts others next step
	var players_too := sim.rules.player_can_be_disabled
	for ship in sim.fleet:
		if ship.dying > 0.0 or ship.gone:
			continue
		if ship.armor <= 0.0:
			_break_up(sim, ship)
			continue
		if ship.crippled and ship.armor > maxf(ship.disable_line(), 1.0):
			ship.crippled = false
		ship.disabled = ship.lies_still(players_too)
		if ship.is_player and not ship.disabled:
			ship.boarded = false        # it can be boarded again
		if ship.disabled != ship.was_disabled:
			_change(sim, ship)
	for one in sim.world.actors:
		if one.dying > 0.0 or one.gone:
			continue
		if one.armor <= 0.0:
			_go_down(sim, one, FcSimEvent.Kind.ACTOR_BREAKING_UP, FcSimEvent.Kind.ACTOR_DESTROYED, one.record.death_delay)
			continue
		if one.crippled and one.armor > maxf(one.disable_line(), 1.0):
			one.crippled = false
		one.disabled = one.crippled or one.armor < one.disable_line()


static func _take(sim: FcSimulation, hit: FcImpact) -> void:
	var ship := hit.ship
	var weapon := hit.weapon
	var by := hit.by
	if weapon and weapon.harm_by_rank:
		var share := FcWeaponRecord.share(weapon.harm_by_rank, ship.rank)
		hit.mass *= share
		hit.energy *= share
	var is_direct := weapon != null and not hit.by_blast and maxf(hit.mass, hit.energy) > 0.0
	var shield_was := ship.shield
	var armor_was := ship.armor
	var is_through := false
	if ship.cannot_be_hurt:
		hit.mass = 0.0
		hit.energy = 0.0
		hit.ion = 0.0
	else:
		is_through = ship.rules.damage.take(ship, hit)
	if hit.gentle or hit.spares or hit.kills:
		_limit(ship, hit, armor_was)
	if by >= 0 and hit.mass + hit.energy > 0.0:
		ship.hit_by = by
	ship.struck(hit, is_direct)
	if hit.push != 0.0:
		var way := ship.position - (hit.from if hit.from.is_finite() else hit.where)
		ship.blown(way if way != Vector2.ZERO else Vector2.UP, hit.push)
	if by >= 0:
		sim.provoke(by, ship)

	var on_armor := ship.armor < armor_was or (shield_was <= 0.0 and is_through)
	var event := sim.world.emit(FcSimEvent.Kind.ARMOR_HIT if on_armor else FcSimEvent.Kind.SHIELD_HIT, hit.where)
	event.actor = by
	event.subject = ship.id
	event.record = weapon.id if weapon else &""
	event.way = hit.way
	event.rise = hit.rise
	event.direct = is_direct
	event.aimed = hit.aimed
	event.amount = armor_was - ship.armor if on_armor else shield_was - ship.shield


## Applies the limits of a hit: some cannot disable or destroy a ship, and some always destroy it.
static func _limit(ship: FcActor, hit: FcImpact, armor_was: float) -> void:
	if hit.kills:
		ship.armor = minf(ship.armor, 0.0)
		return
	var line := ship.disable_line()
	if hit.gentle and ship.armor < line and armor_was >= line:
		ship.armor = minf(line + 1.0, armor_was)
	elif hit.gentle and ship.armor <= 0.0:
		ship.armor = minf(armor_was, 1.0)
	elif hit.spares and ship.armor < 1.0:
		ship.armor = minf(armor_was, 1.0)
		ship.crippled = true


static func _change(sim: FcSimulation, ship: FcLiveShip) -> void:
	ship.was_disabled = ship.disabled
	var event := sim.world.emit(FcSimEvent.Kind.SHIP_DISABLED if ship.disabled else FcSimEvent.Kind.SHIP_REPAIRED, ship.position)
	event.subject = ship.id
	if not ship.disabled:
		return
	event.actor = ship.hit_by
	if ship.is_player:
		ship.armor_pause = ship.rules.armor_pause
	sim.report_crime(ship.hit_by, ship, "disable")


# ---------------------------------------------------------------- death

static func _break_up(sim: FcSimulation, ship: FcLiveShip) -> void:
	if not ship.was_disabled:
		sim.report_crime(ship.hit_by, ship, "disable")   # it passed through disabled on the way
	sim.report_crime(ship.hit_by, ship, "kill")
	sim.credit_kill(ship.hit_by, ship)
	ship.jump_time = -1.0
	ship.jump_braking = false
	ship.burning = false
	_go_down(sim, ship, FcSimEvent.Kind.SHIP_BREAKING_UP, FcSimEvent.Kind.SHIP_DESTROYED,
			ship.record.death_delay * (sim.rules.player_death if ship.is_player else 1.0))


static func _go_down(sim: FcSimulation, ship: FcActor, breaks: FcSimEvent.Kind, ends: FcSimEvent.Kind, delay: float) -> void:
	ship.disabled = false
	var event := sim.world.emit(breaks, ship.position)
	event.actor = ship.hit_by
	event.subject = ship.id
	event.record = ship.record.break_up_explosion
	ship.dying = delay
	if delay <= 1.0:
		ship.dying = STEP
		_explode(sim, ship, ends)


static func _explode(sim: FcSimulation, ship: FcActor, ends: FcSimEvent.Kind) -> void:
	ship.gone = true
	if ship.is_player and sim.lent:
		ship.brain = sim.lent.brain         # who hears of its end asks whose it was
	var event := sim.world.emit(ends, ship.position)
	event.actor = ship.hit_by
	event.subject = ship.id
	event.record = ship.record.final_explosion
	FcWaves.rise(sim, ship)


## Lets the player leave the ship, in a fighter from its bay if one has the tag
## [code]escape_ship[/code], or else in an escape pod. AI ships that attacked the old ship keep
## attacking it. Returns [code]false[/code] if there is neither, or if the player controls a ship
## other than the player's own.
static func eject(sim: FcSimulation, ship: FcLiveShip) -> bool:
	if not ship.is_own:
		return false
	var fighter := _lifeboat(sim, ship)
	var pod := fighter if fighter else _pod(sim, ship)
	if not pod or ship.no_pod:
		return false
	var made := sim.spawn_record(pod, &"", ship.position, ship.heading)
	ship.is_own = false
	ship.is_player = false
	ship.player_side = false
	ship.boarded = true
	made.is_own = true
	made.is_player = true
	made.name = ship.name
	sim.world.player = made.id
	made.velocity = made.nose() * maxf(made.record.top_speed, 1.0)
	FcInSpace.lift(made, FcInSpace.height_of(ship))
	if fighter:
		for other in sim.fleet:
			if other.leader == ship.id:
				other.leader = made.id
	else:
		made.figures = FcOutfitFigures.new()
		made.group = made.id
		made.player_side = true
		made.pod_time = sim.rules.pod_ticks
	if ship.dying <= 0.0 and not ship.disabled:
		ship.hit_by = -1
		ship.armor = 0.0
	var event := sim.world.emit(FcSimEvent.Kind.EJECTED, ship.position)
	event.actor = ship.id
	event.subject = made.id
	event.record = fighter.id if fighter else &""
	return true


## Returns the type of fighter in which the player can escape, or [code]null[/code]. Only the first
## bay with such a type counts, even if it is empty.
static func _lifeboat(sim: FcSimulation, ship: FcLiveShip) -> FcShipRecord:
	var bay: FcWeaponRecord
	var found: FcShipRecord
	for bank in ship.banks:
		if bank.weapon.guidance == FcWeaponRecord.Guidance.BAY and (not bay or String(bank.weapon.id).naturalnocasecmp_to(bay.id) < 0):
			var fighter: FcShipRecord = sim.world.campaign.find(FcRecord.SHIP, bank.weapon.carried_ship)
			if fighter and fighter.has(&"escape_ship"):
				bay = bank.weapon
				found = fighter
	return found


## Sets the shield, armor and fuel of a fighter in which the player escapes, at random between
## [member FcCampaignRules.lifeboat_least] and [member FcCampaignRules.lifeboat_most].
static func hurry_out(sim: FcSimulation, ship: FcLiveShip) -> void:
	var rules := sim.rules
	var parts: Array[float] = []
	for i in 3:
		parts.append((rules.lifeboat_least + sim.world.random.below(maxi(rules.lifeboat_most - rules.lifeboat_least, 0) + 1)) / 100.0)
	ship.shield = minf(ship.record.shield * parts[0], ship.max_shield)
	ship.armor = minf(ship.record.armor * parts[1], ship.max_armor)
	ship.fuel = minf(ship.record.fuel * parts[2], ship.max_fuel)


## Returns the type of ship used as the escape pod, or [code]null[/code] if the ship has none.
static func _pod(sim: FcSimulation, ship: FcLiveShip) -> FcShipRecord:
	if not ship.figures.has(&"escape_pod"):
		return null
	var pod: FcShipRecord = sim.world.campaign.find(FcRecord.SHIP, sim.rules.escape_pod_ship)
	if pod:
		return pod
	# A campaign need not describe its pod. It then looks like the ship it left.
	pod = FcShipRecord.new(FcRecord.SHIP, &"escape_pod")
	pod.name = "Escape Pod"
	pod.look = ship.record.look
	pod.model = ship.record.model
	pod.length = ship.record.length
	pod.mass = ship.record.mass
	pod.armor = 10.0
	pod.top_speed = POD_SPEED
	FcShipClasses.settle_one(sim.world.campaign, pod, FcShipClasses.of(sim.world.campaign, pod))
	return pod
