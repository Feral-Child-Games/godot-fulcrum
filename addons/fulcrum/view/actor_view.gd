class_name FcActorView
extends Node3D
## Draws one ship or actor: its hull and weapons, lamps, shield, damage and fires, and how it blows
## up. [FcShipView] adds what only ships show, such as engines. A view stays until the departure or
## explosion of its ship has been drawn.

## How the ship or actor left. [constant JUMP] is by a jump, and [constant GONE] in any other way,
## for example because it was destroyed.
enum Exit { NONE, JUMP, GONE }

const SMOKE_EVERY := 0.11           ## Seconds between two puffs of smoke from a fire.
## Share of the ship's length that sets how fast parts fly that fall off a dying ship.
const SHED := 0.7
const FIRE := Color(1.0, 0.34, 0.06) ## Color of the light of fires.
const SOOT := Color(0.105, 0.090, 0.085, 0.80) ## Color of the smoke of fires.
## Share of its width that a leaning ship adds to its height. See [member thick].
const DEEP := 0.35
const FLAT := 8.0                   ## Height of a ship that is drawn with flat pictures, in units.
## Turns a model, whose nose is +Z, so that its nose is -Z.
const TURNED := Transform3D(Vector3.LEFT, Vector3.UP, Vector3.FORWARD, Vector3.ZERO)
## Vertical part of the direction of a hit, from 0 to 1, above which it hits the top or bottom of
## the hull and not a side.
const STEEP := 0.5
const THROUGH_SHIELD := 0.55        ## Share of the push of a hit that the hull feels through its shield.

static var _white := FcStage.linear(FcViewLook.colour("lamp_stern"))

var id := -1                        ## Id of the ship or actor.
var record: FcActorRecord           ## Its entry in the campaign.
var model: FcHullModel              ## Its model.
var length := 40.0                  ## Its length in units.
var velocity := Vector3.ZERO        ## Its velocity in units per second.
var paint := Color.WHITE            ## Color of the painted parts of its hull. It comes from its faction.
var tint := Color.WHITE             ## Color by which the whole hull is multiplied.
var exit := Exit.NONE               ## How it left, or [constant NONE] while it is there.
var had_shield := true              ## If [code]true[/code], it had a shield when it was drawn last.

var ground := Vector3.ZERO          ## Its position on the plane.
var lift := 0.0                     ## How far it is moved toward the camera, in units. See [FcLanes].
var climb := 0.0                    ## How fast [member lift] changes, in units per second.
var wanted_lift := 0.0              ## The [member lift] it moves to.
var thick := 10.0                   ## Height that it needs when another ship passes above or below it, in units.
var weight := 0.0                   ## How heavy it looks, from 0 for a fighter to 1 for a carrier.
var body: FcShipBody                ## The node that draws the hull. It leans within this one.
var ending: FcEnding                ## How it blows up.

var _shop: FcHullShop
var _mounts: Array[FcShipMount] = [] ## The mounts that are shown.
var _shield: FcShieldSkin
var _shield_look: FcShieldLook
var _strength := 1.0                ## Full shield and full armor together.
var _row := -1                      ## Its row in the [FcBlowTable], or -1 before the first hit.
var _wounds: FcWounds
var _lamps := 1.0
## Time at which a pulse turns its lamps off (x) and at which they are on again (y).
var _dark := Vector2.ZERO
var _disabled_at := -1.0
var _next_smoke := 0.0
var _was_leaking := false
var _exit_at := 0.0
var _power := Vector4.ZERO
## The actor, if hits can come from above and below: in 3D and for bodies in a level. Otherwise
## [code]null[/code].
var _in_space: FcActor
var _rise := 0.0                    ## Vertical part of the direction of the hit that is being shown.


