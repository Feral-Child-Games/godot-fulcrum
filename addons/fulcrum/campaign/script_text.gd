class_name FcScriptText
extends RefCounted
## Checks the conditions and scripts in campaign files: letters, brackets and ids. The game runs
## them; this only finds mistakes.


## A letter that a condition or script can use.
class FcLetter:
	var means := ""                 ## What it means.
	## Kind of entry that its id names, or [constant FcScriptText.BIT], [constant FcScriptText.NUMBER]
	## or [constant FcScriptText.NOTHING].
	var kind: StringName
	var example := ""               ## An example, such as [code]b:some_mark[/code].
	var may_stand_alone := false    ## If [code]true[/code], the id can be left out.

	func _init(kind_of_id: StringName, meaning: String, written: String, alone := false) -> void:
		may_stand_alone = alone
		kind = kind_of_id
		means = meaning
		example = written


## A mistake in a condition or script.
class FcFault:
	var at := 0                     ## Position of the character, counted from 1.
	var what := ""
	var fix := ""


const BIT := &"bit"                 ## Kind of an id that is a mark with a free name.
const NUMBER := &"number"           ## Kind of an id that is a number.
const NOTHING := &""                ## Kind of a letter without an id.
const ID_LETTERS := "abcdefghijklmnopqrstuvwxyz0123456789_-"
## Letters that conditions can use. The game registers them; the framework has none.
static var conditions: Dictionary[String, FcLetter] = {}
## Letters that scripts can use. The game registers them.
static var commands: Dictionary[String, FcLetter] = {}
## Tags that texts can use, such as [code]PN[/code] for [code]<PN>[/code]. The game registers them.
static var tags: Dictionary[String, String] = {}

var faults: Array[FcFault] = []     ## The mistakes found.
var set_bits: Dictionary[String, bool] = {}  ## Marks that the script sets.
var tested_bits: Dictionary[String, bool] = {}  ## Marks that the condition tests.

var _text := ""
var _at := 0
## Takes a kind and an id. Returns [code]true[/code] if there is such an entry.
var _known := Callable()
var _names := Callable()            ## Takes a kind. Returns all ids of it.


func _init(known: Callable, names: Callable) -> void:
	_known = known
	_names = names


## Checks a condition.
func check_condition(text: String) -> void:
	_text = text
	_at = 0
	if _peek() == "":
		return
	_either()
	if faults.is_empty() and _peek():
		if _peek() == ")":
			_fault("there is a ) with no ( before it.")
		else:
			_fault("expected & or | before \"%s\"." % _rest())


## Checks a script.
func check_script(text: String) -> void:
	_text = text
	_at = 0
	while _peek() and faults.size() < 8:
		_command()


## Checks the conditions in a text for the player, such as [code]{b:mark "yes" "no"}[/code], and
## tags such as [code]<PN>[/code].
func check_words(text: String) -> void:
	var from := text.find("{")
	while from >= 0:
		var shape := RegEx.create_from_string(
				"^\\{\\s*([^\"{}]*?)\\s*\"(?:[^\"\\\\]|\\\\.)*\"\\s*(?:\"(?:[^\"\\\\]|\\\\.)*\"\\s*)?\\}")
		var found := shape.search(text.substr(from))
		if not found:
			_text = text
			_at = from
			_fault("this choice is not complete.",
					"Write it as {b:some_mark \"words if true\" \"words if not\"}.")
			return
		var inner := FcScriptText.new(_known, _names)
		inner.check_condition(found.get_string(1))
		tested_bits.merge(inner.tested_bits)
		for fault in inner.faults:
			fault.at += from + found.get_start(1)
			faults.append(fault)
		from = text.find("{", from + found.get_end())
	for tag in RegEx.create_from_string("<([A-Z]{2,4})(?::[a-z0-9_-]+|\\d*)>").search_all(text):
		if tag.get_string(1) not in tags:
			_text = text
			_at = tag.get_start()
			_fault("%s is not a tag." % tag.get_string(), FcRecordFiller.suggest(tag.get_string(1), tags.keys()))


# Conditions

func _either() -> void:
	_both()
	while _peek() == "|" and faults.is_empty():
		_skip("|")
		_both()


func _both() -> void:
	_one()
	while _peek() == "&" and faults.is_empty():
		_skip("&")
		_one()


func _one() -> void:
	while _peek() == "!":
		_at += 1
	match _peek():
		"":
			_fault("something is missing at the end.")
		"(":
			_at += 1
			_either()
			if faults.is_empty():
				_close(")")
		"[":
			_count()
		_:
			_named(conditions, "condition")


## Reads a count, such as [code][b:one b:two b:three] = 2[/code].
func _count() -> void:
	_at += 1
	while _peek() not in ["]", ""] and faults.is_empty():
		_one()
	if not faults.is_empty() or not _close("]"):
		return
	if _peek() not in ["=", "<", ">"]:
		_fault("a [ ] list must be followed by =, < or > and a number.", "For example [b:one b:two] = 2.")
		return
	_at += 1
	_peek()
	var from := _at
	while _at < _text.length() and _text[_at] in "0123456789":
		_at += 1
	if _at == from:
		_fault("a number is missing here.")


