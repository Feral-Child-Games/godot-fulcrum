class_name FcCampaignDb
extends RefCounted
## The content of a loaded campaign and its plug-ins: every ship, weapon, system and so on, by kind
## and id.
##
## [method FcCampaigns.load] returns one. Ask it for entries:
## [codeblock]
## var scout := campaign.find(FcRecord.SHIP, &"scout") as FcShipRecord
## for ship: FcShipRecord in campaign.all(FcRecord.SHIP):
## 	print(ship.name)
## [/codeblock]

## Beginning of the values in [member hashes] that are made from the full content of all files.
const WHOLE := "whole-"

var title := ""                     ## Title of the campaign.
var rules := FcCampaignRules.new()  ## Its rules.
## Errors found while loading, and those added with [method report].
var problems: Array[String] = []
var replaced: Array[String] = []    ## A line for each entry that a plug-in replaced or changed.
## Full paths of the files of the campaign and its plug-ins, by their path inside the campaign, such
## as [code]art/scout.png[/code]. A file of a plug-in replaces that of the campaign. See
## [method file].
var files: Dictionary[String, String] = {}
## Hash of the content of the campaign and of each plug-in, by id.
var hashes: Dictionary[String, String] = {}
## Bits of the collision layers, by name. See [FcCollisionLayers].
var layers := FcCollisionLayers.FIRST.duplicate()

var _entries: Dictionary[StringName, Dictionary] = {}
var _ids_by_number: Dictionary[StringName, Dictionary] = {}


func _init() -> void:
	for nature in FcExhaustRecord.natures():
		put(nature)
	for nature in FcFinishRecord.natures():
		put(nature)
	for nature in FcWorldRecords.FcExplosion.natures():
		put(nature)
	for kind in FcWorldRecords.FcMountKind.standard():
		put(kind)


## Adds an entry. It replaces the entry of the same kind and id. If [member FcRecord.number] is set,
## it replaces the one with the same number and takes over its id.
func put(record: FcRecord) -> void:
	var table: Dictionary = _entries.get_or_add(record.kind, {})
	var numbers: Dictionary = _ids_by_number.get_or_add(record.kind, {})
	var old: FcRecord = table.get(numbers.get(record.number, record.id)) if record.number >= 0 \
			else table.get(record.id)
	if old:
		replaced.append("%s '%s' from %s replaced by %s" % [record.kind, old.id, old.source, record.source])
		# Keep the first name, so entries that already refer to it still work.
		record.id = old.id
	table[record.id] = record
	if record.number >= 0:
		numbers[record.number] = record.id


## Returns the full path of a file of the campaign or its plug-ins, such as
## [code]art/scout.png[/code], or an empty string if there is none. An absolute path is returned as
## it is if the file exists.
func file(name: String) -> String:
	if name.is_absolute_path():
		return name if FileAccess.file_exists(name) else ""
	return files.get(name, "")


## Returns the entry of this kind with this id, or [code]null[/code] if there is none. [param kind]
## is a constant of [FcRecord], or the id of a kind you have registered with
## [method FcKindTables.register].
func find(kind: StringName, id: StringName) -> FcRecord:
	return _entries.get(kind, {}).get(id)


## Returns the entry of this kind with this [member FcRecord.number], or [code]null[/code] if there
## is none.
func find_number(kind: StringName, number: int) -> FcRecord:
	return find(kind, _ids_by_number.get(kind, {}).get(number, &""))


## Returns all entries of a kind, in the order in which they were added.
func all(kind: StringName) -> Array:
	return _entries.get(kind, {}).values()


## Returns the number of entries of a kind.
func count(kind: StringName) -> int:
	return _entries.get(kind, {}).size()


## Returns [code]true[/code] if the campaign has a system, and a ship or an actor.
func can_play() -> bool:
	return missing().is_empty()


## Returns what the campaign lacks for [method can_play], in words. Empty if it lacks nothing.
func missing() -> PackedStringArray:
	var kinds := PackedStringArray()
	if not count(FcRecord.SYSTEM):
		kinds.append("systems")
	if not count(FcRecord.SHIP) and not count(FcRecord.ACTOR):
		kinds.append("ships or actors")
	return kinds


## Returns the length of a ship or actor in the game, in units. Its model is scaled to it. This is
## its [member FcActorRecord.play_size], else the size of its picture, else its
## [member FcActorRecord.length], else a length based on its mass.
func length_of(ship: FcActorRecord) -> float:
	var look := find(FcRecord.SPRITE, ship.look) as FcWorldRecords.FcLook
	if ship.play_size > 0:
		return ship.play_size
	if look and look.frame_size.x > 0:
		return maxi(look.frame_size.x, look.frame_size.y)
	if ship.length > 0:
		return ship.length
	return clampf(9.0 * sqrt(maxf(ship.mass, 5.0)), 22.0, 280.0)


## Returns the width of an asteroid in the game, in units.
func width_of(rock: FcWorldRecords.FcAsteroid) -> float:
	var look := find(FcRecord.SPRITE, rock.look) as FcWorldRecords.FcLook
	if rock.play_size > 0:
		return rock.play_size
	return look.frame_size.x * 0.8 if look and look.frame_size.x > 0 else 32.0


## Adds an error to [member problems]. [param source] says where it comes from, such as a file.
func report(source: String, message: String) -> void:
	problems.append("%s: %s" % [source, message])
