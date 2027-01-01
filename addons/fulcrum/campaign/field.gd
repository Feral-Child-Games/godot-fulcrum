class_name FcField
extends RefCounted
## A field that an author can write in a campaign file. [FcKindTables] lists the fields of every
## kind of entry.
##
## Create one with a static function such as [method number], and add conditions with methods such
## as [method need], which return the field:
## [codeblock]
## FcField.whole("bounty", "Score for destroying this ship.", 0, 1000).need()
## [/codeblock]

## The kinds of value that a field can have. Each has a static function that creates such a field,
## for example [method number] for [constant NUMBER].
enum Type {
	TEXT, PROSE, WHOLE, NUMBER, SWITCH, CHOICE, WORD, REF, CONDITION, SCRIPT,
	POINT, COLOR, DATE, PLACE, PICTURE, MODEL, SOUND, OBJECT, LIST, MAP,
}

## The units an author can use, and the factor from each to the value that the game stores.
const UNITS: Dictionary[String, float] = {
	"degrees": 1.0,
	"seconds": 30.0,
	"units per second": 1.0 / 30.0,
	"units per second squared": 1.0 / 900.0,
	"degrees per second": 1.0 / 30.0,
	"points per second": 1.0 / 30.0,
	"fuel per second": 1.0 / 30.0,
	"per second": 1.0 / 30.0,
	"frames per second": 1.0 / 30.0,
	"tons times units per second": 1.0 / 30.0,
}

var name := ""                      ## Name of the field in the file.
var into := ""                      ## Property of the record that stores the value.
var type := Type.TEXT               ## The type of its value.
var help := ""                      ## Description, for messages and the field reference.
var required := false               ## If [code]true[/code], an entry without this field is an error.
var low := -1.0e9                   ## Lowest value allowed.
var high := 1.0e9                   ## Highest value allowed.
var unit := ""                      ## Unit in which an author writes the value, from [constant UNITS].
var counts_from := 0                ## The number an author writes for a stored 0.
var choices: Dictionary = {}        ## For a [constant CHOICE]: the stored value for each word.
var choice_help: Dictionary = {}    ## For a [constant CHOICE]: the description of each word.
var kinds: Array[StringName] = []   ## The kinds of entry that a [constant REF] or [constant PLACE] can name.
var also: Array[String] = []        ## Words that a [constant REF] accepts besides ids.
var pool: StringName                ## The family of a [constant WORD]; see [member FcKindTables.pools].
## If [code]true[/code], this field defines words of the family. Other fields use them, and the
## validator warns about words that are defined nowhere.
var defines := false
var size := 0                       ## Number of values in a [constant POINT] or [constant LIST]. 0 for any number.
var fewest := 0                     ## Smallest length of a [constant LIST].
var most := 0                       ## Largest length of a [constant LIST]. 0 for any length.
## The field for each element of a [constant LIST] or each value of a [constant MAP].
var item: FcField
var key: FcField                      ## The field for each key of a [constant MAP].
var fields: Array[FcField] = []       ## The fields of an [constant OBJECT].
var variants: Dictionary[StringName, Array] = {}  ## More fields of an [constant OBJECT], by its [code]type[/code].
## The rule in [FcRuleTypes] whose types an [constant OBJECT] can have. They are looked up when
## needed, so the types that a game registers are included.
var rule_type: StringName
var base_fields: Array[FcField] = []  ## Fields that every type of [member rule_type] has.
## Creates the object that stores an [constant OBJECT]. Without it, a dictionary does.
var make := Callable()
var turn := Callable()              ## Converts a value before it is stored.
## Value that is stored if the field is left out. If [code]null[/code], the record keeps its
## default.
var fallback: Variant
var rules: Array = []               ## The [enum FcWorldRecords.FcPlace.Rule] values that a [constant PLACE] allows.
var one_of: Array[String] = []      ## An [constant OBJECT] must have at least one of these fields.
var above := ""                     ## Name of the field with the lower limit. The value must not be below it.
## For a [constant LIST] of numbers: 1 if they must ascend, -1 if they must descend, 0 for any
## order.
var order := 0
## If [code]true[/code], a 0 means no limit and is allowed by [member above] and [member order].
var zero_is_none := false


