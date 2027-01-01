class_name FcDrive
extends RefCounted
## Draws the engines of a ship and the trail they leave. The [FcExhaustRecord] of the ship decides
## how they look.

const N := FcExhaustRecord.Nature   ## Short for [enum FcExhaustRecord.Nature].
const TICKS := FcCampaignRules.TICKS_PER_SECOND ## Ticks in one second.
## Seconds between two pieces of a trail, for the smallest (x) and the largest ship (y).
const LAY := Vector2(0.06, 0.13)
## Number of waves in the wake of a [code]wash[/code] for each wave that leaves the engine.
const WAKES := 3.5
const HIDDEN := 0.6                 ## How far a ship must be cloaked, from 0 to 1, for its engines to be invisible.
const DIES := {N.WASH: 5.0, N.AURA: 2.5} ## How fast these kinds fade when the engines stop, per second.
const FIRE_DIES := 22.0             ## How fast all other kinds fade.
## Strength of the light of each kind of engine.
const LIGHT := {N.FLAME: 1.0, N.TORCH: 1.5, N.ION: 0.8, N.WASH: 1.1, N.AURA: 1.3, N.NONE: 0.0}
const SOOT := Color("#5A4C44")      ## Color of the smoke that a [code]flame[/code] or [code]torch[/code] leaves.


## The trail of one engine, or of several close together.
class FcTrail:
	var at := Vector3.ZERO          ## Where it starts on the ship.
	var wide := 1.0                 ## Half its width there, in units.
	var look: FcExhaustRecord
	var last := Vector3.INF         ## Where its last piece ended, or [constant Vector3.INF] for a new trail.
	# These never change for a ship.
	var lasts := 1.0                ## Seconds for which it can be seen.
	var sizes := Vector2.ONE        ## Half its width at the start (x) and at the end (y), in units.
	## Its color. For a [code]wash[/code], the alpha is a tenth of the waves per second.
	var tone := Color.WHITE


## How strongly the engines burn, from 0 to 1, as drawn. It follows the ship with a short delay.
var power := 0.0
var burner := 0.0                   ## The same for the afterburner.
## How much of the engines can be seen, from 0 to 1. Less than 1 while the ship passes through a
## gate.
var seen := 1.0

var _jets: FcJets                   ## The flames, or [code]null[/code] if there are none.
var _aura: FcAura                   ## The glow of an [code]aura[/code], or [code]null[/code].
var _trails: Array[FcTrail] = []
var _length := 40.0
var _heavy := 0.0                   ## Size of the ship, from 0 for the smallest to 1 for the largest.
var _look: FcExhaustRecord          ## The look of the ship's engines. An engine of the model can have another one.
var _light := Color.WHITE           ## Color of the light they give.
var _glow := 0.0                    ## Strength of that light.
var _dies := FIRE_DIES              ## How fast they fade, per second.
var _pace := 1.0                    ## How fast they pulse. Large ships are slower.
var _lay := 0.06                    ## Seconds between two pieces of a trail.
var _beats := 0.0                   ## How often they have pulsed so far.
var _number := 0.0                  ## A number from 0 to 1, so that ships do not pulse together.
var _rest := 0.0                    ## What is visible while the engines rest, from 0 to 1.
var _laid := 0.0                    ## Time of the last piece of the trails.
## Time of the next piece. It differs between ships, so that a fleet does not add all in one frame.
var _lay_at := 0.0
var _is_free := false               ## If [code]true[/code], the ship moves without inertia.


