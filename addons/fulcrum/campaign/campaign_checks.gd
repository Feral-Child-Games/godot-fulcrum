class_name FcCampaignChecks
extends RefCounted
## Checks that need the whole campaign, and values that are calculated once it is loaded.

## Kinds whose entries can have a model.
const WITH_MODEL: Array[StringName] = [FcRecord.SHIP, FcRecord.ACTOR, FcRecord.STELLAR, FcRecord.ASTEROID]

var _loader: FcCampaignLoader
var _db: FcCampaignDb


func _init(loader: FcCampaignLoader) -> void:
	_loader = loader
	_db = loader.db


# Completing one record

## Completes a record: names that default to that of the entry, links in both directions, and the
## range of a weapon.
static func complete(db: FcCampaignDb, record: FcRecord) -> void:
	var kind := FcKindTables.of(record.kind)
	for property in kind.named_after:
		if record.get(property) == "":
			record.set(property, record.name if record.name else String(record.id))
	if record is FcSystemRecord:
		for link: StringName in record.links:
			var other: FcSystemRecord = db.find(FcRecord.SYSTEM, link)
			if other and record.id not in other.links:
				other.links.append(record.id)
	elif record is FcWeaponRecord:
		if record.guidance == FcWeaponRecord.Guidance.BAY:
			record.ammo = FcWeaponRecord.Ammo.ROUNDS
		if record.ammo == FcWeaponRecord.Ammo.ROUNDS and record.ammo_weapon == &"":
			record.ammo_weapon = record.id
		record.reach = reach(db, record, [])
	if kind.completes:
		kind.completes.call(record)


## Returns the range of a weapon in units, including its submunitions. [param passed] holds the
## weapons that were counted already.
static func reach(db: FcCampaignDb, weapon: FcWeaponRecord, passed: Array) -> float:
	var own := weapon.beam_length if weapon.is_beam() else weapon.life * weapon.speed
	if weapon.sub_count < 1 or weapon in passed:
		return own
	if weapon.sub_weapon == weapon.id:
		return own * (1 + weapon.sub_limit)
	var part: FcWeaponRecord = db.find(FcRecord.WEAPON, weapon.sub_weapon)
	return own + (reach(db, part, passed + [weapon]) if part else 0.0)


## Sets the model of each entry for which there is one named after it, such as
## [code]models/ships/scout.glb[/code], or named after its look, such as
## [code]models/looks/scout.glb[/code]. The first wins, also over a model that the entry names.
static func find_models(db: FcCampaignDb, files: Dictionary[String, String]) -> void:
	for kind in WITH_MODEL:
		for record: FcRecord in db.all(kind):
			find_model(record, files)


## Sets the model of one entry in the same way.
static func find_model(record: FcRecord, files: Dictionary[String, String]) -> void:
	for path: String in [model_by_look(record), model_by_name(record)]:
		if path in files and (record.model == "" or "/models/" in record.model):
			record.model = files[path]


## Returns the path of a model for all entries with the same look.
static func model_by_look(record: FcRecord) -> String:
	return "models/looks/%s.glb" % record.look


## Returns the path of a model that is named after its entry.
static func model_by_name(record: FcRecord) -> String:
	return "models/%s/%s.glb" % [FcKindTables.of(record.kind).folder, record.id]


## Reads slots and shield outlines from the models of ships and actors that do not set them.
static func find_slots(db: FcCampaignDb) -> void:
	for ship: FcActorRecord in db.all(FcRecord.SHIP) + db.all(FcRecord.ACTOR):
		if ship.slots.is_empty() and ship.model:
			FcHullMarks.give_slots(ship, db.length_of(ship))
		if db.rules.own_outlines and ship.outline.is_empty():
			var ether := db.find(FcRecord.ETHER, ship.ether) as FcEtherRecord
			var whirl := db.find(FcRecord.WHIRL, ship.whirl) as FcWhirlRecord
			if whirl:
				ship.outline = whirl.outline(db.length_of(ship))
			elif ship.model:
				FcHullMarks.give_outline(ship, db.length_of(ship))
			elif ether:
				ship.outline = ether.outline(db.length_of(ship))
		join_slots(db, ship)


## Connects each slot to its mount kind and its ring. A kind that does not exist counts as a gun
## mount.
static func join_slots(db: FcCampaignDb, ship: FcActorRecord) -> void:
	for slot in ship.slots:
		slot.type = db.find(FcRecord.MOUNT_KIND, slot.kind)
		if not slot.type:
			slot.kind = &"gun"
			slot.type = db.find(FcRecord.MOUNT_KIND, slot.kind)
		for ring in ship.rings:
			if ring.part == slot.on:
				slot.ring = ring


# The whole campaign

## Checks the campaign as a whole.
func whole_campaign() -> void:
	_check_names()
	_check_map()
	_check_things()
	_check_words()
	for kind in FcKindTables.all:
		if kind.checks:
			kind.checks.call(_loader)


func _check_names() -> void:
	for kind in FcKindTables.all:
		for record: FcRecord in _db.all(kind.id) if kind.named == FcRecordKind.Named.NEEDED else []:
			if record.name == "":
				_warn(record, "", "this %s has no name, so players see \"%s\"." % [kind.spoken, record.id],
						"Add \"name\".")