static func _new(field_type: FcField.Type, field_name: String, about: String) -> FcField:
	var f := FcField.new()
	f.type = field_type
	f.name = field_name
	f.into = field_name
	f.help = about
	return f


## Creates a field for any text.
static func text(field_name: String, about: String) -> FcField:
	return _new(Type.TEXT, field_name, about)


## Creates a field for text that the player sees. An author writes it in place, or names a file in
## [code]text/[/code] as [code]"@text/file.txt"[/code].
static func prose(field_name: String, about: String) -> FcField:
	return _new(Type.PROSE, field_name, about)


## Creates a field for a whole number.
static func whole(field_name: String, about: String, lowest := 0.0, highest := 1.0e9) -> FcField:
	return _new(Type.WHOLE, field_name, about).between(lowest, highest)


## Creates a field for a number. [param measured_in] is its unit, from [constant UNITS].
static func number(field_name: String, about: String, lowest := 0.0, highest := 1.0e9,
		measured_in := "") -> FcField:
	var f := _new(Type.NUMBER, field_name, about).between(lowest, highest)
	f.unit = measured_in
	return f


## Creates a field for [code]true[/code] or [code]false[/code].
static func switch(field_name: String, about: String) -> FcField:
	return _new(Type.SWITCH, field_name, about)


## Creates a field for one of several words. [param from] is an enum, whose values are stored, or a
## list of words, which are stored as they are. [param meanings] describes each word.
static func choice(field_name: String, about: String, from: Variant, meanings := {}) -> FcField:
	var f := _new(Type.CHOICE, field_name, about)
	if from is Dictionary:
		for word: String in from:
			f.choices[word.to_lower()] = from[word]
	else:
		for word: StringName in from:
			f.choices[String(word)] = word
	f.choice_help = meanings
	return f


## Creates a field for a name that the author makes up and uses in several entries. Set its family
## with [method of].
static func word(field_name: String, about: String) -> FcField:
	return _new(Type.WORD, field_name, about)


## Creates a field for the id of an entry of this kind.
static func ref(field_name: String, about: String, kind: StringName) -> FcField:
	var f := _new(Type.REF, field_name, about)
	f.kinds = [kind]
	return f


## Creates a field for a condition in the script language of the game.
static func condition(field_name: String, about: String) -> FcField:
	return _new(Type.CONDITION, field_name, about)


## Creates a field for actions in the script language of the game.
static func script(field_name: String, about: String) -> FcField:
	return _new(Type.SCRIPT, field_name, about)


## Creates a field for a list of 2, 3 or 4 numbers, stored as a [Vector2], [Vector3] or [Rect2].
static func point(field_name: String, about: String, numbers := 2) -> FcField:
	var f := _new(Type.POINT, field_name, about)
	f.size = numbers
	return f


## Creates a field for a color such as [code]"#d8402c"[/code].
static func color(field_name: String, about: String) -> FcField:
	return _new(Type.COLOR, field_name, about)


## Creates a field for a day, month and year, stored as a [Vector3i].
static func date(field_name: String, about: String) -> FcField:
	return _new(Type.DATE, field_name, about)


## Creates a field for a place: the id of an entry of this kind, or one of the [param allowed] rules
## for choosing one.
static func place(field_name: String, about: String, kind: StringName, allowed: Array) -> FcField:
	var f := _new(Type.PLACE, field_name, about)
	f.kinds = [kind]
	f.rules = allowed
	return f


## Creates a field for the name of a picture in the campaign.
static func picture(field_name: String, about: String) -> FcField:
	return _new(Type.PICTURE, field_name, about)


## Creates a field for the name of a model in the campaign.
static func model(field_name: String, about: String) -> FcField:
	return _new(Type.MODEL, field_name, about)


## Creates a field for the name of a sound in the campaign.
static func sound(field_name: String, about: String) -> FcField:
	return _new(Type.SOUND, field_name, about)


## Creates a field for a group of fields. [param builder] creates the object that stores them.
static func object(field_name: String, about: String, inside: Array[FcField], builder := Callable()) -> FcField:
	var f := _new(Type.OBJECT, field_name, about)
	f.fields = inside
	f.make = builder
	return f


