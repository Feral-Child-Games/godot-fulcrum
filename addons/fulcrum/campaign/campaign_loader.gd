class_name FcCampaignLoader
extends RefCounted
## Loads a campaign and its plug-ins into one [FcCampaignDb]. [FcCampaigns] calls it.
##
## A file of a plug-in replaces the entry with the same id, or changes it if the file sets
## [code]edit[/code]. Entries with [code]like[/code] are made at the end, by [FcEntryCopies].

## Folders that hold files other than entries.
const MEDIA_FOLDERS: Array[String] = ["art", "models", "close-up", "sounds", "music"]
## Reason that the player sees for an entry that was left out.
const LEFT_OUT := "this %s was left out because of a mistake in it."

var db: FcCampaignDb                ## The campaign that is being loaded.
var report: FcCampaignReport        ## Errors and warnings.
var filler: FcRecordFiller
var copies: FcEntryCopies
## Full path of each file by its path in the campaign. The last plug-in wins.
var files: Dictionary[String, String] = {}
## For each record, its [FcJsonFile] and those that have changed it.
var read_from: Dictionary[RefCounted, Array] = {}
## Models that cannot be used, by their path in the campaign.
var damaged: Dictionary[String, bool] = {}
## The file of each entry that was left out because of a mistake, by kind and id, such as
## [code]ship/scout[/code].
var left_out: Dictionary[String, FcJsonFile] = {}
## Names of files that refer to something that does not exist.
var lacking: Dictionary[String, bool] = {}

## Titles of the plug-ins that wrote an entry, by kind and id, in loading order.
var _writers: Dictionary[String, Array] = {}
var _known_clashes: Array[String] = []
## Names of the files that refer to an entry that was left out, by its kind and id.
var _missed: Dictionary[String, Dictionary] = {}


## Loads a campaign and its plug-ins. If they cannot be used, the result is empty, and its findings
## say why. [param share] is how much ships change to the sizes of their classes; see [FcPlaySizes].
func load_layers(info: FcCampaignInfo, plugins: Array[FcCampaignInfo], share: float) -> FcLoadedCampaign:
	var made := FcLoadedCampaign.new()
	made.info = info
	made.rules = FcManifest.rules_class.new()
	made.plugins = plugins
	made.title = info.title
	_begin(made, made.findings)
	report.problems.append_array(info.findings.problems)
	if info.is_plugin:
		report.error(FcManifest.FILE, 0, "%s is a plug-in." % info.title, "Choose a campaign to add it to.")
	elif info.usable and _usable(info.id, plugins):
		var all_rules := FcCampaignInfo.new()
		all_rules.rules = info.rules.duplicate()
		for plugin in plugins:
			all_rules.rules.merge(plugin.rules, true)
		made.rules = FcManifest.make_rules(all_rules)
		made.hashes[info.id] = _read_layer(info, "")
		for plugin in plugins:
			made.hashes[plugin.id] = _read_layer(plugin, plugin.folder.get_file() + "/")
		_settle(share)
		_check_rules(made)
		FcCampaignChecks.new(self).whole_campaign()
	made.files = files
	made.clashes = _known_clashes
	made.stamp = stamp_of(info, plugins)
	made.problems = report.errors()
	return made


## Loads plug-ins into a campaign that is loaded already, such as one from an [FcGameReader], and
## returns the findings.
func add_layers(onto: FcCampaignDb, plugins: Array[FcCampaignInfo], share: float) -> FcCampaignReport:
	_begin(onto, FcCampaignReport.new())
	if _usable("", plugins):
		for plugin in plugins:
			onto.hashes[plugin.id] = _read_layer(plugin, plugin.folder.get_file() + "/")
			FcManifest.apply_rules(onto.rules, plugin)
		_settle(share)
	onto.files = files
	db.problems.append_array(report.errors())
	return report


