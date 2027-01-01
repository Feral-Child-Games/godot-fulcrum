class_name FcBeamLayer
extends Node3D
## Draws all beams. The [enum FcWeaponRecord.Beam] of its weapon decides how a beam looks.

const Nature := FcWeaponRecord.Beam ## Short for [enum FcWeaponRecord.Beam].
const CLOSES := 0.08                ## Seconds in which a beam fades when it is over.
const GOES_ON := 0.07               ## Seconds within which the next beam of a weapon continues the last one.
## Added to the strength of a beam, for its shader, if it ends on something and not at its range.
const ENDS_ON := 2.0
const RUNS_ON := 0.45               ## Least seconds between two pulses that several barrels fire as one.
const CHARGE_AFTER := 0.05          ## Seconds from the pellet of a [code]hammer[/code] to its discharge.


## A beam as it is drawn. It stays for a moment after the simulation has removed the beam, so that
## it can fade.
class FcGhost:
	var weapon: FcWeaponRecord
	var nature := Nature.LASER
	var look: FcShotLook
	var place := -1                 ## Index of its mount in [member FcActor.mounts], or -1.
	var group := 0                  ## The [member FcBeamState.group] of the beam.
	var mount: FcMuzzle             ## The barrel that it comes from, or [code]null[/code].
	var owner := -1                 ## Id of the ship that fires it.
	var target := -1                ## Id of what it hits, or of its target if it hits nothing.
	var open := 0.0                 ## Its strength, from 0 to 1.
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var born := 0.0                 ## When it began, in seconds as in [member FcStage.now].
	var seen := 0.0                 ## When the simulation last had it.
	var rests := 0.0                ## Seconds until the same barrel fires again, if several barrels take turns.
	var number := 0.0               ## A number from 0 to 1, so that beams do not all look the same.
	var bites := false              ## If [code]true[/code], it ends on something and not at its range.
	## Id of the ship that its end moves with: the one it hits, or else the one that fires.
	var end_on := -1
	var end_at := Vector3.ZERO      ## Where it ends, relative to the body of that ship.
	var has_struck := false         ## If [code]true[/code], the discharge of a [code]hammer[/code] has begun.
	var ran_on := -INF              ## When the last pulse of several barrels left.
	var leaves_scar := true         ## If [code]true[/code], it can leave a thin glow behind.
	var lightning: FcLightning
	var wound: FcWoundLance         ## Draws a [code]lance[/code] that has [code]beam_strands[/code].
	var closes := CLOSES            ## Seconds in which it fades.

	## Frees its node.
	func let_go() -> void:
		if wound:
			wound.queue_free()
			wound = null


var _beams: Dictionary[int, FcGhost] = {}
var _scars: Array[FcGhost] = []     ## Beams that are over and still glow.
var _classes: Dictionary[FcActorRecord, FcWorldRecords.FcShipClass] = {}
## Draws beams that bend the picture behind them.
var _lenses := FcStrokes.new(preload("shaders/lens.gdshader"), -1)


func _init() -> void:
	add_child(_lenses)


## Removes all beams.
func clear() -> void:
	for ghost: FcGhost in _beams.values():
		ghost.let_go()
	_beams.clear()
	_scars.clear()
	_classes.clear()


## Returns the kind of beam that a weapon fires. For [constant FcWeaponRecord.AUTO], it follows from
## the damage, duration and lightning of the weapon.
static func nature_of(weapon: FcWeaponRecord) -> FcBeamLayer.Nature:
	if weapon.beam_nature != Nature.AUTO:
		return weapon.beam_nature
	var damage := weapon.mass_damage + weapon.energy_damage
	if damage + weapon.ion_damage <= 0.0:
		return Nature.TETHER
	if weapon.lightning_density >= 8:
		if weapon.reload > weapon.life * 3.0:
			return Nature.HAMMER
		return Nature.CUTTER if weapon.lightning_size <= 1.5 else Nature.ARC
	if weapon.lightning_density > 0:
		return Nature.GRAVITON if weapon.lightning_density <= 3 else Nature.STREAM
	if weapon.ion_damage > damage * 0.3:
		return Nature.STREAM
	if damage >= 20.0 and weapon.life >= 10.0:
		return Nature.PULSE
	return Nature.LASER


