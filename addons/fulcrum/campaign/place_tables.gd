class_name FcPlaceTables
extends Object
## Fields of systems, stellars and nebulas, and of the factions and ships in them. [FcKindTables]
## uses them.


static func system() -> Array[FcField]:
	return [
		FcField.point("map_position", "Position on the star map, [right, down].").need(),
		FcField.refs("links", "Systems one jump away. Links work both ways, so one side is enough.", FcRecord.SYSTEM),
		FcField.refs("stellars", "Planets, stations and gates here.", FcRecord.STELLAR),
		FcField.list("actors", "Actors placed here. Each visit starts with all of them.", FcField.object("", "", [
			FcField.ref("actor", "Which actor.", FcRecord.ACTOR).need(),
			FcField.point("at", "Position from the middle of the system in units, [right, down].").need(),
			FcField.number("facing", "Direction it faces, in degrees clockwise from up.", -360, 360),
			FcField.ref("faction", "Who it belongs to, which decides its enemies. Defaults to nobody.", FcRecord.FACTION),
		], func() -> FcSystemRecord.FcPlaced: return FcSystemRecord.FcPlaced.new())),
		FcField.number("jump_from", "Distance from the middle, in units, beyond which ships can jump. Keep it beyond every port. The player arrives farther out by the rule `jump_arrives`.", 100, 20000),
		FcField.ref("faction", "Who owns it. Defaults to nobody.", FcRecord.FACTION),
		FcField.list("traffic", "Ships seen here, by ship group or fleet.", FcField.object("", "", [
			FcField.ref("group", "A ship group.", FcRecord.SHIP_GROUP),
			FcField.ref("fleet", "A fleet, instead of a group.", FcRecord.FLEET),
			FcField.whole("weight", "How often this line is picked, relative to the others.", 1, 10000).need(),
		], func() -> FcSystemRecord.FcTraffic: return FcSystemRecord.FcTraffic.new()).with_one_of(["group", "fleet"])),
		FcField.map("fleets", "Fleets that can turn up in addition to the traffic, with the chance of each in percent. Half of all arrivals try these first.",
				FcField.ref("", "", FcRecord.FLEET), FcField.whole("", "", 0, 100)),
		FcField.whole("average_ships", "Usual number of other ships.", 0, 60),
		FcField.whole("asteroid_count", "Number of asteroids.", 0, 64),
		FcField.refs("asteroid_types", "Types of asteroid. Defaults to any type in the campaign.", FcRecord.ASTEROID),
		FcField.whole("interference", "Radar static, in percent.", 0, 100),
		FcField.whole("murk", "Fog, in percent.", 0, 100),
		FcField.switch("starfield", "Shows stars."),
		FcField.color("background", "Color of empty space."),
		FcField.object("sky", "Clouds and light in the distance. What you leave out is derived from `background` and the system's id.", [
			FcField.list("hues", "Hues of the clouds and of the thin gas between them, in degrees, such as [218, 236].", FcField.number("", "", 0, 360), 2),
			FcField.number("clouds", "Share of the sky covered by clouds.", 0, 1),
			FcField.color("star", "Color of its star, which lights ships in port."),
			FcField.number("stars", "Brightness of the stars.", 0, 1),
			FcField.number("dust", "Amount of dust that rushes past ships. Defaults to one based on `asteroid_count`: none up to 4, full from 10.", 0, 1),
		]),
		FcField.ref("help_fleet", "Fleet that comes when a ship on its side calls for help.", FcRecord.FLEET),
		FcField.number("help_delay", "Time before the `help_fleet` arrives.", 0, 3600, "seconds"),
		FcField.whole("help_restock_days", "Days before the `help_fleet` can be called again.", 1, 10000),
	]