## Returns a hash that changes when a file is added, removed or saved.
static func stamp_of(info: FcCampaignInfo, plugins: Array[FcCampaignInfo]) -> int:
	var seen := []
	for layer: FcCampaignInfo in [info] + plugins:
		var found: Dictionary[String, String] = {}
		_list(layer.folder, "", found, null, "")
		for relative in found:
			seen.append([relative, FileAccess.get_modified_time(found[relative])])
	return hash(seen)


## Returns the file name and line of a field, for messages about a loaded record. If the entry does
## not set the field, returns the place in the entry that it copies. [param also] names other fields
## that can have caused the same problem. If the entry sets one of them, returns that place.
func place_of(record: FcRecord, field := "", also: Array[String] = []) -> Array:
	var names := [field.get_slice(".", 0).get_slice("[", 0)] + also
	var from := record
	while from and field:
		var written := copies.files_of(from)
		for i in range(written.size() - 1, -1, -1):
			var file: FcJsonFile = written[i]
			for name: String in names:
				for action: String in ["", "add"]:
					var said: Variant = file.data.get(action) if action else file.data
					if said is Dictionary and name in said:
						return [file.name, file.line_of(FcRecordFiller._join(action, field if name == names[0] else name))]
		from = copies.like.get(from)
	return [read_from[record][0].name if record in read_from else record.source, 0]


func _begin(into: FcCampaignDb, reporting: FcCampaignReport) -> void:
	db = into
	report = reporting
	filler = FcRecordFiller.new(db, report)
	copies = FcEntryCopies.new(self)


func _usable(campaign_id: String, plugins: Array[FcCampaignInfo]) -> bool:
	var usable := true
	for plugin in plugins:
		usable = usable and plugin.usable
		for problem in plugin.findings.problems:
			problem.file = plugin.folder.get_file().path_join(FcManifest.FILE)
			report.problems.append(problem)
	return FcManifest.check_set(campaign_id, plugins, report) and usable


# Reading

## Reads one folder and returns a hash of its content.
func _read_layer(info: FcCampaignInfo, shown_before: String) -> String:
	var found: Dictionary[String, String] = {}
	_list(info.folder, "", found, report, shown_before)
	for relative in found:
		if relative.begins_with("models/") and relative.get_extension() == "glb":      # another ship: how the one before it looked close up goes with it
			files.erase("close-up/" + relative.get_file())
	var fingerprint := HashingContext.new()
	fingerprint.start(HashingContext.HASH_SHA256)
	var media: Array[String] = []
	media.assign(found.values().filter(func(path: String) -> bool: return path.get_extension().to_lower() not in ["json", "txt"]))
	var marks := FcFileMarks.of(media)
	var edits: Array[Array] = []
	var ids_here: Dictionary[String, String] = {}
	var odd_folders: Dictionary[String, bool] = {}
	for relative in found:
		var path := found[relative]
		var shown := shown_before + relative
		var folder := relative.get_slice("/", 0)
		var type := relative.get_extension().to_lower()
		if type != "glb" or FcModelChecks.passes(path, shown, filler):
			files[relative] = path
			damaged.erase(relative)
		else:
			damaged[relative] = true
		var is_words := type == "json" or type == "txt"
		fingerprint.update((relative + "\n").to_utf8_buffer())
		if is_words:
			var bytes := FileAccess.get_file_as_bytes(path)
			if bytes:
				fingerprint.update(bytes)
		else:
			fingerprint.update(marks[path].to_utf8_buffer())
		if folder in ["models", "close-up"] and type == "json":
			var settings := FcJsonFile.read(path, shown, report)
			var wrong := FcMedia.settings_problem(settings.data)
			if wrong:
				report.error(shown, 0, wrong + ".")
		if relative == FcManifest.FILE or folder in MEDIA_FOLDERS or folder == "schema":     # the author's field list
			continue
		var kind := FcKindTables.in_folder(folder)
		if "/" not in relative or not kind:
			if "/" in relative and folder not in odd_folders:
				odd_folders[folder] = true
				report.error(shown_before + folder, 0, "this game has no kind of entry called %s, so the folder was ignored." % folder,
						FcRecordFiller.suggest(folder, FcKindTables.all.map(func(one: FcRecordKind) -> String: return one.folder) + MEDIA_FOLDERS))
			elif "/" not in relative and type == "json":
				report.error(shown, 0, "entries must be in a folder for their kind, such as ships.")
			continue
		if not is_words or (type == "txt" and folder != "text"):
			report.warn(shown, 0, "this file does not belong in %s and was ignored." % folder,
					"Pictures go in art, models in models, sounds in sounds.")
			continue
		var id := relative.get_file().get_basename()
		if not FcRecordFiller.is_id(id):
			report.error(shown, 0, "the file name is the entry's id and can use only a-z, 0-9, _ and -.",
					"Rename it to %s.%s." % [FcRecordFiller.as_id(id), type])
			continue
		var key := "%s/%s" % [kind.id, id]
		if key in ids_here:
			report.error(shown, 0, "%s has the same name, and names must differ within a kind." % ids_here[key],
					"Rename one of them.")
			continue
		ids_here[key] = shown
		if type == "txt":
			_read_words(id, path, shown, info)
			continue
		var file := FcJsonFile.read(path, shown, report)
		file.plugin = info.title if info.is_plugin else ""
		if not file.ok:
			_leave_out(kind.id, id, file)
		elif file.data.get("edit") == true:
			edits.append([kind.id, id, file])
		elif FcEntryCopies.is_one(file):
			_note_writer(kind.id, id, info, true)
			copies.put_aside(key, file)
		else:
			_read_entry(kind.id, id, file, info)
	# Edits come last, so they can change entries of their own layer too.
	for edit in edits:
		_edit_entry(edit[0], edit[1], edit[2], info)
	return FcCampaignDb.WHOLE + fingerprint.finish().hex_encode().left(16)


