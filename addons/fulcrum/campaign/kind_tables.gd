class_name FcKindTables
extends Object
## All kinds of entry that a campaign can hold, such as ships and weapons, with their fields.
##
## Call these functions in [code]say()[/code] of your game's [code]data[/code] script, before a
## campaign is loaded. To add fields to a kind that exists, or a kind of your own:
## [codeblock]
## FcKindTables.of(FcRecord.SHIP).add_fields(ship_fields)
##
## FcKindTables.register(FcRecordKind.new(&"wave", "waves", "wave", Wave, Wave.fields,
## 		FcRecordKind.Named.UNSEEN, "A wave of enemies."))
## [/codeblock]

const P := FcWorldRecords.FcPlace.Rule ## Short for [enum FcWorldRecords.FcPlace.Rule].
## The rules for a place that depend on the faction that owns it. For [method FcField.place].
const BY_FACTION := [P.INDEPENDENT, P.OWNED_BY, P.ALLY_OF, P.NOT_OWNED_BY, P.ENEMY_OF,
		P.CLASS_OF, P.NOT_CLASS_OF]
## The rules for the systems in which a fleet can appear.
const FLEET_PLACES := [P.EXACT, P.NEVER] + BY_FACTION
const SHIELD_TYPES := {             ## Descriptions of the shield types, for the field reference.
	"none": "Not set here.", "glass": "Clear, cold light where it is hit, with a small ring.",
	"lattice": "Like `glass`, with hexagonal cells in the ring.", "smooth": "A smooth skin that ripples across the ship.",
	"threads": "Fine threads of light along the hull.", "hexagons": "Hexagonal cells that light up one after another."}

## Descriptions of the rules for a place, for the field reference. A game that adds rules adds
## theirs.
static var place_help: Dictionary[int, String] = {
	P.EXACT: "This one entry. The same as writing its id alone.",
	P.INDEPENDENT: "Owned by no faction.",
	P.OWNED_BY: "Owned by this faction.",
	P.ALLY_OF: "Owned by an ally of this faction.",
	P.NOT_OWNED_BY: "Not owned by this faction.",
	P.ENEMY_OF: "Owned by an enemy of this faction.",
	P.CLASS_OF: "Owned by a faction that shares a class with this one.",
	P.NOT_CLASS_OF: "Owned by a faction that shares no class with this one.",
	P.NEVER: "Nowhere. Only a script can make it appear.",
}
## The families of names that authors make up, such as faction classes. Each has a description, and
## the message of the validator for a name that is defined nowhere. A game can add families. See
## [method FcField.word].
static var pools: Dictionary[StringName, Array] = {
	&"class": ["a class some faction has", "no faction has the class \"%s\"."],
	&"layer": ["a collision layer"],
}
static var all: Array[FcRecordKind] = [] ## All kinds, in the order of the field reference.

static var _by_id: Dictionary[StringName, FcRecordKind] = {}
static var _by_folder: Dictionary[String, FcRecordKind] = {}


