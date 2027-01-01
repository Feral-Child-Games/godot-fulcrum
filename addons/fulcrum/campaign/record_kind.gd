class_name FcRecordKind
extends RefCounted
## A kind of entry that a campaign can hold, such as ships or weapons: its folder, its record class
## and its fields.
##
## To add a kind, create one and pass it to [method FcKindTables.register]. To add fields to a kind
## that exists, get it with [method FcKindTables.of] and call [method add_fields].

## What the name of an entry is for: [constant UNSEEN] is a note for the author, [constant SEEN] is
## shown to the player, and so is [constant NEEDED], which the validator also asks for.
enum Named { UNSEEN, SEEN, NEEDED }

var id: StringName                  ## Its id, for [method FcCampaignDb.find] and [method FcCampaignDb.all].
var folder := ""                    ## Folder of its files in a campaign.
var spoken := ""                    ## What messages call an entry of this kind.
var about := ""                     ## What it is, for the field reference.
var type: GDScript                  ## Its record class, which extends [FcRecord].
var named := Named.SEEN             ## What the name of an entry of this kind is for.
var named_after: Array[String] = [] ## Properties that are set to the name of the entry if they are left out.
## Called with each record once all files are read, to work out values that depend on others.
var completes := Callable()
## Called with the [FcCampaignLoader] once the campaign is complete, to report problems in entries
## of this kind.
var checks := Callable()
## If [code]true[/code], an entry with a mistake stays in the campaign with only its id. Its record
## class needs a variable [code]refused[/code], which is set to the reason, and a method
## [code]why_not()[/code].
var says_why := false

var _table: Callable                ## Returns its fields except the name.
var _more := Callable()             ## Returns the fields added by [method widen].
var _extras: Array[Callable] = []   ## Return the fields added by [method add_fields].
var _fields: Array[FcField] = []


func _init(kind_id: StringName, kind_folder: String, spoken_name: String, record: GDScript, table: Callable,
		names: FcRecordKind.Named, what: String, after: Array[String] = []) -> void:
	id = kind_id
	folder = kind_folder
	spoken = spoken_name
	type = record
	named = names
	named_after = after
	about = what
	_table = table


## Replaces the record class of a kind by one that extends it, for a game that needs more than
## fields. [param table] returns the additional fields, and [param after] is added to
## [member named_after].
func widen(record: GDScript, table: Callable, after: Array[String] = []) -> void:
	type = record
	_more = table
	named_after.append_array(after)
	_fields.clear()


## Adds the fields that [param table] returns. Their values are in [member FcRecord.extra]. Several
## modules and the game can each add some.
func add_fields(table: Callable) -> void:
	if table not in _extras:
		_extras.append(table)
		_fields.clear()


## Creates an empty record of this kind.
func make(entry: StringName) -> FcRecord:
	return type.new(id, entry)


## Returns all fields that an entry of this kind can have.
func fields() -> Array[FcField]:
	if _fields.is_empty():
		var made: Array[FcField] = [FcField.text("name", "Name for your own notes. Players do not see it."
				if named == Named.UNSEEN else "Name shown to the player.")]
		made.append_array(_table.call())
		for extra_table in _extras:
			FcField.join(made, extra_table.call())
		if _more:
			FcField.join(made, _more.call())
		_fields = made
	return _fields