# Scripts

func _command() -> void:
	var sign := _peek()
	if sign == ",":
		_fault("commands are separated by spaces, not commas.")
		_at += 1
		return
	if sign == ")":
		if faults.is_empty():           # otherwise an earlier mistake is the likely cause
			_fault("there is a ) with no R( before it.")
		_at += 1
		return
	if sign == "!" or sign == "^":
		_at += 1
		if _peek().to_lower() != "b":
			_fault("%s works only before b." % sign)
			_to_space()
			return
	if _peek().to_lower() == "r":
		_choice()
		return
	var start := _at
	var letter := _peek().to_lower()
	var id := _named(commands, "command")
	if id and letter == "b":
		tested_bits.erase(id)
		if sign != "!":
			set_bits[id] = true
	if _at == start:
		_to_space()


## Reads a random choice, such as [code]R(b:left b:right)[/code]. A side can be a group:
## [code]R((b:left S:more) b:right)[/code].
func _choice() -> void:
	var start := _at
	_at += 1
	if _peek() != "(":
		_at = start
		_fault("a random choice is written R(b:left b:right).")
		_to_space()
		return
	_at += 1
	var parts := 0
	while _peek() not in [")", ""]:
		var before := faults.size()
		if _peek() == "(":
			_at += 1
			while _peek() not in [")", ""] and faults.size() == before:
				_command()
			if faults.size() == before:
				_close(")")
		else:
			_command()
		parts += 1
		if faults.size() > before:
			return                      # one mistake inside would only cause more
	if _peek() == "":
		_fault("the ) of a random choice is missing.")
		return
	if parts != 2:
		_fault("a random choice needs exactly 2 sides, and this has %d." % parts,
				"Put brackets round a side with several commands, as in R((b:one b:two) b:three).")
	_at += 1


# Both

## Reads a letter with its id and returns the id. Reports an unknown letter or id.
func _named(letters: Dictionary[String, FcLetter], spoken: String) -> String:
	var letter := _peek()
	var start := _at
	if letter.to_lower() not in letters:
		_fault("\"%s\" is not a %s." % [letter if letter not in ID_LETTERS else _word(), spoken],
				"The letters are %s." % ", ".join(letters.values().map(
				func(entry: FcLetter) -> String: return entry.example[0])) if letters else "This game has no %ss." % spoken)
		return ""
	var entry := letters[letter.to_lower()]
	_at += 1
	var colon := _text.substr(_at, 1) == ":"
	if colon:
		_at += 1
	var from := _at
	while _at < _text.length() and _text[_at].to_lower() in ID_LETTERS:
		_at += 1
	var id := _text.substr(from, _at - from)
	if entry.kind == NOTHING:
		if id or colon:
			_at = start
			_fault("%s stands alone." % letter, "For example %s." % entry.example)
			_to_space()
		return ""
	if id == "" and not colon and entry.may_stand_alone:
		return ""
	if id == "" or (not colon and not id.is_valid_int()):
		var end := _at
		_at = start
		_fault("\"%s\" is not a %s." % [_text.substr(start, end - start), spoken],
				"Write a letter, a colon and a name, such as %s." % entry.example)
		_at = end
		return ""
	if id != id.to_lower():
		var end := _at
		_at = from
		_fault("names use small letters.", "Write \"%s\"." % id.to_lower())
		_at = end
		return ""
	if entry.kind == BIT:
		tested_bits[id] = true
	elif entry.kind != NUMBER and not _known.call(entry.kind, id):
		var end := _at
		_at = from
		var what := FcKindTables.of(entry.kind).spoken if FcKindTables.of(entry.kind) else "sound"
		_fault("%s \"%s\" does not exist." % [what, id], FcRecordFiller.suggest(id, _names.call(entry.kind)))
		_at = end
	return id


## Returns the next character that is not a space, without going past it.
func _peek() -> String:
	while _at < _text.length() and _text[_at] in " \t\n":
		_at += 1
	return _text.substr(_at, 1)


func _skip(letter: String) -> void:
	while _peek() == letter:
		_at += 1


func _close(bracket: String) -> bool:
	if _peek() == bracket:
		_at += 1
		return true
	if _peek() == "":
		_fault("a %s is missing at the end." % bracket)
	else:
		_fault("expected & or | or %s before \"%s\"." % [bracket, _rest()])
	return false


func _word() -> String:
	return _text.substr(_at).get_slice(" ", 0).get_slice(")", 0)


func _rest() -> String:
	return _text.substr(_at, 16)


func _to_space() -> void:
	while _at < _text.length() and _text[_at] not in " ,)":
		_at += 1
	if _at < _text.length() and _text[_at] == ")":
		return
	_at += 1


func _fault(what: String, fix := "") -> void:
	var fault := FcFault.new()
	fault.at = mini(_at, _text.length()) + 1
	fault.what = what
	fault.fix = fix
	faults.append(fault)
