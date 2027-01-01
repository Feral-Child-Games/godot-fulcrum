class_name FcCloaking
extends Object
## Decides when an AI ship cloaks, by tags of the ship such as [code]cloaks_fleeing[/code].
## [FcCondition] runs the cloak itself.

const S := FcBrain.State            ## Short for [enum FcBrain.State].


## Sets [member FcBrain.hides]. Called once per tick for a ship that has a cloak.
static func decide(ship: FcShipState, brain: FcBrain, s: FcSituation) -> void:
	if brain.ducks:                 # cloaks for one decision; after that its tags decide again
		brain.ducks = false
		brain.hides = true
	elif brain.hold <= 0.0 and brain.state not in [S.WAIT, S.COAST]:    # a waiting ship stays as it is
		brain.hides = _wants(ship, brain, s)


static func _wants(ship: FcShipState, brain: FcBrain, s: FcSituation) -> bool:
	var hull := ship.record
	var is_drilling := ship.intent.drift.is_finite()
	match brain.state:
		S.RETREAT:
			if hull.has(&"cloaks_fleeing"):
				return true
		S.MINE:
			if hull.has(&"cloaks_fleeing") and brain.rock and not is_drilling \
					or hull.has(&"cloaks_until_close") and s.sim.hidden(ship) and not is_drilling:
				return true
		S.ARRIVE, S.FOLLOW_JUMP:
			if hull.has(&"cloaks_jumping"):
				return true
		S.TRAVEL, S.PARK, S.GATE_IN, S.SCAN, S.STATION:
			var leader := s.alive(ship.leader) if brain.state == S.STATION else null
			if hull.has(&"cloaks_idle") or leader and s.sim.hidden(leader):
				return true
		S.IDLE:
			if hull.has(&"cloaks_docking"):
				return true
		S.ATTACK:                   # only until it has shown itself
			var target := s.alive(brain.target)
			if target and hull.has(&"cloaks_until_close") and s.sim.hidden(ship) and not s.presses(ship, brain) \
					and FcManeuvers._box(ship, target.position) > s.campaign.rules.close_fight:
				return true
	var rules := s.campaign.rules    # a wait has a turn of the loop more than its weapon says: FcGunnery._load
	return hull.has(&"cloaks_reloading") and ship.banks.any(func(bank: FcShipState.FcBank) -> bool:
			return bank.count > 0 and bank.wait > rules.wait_of(bank.weapon.reload) + rules.loop_ticks)


## Called when a ship is hit by one that it was not fighting. If it is tagged
## [code]cloaks_when_attacked[/code], it cloaks, and its weapons that fire in bursts reload.
static func duck(ship: FcShipState, brain: FcBrain) -> void:
	if not ship.record.has(&"cloaks_when_attacked"):
		return
	brain.ducks = true
	for bank in ship.banks:
		if bank.weapon.burst_count > 0 and bank.weapon.burst_reload > 0.0:
			bank.volleys = 0
			bank.wait = bank.weapon.burst_reload
