class_name FcRelations
extends Object
## Tells which factions are allied and which are enemies, by their data. [code]null[/code] stands
## for no faction. During a visit, [method FcSituation.tie] is faster.


## Returns [code]true[/code] if two factions are the same or if one of them lists a class of the
## other in [code]allies[/code]. A faction tagged [code]derelict[/code] has no allies.
static func allied(a: FcFactionRecord, b: FcFactionRecord) -> bool:
	if not a or not b or a.has(&"derelict") or b.has(&"derelict"):
		return false
	return a.id == b.id or _names_one_of(a.allies, b.classes) or _names_one_of(b.allies, a.classes)


## Returns [code]true[/code] if two factions are the same or have the same class at the same
## position in [code]classes[/code].
static func share_class(a: FcFactionRecord, b: FcFactionRecord) -> bool:
	if not a or not b:
		return false
	for i in mini(a.classes.size(), b.classes.size()):
		if a.classes[i] and a.classes[i] == b.classes[i]:
			return true
	return a.id == b.id


## Returns [code]true[/code] if one of two factions lists a class of the other in
## [code]enemies[/code], or is tagged [code]xenophobic[/code] and not allied with it. A faction
## tagged [code]derelict[/code] has no enemies.
static func enemies(a: FcFactionRecord, b: FcFactionRecord) -> bool:
	if a and a.has(&"derelict") or b and b.has(&"derelict"):
		return false
	if not a or not b:
		return (a and a.has(&"xenophobic")) or (b and b.has(&"xenophobic"))
	if a.id == b.id:
		return false
	if _names_one_of(a.enemies, b.classes) or _names_one_of(b.enemies, a.classes):
		return true
	return (a.has(&"xenophobic") or b.has(&"xenophobic")) and not allied(a, b)


static func _names_one_of(names: Array[StringName], classes: Array[StringName]) -> bool:
	for name in names:
		if name in classes:
			return true
	return false