static func _static_init() -> void:
	for kind: FcRecordKind in [
		FcRecordKind.new(FcRecord.SHIP, "ships", "ship", FcShipRecord, FcThingTables.ship, FcRecordKind.Named.NEEDED,
				"A type of ship."),
		FcRecordKind.new(FcRecord.ACTOR, "actors", "actor", FcActorRecord, FcThingTables.actor, FcRecordKind.Named.NEEDED,
				"Something that fights but is not a ship, such as a gun platform, a turret on an asteroid, a creature, a tank or a soldier. Systems place them with `actors`, or a level built in Godot does."),
		FcRecordKind.new(FcRecord.SHIP_CLASS, "classes", "ship class", FcWorldRecords.FcShipClass, FcThingTables.ship_class, FcRecordKind.Named.NEEDED,
				"Shared size, handling and rules for a group of ships, such as corvettes. Optional."),
		FcRecordKind.new(FcRecord.ETHER, "ethers", "ether", FcEtherRecord, FcThingTables.ether, FcRecordKind.Named.UNSEEN,
				"A ship drawn as glowing gas: a small core, layers of ether and trailing tendrils. Ships name one in `ether`. `{}` is a complete one."),
		FcRecordKind.new(FcRecord.WHIRL, "whirls", "whirl", FcWhirlRecord, FcThingTables.whirl, FcRecordKind.Named.UNSEEN,
				"A creature drawn as dark pods that circle a dark seed, each trailing an arm of light. Ships name one in `whirl`. `{}` is a complete one."),
		FcRecordKind.new(FcRecord.WEAPON, "weapons", "weapon", FcWeaponRecord, FcThingTables.weapon, FcRecordKind.Named.NEEDED,
				"Anything that fires, and its shots."),
		FcRecordKind.new(FcRecord.EXHAUST, "exhausts", "exhaust", FcExhaustRecord, FcThingTables.exhaust, FcRecordKind.Named.UNSEEN,
				"How a drive looks. Ships, factions and the `exhaust` rule name one. `flame`, `torch`, `ion`, `wash`, `aura` and `none` are built in; a file of that name with `\"edit\": true` changes it everywhere."),
		FcRecordKind.new(FcRecord.FINISH, "finishes", "finish", FcFinishRecord, FcThingTables.finish, FcRecordKind.Named.UNSEEN,
				"How a surface reflects light. Ships and factions name one in `finish`, a material in a model names one in its extras: `{\"finish\": \"satin\"}`. `plain`, `satin`, `brushed`, `polished`, `wet`, `grown`, `dead`, `rift` and `seam` are built in; a file of that name with `\"edit\": true` changes it everywhere."),
		FcRecordKind.new(FcRecord.MOUNT_KIND, "mount_kinds", "mount kind", FcWorldRecords.FcMountKind, FcThingTables.mount_kind, FcRecordKind.Named.NEEDED,
				"A kind of place on a hull where weapons stand. `gun`, `turret`, `launcher` and `bay` are built in and can be changed. Weapons name kinds in `mounts_on`, slots in `kind`."),
		FcRecordKind.new(FcRecord.OUTFIT, "outfits", "outfit", FcOutfitRecord, FcThingTables.outfit, FcRecordKind.Named.NEEDED,
				"Equipment that a ship carries."),
		FcRecordKind.new(FcRecord.SYSTEM, "systems", "system", FcSystemRecord, FcPlaceTables.system, FcRecordKind.Named.NEEDED,
				"A star system: its place on the map and what is in it."),
		FcRecordKind.new(FcRecord.STELLAR, "stellars", "stellar", FcStellarRecord, FcPlaceTables.stellar, FcRecordKind.Named.NEEDED,
				"A planet, moon, station or gate. It appears in the systems that list it."),
		FcRecordKind.new(FcRecord.FACTION, "factions", "faction", FcFactionRecord, FcPlaceTables.faction, FcRecordKind.Named.NEEDED,
				"A faction, and how it treats others.", ["medium_name"]),
		FcRecordKind.new(FcRecord.SPRITE, "looks", "look", FcWorldRecords.FcLook, FcThingTables.look, FcRecordKind.Named.UNSEEN,
				"Sprites for something without a 3D model, and where its weapons fire from."),
		FcRecordKind.new(FcRecord.EXPLOSION, "explosions", "explosion", FcWorldRecords.FcExplosion, FcThingTables.explosion, FcRecordKind.Named.UNSEEN,
				"An explosion or flash."),
		FcRecordKind.new(FcRecord.TEXT, "text", "text", FcWorldRecords.FcText, words, FcRecordKind.Named.UNSEEN,
				"A longer text. Plain text needs only a `.txt` file here, or can be written where it is used."),
		FcRecordKind.new(FcRecord.SHIP_GROUP, "ship_groups", "ship group", FcWorldRecords.FcShipGroup, FcPlaceTables.group, FcRecordKind.Named.UNSEEN,
				"A weighted mix of ships to pick from."),
		FcRecordKind.new(FcRecord.FLEET, "fleets", "fleet", FcWorldRecords.FcFleet, FcPlaceTables.fleet, FcRecordKind.Named.UNSEEN,
				"A leader and escorts that travel together."),
		FcRecordKind.new(FcRecord.ASTEROID, "asteroids", "asteroid", FcWorldRecords.FcAsteroid, FcThingTables.asteroid, FcRecordKind.Named.UNSEEN,
				"A type of asteroid."),
		FcRecordKind.new(FcRecord.COLLISION, "collisions", "collision", FcWorldRecords.FcCollision, FcThingTables.collision, FcRecordKind.Named.UNSEEN,
				"Makes two collision layers solid to each other. Without one, ships, actors and asteroids pass through each other."),
		FcRecordKind.new(FcRecord.GOOD, "goods", "good", FcWorldRecords.FcGood, FcThingTables.good, FcRecordKind.Named.NEEDED,
				"Something that can be carried as cargo."),
		FcRecordKind.new(FcRecord.NEBULA, "nebulae", "nebula", FcWorldRecords.FcNebula, FcPlaceTables.nebula, FcRecordKind.Named.SEEN,
				"A cloud on the star map. Systems inside it have thicker clouds in their sky."),
	]:
		register(kind)


## Adds a kind of entry. It is listed last in the field reference, or behind the kind with the id
## [param after].
static func register(kind: FcRecordKind, after := &"") -> void:
	all.insert(all.find(of(after)) + 1 if after else all.size(), kind)
	_by_id[kind.id] = kind
	_by_folder[kind.folder] = kind


## Returns the kind with this id, such as [constant FcRecord.SHIP], or [code]null[/code] if there is
## none.
static func of(kind: StringName) -> FcRecordKind:
	return _by_id.get(kind)


## Returns the kind whose files are in this folder of a campaign, such as [code]ships[/code], or
## [code]null[/code] if there is none.
static func in_folder(folder: String) -> FcRecordKind:
	return _by_folder.get(folder)


## Returns the fields of a text.
static func words() -> Array[FcField]:
	return [
		FcField.text("body", "The text. A game can define tags for it, such as `<PN>`.").need(),
	]


## Returns the field [code]shield_look[/code], which ships and factions have. [param about] is its
## description.
static func shield_look(about: String) -> FcField:
	return FcField.object("shield_look", about, [
		FcField.choice("type", "Type of shield. An outfit's `shield_type` wins over it.", FcShieldLook.Type, SHIELD_TYPES),
		FcField.color("color", "Color of the shield."),
		FcField.color("low_color", "Color it turns to as the shield runs out."),
	])


## Returns the field [code]scope[/code], which ships and factions have. [param about] is its
## description.
static func scope(about: String) -> FcField:
	return FcField.choice("scope", about, FcShipRecord.Scope, {
		"swept": "Updates four times a second.", "smooth": "Updates continuously.",
		"fine": "Updates continuously, and shows each ship's shape, heading and next second of movement, and every missile aimed at the player.",
	})


## Returns the field [code]mounts[/code], a list of weapons. [param about] is its description.
static func mounts(about: String) -> FcField:
	return FcField.list("mounts", about, FcField.object("", "", [
		FcField.ref("weapon", "Weapon to mount.", FcRecord.WEAPON).need(),
		FcField.whole("count", "How many are mounted.", -100, 1000).need(),
		FcField.whole("rounds", "Rounds or fighters aboard for it.", -10000, 100000),
	], func() -> FcShipRecord.FcMount: return FcShipRecord.FcMount.new()))