func _check_map() -> void:
	var listed: Dictionary[StringName, bool] = {}
	for system: FcSystemRecord in _db.all(FcRecord.SYSTEM):
		for stellar in system.stellars:
			listed[stellar] = true
		if system.id in system.links:
			_warn(system, "links", "this system links to itself.", "Remove that link.")
		if system.average_ships > 0 and system.traffic.is_empty() and system.fleets.is_empty():
			_warn(system, "average_ships", "ships are wanted but traffic is empty, so only named people appear.", "", ["traffic", "fleets"])
	var whole := _map_is_whole()
	for stellar: FcStellarRecord in _db.all(FcRecord.STELLAR):
		if stellar.id not in listed and whole:
			_warn(stellar, "", "no system lists this, so it never appears.", "Add it to a system's stellars.")
		if stellar.gate == FcStellarRecord.Gate.HYPERGATE and stellar.gate_links.is_empty():
			_warn(stellar, "gate", "this hypergate leads nowhere.", "Add gate_links.", ["gate_links"])


## Returns [code]false[/code] if a system was left out or refers to something missing. A stellar
## that no system lists may belong there, so it is not reported.
func _map_is_whole() -> bool:
	return not _loader.left_out.keys().any(func(key: String) -> bool: return key.begins_with("system/")) \
			and not _loader.lacking.keys().any(func(name: String) -> bool: return "systems/" in name)


func _check_things() -> void:
	for weapon: FcWeaponRecord in _db.all(FcRecord.WEAPON):
		if weapon.guidance == FcWeaponRecord.Guidance.BAY and weapon.carried_ship == &"" \
				and _loader.place_of(weapon)[0] not in _loader.lacking:
			_error(weapon, "guidance", "a bay needs \"carried_ship\".", "Name the ship it launches.", ["carried_ship"])
		if weapon.is_beam() and weapon.beam_length <= 0.0:
			_warn(weapon, "guidance", "this beam has no beam_length, so it reaches nothing.", "", ["beam_length"])
		elif weapon.life <= 0.0 and weapon.guidance != FcWeaponRecord.Guidance.BAY:
			_warn(weapon, "guidance", "this weapon has no life, so its shots vanish at once.", "Add \"life\" in seconds.", ["life"])
		if weapon.takes_rank > 0 and weapon.max_rounds == 0:
			_warn(weapon, "takes_rank", "this bay has no max_rounds, so it never has room for another ship.", "Add \"max_rounds\".", ["max_rounds"])
		if weapon.follow_by_rank and weapon.guidance not in FcWeaponRecord.TURNING:
			_warn(weapon, "follow_by_rank", "this weapon does not turn by itself, so it follows nothing.", "", ["guidance"])
		if weapon.sub_weapon == weapon.id and weapon.sub_limit == 0:
			_warn(weapon, "sub_weapon", "this splits into itself for ever.", "Add \"sub_limit\".", ["sub_limit"])
	for ship: FcActorRecord in _db.all(FcRecord.SHIP) + _db.all(FcRecord.ACTOR):
		var stock := ship.stock()
		var left := FcShipMount.without_place(FcShipMount.fit(ship, stock, _db), stock, _db)
		for weapon in left:
			_warn(ship, "mounts", "%d of its %s have no mount to stand on." % [left[weapon], _db.find(FcRecord.WEAPON, weapon).name],
					"Give it more slots of the kind that weapon's mounts_on names.", ["slots", "model"])
	for look: FcWorldRecords.FcLook in _db.all(FcRecord.SPRITE):
		for sheet in look.sheets:
			_check_sheet(look, sheet)


## Checks that a sprite sheet can be divided into frames and has enough of them.
func _check_sheet(look: FcWorldRecords.FcLook, sheet: StringName) -> void:
	var size := FcMedia.size_of(look.sheets[sheet])
	if size == Vector2i.ZERO or look.frame_size.x < 1 or look.frame_size.y < 1:
		return
	var wanted := look.frames_per_turn * int(look.sets.get(sheet, 1))
	if size.x % look.frame_size.x or size.y % look.frame_size.y:
		_error(look, "sheets." + sheet, "the picture is %d x %d, which does not divide evenly into frames of %d x %d."
				% [size.x, size.y, look.frame_size.x, look.frame_size.y], "", ["frame_size"])
	else:
		var frames := size.x / look.frame_size.x * (size.y / look.frame_size.y)
		if frames < wanted:
			_error(look, "sheets." + sheet, "%d frames are needed, but the picture has %d." % [wanted, frames],
					"Check frame_size, frames_per_turn and sets.", ["frame_size", "frames_per_turn", "sets"])


## Warns about words that are used but that no entry defines, such as a misspelled class of factions.
func _check_words() -> void:
	var defined: Dictionary[StringName, Dictionary] = {}
	for pool in FcKindTables.pools:
		defined[pool] = {}
	for word in _loader.filler.words:
		if word.defines:
			defined[word.pool][word.word] = true
	var uses: Dictionary[String, Array] = {}
	for word in _loader.filler.words:
		if FcKindTables.pools[word.pool].size() > 1 and not word.defines and word.word not in defined[word.pool]:
			uses.get_or_add("%s/%s" % [word.pool, word.word], []).append(word)
	for key in uses:
		var first: FcRecordFiller.FcWord = uses[key][0]
		var more := " It is used in %d other places." % (uses[key].size() - 1) if uses[key].size() > 1 else ""
		_loader.report.warn(first.file.name, first.line, FcKindTables.pools[first.pool][1] % first.word + more,
				FcRecordFiller.suggest(first.word, defined[first.pool].keys()))


func _error(record: FcRecord, field: String, what: String, fix := "", also: Array[String] = []) -> void:
	var place := _loader.place_of(record, field, also)
	_loader.report.error(place[0], place[1], what, fix)


func _warn(record: FcRecord, field: String, what: String, fix := "", also: Array[String] = []) -> void:
	var place := _loader.place_of(record, field, also)
	_loader.report.warn(place[0], place[1], what, fix)