## Draws all beams for this frame.
func draw(shots: FcShotLayer, stage: FcStage) -> void:
	_lenses.begin()
	for beam in stage.world.beams:
		_follow(beam, shots, stage)
	var together: Dictionary[Array, Array] = {}
	var from_mouth: Dictionary[Array, FcGhost] = {}
	for id: int in _beams.keys():
		var ghost := _beams[id]
		if stage.now > ghost.seen:
			_go_along(ghost, stage)
		var gone := maxf(stage.now - ghost.seen - ghost.rests, 0.0)
		if ghost.lightning:
			if not _discharge(ghost, stage):
				_beams.erase(id)
			continue
		if gone > ghost.closes:
			_beams.erase(id)
			ghost.let_go()
			if FcViewLook.section("beams")["thread"] > 0.0 and ghost.nature in [FcBeamLayer.Nature.LASER, FcBeamLayer.Nature.PULSE, FcBeamLayer.Nature.LANCE, FcBeamLayer.Nature.CUTTER] and ghost.leaves_scar:
				ghost.born = stage.now
				_scars.append(ghost)
			continue
		# A weapon that fires again before its last beam is over burns on as one beam.
		var mouth := [ghost.owner, ghost.weapon, ghost.place, ghost.mount.at if ghost.mount else Vector3.ZERO, id if ghost.nature == Nature.PULSE else 0]
		var older: FcGhost = from_mouth.get(mouth)
		if older:
			ghost.born = minf(ghost.born, older.born)
			if older.wound:
				older.wound.hide()
			together[[older.group, older.target]].erase(older)
		from_mouth[mouth] = ghost
		if ghost.wound:
			ghost.wound.show()
		ghost.open = lerpf(0.35, 1.0, minf((stage.now - ghost.born) / 0.033, 1.0)) * (1.0 - gone / ghost.closes)
		together.get_or_add([ghost.group, ghost.target], []).append(ghost)
	for group: Array in together.values():
		if group:
			_draw_group(group, stage)
	_draw_scars(stage)
	_lenses.finish()


# --- Beams that join

## Draws the beams that one ship fires at one target with the same kind of weapon. A thin beam
## leaves each barrel, and they join ahead of the ship. The joined beam is stronger than one of
## them, but not as strong as their sum. Beams that cannot join are drawn one by one.
func _draw_group(group: Array, stage: FcStage) -> void:
	var first: FcGhost = group[0]
	var owner: FcActorView = stage.views.get(first.owner)
	var length := owner.length if owner else 60.0
	var its := _class_of(owner, stage)
	var record: FcActorRecord = owner.record if owner else null
	var wide := (record.beam_width if record and record.beam_width > 0.0 else its.beam_width if its else width_for(length)) * FcStage.grain
	var most: float = length * FcViewLook.section("beams")["slim"]
	var strength := 0.0
	var newest := -INF
	var ran_on := -INF
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	for ghost: FcGhost in group:
		ghost.leaves_scar = true
		strength += ghost.open
		newest = maxf(newest, ghost.born)
		ran_on = maxf(ran_on, ghost.ran_on)
		from += ghost.from / group.size()
		to += ghost.to / group.size()
	var meet := _meeting_place(group, owner, from, to) if not first.wound else Vector3.INF
	if meet == Vector3.INF:
		for ghost: FcGhost in group:
			_draw_beam(ghost, ghost.from, ghost.to, ghost.open, wide, most, ghost.bites, stage)
			_draw_ends(ghost, ghost.from, ghost.to, ghost.open, wide, stage)
		return
	var growth := record.beam_growth if record and record.beam_growth >= 0.0 else its.beam_growth if its else float(FcViewLook.section("beams")["together"])
	var many := pow(maxf(strength, 0.05), growth)
	for ghost: FcGhost in group:
		ghost.leaves_scar = false
		if ghost.from.distance_to(meet) > 1.0:
			_draw_beam(ghost, ghost.from, meet, ghost.open, wide * 0.42, most * 0.5, true, stage)
			stage.lights.glow(ghost.from, 14.0 + ghost.weapon.beam_width * 3.0, 0.2 * ghost.open, ghost.look.colour)
	first.leaves_scar = true
	first.from = meet
	first.to = to
	var fired := first.born
	if first.nature == Nature.PULSE:
		# The barrels fire one after another. The joined beam is a pulse of its own, which has to
		# arrive before the next one leaves. All of them store when it left, because any of them can
		# be the first in the next frame.
		if newest - ran_on >= RUNS_ON:
			ran_on = newest
		for ghost: FcGhost in group:
			ghost.ran_on = ran_on
		first.born = ran_on
	_draw_beam(first, meet, to, minf(strength, 1.0), wide * many, most, first.bites, stage)
	first.born = fired
	_draw_ends(first, meet, to, minf(strength, 1.0), wide * many, stage)