## Creates the view. [param painted] is the color in which its owner has painted it, over the colors
## of its faction.
func _init(ship: FcActor, campaign: FcCampaignDb, shop: FcHullShop, painted := Color.WHITE) -> void:
	id = ship.id
	record = ship.record
	model = shop.hull(ship.record)
	length = model.size.z
	var owner_record := campaign.find(FcRecord.FACTION, ship.faction) as FcFactionRecord
	var paints := FcViewLook.colours("paints")
	paint = Color(paints[absi(hash(ship.faction)) % paints.size()])
	if owner_record:
		tint = owner_record.hull_tint
		if owner_record.map_color != Color.WHITE:
			paint = owner_record.map_color
			paint.s *= 0.75
			paint.v = minf(paint.v, 0.62)
	tint *= painted
	body = FcEtherBody.new(model, record.mass, id, tint) if model.ether else FcWhirlBody.new(model, record.mass, id, tint) if model.whirl else FcFlatBody.new(model, record.mass, tint) if model.pictures else FcSolidBody.new(model, record.mass, paint, tint)
	weight = body.weight
	_fit_out(ship, campaign)
	ending = FcEnding.new(FcWorldRecords.FcExplosion.of(campaign, record))
	thick = FLAT if model.pictures else model.size.y + model.size.x * DEEP * (1.0 - weight)
	add_child(body)
	_shop = shop
	_shield_look = FcShieldLook.of(ship, campaign)
	body.give_finish(FcFinishRecord.of(campaign, record), shop)
	body.give_moves(record.moves)
	arm(ship)
	show_heat(0.0)


## Called once the body exists, before it gets its surface and weapons. Override it to add parts.
func _fit_out(_ship: FcActor, _campaign: FcCampaignDb) -> void:
	pass


## Called when it is hit. Override it to react.
func _alarm(_now: float) -> void:
	pass


## Makes the whole hull glow, for example before it explodes. Above 0, [param heat] is fire inside
## the hull; below 0, it is light in the color [param colour].
func show_heat(heat: float, colour := Color.BLUE) -> void:
	var is_cold := ending.leaks.a > 0.0
	var its := hue(ending.leaks if is_cold and heat >= 0.0 else colour)
	body.show_value(&"heat", Vector4(heat, (2.5 + length * 0.055) * (-1.0 if is_cold else 1.0), its.x, its.y))


## Returns the shares of red and green in a color. The shader of the hull takes a color in this
## form.
static func hue(colour: Color) -> Vector2:
	return Vector2(colour.r, colour.g) / maxf(colour.r + colour.g + colour.b, 0.001)


## Shows the weapons that are mounted.
func arm(ship: FcActor) -> void:
	_mounts = ship.mounts
	_strength = maxf(ship.max_shield + ship.max_armor, 1.0)
	body.arm(ship, _shop)


## Moves the view to where its ship is now. [param blend], from 0 to 1, is how far the frame lies
## between the last two steps. Call it before an effect that starts before the ship is drawn.
func place(ship: FcActor, blend: float) -> void:
	var here := ship.drawn_position(blend)
	ground = FcStage.at(here)
	body.heading = ship.drawn_heading(blend)
	transform = Transform3D(Basis.from_euler(Vector3(0.0, PI - deg_to_rad(body.heading), 0.0)), FcStage.raised(here, lift))
	velocity = FcStage.speed(ship)


## Shows it at rest, for example in a menu: with its lamps on, and engines that burn as strongly as
## [param engines] says, from 0 to 1.
func stand_still(engines: float) -> void:
	body.show_value(&"power", Vector4(engines, 1.0, 0.0, 0.0))


## Draws the ship for this frame.
func draw(ship: FcActor, stage: FcStage) -> void:
	var is_dead := ship.disabled or ship.dying > 0.0
	place(ship, stage.blend)
	if not is_same(ship.mounts, _mounts):
		_arm_anew(ship, stage)
	had_shield = ship.shield > 0.0
	_move_body(ship, stage)
	var turning := wrapf(ship.heading - ship.was_heading, -180.0, 180.0) / FcCampaignRules.TICKS_PER_STEP
	body.move_parts((4 if ship.intent.thrust > 0.0 else 0) | (8 if ship.guns_out > 0.0 else 0) | (64 if ship.dying > 0.0 and ending.clenches else 0),
			Vector3(minf(ship.velocity.length() / maxf(ship.top_speed, 0.1), 1.0), clampf(turning / maxf(ship.turn_rate, 0.5), -1.0, 1.0), 0.0), is_dead, stage.now)
	if body.is_built():
		_light_lamps(ship, stage)
		_wear(ship, stage)
		if ship.dying > 0.0:
			_burn_down(ship, stage)
	_show_state(ship, Vector4(0.0, _lamps, 0.0, 0.0), stage)