## Creates a field for a list whose elements are like [param of]. If [param exactly] is not 0, the
## list must have that length.
static func list(field_name: String, about: String, of: FcField, exactly := 0) -> FcField:
	var f := _new(Type.LIST, field_name, about)
	f.item = of
	f.size = exactly
	return f


## Creates a field for a list of ids of entries of this kind.
static func refs(field_name: String, about: String, kind: StringName) -> FcField:
	return list(field_name, about, ref("", "", kind))


## Creates a field for a list of names that the author makes up. See [method word] and [method of].
static func words(field_name: String, about: String, family: StringName, source := false) -> FcField:
	return list(field_name, about, word("", "").of(family, source))


## Creates a field for a list of texts.
static func texts(field_name: String, about: String) -> FcField:
	return list(field_name, about, text("", ""))


## Sets the smallest and the largest length of a [constant LIST].
func from_to(least: int, greatest: int) -> FcField:
	fewest = least
	most = greatest
	return self


## Creates the field [code]tags[/code]: a list of the properties that an entry has, from the
## [param allowed] words.
static func tags(allowed: Array[StringName], meanings: Dictionary) -> FcField:
	return list("tags", "Properties it has. List the ones that apply.",
			choice("", "", allowed, meanings))


## Creates a field for values by name, such as [code]{ "food": 10 }[/code].
static func map(field_name: String, about: String, keys: FcField, values: FcField) -> FcField:
	var f := _new(Type.MAP, field_name, about)
	f.key = keys
	f.item = values
	return f


## Extends this field by another of the same name: adds its choices, variants and fields, and takes
## its description.
func take_in(more: FcField) -> void:
	help = more.help if more.help else help
	choices.merge(more.choices)
	choice_help = choice_help.merged(more.choice_help, true)      # a table of constants cannot be changed
	variants.merge(more.variants)
	if more.rule_type:
		rule_type = more.rule_type
	if not more.base_fields.is_empty():
		join(base_fields, more.base_fields)
	join(fields, more.fields)
	make = more.make if more.make else make
	if more.item:
		item.take_in(more.item)


## Adds fields to a list. One whose name is already in the list extends that field; see
## [method take_in].
static func join(there: Array[FcField], more: Array[FcField]) -> void:
	for field in more:
		var same := there.find_custom(func(one: FcField) -> bool: return one.name == field.name)
		if same < 0:
			there.append(field)
		else:
			there[same].take_in(field)


## Makes the field required.
func need() -> FcField:
	required = true
	return self


## Stores the value in this property instead of the one with the name of the field.
func fills(property: String) -> FcField:
	into = property
	return self


## Lets authors count from 1 where the record counts from 0.
func from_one() -> FcField:
	counts_from = 1
	return self


## Sets the family of a [constant WORD]; see [member FcKindTables.pools]. With [param source], the
## field defines words of the family.
func of(family: StringName, source := false) -> FcField:
	pool = family
	defines = source
	return self


## Allows these words besides ids.
func or_words(extra: Array[String]) -> FcField:
	also = extra
	return self


## Converts each value with this function before it is stored.
func through(change: Callable) -> FcField:
	turn = change
	return self


## Sets the value that is stored if the field is left out.
func otherwise(value: Variant) -> FcField:
	fallback = value
	return self


## Sets the lowest and the highest value.
func between(lowest: float, highest: float) -> FcField:
	low = lowest
	high = highest
	return self


## Requires a group to have at least one of these fields.
func with_one_of(names: Array[String]) -> FcField:
	one_of = names
	return self


## Requires the number to be no lower than that in the field [param name_of_lower]. With
## [param or_zero], 0 is allowed and means no limit.
func over(name_of_lower: String, or_zero := false) -> FcField:
	above = name_of_lower
	zero_is_none = or_zero
	return self


## Requires the numbers of a list to ascend (1) or descend (-1). With [param or_zero], the last one
## can be 0 for no limit.
func going(way: int, or_zero := false) -> FcField:
	order = way
	zero_is_none = or_zero
	return self


## Returns the factor from the number in the file to the stored value.
func scale() -> float:
	return UNITS[unit] if unit else 1.0      # a unit that is not in the table is an error, never a figure taken as it stands