## Returns the class of a ship, or [code]null[/code].
func _class_of(owner: FcActorView, stage: FcStage) -> FcWorldRecords.FcShipClass:
	if not owner:
		return null
	var record := owner.record
	if not _classes.has(record):
		_classes[record] = FcShipClasses.of(stage.world.campaign, record)
	return _classes[record]


## Returns how wide a beam is on a ship of this length, relative to a ship 60 units long. Only for
## campaigns without classes, which otherwise set the width.
static func width_for(length: float) -> float:
	var steps: Array = FcViewLook.section("beams")["wide"]
	for i in range(1, steps.size()):
		if length < steps[i][0] or i == steps.size() - 1:
			return lerpf(steps[i - 1][1], steps[i][1], clampf(inverse_lerp(steps[i - 1][0], steps[i][0], length), 0.0, 1.0))
	return 1.0


## Returns the point at which these beams join: clear of the hull, and far enough ahead that none
## has to turn sharply. Returns [constant Vector3.INF] for a single beam, or if the barrels are too
## far apart or the target is too near.
static func _meeting_place(group: Array, owner: FcActorView, from: Vector3, to: Vector3) -> Vector3:
	if group.size() < 2 or not owner:
		return Vector3.INF
	var ahead := (to - from).normalized()
	var out := owner.body.global_basis.inverse() * ahead
	var hull := owner.model.size * 0.5
	var least := owner.length * 0.08 + absf(out.x) * hull.x + absf(out.z) * hull.z - (from - owner.position).dot(ahead)
	var most_aside: float = owner.length * FcViewLook.section("beams")["apart"]
	for ghost: FcGhost in group:
		var off := ghost.from - from
		var before := off.dot(ahead)
		var aside := (off - ahead * before).length()
		if aside > most_aside:
			return Vector3.INF
		least = maxf(least, before + aside * 1.6)
	return from + ahead * least if least < from.distance_to(to) * 0.7 else Vector3.INF


# --- Following the ships

## Updates a beam from the simulation. Its ends follow the ships as they are drawn, not as they were
## after the last step.
func _follow(beam: FcBeamState, shots: FcShotLayer, stage: FcStage) -> void:
	var ship := stage.world.actor(beam.owner)
	var owner: FcActorView = stage.views.get(beam.owner)
	var strikes := beam.hit
	var struck := stage.world.actor(strikes)
	var to := _with_ship(beam.to, struck if struck else ship, stage.blend)
	var ghost: FcGhost = _beams.get(beam.id)
	if not ghost:
		ghost = _carry_on(beam, stage)
	if not ghost:
		ghost = FcGhost.new()
		ghost.owner = beam.owner
		ghost.weapon = beam.weapon
		ghost.nature = nature_of(beam.weapon)
		ghost.look = shots.look_of(beam.weapon, stage.shop, owner.body.look_at_mount(beam.mount) if owner else null)
		ghost.place = beam.mount
		ghost.born = stage.now
		ghost.number = fmod(beam.id * 0.137, 1.0)
		if ghost.nature in [FcBeamLayer.Nature.ARC, FcBeamLayer.Nature.HAMMER]:
			ghost.lightning = FcLightning.new(beam.weapon, ghost.look.colour, ghost.nature == Nature.HAMMER)
		elif ghost.nature == Nature.LANCE and beam.weapon.beam_strands:
			ghost.wound = FcWoundLance.made_of(beam.weapon.beam_strands)
			ghost.closes = FcWoundLance.CLOSES
			add_child(ghost.wound)
		_beams[beam.id] = ghost
	if owner and ship:
		var way := rad_to_deg((beam.to - beam.from).angle()) + 90.0
		if ghost.mount and is_instance_valid(ghost.mount.body):
			ghost.mount = owner.body.nearest_mouth(ghost.mount, beam.from - ship.position, way)
		else:                       # it has just been fired, or the ship is drawn for the first time
			ghost.mount = owner.body.muzzle_of(beam.mount, beam.muzzle, beam.from - ship.position, way, stage.now)
			if beam.weapon.has(&"glows"):
				owner.body.glow_from_firing()
	ghost.seen = stage.now
	ghost.rests = _turn_comes_in(beam, ship, stage)
	ghost.group = beam.group
	ghost.bites = beam.is_stopped
	ghost.target = strikes if strikes >= 0 else beam.target
	var lift := 0.0
	if ghost.mount and is_instance_valid(ghost.mount.body):
		var mouth := FcStage.grounded(ghost.mount.tip())
		ghost.mount.hold(rad_to_deg((to - Vector2(mouth.x, mouth.z)).angle()) + 90.0)
		ghost.from = ghost.mount.tip()
		lift = mouth.y
	else:
		ghost.from = FcStage.at(_with_ship(beam.from, ship, stage.blend))
	var hit: FcActorView = stage.views.get(strikes)
	ghost.to = FcStage.raised(to, hit.lift if hit else lift)
	if hit:                         # it ends on the outline of the ship, not on the simpler shape in the simulation
		ghost.to = hit.edge_on_way(ghost.from, ghost.to)
	ghost.end_on = strikes if hit else beam.owner
	var holds: FcActorView = stage.views.get(ghost.end_on)
	if holds:
		ghost.end_at = holds.body.global_transform.affine_inverse() * ghost.to