func _move_body(ship: FcActor, stage: FcStage) -> void:
	body.fly(ship, 0.0, 0.0, 0.0, stage)


## Shows other weapons as soon as their models are loaded.
func _arm_anew(ship: FcActor, stage: FcStage) -> void:
	if not _shop.has_arms(record, ship.mounts):
		return
	arm(ship)
	_shield_look = FcShieldLook.of(ship, stage.world.campaign)
	if _shield:
		_shield.wear(_shield_look)


## Draws a ship that is breaking up.
func _burn_down(ship: FcActor, stage: FcStage) -> void:
	ending.burn(ship, self, stage)
	var loose := body.shed(ending.done, stage.now)
	if loose:
		stage.effects.wrecks.scatter(loose, body.global_transform.orthonormalized(), body.global_position, length * SHED, velocity, stage.now)


## Passes the state of the ship to its shaders. [param power] holds the engines, lamps, ionization
## and cloak, each from 0 to 1. Also updates the shield.
func _show_state(ship: FcActor, power: Vector4, stage: FcStage) -> void:
	body.is_mine = ship.id == stage.world.player
	if power != _power or not body.has_own_lights():
		if power.w != _power.w:
			body.cast(power.w < 0.7)
		_power = power
		body.show_value(&"power", power)
	if _shield:
		_shield.is_out = body.is_out()        # parts of the ship can have moved in since the last hit
		_shield.watch(ship.shield / maxf(ship.max_shield, 1.0), stage.now)


## Turns its lamps off at the time [param from], in seconds as in [member FcStage.now]. After
## [param lasts] seconds they flicker and come on again.
func go_dark(from: float, lasts: float) -> void:
	if lasts > 0.05:
		_dark = Vector2(from, from + lasts)


## Draws its lamps. With [param veiled], a cloak hides them.
func _light_lamps(ship: FcActor, stage: FcStage, veiled := false) -> void:
	var now := stage.now
	var is_dying := ship.dying > 0.0
	var out := ship.disabled or is_dying
	if out and _disabled_at < 0.0:
		_disabled_at = now
	elif not out:
		_disabled_at = -1.0
	var since := now - _disabled_at
	if out:
		# They flicker, then go dark.
		_lamps = 0.0 if since > 0.1 or fmod(since, 0.05) > 0.025 else 1.0
	else:
		_lamps = lerpf(_lamps, 1.0, 1.0 - exp(-8.0 * stage.seconds))
		if now > _dark.x and now < _dark.y and (now < _dark.y - 0.3 or fmod(now, 0.09) < 0.05):
			_lamps = 0.0
	var is_seen := not veiled and length >= 26.0
	body.light(_lamps if is_seen and _lamps > 0.05 else 0.0, id)
	if is_seen and out and not is_dying and since > 0.6 and not record.is_living():
		# A disabled ship shows two white lamps in line that pulse slowly together.
		var pulse := 0.45 + 0.55 * (0.5 + 0.5 * sin(now * PI))
		var size := clampf(length * 0.028, 2.2, 5.0)
		for along: float in [0.2, -0.2]:
			var lamp := position + global_basis.z * length * along + Vector3.UP * (model.size.y * 0.5 + 2.0)
			stage.strokes.add(FcStrokes.Shape.LAMP, lamp, Vector3.ZERO, size * 1.7, _white, 4.5 * pulse)
			stage.lights.glow(lamp, 24.0 + length * 0.2, 0.08 * pulse, _white)


