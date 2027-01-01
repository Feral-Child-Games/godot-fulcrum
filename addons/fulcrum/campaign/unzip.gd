class_name FcUnzip
extends Object
## Unpacks a downloaded campaign or plug-in. The list of files in the zip is checked first, and
## nothing is written unless all of it is safe.

const MOST_FILES := 20000           ## Most files in a zip.
const MOST_BYTES := 2_000_000_000   ## Most bytes that a zip can unpack to.
const LARGEST_FILE := 268_435_456   ## Largest file in a zip, in bytes.


## Unpacks a zip into a new folder inside [param into] and returns the campaign. If that fails,
## [member FcCampaignInfo.usable] is [code]false[/code], and its findings say why.
static func install(zip_file: String, into: String) -> FcCampaignInfo:
	var refused := FcCampaignInfo.new()
	refused.usable = false
	var shown := zip_file.get_file()
	var names := _read_list(zip_file, shown, refused.findings)
	if refused.findings.errors():
		return refused
	var top := ""
	for name in names:
		if name.get_file() == FcManifest.FILE and (top == "" or name.length() < top.length()):
			top = name
	if top == "":
		refused.findings.error(shown, 0, "there is no campaign.json inside, so this is not a campaign or plug-in.")
		return refused
	var root := top.trim_suffix(FcManifest.FILE)

	var zip := ZIPReader.new()
	if zip.open(zip_file) != OK:
		refused.findings.error(shown, 0, "this zip could not be opened.")
		return refused
	# Unpack beside the final place, so a failure never leaves half a campaign.
	var folder := FcRecordFiller.as_id(root.trim_suffix("/").get_file())
	if folder == "":
		folder = FcRecordFiller.as_id(shown.get_basename())
	var target := into.path_join(folder)
	if DirAccess.dir_exists_absolute(target):
		refused.findings.error(shown, 0, "%s is already there." % target, "Remove or rename it first.")
		return refused
	var draft := target + ".unpacking"
	remove_folder(draft)
	var skipped: Array[String] = []
	for name in names:
		if not name.begins_with(root) or name.ends_with("/"):
			continue
		if name.get_extension().to_lower() not in FcManifest.ALLOWED_TYPES:
			skipped.append(name)
			continue
		var path := draft.path_join(name.trim_prefix(root))
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var out := FileAccess.open(path, FileAccess.WRITE)
		if not out or not out.store_buffer(zip.read_file(name)):
			refused.findings.error(shown, 0, "%s could not be written. Is the disk full?" % path)
			remove_folder(draft)
			return refused
		out.close()
	zip.close()
	if DirAccess.rename_absolute(draft, target) != OK:
		refused.findings.error(shown, 0, "%s could not be made." % target)
		remove_folder(draft)
		return refused
	var info := FcManifest.read(target)
	for name in skipped:
		info.findings.warn(shown, 0, "%s was left out: campaigns cannot hold that type of file." % name)
	return info


## Deletes a folder with everything in it.
static func remove_folder(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for name in DirAccess.get_directories_at(folder):
		remove_folder(folder.path_join(name))
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


## Returns the names in the index of a zip. Reports unsafe paths, links and files that are too
## large.
static func _read_list(zip_file: String, shown: String, report: FcCampaignReport) -> Array[String]:
	var names: Array[String] = []
	var file := FileAccess.open(zip_file, FileAccess.READ)
	if not file:
		report.error(shown, 0, "this file could not be opened.")
		return names
	var tail_size := mini(file.get_length(), 65557)
	file.seek(file.get_length() - tail_size)
	var tail := file.get_buffer(tail_size)
	var end := tail.size() - 22
	while end >= 0 and tail.decode_u32(end) != 0x06054B50:
		end -= 1
	if end < 0:
		report.error(shown, 0, "this is not a zip file, or it is cut short.")
		return names
	var count := tail.decode_u16(end + 10)
	var size := tail.decode_u32(end + 12)
	var start := tail.decode_u32(end + 16)
	if count > MOST_FILES or start == 0xFFFFFFFF or start + size > file.get_length():
		report.error(shown, 0, "this zip is too large or damaged. At most %d files are allowed." % MOST_FILES)
		return names
	file.seek(start)
	var index := file.get_buffer(size)
	var at := 0
	var total := 0
	for i in count:
		if at + 46 > index.size() or index.decode_u32(at) != 0x02014B50:
			report.error(shown, 0, "the zip's list of files is damaged.")
			return names
		var bytes := index.decode_u32(at + 24)
		var name_size := index.decode_u16(at + 28)
		var name := index.slice(at + 46, at + 46 + name_size).get_string_from_utf8()
		var is_link := index.decode_u32(at + 38) >> 16 & 0xF000 == 0xA000
		at += 46 + name_size + index.decode_u16(at + 30) + index.decode_u16(at + 32)
		total += bytes
		if name.begins_with("__MACOSX/") or name.get_file().begins_with("."):
			continue
		if ".." in name.split("/") or name.begins_with("/") or "\\" in name or ":" in name:
			report.error(shown, 0, "it holds \"%s\", which would be written outside its own folder. Nothing was unpacked." % name)
		elif is_link:
			report.error(shown, 0, "it holds a link, \"%s\". Links are not allowed. Nothing was unpacked." % name)
		elif bytes > LARGEST_FILE:
			report.error(shown, 0, "\"%s\" is %d MB. The largest allowed is %d MB. Nothing was unpacked."
					% [name, bytes >> 20, LARGEST_FILE >> 20])
		names.append(name)
	if total > MOST_BYTES:
		report.error(shown, 0, "it unpacks to %d MB. The most allowed is %d MB. Nothing was unpacked."
				% [total >> 20, MOST_BYTES >> 20])
	return names