## Reads a new entry.
func _read_entry(kind: StringName, id: String, file: FcJsonFile, info: FcCampaignInfo) -> void:
	var record := FcKindTables.of(kind).make(id)
	record.source = file.name
	if not filler.fill(record, file):
		_leave_out(kind, id, file)
		return
	left_out.erase("%s/%s" % [kind, id])
	copies.replace("%s/%s" % [kind, id], file)
	read_from[record] = [file]
	_note_writer(kind, id, info, true)
	db.put(record)


## Applies a file with [code]"edit": true[/code] and notes it as a change by a plug-in.
func _edit_entry(kind: StringName, id: String, file: FcJsonFile, info: FcCampaignInfo) -> void:
	if FcEntryCopies.is_one(file):
		var word := "like" if "like" in file.data else "abstract"
		report.error(file.name, file.line_of(word), "\"%s\" and \"edit\" do not go together, so this file was ignored." % word,
				"Without \"edit\" it is a new entry, without \"%s\" it changes the one that is there." % word)
	elif _change(kind, id, file):
		db.replaced.append("%s '%s' changed by %s" % [FcKindTables.of(kind).spoken, id, file.name])
		_note_writer(kind, id, info, false)


## Applies a file with [code]"edit": true[/code]. Returns [code]false[/code] if there is no such
## entry.
func _change(kind: StringName, id: String, file: FcJsonFile) -> bool:
	if copies.edit("%s/%s" % [kind, id], file):
		return true
	var record := db.find(kind, id)
	var spoken := FcKindTables.of(kind).spoken
	if not record:
		var reason: FcJsonFile = left_out.get("%s/%s" % [kind, id])
		if reason:
			report.error(file.name, 0, "the %s it edits was left out because of a problem in %s." % [spoken, reason.name])
		else:
			var line := file.line_of("edit")
			var near := FcRecordFiller.suggest(id, _ids(kind) + copies.ids(kind))
			report.error(file.name, line, "there is no %s \"%s\" to edit." % [spoken, id],
					near + " Rename this file to match." if near else "Remove \"edit\" to make a new one.")
		return false
	filler.edit(record, file)
	read_from.get_or_add(record, []).append(file)
	record.source += ", changed by " + file.name
	return true