static func stellar() -> Array[FcField]:
	return [
		FcField.tags(FcStellarRecord.TAGS, FcTagHelp.STELLAR),
		FcField.point("position", "Position from the middle of the system in units, [right, down]. A planet's size is its radius, and a screen is about 690 units wide."),
		FcField.ref("faction", "Who owns it. Defaults to nobody.", FcRecord.FACTION),
		FcField.list("landing_places", "Where ships land. Defaults to one place: the middle, or the day side of a planet with a radius of 250 or more.", FcField.object("", "", [
			FcField.point("position", "Position from the middle of the planet or station in units, [right, down]."),
			FcField.number("reach", "How close a ship must come, in units. Defaults to 1.75 times the width of its look, or 224 without one. On a planet that is at most a third of its radius, and at least 80.", 10, 5000),
			FcField.text("name", "Name shown to the player when there are several."),
			FcField.number("deep", "How far below the ships it lies, in units, for a port on a model around a planet. The planet's middle is 950 below. Defaults to the ground.", 0, 5000),
		], func() -> FcStellarRecord.FcLandingPlace: return FcStellarRecord.FcLandingPlace.new())),
		FcField.choice("gate", "Kind of gate, if it is one.", FcStellarRecord.Gate, {
			"none": "Not a gate.", "hypergate": "The player chooses one of its `gate_links`.",
			"wormhole": "Leads to one of its `gate_links` at random."}),
		FcField.refs("gate_links", "Gates it leads to. A wormhole without links leads to any other wormhole without links.", FcRecord.STELLAR),
		FcField.number("gate_angle", "Direction ships leave it in, in degrees. Defaults to any direction.", 0, 360),
		FcField.number("gravity", "Pull on ships. Negative pushes. Slow ships cannot escape from more than about 2.", -1.0e6, 1.0e6),
		FcField.ref("weapon", "Weapon it fires at enemies, from the turrets of its model if it has any. Its range counts from the edge. Beams do not work.", FcRecord.WEAPON),
		FcField.whole("strength", "Damage from `planet_class` weapons that destroys it. 0 cannot be destroyed.", 0, 1.0e9),
		FcField.ref("explosion", "Explosion when it is destroyed.", FcRecord.EXPLOSION),
		FcField.ref("look", "Sprites, used when there is no model.", FcRecord.SPRITE),
		FcField.ref("destroyed_look", "Sprites once it is destroyed.", FcRecord.SPRITE),
		FcField.model("model", "3D model. `models/stellars/<id>.glb` is used instead if it exists."),
		FcField.whole("play_size", "Width in the game, in units, of a station or gate with a model. Ships can land anywhere over it and up to 60 units beside it. Defaults to the width of its picture.", 0, 2000),
		FcThingTables.moves(),
		FcField.object("planet", "How it looks if it is a planet or moon. What you leave out follows from its `kind`.", planet_fields()),
		FcField.number("frame_time", "Time each picture of its animation shows.", 0, 3600, "seconds"),
		FcField.text("type_name", "What it is, such as \"ice moon\"."),
	]


static func sky() -> FcField:
	return FcField.list("sky", "Daytime sky seen from its ports: colors overhead and at the horizon. Defaults to colors based on its air.", FcField.color("", ""), 2)


static func shore() -> FcField:
	return FcField.switch("shore", "There is water around its ports, or floating plates on a molten world. Without `land` there always is. Default false.")


## Returns the fields for what can only be seen on the ground. A planet has them, and so does its
## field [code]ground[/code].
static func seen_from_ports() -> Array[FcField]:
	return [
		FcField.list("rock", "Ground around its ports: two colors of rock and one of soil. Defaults to colors based on `colours`.", FcField.color("", ""), 3),
		FcField.color("daylight", "Color of sunlight at its ports. Defaults to one based on its air: thicker air makes it warmer."),
		FcField.color("glow", "Color of molten ground and volcanoes."),
		FcField.color("water", "Color of the water around its ports. Defaults to one based on its lowest ground."),
		FcField.number("water_glows", "How brightly that water glows by itself. 0 for not at all.", 0, 1),
		FcField.whole("volcanoes", "Volcanoes on the horizon around its ports.", 0, 4),
		FcField.ref("overhead", "Another planet of the same system that hangs large in the sky over its ports. Suits thin air, because no cloud passes in front of it.", FcRecord.STELLAR),
	]