## Moves a beam that is over along with the two ships. If one of them is gone, it stays where it is.
static func _go_along(ghost: FcGhost, stage: FcStage) -> void:
	var holds: FcActorView = stage.views.get(ghost.end_on)
	if holds and stage.views.has(ghost.owner):
		ghost.to = holds.body.global_transform * ghost.end_at
		if ghost.mount:
			ghost.from = ghost.mount.tip()


## Returns the seconds in which all barrels of a weapon without reload fire once, if they take
## turns. See [member FcCampaignRules.whole_turns].
static func _turn_comes_in(beam: FcBeamState, ship: FcActor, stage: FcStage) -> float:
	var rules := stage.world.campaign.rules
	if ship and beam.mount >= 0 and beam.weapon.reload <= 0.0 and rules.whole_turns:
		for bank in ship.banks:
			if bank.weapon == beam.weapon:
				return (bank.mounts.size() - 1) * rules.loop_ticks / FcCampaignRules.TICKS_PER_SECOND
	return 0.0


## Returns the beam that this one continues, or [code]null[/code]. A weapon that fires a new beam in
## every tick is drawn with one steady beam.
func _carry_on(beam: FcBeamState, stage: FcStage) -> FcGhost:
	var alive := {}
	for other in stage.world.beams:
		alive[other.id] = true
	for id: int in _beams:
		var ghost := _beams[id]
		if not alive.has(id) and ghost.owner == beam.owner and ghost.weapon == beam.weapon and ghost.place == beam.mount \
				and ghost.nature != Nature.HAMMER and stage.now - ghost.seen < GOES_ON + ghost.rests:
			_beams.erase(id)
			_beams[beam.id] = ghost
			if ghost.nature == Nature.PULSE:
				ghost.born = stage.now
			return ghost
	return null


## Returns where a point that moves with a ship is in this frame.
static func _with_ship(where: Vector2, ship: FcActor, blend: float) -> Vector2:
	if not ship:
		return where
	var turned := deg_to_rad(ship.drawn_heading(blend) - ship.heading)
	return ship.drawn_position(blend) + (where - ship.position).rotated(turned)


## Adds a beam that is at most [param most] units wide to either side, a limit set by the ship that
## fires it. A beam that would be wider is drawn brighter instead.
func _add_slim(shape: FcStrokes.Shape, ghost: FcGhost, middle: Vector3, half: Vector3, width: float, wide: float, most: float,
		bright: float, open: float, number: float, stage: FcStage) -> void:
	var wanted := width * wide
	var drawn := maxf(minf(wanted, most), 5.0 * stage.pixel)
	stage.strokes.add(shape, middle, half, drawn, ghost.look.colour, bright * clampf(pow(wanted / drawn, 0.8), 0.8, 2.6), open,
			stage.now - ghost.born, number)