## Reads a [code].txt[/code] file as a text entry.
func _read_words(id: String, path: String, shown: String, info: FcCampaignInfo) -> void:
	var words := FcKindTables.of(FcRecord.TEXT).make(id) as FcWorldRecords.FcText
	words.source = shown
	words.body = FileAccess.get_file_as_string(path).strip_edges()
	if words.body == "":
		report.warn(shown, 0, "this file is empty.")
	var file := FcJsonFile.new()
	file.name = shown
	file.text = words.body
	read_from[words] = [file]
	var note := FcRecordFiller.FcWritten.new()
	note.file = file
	note.type = FcField.Type.PROSE
	note.text = words.body
	filler.scripts.append(note)
	copies.replace("%s/%s" % [FcRecord.TEXT, id], file)
	_note_writer(FcRecord.TEXT, id, info, true)
	db.put(words)


## Notes an entry that cannot be used, unless an earlier folder has one that can.
func _leave_out(kind: StringName, id: String, file: FcJsonFile) -> void:
	if not db.find(kind, id):
		left_out["%s/%s" % [kind, id]] = file


## Notes which plug-ins write an entry, and reports a clash if one replaces what another has
## written. It is no clash if the later one only edits it.
func _note_writer(kind: StringName, id: String, info: FcCampaignInfo, whole: bool) -> void:
	if not info.is_plugin:
		return
	var writers: Array = _writers.get_or_add("%s/%s" % [kind, id], [])
	if writers and whole:
		_known_clashes.append("%s \"%s\": %s wins over %s." % [FcKindTables.of(kind).spoken, id, info.title,
				" and ".join(writers)])
	if info.title not in writers:
		writers.append(info.title)


## Removes the clashes of a plug-in whose entry cannot be used.
func forget_clash(kind: StringName, id: String, title: String) -> void:
	_known_clashes.assign(_known_clashes.filter(func(line: String) -> bool:
		return not title or not line.begins_with("%s \"%s\": %s wins over " % [FcKindTables.of(kind).spoken, id, title])))


## Collects all files of the allowed types in a fixed order. Links are ignored, because they could
## lead out of the folder.
static func _list(folder: String, inside: String, found: Dictionary[String, String],
		telling: FcCampaignReport, shown_before: String) -> void:
	var access := DirAccess.open(folder.path_join(inside))
	if not access:
		return
	var names := Array(access.get_files())
	names.sort()
	for name: String in names:
		var relative := inside.path_join(name)
		var type := name.get_extension().to_lower()
		if name.begins_with(".") or type in ["import", "uid", "md", ""]:
			continue
		if access.is_link(name):
			if telling:
				telling.error(shown_before + relative, 0, "links are not allowed, so it was ignored.",
						"Put the file itself here.")
		elif type not in FcManifest.ALLOWED_TYPES:
			if telling:
				telling.warn(shown_before + relative, 0, "campaigns cannot hold .%s files, so it was ignored." % type)
		else:
			found[relative] = folder.path_join(relative)
	var folders := Array(access.get_directories())
	folders.sort()
	for name: String in folders:
		if name.begins_with("."):
			continue
		if access.is_link(name):
			if telling:
				telling.error(shown_before + inside.path_join(name), 0, "links are not allowed, so it was ignored.",
						"Put the folder itself here.")
		else:
			_list(folder, inside.path_join(name), found, telling, shown_before)


# Once everything is read

