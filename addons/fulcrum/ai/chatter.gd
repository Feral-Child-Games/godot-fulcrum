class_name FcChatter
extends Object
## What the player's escorts say when they get an order, choose a target or destroy one. Emits
## [constant FcSimEvent.SPOKE]; [FcSoundDesk] chooses the sound.

const CALLS := 3                    ## An escort that chooses a target itself says so one time in this many.


## Lets one of the escorts in [param told] answer an order, at the next call of [method pass_on]. If
## [param mark] is not [code]null[/code], the order was to attack it.
static func answer(told: Array[FcShipState], mark: FcActor, s: FcSituation) -> void:
	var speaker: FcShipState = null
	for ship in told:
		if not ship.record.has(&"never_speaks") and (not speaker or s.random.below(2) == 0):
			speaker = ship
	if speaker:
		s.answers = speaker
		s.answer = "target" if mark else "order"


## Emits the answer that is waiting in [member FcSituation.answers]. Called once per tick.
static func pass_on(s: FcSituation) -> void:
	if s.answers and s.alive(s.answers.id):
		_speak(s.answers, s.answer, s)
	s.answers = null


## Lets a fighter or medium ship of the player announce a target that it has chosen itself, not
## every time. See [constant CALLS].
static func call_out(ship: FcShipState, s: FcSituation) -> void:
	if ship.leader == s.world.player and ship.record.role < FcShipRecord.Role.WARSHIP and not ship.record.has(&"never_speaks") \
			and s.random.below(CALLS) == 0:
		_speak(ship, "target", s)


## Lets the player's escorts that were fighting the ship or actor with the id [param lost] report
## that it is destroyed.
static func cheer(lost: int, s: FcSituation) -> void:
	for id in s.world.ships:
		var ship := s.world.ships[id]
		var brain := s.brain_of(ship)
		if brain and ship.leader == s.world.player and brain.state == FcBrain.State.ATTACK and brain.target == lost \
				and brain.behaviour >= FcBrain.Behaviour.WARSHIP and not ship.record.has(&"never_speaks"):
			_speak(ship, "victory", s)


static func _speak(ship: FcShipState, what: String, s: FcSituation) -> void:
	var event := s.world.emit(FcSimEvent.Kind.SPOKE, ship.position)
	event.actor = ship.id
	event.text = what