## Draws one beam. [param wide] is its width relative to that on a ship 60 units long, and
## [param most] the limit for its half width, in units. If [param ends_on] is [code]false[/code], it
## thins out toward its range.
func _draw_beam(ghost: FcGhost, from: Vector3, to: Vector3, open: float, wide: float, most: float, ends_on: bool, stage: FcStage) -> void:
	var is_wound := ghost.wound != null
	if ends_on and not is_wound:
		open += ENDS_ON
	var tone := ghost.look.colour
	var width := ghost.weapon.beam_width
	var half := (to - from) * 0.5
	var middle := from + half
	var age := stage.now - ghost.born
	var least := 5.0 * stage.pixel
	var bright := clampf(pow(wide, 0.35), 0.7, 1.6)
	match ghost.nature:
		FcBeamLayer.Nature.PULSE:
			_add_slim(FcStrokes.Shape.PULSE, ghost, middle, half, 5.0 + width * 1.7, wide, most, 3.0, open, ghost.number, stage)
		Nature.STREAM:
			_add_slim(FcStrokes.Shape.STREAM, ghost, middle, half, 4.6 + width * 1.5, wide, most, 3.0, open,
					ghost.number * 0.99 + (1.0 if ghost.weapon.lightning_density > 0 else 0.0), stage)
		Nature.GRAVITON:
			_lenses.add(FcStrokes.Shape.BEAM, middle, half, maxf((8.0 + width * 4.0) * wide, least * 2.0), tone, 1.0, open, age, ghost.number)
		Nature.WEAVE:
			# Widths of 1, 2 and 3 have different patterns.
			_lenses.add(FcStrokes.Shape.WEAVE, middle, half, maxf((15.0 + width * 2.0) * wide, least), tone, 1.0, open, age,
					ghost.number * 0.99 + clampf(width - 1.0, 0.0, 2.0))
		Nature.LANCE when ghost.wound:
			ghost.wound.lie(from, to, wide, age, clampf((stage.now - ghost.seen) / ghost.closes, 0.0, 1.0), ends_on)
		Nature.LANCE:
			_add_slim(FcStrokes.Shape.LANCE, ghost, middle, half, 5.5 + width * 1.7, wide, most, 2.0, open, ghost.number, stage)
			_shed_fire(from, to, tone, stage)
		Nature.TETHER:
			stage.strokes.add(FcStrokes.Shape.TETHER, middle, half, maxf((3.0 + width * 0.7) * wide, least), tone, 1.6, open, age,
					ghost.number + (1.0 if ghost.weapon.impact < 0.0 else 0.0))
		_:
			stage.strokes.add(FcStrokes.Shape.BEAM, middle, half, maxf((3.2 + width * 1.3) * wide, least), tone, 3.4 * bright, open, age, ghost.number)


## How strongly a beam lights the scene at its ends, by its kind. 1 for all others.
const LIGHTS := {Nature.PULSE: 1.6, FcBeamLayer.Nature.GRAVITON: 0.35, FcBeamLayer.Nature.WEAVE: 1.2, FcBeamLayer.Nature.LANCE: 1.3, FcBeamLayer.Nature.TETHER: 0.4}

## Draws the light at the barrel and at the end of a beam.
func _draw_ends(ghost: FcGhost, from: Vector3, to: Vector3, open: float, wide: float, stage: FcStage) -> void:
	var tone := ghost.look.colour
	var width := ghost.weapon.beam_width
	if ghost.nature not in [FcBeamLayer.Nature.GRAVITON, FcBeamLayer.Nature.TETHER, FcBeamLayer.Nature.WEAVE]:
		stage.strokes.add(FcStrokes.Shape.LAMP, from, Vector3.ZERO, (2.0 + width * 0.5) * wide * open, tone.lerp(Color.WHITE, 0.3), 2.6)
		if stage.seconds > 0.0:
			_shed_sparks(ghost, (to - from).normalized(), tone, stage)
	for end: Vector3 in [from, to]:
		stage.lights.glow(end, (26.0 + width * 4.0) * sqrt(wide), 0.34 * open * LIGHTS.get(ghost.nature, 1.0), tone)


## Adds sparks at the barrel and, if the beam hits something, at its end.
static func _shed_sparks(ghost: FcGhost, ahead: Vector3, tone: Color, stage: FcStage) -> void:
	var paint := tone.lerp(Color.WHITE, 0.55)
	if randf() < stage.seconds * 55.0 * stage.effects.share:
		stage.effects.fire.add(FcMotes.Fire.EMBER, stage.now, randf_range(0.25, 0.9), ghost.from + ahead * randf_range(0.0, 16.0),
				_any_way() * randf_range(4.0, 26.0) + ahead * 10.0, Vector2(0.42, 0.18), paint, 2.6, 1.6)
	if not ghost.bites:
		return
	var is_cutter := ghost.nature == Nature.CUTTER
	if randf() < stage.seconds * (110.0 if is_cutter else 34.0) * stage.effects.share:
		stage.effects.fire.add(FcMotes.Fire.SPARK, stage.now, randf_range(0.10, 0.4), ghost.to,
				(_any_way() - ahead * 0.8).normalized() * randf_range(30.0, 200.0 if is_cutter else 110.0),
				Vector2(0.26, 0.10), Color(1.0, 0.62, 0.26) if is_cutter else paint, 5.0, 3.0, 0.03)