## Checks and completes everything once all files are read.
func _settle(share: float) -> void:
	copies.make()
	for waiting in filler.pending:
		match waiting.type:
			FcField.Type.REF:
				_settle_ref(waiting)
			FcField.Type.SOUND:
				if not _has_sound(waiting.wanted):
					report.error(waiting.file.name, waiting.line, "\"%s\" is \"%s\", but there is no sounds/%s.ogg."
							% [waiting.field, waiting.wanted, waiting.wanted],
							FcRecordFiller.suggest(waiting.wanted, _ids(&"sound")))
					_take_out(waiting)
			_:
				_settle_media(waiting)
	for key in left_out:
		var kind := FcKindTables.of(key.get_slice("/", 0))
		if kind.says_why and not left_out[key].data.get("abstract"):       # it has a name and nothing else, so that a list of them can say why
			var broken := kind.make(key.get_slice("/", 1))
			broken.name = broken.id
			broken.refused = left_out[key].blame(0, LEFT_OUT % kind.spoken)
			db.put(broken)
		var wanted_by: Array = _missed.get(key, {}).keys()
		if wanted_by:
			report.error(left_out[key].name, 0, "this %s was left out until that is fixed, so it is missing from %s."
					% [kind.spoken,
					", ".join(wanted_by.slice(0, 6)) + (" and %d more" % (wanted_by.size() - 6) if wanted_by.size() > 6 else "")])
	_check_scripts()
	for record in read_from:
		FcCampaignChecks.complete(db, record)
	FcCampaignChecks.find_models(db, files)
	copies.find_models(files)
	for record in read_from:
		if record is FcActorRecord or record is FcStellarRecord:
			FcModelChecks.check_parts(record, self)
		if record is FcShipRecord:
			_check_class(record)
		elif record is FcActorRecord:
			_check_guns(record)
		if record is FcActorRecord:
			_check_outline(record)
		if record is FcWeaponRecord:
			_check_shots(record)
	FcPlaySizes.settle(db, share)
	FcShipClasses.settle(db)
	_check_layers()
	_check_rigid()
	FcCampaignChecks.find_slots(db)


## Warns if a ship is too long or too short for its class, or if a tag has no effect with its
## movement.
func _check_class(ship: FcShipRecord) -> void:
	var wrong := FcShipClasses.misfit(db, ship)
	for field: String in ["class", "play_size", "look", "length"]:
		if wrong and read_from[ship].any(func(file: FcJsonFile) -> bool: return field in file.data):
			var place := place_of(ship, field)
			report.warn(place[0], place[1], "this ship does not fit its class: %s." % wrong,
					"Change its class, or how long it is with \"play_size\".")
			break
	var moves: Variant = ship.own_rules.get("movement")
	if ship.has(&"inertialess") and (moves is FcDrift or moves is FcDirectional):
		var place := place_of(ship, "rules.movement")
		report.warn(place[0], place[1], "the tag \"inertialess\" does not change how a ship moves that moves this way. Only the glow of its engines, and from how near another pilot boards with it, go by it.", "Take the tag away, or \"movement\" out.")


## Removes weapons that only a ship can have, such as bays, from an actor, and reports them.
func _check_guns(actor: FcActorRecord) -> void:
	for i in range(actor.mounts.size() - 1, -1, -1):
		var weapon: FcWeaponRecord = db.find(FcRecord.WEAPON, actor.mounts[i].weapon)
		if not weapon:
			continue
		var needs := "is a bay" if weapon.guidance == FcWeaponRecord.Guidance.BAY else "burns fuel" if weapon.ammo == FcWeaponRecord.Ammo.FUEL \
				else "waits for a fighter in a bay" if weapon.has(&"needs_key_fighter") \
				else "is a tractor beam" if weapon.is_beam() and weapon.impact < 0.0 else ""
		if needs:
			var place := place_of(actor, "mounts[%d].weapon" % i)
			report.error(place[0], place[1], "the weapon \"%s\" %s, which only a ship can have." % [weapon.id, needs], "Give it another, or make it a ship.")
			actor.mounts.remove_at(i)


