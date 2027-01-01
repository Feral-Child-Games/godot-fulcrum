class_name FcCampaignReport
extends RefCounted
## The problems found in a campaign.
##
## An error means that something was left out. A warning means that it was loaded, but is probably a
## mistake.
## [codeblock]
## var campaign := FcCampaigns.load(info)
## for line in campaign.findings.errors():
## 	print(line)
## [/codeblock]


## One problem. Converted to a string, it is a complete message.
class FcProblem:
	## File it was found in, relative to the folder of the campaign. For a plug-in, the name of its
	## folder comes first.
	var file := ""
	var line := 0                   ## Line in the file, or 0 if it is not about a single line.
	var what := ""                  ## What is wrong.
	var fix := ""                   ## What to do about it. Can be empty.
	var is_error := true            ## If [code]false[/code], it is a warning.
	var order := 0                  ## How many problems were found before it.

	func _to_string() -> String:
		var place := "%s line %d" % [file, line] if line > 0 else file
		return "%s: %s%s" % [place, what, " " + fix if fix else ""]


var problems: Array[FcProblem] = [] ## All problems, in the order they were found.

var _told: Dictionary[Array, bool] = {}


## Adds an error, unless it is there already. [param line] is 0 if it is not about a single line.
func error(file: String, line: int, what: String, fix := "") -> void:
	_add(file, line, what, fix, true)


## Adds a warning, unless it is there already. [param line] is 0 if it is not about a single line.
func warn(file: String, line: int, what: String, fix := "") -> void:
	_add(file, line, what, fix, false)


## Returns the errors as text, sorted by file and line.
func errors() -> Array[String]:
	return _lines(true)


## Returns the warnings as text, sorted by file and line.
func warnings() -> Array[String]:
	return _lines(false)


## Adds a problem, unless the same one was reported before.
func _add(file: String, line: int, what: String, fix: String, is_error: bool) -> void:
	if [file, line, what] in _told:
		return
	_told[[file, line, what]] = true
	var problem := FcProblem.new()
	problem.file = file
	problem.line = line
	problem.what = what
	problem.fix = fix
	problem.is_error = is_error
	problem.order = problems.size()
	problems.append(problem)


func _lines(is_error: bool) -> Array[String]:
	var lines: Array[String] = []
	var wanted := problems.filter(func(p: FcProblem) -> bool: return p.is_error == is_error)
	wanted.sort_custom(func(a: FcProblem, b: FcProblem) -> bool:
		if a.file != b.file:
			return a.file.naturalnocasecmp_to(b.file) < 0
		if a.line == b.line:
			return a.order < b.order
		return a.line != 0 and (b.line == 0 or a.line < b.line))
	for problem: FcProblem in wanted:
		lines.append(str(problem))
	return lines
