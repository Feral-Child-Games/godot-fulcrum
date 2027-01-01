class_name FcPlaySizes
extends Object
## Changes the size of ships, stations and gates to the sizes the campaign wants in play.
## [FcCampaignLoader] calls it once at the end of loading.
##
## Ships get a length from the [code]play_lengths[/code] of their class, or their own
## [code]fixed_size[/code]. Stations and gates are multiplied by
## [member FcCampaignRules.built_scale]. The result is stored in [code]play_size[/code], and mounts,
## outlines and zoom are adjusted to it. A campaign without these settings stays unchanged.
##
## A game can let the player choose how much of the change applies, from 0 (none) to 1 (all).

## Least distance between the edges of two stations or gates, in units.
const BESIDE := 60.0
const STEP := 10.0                  ## Distance by which a place is moved at a time to make room, in units.
## Distance between the outermost place and where ships can jump, in units.
const PAST := 300.0
## Shares for a setting with three choices.
const SHARES: Dictionary[String, float] = {"small": 0.0, "middle": 0.45, "bold": 1.0}


## Changes the sizes in a campaign. [param share] is how much of the change applies, from 0 to 1.
static func settle(campaign: FcCampaignDb, share: float) -> void:
	_settle_ships(campaign, share)
	var scale := _between(1.0, campaign.rules.built_scale, share)
	if scale != 1.0:
		_settle_places(campaign, scale)


## Returns exactly [param whole] at a share of 1, without rounding errors.
static func _between(before: float, whole: float, share: float) -> float:
	return whole if share >= 1.0 else lerpf(before, whole, share)


static func _settle_ships(campaign: FcCampaignDb, share: float) -> void:
	var classes := campaign.all(FcRecord.SHIP_CLASS)
	if not classes.any(func(its: FcWorldRecords.FcShipClass) -> bool: return not its.play_lengths.is_empty()):
		return
	var lengths: Dictionary[FcShipRecord, int] = {}
	for ship: FcShipRecord in campaign.all(FcRecord.SHIP):
		var its := FcShipClasses.of(campaign, ship)
		if its:                      # by the lengths of its files, before any of them changes
			ship.ship_class = its.id
		var before := campaign.length_of(ship)
		var whole := float(ship.fixed_size) if ship.fixed_size > 0 else _length(before, its)
		var after := whole if ship.fixed_size > 0 else _between(before, whole, share)
		lengths[ship] = roundi(after)
		if ship.zoom:                # what it says itself goes along as its class's does
			ship.zoom[1] = clampf(ship.zoom[1] * whole / after, ship.zoom[2], ship.zoom[0])
		if ship.shot_size > 0.0:
			ship.shot_size = _between(1.0, ship.shot_size, share)
		for slot in ship.slots + ship.rings:       # those its file names; a model's are read later
			slot.at *= after / before
			for i in slot.muzzles.size():
				slot.muzzles[i] *= after / before
		for i in ship.outline.size():
			ship.outline[i] *= after / before
	for ship in lengths:
		ship.play_size = lengths[ship]
	for its: FcWorldRecords.FcShipClass in classes:
		if its.play_lengths:
			_go_along(its, share)
			its.least_length = floori(_between(its.least_length, its.play_lengths[0], share))
			its.most_length = ceili(_between(its.most_length, its.play_lengths[1], share))
			its.play_lengths.clear()


## Adjusts what the class sets for ships at their full size to a smaller [param share]: the same
## zoom on the screen, and weaker changes to the size of shots and beams.
static func _go_along(its: FcWorldRecords.FcShipClass, share: float) -> void:
	if share >= 1.0:
		return
	var whole := (its.play_lengths[0] + its.play_lengths[1]) / maxf(its.least_length + its.most_length, 1.0)
	var part := lerpf(1.0, whole, share) / whole
	if its.zoom:
		its.zoom[1] = clampf(its.zoom[1] / part, its.zoom[2], its.zoom[0])
	its.shot_size = lerpf(1.0, its.shot_size, share)
	its.beam_width *= sqrt(part)


## Returns the length in play of a ship that is [param before] units long by its file.
static func _length(before: float, its: FcWorldRecords.FcShipClass) -> float:
	if not its or its.play_lengths.is_empty():
		return before
	if its.most_length <= 0 or its.play_lengths[1] <= 0.0:
		return maxf(before / maxf(its.least_length, 1.0), 1.0) * its.play_lengths[0]
	return remap(clampf(before, its.least_length, its.most_length), its.least_length, its.most_length,
			its.play_lengths[0], its.play_lengths[1])


## Scales stations and gates. Planets keep their size, because they are drawn far below the ships.
## Places that are drawn from a sprite also keep it, because the picture would become coarse.
static func _settle_places(campaign: FcCampaignDb, scale: float) -> void:
	var wide: Dictionary[FcStellarRecord, float] = {}
	for place: FcStellarRecord in campaign.all(FcRecord.STELLAR):
		if place.gate == FcStellarRecord.Gate.NONE and not place.has(&"station") and place.play_size <= 0:
			continue
		var look: FcWorldRecords.FcLook = campaign.find(FcRecord.SPRITE, place.look)
		var before := place.play_size if place.play_size > 0 else look.frame_size.x if look else 0
		if look and place.model.is_empty():
			wide[place] = before
			continue
		place.play_size = roundi(before * scale)
		wide[place] = place.play_size
	for system: FcSystemRecord in campaign.all(FcRecord.SYSTEM):
		_make_room(campaign, system, wide)


## Moves places apart that now overlap. The one farther from the middle of the system moves outward.
static func _make_room(campaign: FcCampaignDb, system: FcSystemRecord, wide: Dictionary[FcStellarRecord, float]) -> void:
	var placed: Array[FcStellarRecord] = []
	var places: Array[FcStellarRecord] = []
	places.assign(system.stellars.map(func(id: StringName) -> FcStellarRecord: return campaign.find(FcRecord.STELLAR, id)).filter(
			func(place: FcStellarRecord) -> bool: return wide.has(place)))
	places.sort_custom(func(a: FcStellarRecord, b: FcStellarRecord) -> bool: return a.position.length_squared() < b.position.length_squared())
	for place in places:
		var was := place.position
		var way := was.normalized() if was else Vector2.RIGHT
		while placed.any(func(other: FcStellarRecord) -> bool:
				return other.position.distance_to(place.position) < (wide[other] + wide[place]) * 0.5 + BESIDE):
			place.position = (place.position + way * STEP).round()
		if was.length() < system.jump_from and place.position != was:
			system.jump_from = maxf(system.jump_from, ceilf(place.position.length() + PAST))
		placed.append(place)