## Warns if the movement of a weapon has no effect on its shots.
func _check_shots(weapon: FcWeaponRecord) -> void:
	var by := weapon.guidance
	var steers := by == FcWeaponRecord.Guidance.HOMING
	var place := place_of(weapon, "movement")
	if weapon.movement and (weapon.is_beam() or by == FcWeaponRecord.Guidance.BAY):
		report.warn(place[0], place[1], "\"movement\" does nothing here, for a beam or a bay has no shots that fly.", "Take it out.")
	elif weapon.movement is FcDirectional and not steers or weapon.movement is FcDrift and weapon.movement is not FcGodotRigid and not steers and by != FcWeaponRecord.Guidance.ROCKET:
		report.warn(place[0], place[1], "\"movement\" does nothing here, for these shots neither steer nor have a motor.", "Take it out, or change \"guidance\".")


## Reports collision layers that have no effect, and tags that contradict them.
func _check_layers() -> void:
	var on := FcCollisionLayers.SHIPS | FcCollisionLayers.PLANET_CLASS | FcCollisionLayers.ROCKS
	for each: FcWorldRecords.FcShipClass in db.all(FcRecord.SHIP_CLASS):
		on |= FcCollisionLayers.bits(db, each.collision_layer)
	for ship: FcActorRecord in db.all(FcRecord.SHIP) + db.all(FcRecord.ACTOR):
		on |= ship.layer_bits
	for said: FcWorldRecords.FcCollision in db.all(FcRecord.COLLISION):
		FcCollisionLayers.bits(db, said.between)
	var told: Dictionary[String, bool] = {}
	for word in filler.words:
		if word.pool != &"layer" or told.has(word.word):
			continue
		told[word.word] = true
		if db.layers[word.word] == 0:
			report.error(word.file.name, word.line, "\"%s\" is one collision layer more than the %d there can be, so nothing meets it." % [word.word, FcCollisionLayers.MOST],
					"Use one that is there: a ship can be on several, and a weapon meet several.")
		elif not db.layers[word.word] & on:
			report.warn(word.file.name, word.line, "no class, ship or actor is on the collision layer \"%s\"." % word.word,
					FcRecordFiller.suggest(word.word, db.layers.keys().filter(func(other: StringName) -> bool: return db.layers[other] & on)))
	for record in read_from:
		var weapon := record as FcWeaponRecord
		if record is FcShipRecord and record.has(&"planet_class") and not record.layer_bits & FcCollisionLayers.PLANET_CLASS:
			_say_opposite(record, "collision_layer", "planet_class", "names other layers")
		elif weapon and weapon.has(&"planet_class") and not weapon.mask_bits & FcCollisionLayers.PLANET_CLASS:
			_say_opposite(record, "collision_mask", "planet_class", "names other layers")
		elif weapon and weapon.has(&"passes_rocks") and weapon.mask_bits & FcCollisionLayers.ROCKS:
			_say_opposite(record, "collision_mask", "passes_rocks", "names rocks")


## Warns about ships and asteroids that Godot's physics moves but that collide with nothing.
func _check_rigid() -> void:
	var met := 0
	for said: FcWorldRecords.FcCollision in db.all(FcRecord.COLLISION):
		met |= FcCollisionLayers.bits(db, said.between)
	var rigid: Dictionary[FcRecord, int] = {}
	for ship: FcShipRecord in db.all(FcRecord.SHIP):
		if FcShipClasses.rules_of(db, ship).movement is FcGodotRigid:
			rigid[ship] = ship.layer_bits
	for kind: FcWorldRecords.FcAsteroid in db.all(FcRecord.ASTEROID):
		if kind.movement is FcGodotRigid:
			rigid[kind] = FcCollisionLayers.ROCKS
	for record in rigid:
		var place := place_of(record, "collision_layer", ["movement", "class"])
		if not rigid[record] & met:
			report.warn(place[0], place[1], "Godot's physics moves it, but it passes through all others, for no entry of collisions/ names a layer it is on.",
					"Add one, such as { \"between\": [\"%s\", \"ships\"] }." % db.layers.find_key(rigid[record] & -rigid[record]))
		elif not rigid[record] & met & FcCollisionLayers.GODOTS:
			report.warn(place[0], place[1], "its collision layer is past the 32 that Godot's physics has, so none that it moves meet it.", "Use fewer layers.")