## Draws fires, or light that leaks out, when less than half of the armor is left. Marks of hits
## fade while the hull is repaired.
func _wear(ship: FcActor, stage: FcStage, veiled := false) -> void:
	var left := ship.armor / maxf(ship.max_armor, 1.0)
	if _wounds:
		_wounds.heal(1.0 - left)
	if left >= 0.5 or veiled:
		if _was_leaking:
			_was_leaking = false
			show_heat(0.0)
		return
	if ending.leaks.a > 0.0:
		_was_leaking = true
		_leak(clampf(1.0 - left * 2.0, 0.0, 1.0), ship.dying > 0.0, stage)
		return
	var most := 1 if length < 45.0 else (3 if length < 120.0 else 7)
	_burn(ceili(minf((0.5 - left) / 0.17, 1.0) * most * ending.fires), stage)       # all of them by the time it is disabled


## Draws flames and smoke that come out of openings in the hull.
func _burn(fires: int, stage: FcStage) -> void:
	var smokes := stage.seconds > 0.0 and stage.now >= _next_smoke
	if smokes:
		_next_smoke = stage.now + SMOKE_EVERY
	for i in fires:
		var root := body.global_transform * model.socket(i)
		var flicker := 0.85 + 0.18 * sin(stage.now * 23.0 + i * 2.0) + 0.12 * sin(stage.now * 41.0 + i * 5.0)
		var tall := clampf(length * 0.13, 4.5 * FcStage.grain, 21.0) * flicker * (1.0 - 0.09 * (i % 4))
		# The flame trails behind the ship and leans over the edge of the hull. Straight up, it
		# would point at the camera.
		var out := ((root - position) * Vector3(1.0, 0.0, 1.0)).normalized()
		var way := (out * 0.7 + Vector3(sin(stage.now * 2.3 + i * 1.7) * 0.3, 0.35, cos(stage.now * 1.9 + i) * 0.3) - velocity * 0.05).normalized()
		var half := way * tall * -0.5            # its hot end is the root
		stage.strokes.add(FcStrokes.Shape.FLAME, root - half * 0.9, half, tall * 0.40, Color.WHITE, 1.5, fmod(i * 0.37 + id * 0.13, 1.0))
		stage.lights.glow(root + way * tall * 0.4, 12.0 + tall * 2.6, 0.16 * flicker, FIRE)
		if not smokes:
			continue
		var tip := root + way * tall * 0.6
		stage.effects.smoke.add(FcMotes.Smoke.PUFF, stage.now, randf_range(1.0, 1.9), tip, velocity * 0.35 + way * 6.0,
				Vector2(tall * 0.16, tall * randf_range(0.45, 0.75)), SOOT, 2.0, 0.5, 0.0, randf_range(-0.7, 0.7))
		if randf() < 0.3 * stage.effects.share:
			stage.effects.fire.add(FcMotes.Fire.EMBER, stage.now, randf_range(0.4, 1.1), tip, velocity * 0.7 + way * randf_range(8.0, 26.0)
					+ Vector3(randf_range(-7.0, 7.0), 0.0, randf_range(-7.0, 7.0)), Vector2(0.34, 0.14), FIRE, 3.0, 0.8)