static func planet_fields() -> Array[FcField]:
	var on_ground: Array[FcField] = [
		FcField.choice("kind", "Kind of ground.", {
			"living": "living", "desert": "desert", "ice": "ice", "barren": "barren", "molten": "molten"}),
		FcField.list("colours", "Five colors, from low ground to high.", FcField.color("", ""), 5),
		FcField.number("clouds", "Share of the sky covered by clouds.", 0, 1),
		FcField.color("cloud_colour", "Color of the clouds."),
		FcField.color("air", "Color of the air."),
		FcField.number("air_amount", "Thickness of the air. 0 is none, 1 is a living planet's.", 0, 3),
		sky(),
		FcField.switch("land", "There is land to stand on."),
		shore(),
		FcField.switch("woods", "Trees grow there.")]
	on_ground.append_array(seen_from_ports())
	var fields: Array[FcField] = [
		FcField.choice("kind", "Kind of planet. Defaults to one that matches `type_name`.", {
			"gas": "gas", "living": "living", "desert": "desert", "ice": "ice", "barren": "barren", "molten": "molten"}, {
			"gas": "A giant with bands and storms.", "living": "Seas, green land and clouds.", "desert": "Dry plateaus and canyons.",
			"ice": "Cracked ice.", "barren": "Craters and no air.", "molten": "Dark crust over glowing cracks."}),
		FcField.whole("seed", "Any number. Another number gives another planet of the same kind.", 0, 1000000),
		FcField.list("colours", "Five colors, from low ground to high, or from dark bands to light on a gas giant.", FcField.color("", ""), 5),
		FcField.number("clouds", "Share of the sky covered by clouds.", 0, 1),
		FcField.color("cloud_colour", "Color of the clouds."),
		FcField.color("air", "Color of the air around its edge."),
		FcField.number("air_amount", "Thickness of the air. 0 is none, 1 is a living planet's.", 0, 3),
		sky(),
		FcField.color("lamps", "Color of city lights at night. Uninhabited planets show none unless this is set."),
		FcField.list("ring", "Inner and outer edge of its rings, as multiples of its radius, such as [1.4, 2.2].", FcField.number("", "", 0, 5), 2).going(1),
		FcField.color("ring_colour", "Color of the rings."),
		FcField.number("ring_amount", "How solid the rings look.", 0, 1),
		FcField.number("tilt", "Tilt of its poles, in degrees.", -90, 90),
		FcField.number("size", "Radius in units. Living planets are 330 to 430, giants up to 800, moons 105 to 145. Defaults to its kind's.", 20, 900),
		FcField.number("day", "Seconds for one rotation, seen from space.", 60, 100000),
		FcField.list("sun_high", "Range for the height of the sun over its ports, in degrees. Each planet gets a fixed value in it.", FcField.number("", "", 5, 80), 2),
		FcField.number("nights", "Share of such planets where ships land at night. 1 is always, 0 is never.", 0, 1),
		FcField.switch("land", "There is land to stand on. Without it, ports stand in open sea."),
		shore(),
		FcField.switch("woods", "Trees grow around the ports of a living planet. Default true."),
		FcField.object("ground", "Ground around its ports, when it differs from how the planet looks from space. What you leave out stays the planet's, or follows from this `kind`.", on_ground),
		FcField.number("winds", "Seconds in which its clouds circle it once. Defaults to a little faster than the ground.", 60, 100000),
		FcField.list("phenomena", "What happens on it, seen from space. Defaults to a few that suit its kind.", FcField.object("", "", [
			FcField.choice("kind", "Kind of phenomenon.", {"storm": "storm", "lightning": "lightning"}, {
				"storm": "A round storm between the bands of a gas giant.", "lightning": "Flashes in the clouds of the night side."}).need(),
			FcField.point("at", "Position in degrees: [east of the side that faces arriving ships, north of the equator]."),
			FcField.number("size", "Radius in degrees.", 0.5, 40),
			FcField.color("colour", "Color of the phenomenon."),
			FcField.number("seconds", "Seconds for one turn, or between two flashes.", 0.5, 10000)])),
		FcField.model("around", "3D model around it, such as an inhabited ring: centered on the planet, lying flat, up toward its north pole. It turns with the ground, and can have turrets and moving parts like a station."),
		FcField.number("around_size", "Outer radius of that model, as a multiple of the planet's radius.", 1, 6),
	]
	fields.append_array(seen_from_ports())
	return fields