func _say_opposite(record: FcRecord, field: String, tag: String, says: String) -> void:
	var place := place_of(record, field, ["tags"])
	report.warn(place[0], place[1], "%s %s, and the tag %s says the opposite. The layers hold." % [field, says, tag],
			"Take out the tag, or change the layers.")


## Reports and removes an outline without an area, because nothing could hit it.
func _check_outline(ship: FcActorRecord) -> void:
	if ship.outline and Geometry2D.convex_hull(ship.outline).size() < 4:        # it ends where it began
		var place := place_of(ship, "outline")
		report.error(place[0], place[1], "\"outline\" has no room inside, so nothing could hit it.",
				"Give at least three points, going round.")
		ship.outline = PackedVector2Array()


## Reports rules that name an entry that does not exist, and clears them.
func _check_rules(made: FcLoadedCampaign) -> void:
	for name in FcManifest.rule_entries:
		var kind := FcManifest.rule_entries[name]
		var id: StringName = made.rules.get(name)
		if id == &"" or db.find(kind, id):
			continue
		for layer: FcCampaignInfo in [made.info] + made.plugins:
			if str(layer.rules.get(name, "")) == id:
				var shown := FcManifest.FILE if layer == made.info else layer.folder.get_file().path_join(FcManifest.FILE)
				var file := FcJsonFile.read(layer.folder.path_join(FcManifest.FILE), shown, FcCampaignReport.new())
				report.error(shown, file.line_of("rules." + name), "%s \"%s\" does not exist."
						% [FcKindTables.of(kind).spoken, id], FcRecordFiller.suggest(id, _ids(kind)))
		made.rules.set(name, &"")


## Checks that an entry exists, and otherwise reports it and removes the reference.
func _settle_ref(waiting: FcRecordFiller.FcPending) -> void:
	for kind in waiting.kinds:
		if db.find(kind, waiting.wanted):
			return
	lacking[waiting.file.name] = true
	var record := waiting.record if FcKindTables.of(waiting.record.kind).says_why else null
	var was_sound: bool = record and not record.why_not()
	_take_out(waiting)
	var names := []
	for kind in waiting.kinds:
		var key := "%s/%s" % [kind, waiting.wanted]
		if key in left_out:
			_missed.get_or_add(key, {})[waiting.file.name] = true
			if was_sound:
				record.refused = left_out[key].blame(0, LEFT_OUT % FcKindTables.of(kind).spoken)
			return
		names.append_array(_ids(kind))
	var fix := FcRecordFiller.suggest(waiting.wanted, names)
	if fix == "":
		var type := "txt" if waiting.kinds[0] == FcRecord.TEXT else "json"
		fix = "Make %s/%s.%s, or name one that exists." % [FcKindTables.of(waiting.kinds[0]).folder, waiting.wanted, type]
	var wrong := "%s \"%s\" does not exist." % [" or ".join(waiting.kinds.map(
			func(kind: StringName) -> String: return FcKindTables.of(kind).spoken)), waiting.wanted]
	if waiting.kinds.any(func(kind: StringName) -> bool: return "%s/%s" % [kind, waiting.wanted] in copies.bases):
		wrong = "\"%s\" is abstract, so it is not in the game." % waiting.wanted
		fix = "Name one that is like it."
	report.error(waiting.file.name, waiting.line, wrong, fix)
	if was_sound:
		record.refused = waiting.file.blame(waiting.line, wrong)