## Draws light that shines out of cracks in the hull, for a ship that leaks light instead of
## burning. [param hurt], from 0 to 1, is how badly it is damaged.
func _leak(hurt: float, is_dying: bool, stage: FcStage) -> void:
	var tone := ending.leaks
	var strength := hurt * ending.fires
	var breath := 0.5 + 0.5 * sin(stage.now * 1.9 + id)
	if not is_dying:                # otherwise its ending sets the glow
		show_heat(-lerpf(0.10, 0.44, hurt) * lerpf(0.80, 1.0, breath), tone)
		stage.lights.glow(position, 20.0 + length * 0.9, 0.10 * hurt * lerpf(0.7, 1.0, breath), tone)
	var most := 2 if length < 45.0 else (5 if length < 120.0 else 8)
	for i in ceili(minf(hurt * 1.25, 1.0) * most * minf(ending.fires, 1.0) * ending.cracks):
		var at := model.cracks[i % model.cracks.size()] if model.cracks else model.socket(i)
		var root := body.global_transform * at
		var swell := 0.80 + 0.20 * sin(stage.now * (1.3 + 0.17 * (i % 5)) + i * 2.4)
		# Over the nearest side of the hull, and up. Straight up, it would point at the camera.
		var out := Vector3(at.x / maxf(model.size.x, 1.0) * 3.0 + 0.3 * sin(i * 2.4), 0.0, at.z / length * 2.4 + 0.45 * sin(i * 4.1))
		out = (body.global_basis * (out.normalized() + Vector3.UP * 0.45)).normalized()
		var far := (5.0 + length * (0.20 + 0.07 * (i % 3))) * lerpf(0.55, 1.6, minf(strength, 1.6)) * swell
		stage.strokes.add(FcStrokes.Shape.SHAFT, root + out * far * 0.5, out * far * 0.5, far * (0.16 + 0.10 * (i % 2)), tone,
				lerpf(1.8, 3.6, minf(strength, 1.6)), swell, i * 0.23 + id * 0.11)
		var tall := clampf(length * 0.095, 3.5, 16.0) * lerpf(0.6, 1.5, hurt) * (0.9 + 0.14 * sin(stage.now * 17.0 + i * 5.0))
		var lies := (out * Vector3(1.0, 0.25, 1.0)).rotated(Vector3.UP, 0.9 * sin(stage.now * 1.1 + i * 1.9) + (1.1 if i % 2 else -1.1)).normalized()
		var half := lies * tall * -0.5
		stage.strokes.add(FcStrokes.Shape.FLAME, root - half * 0.9 + Vector3.UP, half, tall * 0.50, tone, 1.3, fmod(i * 0.37 + id * 0.13, 1.0), 1.0)
		stage.strokes.add(FcStrokes.Shape.LAMP, root + out * 1.5, Vector3.ZERO, tall * 0.75, tone, 1.1 * swell * lerpf(0.4, 1.0, hurt))
		stage.lights.glow(root + out * tall * 0.5, 12.0 + tall * 3.0, 0.17 * swell * lerpf(0.6, 1.1, hurt), tone)


## Returns a point on the hull, relative to the middle of the ship. [param out], from 0 to 1, is how
## far it is from the middle to the edge, and [param angle] its direction in radians.
func scatter(out: float, angle: float) -> Vector3:
	return body.global_basis * body.spot_at(out, angle)


## Returns where and on what an effect is played on this ship. [param scale_length] is the length,
## in units, that sets the size of the effect.
func scene_at(where: Vector3, scale_length: float) -> FcEffects.FcScene:
	var scene := FcEffects.FcScene.new()
	scene.at = where
	scene.velocity = velocity
	scene.length = scale_length
	scene.hull = self
	scene.colour = body.own_colour()
	scene.burns = ending.leaks
	var out := where - position
	out.y = 0.0
	scene.along = out.normalized() if out.length_squared() > 0.5 else global_basis.z
	return scene


# --- Hits

## Shows a hit on the shield. [param where] is the position of the shot in the scene, and
## [param share] the damage as a share of the full shield.
func shield_struck(event: FcSimEvent, where: Vector3, share: float, weapon: FcWeaponRecord, look: FcShotLook, stage: FcStage) -> void:
	if not had_shield:              # a weapon against shields does little to armor, and is shown that way
		armor_struck(event, where, share, false, weapon, look, stage)
		return
	_rise = event.rise.y
	_alarm(stage.now)
	if not body.is_built():
		_struck(event, where, stage)
		return
	_meet_shield(event, where, share, FcBlowLook.kind_of(weapon, look), weapon, look, stage)