func _init(ship: FcShipState, body: FcShipBody, campaign: FcCampaignDb) -> void:
	var model := body.model
	_length = model.size.z
	_heavy = (ship.rank - 1) / 7.0 if ship.rank > 0 else body.weight
	_look = FcExhaustRecord.of(campaign, ship.record)
	_is_free = ship.record.has(&"inertialess")
	_number = fmod(ship.id * 0.37, 1.0)
	_light = FcStage.linear(_look.color)
	_glow = LIGHT[_look.nature] * minf(_look.bright, 2.0)
	_dies = DIES.get(_look.nature, FIRE_DIES)
	_pace = lerpf(1.0, 0.45, _heavy)
	_lay = lerpf(LAY.x, LAY.y, _heavy)
	if model.pictures and model.pictures.textures.has(&"glow"):
		return                      # the picture shows them already
	var nozzles: Array[FcJets.FcNozzle] = []
	for i in model.engines.size():
		var own := FcExhaustRecord.named(campaign, model.exhausts.get(i, &""))
		_add(nozzles, model.engines[i], own if own else _look, model.size.x)
	if nozzles:
		_jets = FcJets.new(nozzles, _length)
		body.add_child(_jets)
	for nozzle in nozzles:
		if nozzle.look.trail > 0.0:
			_join_trail(nozzle, model.size.x)
	for trail in _trails:
		_measure(trail)


## Adds the nozzle of an engine. Engines with a [code]wash[/code] that are side by side share one.
static func _add(nozzles: Array[FcJets.FcNozzle], engine: Vector4, look: FcExhaustRecord, across: float) -> void:
	var at := Vector3(engine.x, engine.y, engine.z)
	if look.nature in [N.NONE, N.AURA]:
		return
	if look.nature == N.WASH:
		for other in nozzles:
			var apart := absf(other.at.x - at.x)
			if other.look == look and apart < across * 0.3:
				other.at = other.at.lerp(at, 0.5)
				other.radius += apart * 0.35
				return
	var nozzle := FcJets.FcNozzle.new()
	nozzle.at = at
	nozzle.radius = engine.w
	nozzle.look = look
	nozzles.append(nozzle)


## Adds an engine to the trails. Engines close together share one.
func _join_trail(nozzle: FcJets.FcNozzle, across: float) -> void:
	for trail in _trails:
		var apart := absf(trail.at.x - nozzle.at.x)
		if trail.look == nozzle.look and apart < across * (0.1 if nozzle.look.nature == N.ION else 0.3):
			trail.wide = maxf(trail.wide, apart * 0.5 + nozzle.radius)
			trail.at = trail.at.lerp(nozzle.at, 0.5)
			return
	var made := FcTrail.new()
	made.at = nozzle.at
	made.wide = nozzle.radius
	made.look = nozzle.look
	_trails.append(made)


## Works out how long a trail can be seen, its width and its color.
func _measure(trail: FcTrail) -> void:
	var look := trail.look
	var wide := maxf(trail.wide, 0.8) * look.width
	trail.lasts = look.trail / TICKS * lerpf(0.75, 1.5, _heavy)
	trail.tone = FcStage.linear(look.color)
	match look.nature:
		N.WASH:
			trail.tone.a = clampf(look.pulse * TICKS * WAKES * _pace * 0.1, 0.02, 1.0)
			wide = (wide + _length * 0.03 * look.width) * 1.1
			trail.sizes = Vector2(wide, wide + 5.0 + _length * 0.10)
		N.ION:
			trail.sizes = Vector2(wide * 0.22, 0.2)
		_:
			trail.tone = SOOT
			trail.sizes = Vector2(wide * 0.8, wide * 1.4 + 2.0 + _length * 0.05)


## Draws the engines for this frame. [param push] is the acceleration along the nose, from -1 to 1,
## as a share of what the engines can do. [param burns] is the thrust to show for a ship that
## corrects its place in a formation, from 0 to 1.
func run(ship: FcShipState, body: FcShipBody, push: float, burns: float, stage: FcStage) -> void:
	var is_out := ship.disabled or ship.dying > 0.0
	var backward := _feel(ship, push, burns, is_out, stage)
	var shown := maxf(power, _rest) * clampf(1.0 - ship.cloak / HIDDEN, 0.0, 1.0) * seen
	if shown < 0.02:
		if _jets and _jets.visible:
			_jets.visible = false
			_lift_trails()
		elif _aura:
			_aura.visible = false
		return
	var hit := minf(ship.ion / ship.record.ion_capacity, 1.0) if ship.ion > 0.0 and ship.record.ion_capacity > 0.0 else 0.0
	if hit > 0.05 and fposmod(sin(floorf(stage.now * 17.0) * 12.9898 + ship.id) * 43758.5, 1.0) < hit * 0.5:
		shown *= 0.3                # the engines flicker
	if _look.pulse > 0.0:
		_beats += _look.pulse * TICKS * stage.seconds * lerpf(0.6, 1.7, power) * (1.0 + 0.5 * burner) * _pace * (-1.0 if backward else 1.0)
	if _jets:
		_jets.burn(shown, burner, _beats, _number)
	elif _look.nature == N.AURA:
		_glow_about(body, shown)
	if ship.cloak > 0.05 or power < 0.1:
		_lift_trails()
	elif _trails and stage.now >= _lay_at:
		_lay_trails(body, shown, stage)
	if _glow > 0.0:
		stage.lights.glow(body.global_position - body.global_basis.z.normalized() * _length * (0.1 if _look.nature == N.AURA else 0.62),
				26.0 + _length * 0.55, _glow * (0.13 + 0.12 * burner) * shown, _light)