## Checks a picture or model and stores its full path, or reports it and removes the reference.
func _settle_media(waiting: FcRecordFiller.FcPending) -> void:
	if waiting.wanted in damaged and waiting.wanted not in files:       # reported already
		_take_out(waiting)
		return
	var types := FcMedia.MODEL_TYPES if waiting.type == FcField.Type.MODEL else FcMedia.PICTURE_TYPES
	var wrong := ""
	var fix := ""
	if waiting.wanted.get_extension().to_lower() not in types:
		wrong = "\"%s\" is \"%s\", which is not a %s." % [waiting.field, waiting.wanted,
				"3D model" if waiting.type == FcField.Type.MODEL else "picture"]
		fix = "It can be a .%s file." % " or .".join(types)
	elif waiting.wanted not in files:
		wrong = "%s does not exist." % waiting.wanted
		fix = FcRecordFiller.suggest(waiting.wanted, files.keys().filter(func(path: String) -> bool:
			return path.get_extension().to_lower() in types))
	else:
		wrong = FcMedia.check(files[waiting.wanted])
		wrong = "%s %s." % [waiting.wanted, wrong] if wrong else ""
	if wrong:
		report.error(waiting.file.name, waiting.line, wrong, fix)
		_take_out(waiting)
	elif waiting.holder is Object:
		if waiting.holder.get(waiting.slot) == waiting.wanted:
			waiting.holder.set(waiting.slot, files[waiting.wanted])
	elif waiting.slot is Dictionary:        # the line of a list that would go without it
		waiting.slot[waiting.field] = files[waiting.wanted]
	elif waiting.holder[waiting.slot] == waiting.wanted:
		waiting.holder[waiting.slot] = files[waiting.wanted]


## Removes a reference that does not work from its record.
func _take_out(waiting: FcRecordFiller.FcPending) -> void:
	if waiting.holder is Object:
		if waiting.holder.get(waiting.slot) is StringName or waiting.holder.get(waiting.slot) is String:
			if waiting.holder.get(waiting.slot) == waiting.wanted:
				waiting.holder.set(waiting.slot, "")
		elif waiting.holder.get(waiting.slot) is FcWorldRecords.FcPlace:
			waiting.holder.set(waiting.slot, FcWorldRecords.FcPlace.new())
	elif waiting.holder != null:
		waiting.holder.erase(waiting.slot)


## Checks all conditions, scripts and texts.
func _check_scripts() -> void:
	var set_bits: Dictionary[String, bool] = {}
	var tested: Array[Array] = []
	for note in filler.scripts:
		var check := FcScriptText.new(_exists, _ids)
		match note.type:
			FcField.Type.CONDITION: check.check_condition(note.text)
			FcField.Type.SCRIPT: check.check_script(note.text)
			_: check.check_words(note.text)
		for fault in check.faults:
			if note.field:
				report.error(note.file.name, note.line, "\"%s\", character %d: %s" % [note.field, fault.at, fault.what], fault.fix)
			else:
				report.error(note.file.name, note.text.left(fault.at - 1).count("\n") + 1, fault.what, fault.fix)
		set_bits.merge(check.set_bits)
		for bit in check.tested_bits:
			tested.append([bit, note])
	if db is not FcLoadedCampaign:
		return                          # the campaign's own marks are not known here
	for pair in tested:
		if pair[0] not in set_bits:
			report.warn(pair[1].file.name, pair[1].line, "nothing ever sets the mark b:%s." % pair[0],
					FcRecordFiller.suggest(pair[0], set_bits.keys()))


func _exists(kind: StringName, id: String) -> bool:
	return _has_sound(id) if kind == &"sound" else db.find(kind, id) != null


func _has_sound(id: String) -> bool:
	return FcMedia.SOUND_TYPES.any(func(type: String) -> bool: return "sounds/%s.%s" % [id, type] in files)


## Returns the ids of a kind, to suggest one in a message. Texts that were written in the field of
## another entry are left out.
func _ids(kind: StringName) -> Array:
	if kind == &"sound":
		return files.keys().filter(func(path: String) -> bool: return path.begins_with("sounds/")) \
				.map(func(path: String) -> String: return path.get_file().get_basename())
	return db.all(kind).map(func(record: FcRecord) -> String: return record.id) \
			.filter(func(id: String) -> bool: return "." not in id)