## Lights the shield where the hit came through its outline, and returns that point relative to the
## body.
func _meet_shield(event: FcSimEvent, where: Vector3, share: float, blow: FcBlowLook.Kind, weapon: FcWeaponRecord, look: FcShotLook, stage: FcStage) -> Vector3:
	var way := _on_body(event.way)
	var local := _plating(where, way)
	if not _has_row(stage):
		return local
	if not _shield:
		_shield = FcShieldSkin.new(stage.blows, _row, model, length, weight)
		_shield.wear(_shield_look)
		body.add_child(_shield)
	var out := _out_at(local, way)
	var along := clampf(1.0 - absf(way.dot(out)) * 1.15, 0.0, 1.0)
	var took := event.amount
	var harm := maxf(took, 1.0)
	var colour := look.colour if look else Color(1.0, 0.6, 0.3)
	# A heavy slug looks heavy even if it does little damage to shields.
	var grown := _grown(event, weapon, stage)
	var force := sqrt(maxf(harm, look.damage * 0.6 if look else 0.0)) * grown
	_shield.is_out = body.is_out()
	if _shield.strike(blow, local, way, along, force, share, stage.now, colour, event.actor):
		var type := _shield.type
		var entry := FcBlowLook.on_shield(blow, type)
		body.knock(local, took / _strength * entry.knock * THROUGH_SHIELD)
		if entry.throws:
			# Beams, ion shots and some shields give the color of the weapon, all others that of the
			# shield.
			var is_weapons := blow in [FcBlowLook.Kind.BEAM, FcBlowLook.Kind.ION] or type >= FcShieldLook.Type.SMOOTH
			stage.effects.play(entry.throws, _thrown(local, way, along, harm * grown * grown, colour if is_weapons else _shield.colour))
	return local


## Returns roughly which way the hull faces at a point.
func _out_at(local: Vector3, way: Vector3) -> Vector3:
	if _in_space and absf(way.y) > STEEP:
		return FcSpaceShotLayer.never_upright(Vector3(0.0, -signf(way.y), 0.0))
	return Vector3(local.x, 0.0, local.z * 0.25).normalized()


## Returns how much larger a hit is drawn because it came from a large ship.
static func _grown(event: FcSimEvent, weapon: FcWeaponRecord, stage: FcStage) -> float:
	return FcShotLook.grown_by(stage.world.actor(event.actor), weapon.shown_size()) if weapon else 1.0


## Returns the scene for what flies off at a hit: outward if the shot came straight, along the hull
## if it grazed.
func _thrown(local: Vector3, way: Vector3, along: float, harm: float, colour: Color) -> FcEffects.FcScene:
	var scene := scene_at(body.global_transform * local, length)
	var out := _out_at(local, way)
	scene.along = (body.global_basis * (out - way * (1.0 - along) * 0.8 + way * along * 1.2)).normalized()
	scene.strength = clampf(sqrt(harm / 12.0), 0.4, 2.2)
	scene.colour = colour
	return scene


## Takes a row in the [FcBlowTable] at the first hit. Returns [code]false[/code] if none is free.
func _has_row(stage: FcStage) -> bool:
	if _row < 0:
		_row = stage.blows.take(self)
		if _row >= 0:
			body.show_value(&"row", _row)
	return _row >= 0


## Converts a direction on the plane to the axes of the body.
func _on_body(way: Vector2) -> Vector3:
	if _in_space:
		return (body.global_basis.inverse() * Vector3(way.x, _rise, way.y)).normalized()
	return (body.global_basis.inverse() * Vector3(way.x, 0.0, way.y) * Vector3(1.0, 0.0, 1.0)).normalized()


## Returns the point in the scene at which a hit crosses the outline of the ship.
func edge_at(event: FcSimEvent, where: Vector3) -> Vector3:
	_rise = event.rise.y
	return body.global_transform * _plating(where, _on_body(event.way))


## Returns the point in the scene at which a beam crosses the outline of the ship.
func edge_on_way(from: Vector3, to: Vector3) -> Vector3:
	_rise = to.y - from.y
	return body.global_transform * _plating(to, _on_body(Vector2(to.x - from.x, to.z - from.z)))


## Returns the point at which a hit crosses the outline of the ship, relative to the body. In 3D,
## [param where] belongs to the position of the ship after the last step.
func _plating(where: Vector3, way: Vector3) -> Vector3:
	var edge := model.boundary(body.is_out())
	if _in_space:
		var its := (Transform3D(FcInSpace.attitude_of(_in_space), FcInSpace.place_of(_in_space)) * TURNED).affine_inverse() * where
		return edge.meet_in_space(its, way) if edge and edge.outline and way != Vector3.ZERO else its.limit_length(length * 0.4)
	return edge.meet(body.global_transform.affine_inverse() * where, way) if edge and edge.outline and way != Vector3.ZERO else _on_hull(where)