## Adds embers along a [code]lance[/code].
static func _shed_fire(from: Vector3, to: Vector3, tone: Color, stage: FcStage) -> void:
	if randf() < stage.seconds * 60.0 * stage.effects.share:
		stage.effects.fire.add(FcMotes.Fire.EMBER, stage.now, randf_range(0.2, 0.7), from.lerp(to, randf()),
				_any_way() * randf_range(8.0, 34.0) + (to - from).normalized() * randf_range(20.0, 90.0), Vector2(0.5, 0.15), tone, 3.4, 1.6, 0.02)


## Returns a random direction.
static func _any_way() -> Vector3:
	return Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 1.0), randf_range(-1.0, 1.0))


## Draws a beam of lightning. Returns [code]false[/code] when it is over. A [code]hammer[/code]
## first fires a pellet that leaves a trail of vapor, and then one discharge along that trail.
func _discharge(ghost: FcGhost, stage: FcStage) -> bool:
	var age := stage.now - ghost.born
	var is_held := ghost.seen == stage.now
	# Lightning ends with its beam. Only the discharge of a hammer runs its full time, unless its
	# ship is gone.
	var kept := 1.0
	if ghost.nature != Nature.HAMMER or not stage.views.has(ghost.owner):
		kept = 1.0 - (stage.now - ghost.seen) / CLOSES
	if kept <= 0.0 or not is_held and not ghost.has_struck and not stage.views.has(ghost.owner):
		return false
	if ghost.nature == Nature.HAMMER:
		if not ghost.has_struck:
			if age <= 0.0:
				_lay_vapour(ghost, stage)
			var done := minf(age / CHARGE_AFTER, 1.0)
			var pellet := ghost.from.lerp(ghost.to, done)
			var half := (pellet - ghost.from) * 0.5
			stage.strokes.add(FcStrokes.Shape.BOLT, pellet - half * 0.5, half * 0.5, 1.1, Color.WHITE, 3.0, ghost.number)
			ghost.has_struck = age >= CHARGE_AFTER
			if ghost.has_struck:
				ghost.lightning.strike(ghost.from, ghost.to, ghost.bites, stage.now)
			return true
	elif is_held and stage.seconds > 0.0 and ghost.lightning.wants_another(stage.now):
		ghost.lightning.strike(ghost.from, ghost.to, ghost.bites, stage.now)
	return ghost.lightning.draw(ghost.from, ghost.to, kept, stage) or is_held


## Adds the trail of vapor behind the pellet of a [code]hammer[/code].
static func _lay_vapour(ghost: FcGhost, stage: FcStage) -> void:
	var way := ghost.to - ghost.from
	var many := clampi(roundi(way.length() / 9.0), 2, 40)
	var lasts: float = FcViewLook.section("beams")["vapour"]
	for i in many if lasts > 0.0 else 0:
		stage.effects.smoke.add(FcMotes.Smoke.TRAIL, stage.now + CHARGE_AFTER * i / many, lasts, ghost.from + way * (i + 0.5) / many,
				way.normalized() * 6.0, Vector2(0.4, 4.2), Color(0.62, 0.68, 0.74, 0.7), 0.0, 0.0, way.length() / many * -1.3 / 6.0)


## Draws the glow that beams have left behind.
func _draw_scars(stage: FcStage) -> void:
	for i in range(_scars.size() - 1, -1, -1):
		var scar := _scars[i]
		var age: float = (stage.now - scar.born) / FcViewLook.section("beams")["thread"]
		if age >= 1.0:
			_scars.remove_at(i)
			continue
		var half := (scar.to - scar.from) * 0.5
		stage.strokes.add(FcStrokes.Shape.SCAR, scar.from + half, half, 3.4, scar.look.colour, 1.7 * (1.0 - age), age, scar.number)
