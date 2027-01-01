class_name FcCampaignCheck
extends Object
## Command-line check of a campaign or plug-in. See [method FcCampaigns.validate].


static var _finished := false


## Checks a campaign or plug-in and prints all problems. For a plug-in, the folder it is in and
## [param more_folders] are searched for the campaign it is for and the plug-ins it requires.
## [param on] is the path of the campaign instead, or of a game that an [FcGameReader] can open.
## Returns an exit code: 0 without errors, 1 with errors, and 3 if the check itself failed.
static func run(folder: String, more_folders: PackedStringArray, on := "") -> int:
	_finished = false
	var code := _run(folder, more_folders, on)
	return code if _finished else 3


static func _run(folder: String, more_folders: PackedStringArray, on: String) -> int:
	folder = ProjectSettings.globalize_path(folder)
	var info := FcCampaigns.info(folder)
	folder = info.folder            # as the loader writes it, however it was typed
	if not info.usable:
		return _print(folder, info.findings, "")
	if not info.is_plugin:
		return _finish(folder, FcCampaigns.load(info))
	var beside := FcCampaigns.scan(more_folders + PackedStringArray([folder.get_base_dir()]))
	beside.reverse()                # what lies beside it comes before what the game has
	var plugins: Array[FcCampaignInfo] = []
	var base: FcCampaignInfo = null
	var owned := FcGameReader.look_at(on) if on else null
	if on and not owned.is_campaign:
		base = FcCampaigns.info(on)
	for other in beside:
		if other.is_plugin and other.id in info.requires:
			plugins.append(other)
		elif not base and not other.is_plugin and (info.made_for.is_empty() or other.id in info.made_for):
			base = other
	if owned and owned.is_campaign:
		return _finish_on_owned(folder, info, FcCampaigns.default_order(plugins), owned, on)
	if not base:
		var wanted := " or ".join(info.made_for) if info.made_for else "any campaign"
		info.findings.error(FcManifest.FILE, 0, "this plug-in is for %s, which was not found." % wanted,
				"Put that campaign's folder beside this one, or name it with --on.")
		return _print(folder, info.findings, "")
	plugins = FcCampaigns.default_order(plugins)
	plugins.append(info)
	return _finish(folder, FcCampaigns.load(base, plugins))


## Checks a plug-in together with a game that an [FcGameReader] can open.
static func _finish_on_owned(folder: String, info: FcCampaignInfo, plugins: Array[FcCampaignInfo], owned: FcGameReader.FcFound, on: String) -> int:
	var opened := owned.reader.open(on, owned.game, [], func(_doing: String) -> void: pass)
	if not opened.db:
		info.findings.error(FcManifest.FILE, 0, "%s cannot be read." % on, " ".join(opened.problems))
		return _print(folder, info.findings, "")
	plugins.append(info)
	var report := FcCampaigns.add_plugins(opened.db, plugins)
	_open_models(folder, opened.db.files, report)
	return _print(folder, report, "Checked on top of %s." % (owned.title if owned.title else on))


static func _finish(folder: String, db: FcLoadedCampaign) -> int:
	var counts := PackedStringArray()
	for kind in FcKindTables.all:
		var total := db.all(kind.id).filter(func(record: FcRecord) -> bool: return "." not in record.id).size()
		if total:
			counts.append("%d %s" % [total, kind.folder.replace("_", " ")])
	var ending := "Read %s.\n" % ", ".join(counts) if counts else ""
	for line in db.replaced:
		if not line.begins_with("text 'text."):
			ending += "Note: %s\n" % line
	for line in db.clashes:
		ending += "Clash: %s\n" % line
	if db.can_play() and db.can_begin:
		ending += "It can be played."
	else:                           # when nothing is missing, the errors say why
		ending += "It cannot be played yet%s." % (": it has no " + " and no ".join(db.missing()) if db.missing() else "")
	_open_models(folder, db.files, db.findings, "" if folder == db.info.folder else folder.get_file())
	return _print(folder, db.findings, ending)


## Opens the geometry of every model in the folder, which the loader does not check.
static func _open_models(folder: String, files: Dictionary[String, String], report: FcCampaignReport, called := folder.get_file()) -> void:
	var models := files.keys().filter(func(relative: String) -> bool:
		return relative.get_extension() == "glb" and files[relative] == folder.path_join(relative))
	var wrong := models.map(func(_relative: String) -> Array[String]: return [])
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(
			func(i: int) -> void: FcModelChecks.open(files[models[i]], wrong[i], true), models.size()))
	for i in models.size():
		for why: String in wrong[i]:
			report.error(called.path_join(models[i]), 0, FcModelChecks.LEFT_OUT % ("cannot be used: " + why))


static func _print(folder: String, report: FcCampaignReport, ending: String) -> int:
	var wrong := FcCampaigns.ask_the_game()
	if wrong:
		report.error("game.json", 0, wrong)
	print("Checking ", folder)
	for line in report.errors():
		print("  ERROR    ", line)
	for line in report.warnings():
		print("  warning  ", line)
	if ending:
		print(ending)
	print("%d errors, %d warnings" % [report.errors().size(), report.warnings().size()])
	_finished = true
	return 1 if report.errors() else 0