static func faction() -> Array[FcField]:
	return [
		FcField.tags(FcFactionRecord.TAGS, FcTagHelp.FACTION),
		FcField.words("classes", "Classes it belongs to, words of your own.", &"class", true),
		FcThingTables.weapon_looks("How weapons look on ships it builds, which are those that name it in `behaves_as` or `fights_for`."),
		FcField.words("allies", "Classes it helps, not factions.", &"class"),
		FcField.words("enemies", "Classes it attacks, not factions.", &"class"),
		FcField.whole("shoot_penalty", "Standing lost for shooting at one of its ships. With 0, its ships ignore most stray hits.", 0, 32000),
		FcField.whole("max_odds", "Odds it accepts in a fight, in percent of its own strength. 100 is even, 200 is two to one.", 1, 32767),
		FcField.number("skill", "How well its pilots fly. 1 is ordinary.", 0.1, 10),
		FcField.list("jamming", "Jamming of its ships on each of the four channels, in percent.",
				FcField.whole("", "", 0, 100), 4),
		FcField.text("medium_name", "Name used inside a sentence. Defaults to `name`."),
		FcField.color("map_color", "Color on the map."),
		FcField.color("hull_tint", "Tint of its ships."),
		FcField.ref("exhaust", "Exhaust of ships it builds. A ship's own `exhaust` wins.", FcRecord.EXHAUST),
		FcField.ref("finish", "Surface finish of ships it builds. The `finish` of the model or the ship wins.", FcRecord.FINISH),
		FcField.ref("explosion", "Final explosion of ships it builds, unless the ship or its class sets one.", FcRecord.EXPLOSION),
		FcKindTables.scope("Quality of the radar in ships it builds. One outfit of `iff`, `density_scanner`, `scanner`, `cloak_scanner` or `static_filter` makes it smooth, two make it fine."),
		FcKindTables.shield_look("How the shields of ships it builds or flies look when hit."),
		FcField.whole("voice", "Voice set of the player's escorts in ships whose `behaves_as` is this faction, from 0. -1 for none. Ships without one use set 0.", -1, 100),
		FcField.whole("voice_variant", "Which of the set's two speakers to use, 1 or 2. 0 gives each pilot one of them.", 0, 2),
	]


static func nebula() -> Array[FcField]:
	return [
		FcField.point("map_area", "Area on the star map, [left, top, width, height].", 4).need(),
	]


static func group() -> Array[FcField]:
	return [
		FcField.tags(FcWorldRecords.FcShipGroup.TAGS, FcTagHelp.SHIP_GROUP),
		FcField.choice("ai", "AI of these ships. `none` uses each ship's own.", FcShipRecord.Ai, FcThingTables.AI_HELP),
		FcField.ref("faction", "Who they fly for. Defaults to nobody.", FcRecord.FACTION),
		FcField.map("ships", "Ships in the mix, and how often each is picked relative to the others.",
				FcField.ref("", "", FcRecord.SHIP), FcField.whole("", "", 1, 10000)).need(),
		FcField.list("members", "More members: ships with a condition, and whole fleets. Missions and garrisons skip the fleets.", FcField.object("", "", [
			FcField.ref("ship", "A ship.", FcRecord.SHIP),
			FcField.ref("fleet", "A fleet, instead of a ship, in systems its `where` allows. Its own `appears_if` does not count here.", FcRecord.FLEET),
			FcField.whole("weight", "How often it is picked, relative to the other lines and to `ships`.", 1, 10000).need(),
			FcField.condition("appears_if", "In the mix only while this is true."),
		], func() -> FcWorldRecords.FcShipGroup.FcMember: return FcWorldRecords.FcShipGroup.FcMember.new()).with_one_of(["ship", "fleet"])),
		FcField.refs("loot", "Cargo they can carry.", FcRecord.GOOD),
	]


static func fleet() -> Array[FcField]:
	return [
		FcField.tags(FcWorldRecords.FcFleet.TAGS, FcTagHelp.FLEET),
		FcField.ref("leader", "Ship that leads.", FcRecord.SHIP).need(),
		FcField.list("escorts", "Ships that follow it.", FcField.object("", "", [
			FcField.ref("ship", "Which ship.", FcRecord.SHIP).need(),
			FcField.whole("min", "Smallest number of them.", 0, 60).need(),
			FcField.whole("max", "Largest number of them.", 1, 60).need().over("min"),
		])),
		FcField.ref("faction", "Who they fly for. Defaults to nobody.", FcRecord.FACTION),
		FcField.place("where", "Systems it can appear in by itself. Defaults to any.", FcRecord.SYSTEM, FcKindTables.FLEET_PLACES),
		FcField.condition("appears_if", "Appears only while this is true."),
		FcField.texts("quotes", "Messages shown when it arrives, one picked at random. Each # becomes a random digit."),
	]