## Draws an [code]aura[/code] as soon as the outline of the ship is known.
func _glow_about(body: FcShipBody, shown: float) -> void:
	if not _aura and body.model.mesh and body.model.boundary():
		_aura = FcAura.new(body.model, _look, _number)
		body.add_child(_aura)
	if _aura:
		_aura.burn(shown, burner, _beats)


## Updates how strongly the engines burn. Returns [code]true[/code] while the ship slows down
## without turning around.
func _feel(ship: FcShipState, push: float, burns: float, is_out: bool, stage: FcStage) -> bool:
	var wanted := maxf(ship.engines, burns)
	var is_burning := ship.intent.afterburner and wanted > 0.0
	var backward := false
	if ship.jump_time > 0.0:            # at 0 it is still turning and braking
		wanted = maxf(wanted, 0.5 + 0.5 * minf(ship.jump_time / FcShipView.FULL_SPIN_UP, 1.0))
	elif _is_free and wanted <= 0.0 and absf(push) > 0.15 and not is_out:
		wanted = 0.7 * absf(push)
		backward = push < 0.0
	if ship.ion > 0.0 and ship.record.ion_capacity > 0.0:
		wanted *= 1.0 - 0.5 * minf(ship.ion / ship.record.ion_capacity, 1.0)
	var quick := lerpf(1.0, 0.5, _heavy) * stage.seconds
	power = lerpf(power, wanted, 1.0 - exp(-(30.0 if wanted > power else _dies) * quick))
	burner = lerpf(burner, 1.0 if is_burning else 0.0, 1.0 - exp(-18.0 * quick))
	if _look.idle > 0.0:
		_rest = lerpf(_rest, 0.0 if is_out else _look.idle, 1.0 - exp(-_dies * quick))
	return backward


## Ends the trails. The next pieces do not connect to them.
func _lift_trails() -> void:
	for trail in _trails:
		trail.last = Vector3.INF


## Adds a piece to each trail, from where the last one ended.
func _lay_trails(body: FcShipBody, shown: float, stage: FcStage) -> void:
	var now := stage.now
	var took := now - _laid
	_laid = now
	_lay_at = (floorf(now / _lay + _number) + 1.0 - _number) * _lay
	var place := body.global_transform
	for trail in _trails:
		var at := place * trail.at
		var from := trail.last
		trail.last = at
		var far := from.distance_to(at)
		if from == Vector3.INF or far < 0.4 or far > 200.0:
			continue
		var middle := (from + at) * 0.5
		var way := (at - from) * (6.0 / far)
		match trail.look.nature:
			N.WASH:
				stage.effects.leave_wake(now, trail.lasts, middle, way, far, took, trail.sizes, trail.tone, shown * trail.look.bright)
			N.ION:
				stage.effects.fire.add(FcMotes.Fire.STREAK, now, trail.lasts, middle, way, trail.sizes, trail.tone,
						0.7 * shown * trail.look.bright, 0.0, far / -6.0, took * 0.5)
			_:
				stage.effects.smoke.add(FcMotes.Smoke.TRAIL, now, trail.lasts, middle, way, trail.sizes, Color(trail.tone, 0.30 * shown),
						0.0, 0.0, far * -1.3 / 6.0, took * 0.65)
