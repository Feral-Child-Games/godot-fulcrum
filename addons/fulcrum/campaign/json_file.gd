class_name FcJsonFile
extends RefCounted
## A JSON file of a campaign, with the line of each value for messages. Reports mistakes that
## Godot's parser does not, such as a field that is written twice.

const TOKENS := "\"(?:[^\"\\\\]|\\\\.)*\"|[{}\\[\\],:\\n]"

## File name for messages, such as [code]ships/scout.json[/code].
var name := ""
## Title of the plug-in it belongs to, or empty for the campaign itself.
var plugin := ""
var text := ""                      ## Content of the file.
var data: Dictionary = {}           ## The parsed data.
## If [code]true[/code], the file was read and [member data] is valid.
var ok := false

## Line of each value by its path, such as [code]mounts[2].weapon[/code].
var _lines: Dictionary[String, int] = {}


## Reads a file. Mistakes go to [param report], with the name [param shown_as]. Check [member ok]
## afterwards.
static func read(path: String, shown_as: String, report: FcCampaignReport) -> FcJsonFile:
	var file := FcJsonFile.new()
	file.name = shown_as
	var bytes := FileAccess.get_file_as_bytes(path)
	if FileAccess.get_open_error() != OK:
		report.error(shown_as, 0, "this file could not be opened (%s)."
				% error_string(FileAccess.get_open_error()))
		return file
	if bytes.slice(0, 3) == PackedByteArray([0xEF, 0xBB, 0xBF]):
		bytes = bytes.slice(3)
	file.text = bytes.get_string_from_utf8()
	if file.text.strip_edges() == "":
		report.error(shown_as, 0, "this file is empty.", "Write { } with the fields inside.")
		return file
	var json := JSON.new()
	if json.parse(file.text) != OK:
		file._explain(json, report)
		return file
	if json.data is not Dictionary:
		report.error(shown_as, 1, "the file must hold one entry.", "Start it with { and end it with }.")
		return file
	file.data = json.data
	file.ok = true
	# Cheap test first: only a file with more names than entries can repeat one.
	if file.text.replace(" ", "").replace("\t", "").count("\":") != _count_names(file.data):
		file._find_lines(report)
	return file


## Returns a message about this file for the player. It names a plug-in by its title.
func blame(line: int, what: String) -> String:
	var place := "%s, %s" % [plugin, name.trim_prefix(name.get_slice("/", 0) + "/")] if plugin else name
	return "%s%s: %s" % [place, " line %d" % line if line else "", what]


## Returns the line of a field such as [code]mounts[2].weapon[/code], or that of the nearest field
## around it. Returns 0 if there is none.
func line_of(path: String) -> int:
	if _lines.is_empty():
		_find_lines(null)
	while path:
		if path in _lines:
			return _lines[path]
		path = path.substr(0, maxi(maxi(path.rfind("."), path.rfind("[")), 0))
	return 0


static func _count_names(value: Variant) -> int:
	var total := 0
	if value is Dictionary:
		total = value.size()
		for key: String in value:
			total += _count_names(value[key])
	elif value is Array:
		for item: Variant in value:
			total += _count_names(item)
	return total


## Finds the line of each value, and reports fields that are written twice.
func _find_lines(report: FcCampaignReport) -> void:
	var line := 1
	var path := ""
	var open: Array[Dictionary] = []    # path, list, index, names
	var word := ""
	var word_line := 1
	for found in RegEx.create_from_string(TOKENS).search_all(text):
		var token := found.get_string()
		match token[0]:
			"\n":
				line += 1
			"\"":
				word = token.substr(1, token.length() - 2)
				word_line = line
				if open and open[-1].list:
					_lines.get_or_add(path, line)
				line += token.count("\n")
			":":
				var names: Dictionary = open[-1].names
				path = "%s.%s" % [open[-1].path, word] if open[-1].path else word
				if word in names and report:
					report.error(name, word_line, "\"%s\" is written twice; the first is on line %d."
							% [word, names[word]], "Keep only one.")
				names[word] = word_line
				_lines[path] = word_line
			"{", "[":
				_lines.get_or_add(path, line)
				open.append({path = path, list = token == "[", index = 0, names = {}})
				if token == "[":
					path += "[0]"
			"}", "]":
				path = open.pop_back().path
			",":
				if open and open[-1].list:
					_lines.get_or_add(path, line)
					open[-1].index += 1
					path = "%s[%d]" % [open[-1].path, open[-1].index]


## Reports a syntax error in plain words, on the line that has to be changed.
func _explain(json: JSON, report: FcCampaignReport) -> void:
	var rows := text.split("\n")
	var at := mini(json.get_error_line(), rows.size() - 1)
	var row := rows[at].strip_edges()
	# A missing quote swallows the lines after it, so look for it first.
	for i in at + 1:
		if rows[i].replace("\\\\", "").replace("\\\"", "").count("\"") % 2:
			report.error(name, i + 1, "a double quote is missing on this line.")
			return
	if row.begins_with("//") or row.begins_with("#") or row.begins_with("/*") or " // " in row:
		report.error(name, at + 1, "comments are not allowed.",
				"Write a note as a field instead: \"_note\": \"...\".")
	elif "'" in row and "\"" not in row.get_slice("'", 0):
		report.error(name, at + 1, "words must be in double quotes, not single ones.")
	elif json.get_error_message().begins_with("Expected '}' or ','") \
			or json.get_error_message().begins_with("Expected ']'") \
			or json.get_error_message().begins_with("Expected ','"):
		var before := at - 1
		while before > 0 and rows[before].strip_edges() == "":
			before -= 1
		if row.begins_with("\"") or row.begins_with("{") or row.begins_with("["):
			report.error(name, before + 1, "a comma is missing at the end of this line.")
		else:
			report.error(name, at + 1, "expected a comma or a closing bracket here.")
	else:
		var said := json.get_error_message()
		var plain: Dictionary[String, String] = {
			"Expected key": "expected a field name in double quotes here.",
			"Expected ':'": "expected a colon after the field name.",
			"Expected '}'": "the last } is missing.",
			"Expected 'EOF'": "there is something after the last }.",
			"Expected 'true'": "words must be in double quotes, except true and false.",
			"Unexpected character": "there is a character here that does not belong.",
			"Invalid escape": "a backslash in text must be written as \\\\.",
			"Unterminated string": "a double quote is missing.",
		}
		var what := said + "."
		for start in plain:
			if said.begins_with(start):
				what = plain[start]
		report.error(name, at + 1, what)