## Shows a hit on the armor. The arguments are those of [method shield_struck]. Pass
## [code]true[/code] for [param shield_just_lost] if the shield went down in this step.
func armor_struck(event: FcSimEvent, where: Vector3, share: float, shield_just_lost: bool, weapon: FcWeaponRecord, look: FcShotLook, stage: FcStage) -> void:
	_rise = event.rise.y
	_alarm(stage.now)
	if not body.is_built():
		_struck(event, where, stage)
		return
	var blow := FcBlowLook.kind_of(weapon, look)
	var way := _on_body(event.way)
	var local := Vector3.ZERO
	if shield_just_lost or had_shield:
		# The shield held until now, or this hit goes through it.
		local = _meet_shield(event, where, share, blow if shield_just_lost else FcBlowLook.Kind.HOLE, weapon, look, stage)
		if shield_just_lost and _shield and _shield.give_out(local, stage.now):
			stage.effects.play(FcBlowLook.entry(FcBlowLook.Kind.SURGE).throws, scene_at(position, length))
	else:
		local = _plating(where, way)
	var took := event.amount
	var harm := maxf(took, 1.0)
	var shown := harm * pow(_grown(event, weapon, stage), 2.0)
	var entry := FcBlowLook.entry(blow)
	var out := _out_at(local, way)
	var along := clampf(1.0 - absf(way.dot(out)) * 1.15, 0.0, 1.0)
	body.knock(local, took / _strength * entry.knock)
	if not _has_row(stage):
		return
	if not _wounds:
		_wounds = FcWounds.new(stage.blows, _row, length)
		body.show_value(&"row", _row + FcBlowTable.HURT)
	if model.boundary() and model.boundary().outline and way != Vector3.ZERO:
		local = _wound_at(local, way, maxf(_wounds.size_of(blow, shown) * 0.9 + 1.0, length * 0.05))
	var colour := look.colour if look else Color(1.0, 0.6, 0.3)
	if _wounds.strike(blow, local, way, shown, stage.now, colour, event.actor) and entry.tears:
		stage.effects.play(entry.tears, _thrown(local, way, along, shown, colour))


## Returns where the mark of a hit is drawn, relative to the body: in 3D where it hit, otherwise on
## the upper side of the hull, which the camera sees.
func _wound_at(local: Vector3, way: Vector3, inward: float) -> Vector3:
	if _in_space:
		return model.boundary().meet_in_space(local, way, FcHullBoundary.MARGIN)
	return model.boundary().plating(local, way, inward)


## Shows a hit on a body that has no metal hull. See [method FcShipBody.is_built].
func _struck(event: FcSimEvent, where: Vector3, stage: FcStage) -> void:
	var local := _plating(where, _on_body(event.way))
	var harm := maxf(event.amount, 1.0)
	if body.take_blow(local, harm, stage.now):
		body.knock(local, event.amount / _strength)
		stage.effects.play(&"ether_struck", scene_at(body.global_transform * local, length))


## Returns the point on the hull, relative to the body, that is nearest to a point on the plane.
func _on_hull(where: Vector3) -> Vector3:
	var local := body.on_body(Vector2(where.x - ground.x, where.z - ground.z), model.size.y * 0.12)
	var half := model.size * 0.5
	var out := Vector2(local.x / half.x, local.z / half.z)
	out = out.limit_length(0.85)
	return Vector3(out.x * half.x, local.y, out.y * half.z)


# --- Leaving

## Starts to draw the departure. Call [method draw_exit] in every frame from then on.
func leave(how: FcActorView.Exit, stage: FcStage) -> void:
	if exit == Exit.NONE:
		exit = how
		_exit_at = stage.now


## Draws the departure. Returns [code]true[/code] once nothing is left to draw.
func draw_exit(stage: FcStage) -> bool:
	position += velocity * stage.seconds
	return body.let_go(stage.now - _exit_at)
