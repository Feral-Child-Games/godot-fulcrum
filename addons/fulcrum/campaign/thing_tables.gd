class_name FcThingTables
extends Object
## Fields of the entries that are not places, such as ships, weapons, outfits and explosions.
## [FcKindTables] uses them.

const GUIDANCE_HELP := {
	"gun": "Fires straight ahead.",
	"fixed_beam": "A beam straight ahead.",
	"homing": "Chases its target.",
	"turret_beam": "A beam aimed at the target.",
	"turret": "Leads the target in any direction.",
	"bomb": "Drops free and drifts. AI ships never use it.",
	"rocket": "Flies straight and speeds up.",
	"front_arc": "Leads targets within 45 degrees of the bow (rule `quarter`).",
	"rear_arc": "Leads targets within 45 degrees of the stern (rule `quarter`).",
	"point_defense": "Shoots down missiles by itself, and ships tagged `point_defense_target`.",
	"point_defense_beam": "Point defense with a beam.",
	"bay": "Launches the ship named in `carried_ship`. Its rounds are the ships aboard.",
}
const AMMO_HELP := {
	"free": "Unlimited.",
	"rounds": "Uses rounds, which come with the mount or from outfits with the `rounds` effect.",
	"fuel": "Burns `fuel_per_shot` of the ship's fuel.",
	"sacrifice": "Firing destroys the ship.",
}
const ROLES_HELP := {
	"fighter": "Small, fast combat ship.",
	"gunship": "Small ship with heavy guns.",
	"warship": "Combat ship.",
	"carrier": "Carries fighters.",
	"scout": "Reconnaissance.",
	"freighter": "Carries cargo.",
	"courier": "Small, fast transport.",
	"liner": "Carries passengers.",
	"miner": "Mines asteroids.",
	"lifeboat": "Escape craft.",
	"creature": "A living creature.",
}
const AI_HELP := {
	"none": "Not set here.",
	"timid_trader": "Trades, and flees when attacked.",
	"brave_trader": "Trades, and fights back.",
	"warship": "Seeks out and fights enemies.",
	"interceptor": "Patrols, scans ships and chases enemies.",
}


## The fields of a ship that an actor has too. A text replaces the description of the field for
## actors.
const ACTORS_TOO: Dictionary[String, String] = {
	"top_speed": "Top speed, also when pushed by a hit. 0 makes it immovable.",
	"thrust": "", "turn_rate": "", "collision_layer": "Collision layers it is on. Defaults to its class's, else `ships`.",
	"mass": "Mass in tons. Heavier actors are pushed less and leave a larger blast.",
	"play_size": "Length in the game, in units. Defaults to the size of its picture, else to one based on its mass.",
	"class": "Class whose rank, rules and collision layers it uses.",
	"shield": "", "shield_regen": "", "armor": "Armor points. It is destroyed at 0.", "armor_regen": "",
	"strength": "Combat strength, for judging odds.",
	"mounts": "Weapons it carries. Bays, tractor beams, and weapons that burn fuel or need a key fighter work only on ships.",
	"slots": "Where its weapons stand and fire from. Replaces the empties in its model.",
	"rings": "Parts that turn toward the target as one and carry slots.",
	"beam_width": "", "beam_growth": "", "shot_size": "", "zoom": "Camera zoom while the player controls it, as [closest, usual, farthest], as in `classes/`. Defaults to its class's.",
	"outline": "", "shield_look": "How its shield looks when hit. Missing values come from its faction.",
	"weapon_looks": "How weapons look on it. Defaults to the weapon's own look.",
	"death_delay": "", "unfold_time": "", "break_up_explosion": "",
	"final_explosion": "Its final explosion. If that has no `nature`, the look comes from its class, its faction or the `explosion` rule.",
	"look": "",
	"model": "3D model. `models/actors/<id>.glb` is used instead if it exists.", "moves": "",
	"finish": "Surface finish of its hull: an entry of `finishes/`. A material in the model can name its own.",
}


static func actor() -> Array[FcField]:
	var fields: Array[FcField] = [FcField.tags(FcActorRecord.ACTOR_TAGS, FcTagHelp.SHIP),
		FcField.object("rules", "Damage and blast rules that replace those of its class or the campaign.", FcManifest.class_fields(FcManifest.actor_rules)).fills("own_rules"),
		FcRuleTypes.field(&"actor_movement", "How it moves. Defaults to `still`.", &"movement"),
		FcRuleTypes.field(&"pilot", "What controls it when the player does not. Without one, only its point defense fires.")]
	for field in ship():
		if ACTORS_TOO.has(field.name):
			field.help = ACTORS_TOO[field.name] if ACTORS_TOO[field.name] else field.help
			fields.append(field)
	return fields


static func ship() -> Array[FcField]:
	return [
		FcField.tags(FcShipRecord.TAGS, FcTagHelp.SHIP),
		FcField.number("top_speed", "Top speed. 90 is ordinary, 150 is fast.", 0, 3000, "units per second"),
		FcField.number("thrust", "Acceleration. 54 is ordinary.", 0, 9000, "units per second squared"),
		FcField.number("turn_rate", "Turn rate. 90 is ordinary.", 0, 3600, "degrees per second"),
		FcField.number("turning", "Multiplies `turn_rate`. Defaults to its class's value.", 0.05, 10),
		FcField.number("turn_time", "Time to reach the full turn rate, and to stop turning. Defaults to its class's value, else to one based on its mass.", 0, 60, "seconds"),
		_rules("Movement, damage and blast rules that replace those of its class or the campaign."),
		_layer("Collision layers it is on. Defaults to its class's."),
		FcField.whole("mass", "Mass in tons. Also sets the size of its blast.", 1, 1.0e6).need(),
		FcField.whole("length", "Length in metres. Sets the size in the game only when there is no `play_size` or picture.", 0, 1.0e6),
		FcField.whole("play_size", "Length in the game, in units. Defaults to the size of its picture, else to its `length`, else to one based on its mass.", 0, 2000),
		FcField.whole("fixed_size", "Length in the game, in units, for a ship that its class's `play_lengths` should not resize.", 0, 2000),
		FcField.ref("class", "Its class. Defaults to the one with the highest rank that its length, mass and roles allow.", FcRecord.SHIP_CLASS).fills("ship_class"),
		FcField.list("roles", "What it is for, main role first. Defaults to carrier with a bay, freighter for traders, fighter below %d tons, else warship." % FcShipClasses.LIGHT,
				FcField.choice("", "", FcShipRecord.ROLES, ROLES_HELP)),
		FcField.ref("exhaust", "How its drive looks. Defaults to the exhaust of the faction in `behaves_as` or `fights_for`, then to the `exhaust` rule. An engine in the model can name its own.", FcRecord.EXHAUST),
		FcKindTables.scope("Quality of its built-in radar. One outfit of `iff`, `density_scanner`, `scanner`, `cloak_scanner` or `static_filter` makes it smooth, two make it fine."),
		FcField.number("shield", "Shield points.", 0, 1.0e7),
		FcField.number("shield_regen", "Shield regeneration.", 0, 1.0e6, "points per second"),
		FcField.number("armor", "Armor points. The ship is destroyed at 0.", 1, 1.0e7).need(),
		FcField.number("armor_regen", "Armor regeneration.", 0, 1.0e6, "points per second"),
		FcField.number("fuel", "Fuel capacity. A jump uses 100 (rule `jump_fuel`).", 0, 1.0e6),
		FcField.number("fuel_regen", "Fuel regeneration. The player only gets it with the `player_fuel_regen` tag.", 0, 1.0e6, "fuel per second"),
		FcField.number("ion_capacity", "Ion charge at which it is fully ionized. 0 is immune.", 0, 1.0e7),
		FcField.number("ion_decay", "Ion charge lost.", 0, 1.0e6, "points per second"),
		FcField.number("jump_rate", "How fast it enters a jump. 1 is ordinary.", 0.1, 10),
		FcField.whole("cargo", "Cargo capacity in tons.", 0, 1.0e6),
		FcField.whole("crew", "Crew size. A ship with 0 cannot be boarded, and its AI does not board others.", 0, 1.0e6),
		FcField.whole("strength", "Combat strength, for judging odds and for the player's rating.", 0, 32767),
		FcField.whole("skill_variance", "How much pilots of this ship differ in skill, in percent.", 1, 50),
		FcKindTables.mounts("Weapons it carries."),
		FcField.list("slots", "Where weapons stand and fire from. Replaces the empties in the model. A ship with neither uses its look's `exits`.",
				FcField.object("", "", _slot(), func() -> FcShipRecord.FcSlot: return FcShipRecord.FcSlot.new())),
		FcField.list("rings", "Parts of the hull that turn toward the target as one and carry slots.",
				FcField.object("", "", _ring(), func() -> FcShipRecord.FcSlot: return FcShipRecord.FcSlot.new())),
		FcField.number("beam_width", "Multiplies the drawn width of its beams. Defaults to its class's value.", 0.1, 10),
		FcField.number("beam_growth", "How much wider several beams drawn as one get: their number to this power. Defaults to its class's value.", 0, 1),
		FcField.number("shot_size", "Multiplies the drawn size of its shots, missiles, muzzle flashes and hits. Defaults to its class's value.", 0.1, 10),
		FcField.list("zoom", "Camera zoom for its pilot, as [closest, usual, farthest], as in `classes/`. Defaults to its class's.",
				FcField.number("", "", 0.1, 20), 3).going(-1),
		FcField.list("outline", "Outline of its shield from above: three or more points around its middle, each [right, forward] in units. Defaults to one made from the model.",
				FcField.point("", "")),
		FcKindTables.shield_look("How its shield looks when hit. Missing values come from the faction in `behaves_as` or `fights_for`, else from the one that flies it."),
		weapon_looks("How weapons look on this ship. Defaults to the faction in `behaves_as` or `fights_for`, then to the weapon."),
		FcField.map("outfits", "Outfits it comes with, and how many of each.",
				FcField.ref("", "", FcRecord.OUTFIT), FcField.whole("", "", 1, 10000)),
		FcField.ref("key_fighter", "Fighter that weapons tagged `needs_key_fighter` need aboard.", FcRecord.SHIP),
		FcField.choice("ai", "Its AI when whatever spawns it sets none.", FcShipRecord.Ai, AI_HELP),
		FcField.choice("role", "How the player's escort orders treat it.", FcShipRecord.Role, {
			"fighter": "Small and fast.", "medium": "In between.",
			"warship": "Large and armed.", "freighter": "Carries cargo."}),
		FcField.ref("fights_for", "Faction whose enemies always attack this ship.", FcRecord.FACTION),
		FcField.ref("behaves_as", "Faction whose voice, jamming and looks it uses.", FcRecord.FACTION),
		FcField.number("death_delay", "Time spent breaking up before the final explosion.", 0, 600, "seconds"),
		FcField.number("unfold_time", "Time its guns take to deploy before the first shot. They retract some time after the last.", 0, 60, "seconds"),
		FcField.ref("break_up_explosion", "Small explosions while it breaks up.", FcRecord.EXPLOSION),
		FcField.ref("final_explosion", "Its final explosion. If that has no `nature`, the look comes from its class, then the faction in `behaves_as` or `fights_for`, then the `explosion` rule.", FcRecord.EXPLOSION),
		FcField.whole("pod_count", "Escape pods launched when it is destroyed.", 0, 100),
		FcField.condition("appears_if", "The AI flies it only while this is true."),
		FcField.text("subtitle", "Second line on the target display."),
		FcField.ref("ether", "Draws the ship as glowing gas, described in `ethers/`, instead of a model.", FcRecord.ETHER),
		FcField.ref("whirl", "Draws the ship as pods circling a seed, described in `whirls/`. A model can supply both: its hull is the seed, its `part_` meshes are the pods.", FcRecord.WHIRL),
		_look("Sprites to draw it from when it has no model, and where its weapons fire from when it has no slots."),
		FcField.model("model", "3D model. `models/ships/<id>.glb` is used instead if it exists."),
		moves(),
		FcField.ref("finish", "Surface finish of its hull. Defaults to the finish of the faction in `behaves_as` or `fights_for`. A material in the model can name its own.", FcRecord.FINISH),
	]


static func _make(about: String) -> FcField:
	return FcField.choice("make", about, FcWeaponRecord.Make, {"any": "The standard model.",
		"forged": "Heavy castings with large bolts.", "patched": "Scrap, welded together.", "grown": "Organic."})


static func _slot() -> Array[FcField]:
	return [
		FcField.ref("kind", "What fits here: `gun` for weapons that fire ahead, `turret` for those that turn, `launcher` for missiles, rockets and bombs, `bay` for fighters, or a mount kind of your own. Guns and launchers can take each other's place.", FcRecord.MOUNT_KIND).need(),
		FcField.point("at", "Position from the ship's middle in units, as [right, forward] or [right, forward, up].", 3).need(),
		FcField.number("facing", "Direction it faces, in degrees clockwise from the nose.", -360, 360),
		FcField.number("arc", "How far it can turn to either side of `facing`, in degrees. Defaults to all the way around. On a ring, 0 fixes it to the ring.", 0, 180),
		FcField.choice("size", "Largest weapon model shown here.", FcShipRecord.SlotSize),
		FcField.list("muzzles", "Mouth of each barrel, measured from `at` and facing forward. Barrels take turns. Defaults to one barrel that suits the `size`.",
				FcField.point("", "", 3)),
		FcField.word("part", "Part of the ship's model that is its own weapon here, such as `turret_1`."),
		FcField.switch("built_in", "The barrel or opening is part of the hull, so no weapon model is added or removed."),
		FcField.ref("made_for", "Weapon that takes this slot before any other. With `built_in` it is the only one that can, and several of it share the slot.", FcRecord.WEAPON),
		FcField.number("spins", "Seconds per turn of a rotary gun while it fires. Negative turns the other way. The `part` turns around its origin. Defaults to no spin.", -1000, 1000),
		FcField.word("group", "Slots with the same word fire their beams as one. Defaults to grouping the same weapon on one ring, or side by side and facing the same way."),
		FcField.word("on", "What carries this slot: the `part` of a ring, or a moving part of the model. On a ring, `at` and `facing` are relative to the ring. On a moving part, they apply while the ship fights."),
	]


static func _ring() -> Array[FcField]:
	return [
		FcField.word("part", "Name of the part in the ship's model, such as `ring_1`.").need(),
		FcField.point("at", "Point it turns around, from the ship's middle in units, as [right, forward] or [right, forward, up].", 3).need(),
		FcField.number("facing", "Direction it rests in, in degrees clockwise from the nose.", -360, 360),
		FcField.number("arc", "How far it can turn to either side of `facing`, in degrees. Defaults to all the way around.", 0, 180),
		FcField.number("circles", "Seconds per turn while it has no target. Negative turns the other way. Only for a ring without `arc`. Defaults to standing still.", -10000, 10000),
	]


## Returns the field [code]weapon_looks[/code], which a ship and a faction have.
static func weapon_looks(about: String) -> FcField:
	return FcField.list("weapon_looks", about, FcField.object("", "", [
		FcField.ref("weapon", "Weapon this is for. An entry with a weapon wins over one with a family.", FcRecord.WEAPON),
		FcField.choice("family", "Weapon family this is for. Without `weapon` and `family` it is for every weapon except bays.", FcWeaponRecord.Family),
		FcField.word("part", "Shows this part of the ship's own model."),
		FcField.model("model", "Shows this model."),
		FcField.choice("shown_as", "Shows the model of another family.", FcWeaponRecord.Family),
		_make("Shows the family's model in this style."),
		FcField.choice("shot", "How its shots look.", FcWeaponLook.SHOTS),
		FcField.color("shot_color", "Color of its shots."),
	], func() -> FcWeaponLook: return FcWeaponLook.new()))


static func ship_class() -> Array[FcField]:
	return [
		FcField.whole("rank", "Place in the order of size, 1 for the smallest. Classes can share a rank.", 1, 100).need(),
		FcField.whole("least_length", "Shortest ship of this class, in units.", 0, 2000),
		FcField.whole("most_length", "Longest ship of this class, in units. 0 for no limit. The validator reports ships that name the class but fall outside.", 0, 2000).over("least_length", true),
		FcField.list("play_lengths", "Resizes its ships from `least_length` and `most_length` to this [shortest, longest], in units. A longest of 0 scales all of them like the shortest. Defaults to no resizing.",
				FcField.number("", "", 0, 4000), 2).going(1, true),
		FcField.list("zoom", "Camera zoom for its pilots, as [closest, usual, farthest]. 1 shows one unit per pixel on a screen 1080 pixels tall, 2 is twice as close. Defaults to the same view for every ship.",
				FcField.number("", "", 0.1, 20), 3).going(-1),
		FcField.whole("least_mass", "Least mass, in tons, at which a ship that names no class can get this one.", 0, 1.0e6),
		FcField.list("roles", "A ship that names no class gets this one only with one of these roles. Defaults to any role.",
				FcField.choice("", "", FcShipRecord.ROLES, ROLES_HELP)),
		FcField.ref("explosion", "Final explosion of its fighters, gunships, warships and carriers, for ships whose own `final_explosion` has no `nature`. Defaults to their faction's.", FcRecord.EXPLOSION),
		FcField.text("civil_name", "Name for ships of this class that only carry goods, such as \"Light freighter\". Defaults to `name`."),
		FcField.number("turning", "Multiplies its ships' `turn_rate`.", 0.05, 10),
		FcField.number("turn_time", "Time its ships take to reach the full turn rate, and to stop turning. Defaults to one based on their mass.", 0, 60, "seconds"),
		FcField.number("shot_size", "Multiplies the drawn size of shots, missiles, muzzle flashes and hits: in full on large mounts, less on medium and small ones.", 0.1, 10),
		FcField.number("beam_width", "Multiplies the drawn width of its beams.", 0.1, 10),
		FcField.number("beam_growth", "How much wider several beams drawn as one get: their number to this power. 0 is no wider, 1 is as many times as there are beams.", 0, 1),
		_rules("Movement, damage and blast rules for its ships, such as { \"disable_below\": 0 }."),
		_layer("Collision layers its ships are on, words of your own. The `collision_mask` of weapons and the files in `collisions/` name them. Defaults to `ships`, or `planet_class` for a ship with that tag."),
	]


static func _layer(about: String) -> FcField:
	return FcField.words("collision_layer", about, &"layer", true).from_to(1, FcCollisionLayers.MOST)


static func _rules(about: String) -> FcField:
	return FcField.object("rules", about, FcManifest.class_fields()).fills("own_rules")


static func ether() -> Array[FcField]:
	return [
		FcField.color("color", "Main color of the ether."),
		FcField.color("near_color", "Color near the core."),
		FcField.color("far_color", "Color at the edges."),
		FcField.number("bright", "Brightness, as a multiplier.", 0, 10),
		FcField.number("dark", "How much it dims what is behind it.", 0, 1),
		FcField.number("core_length", "Length of the solid core, as a share of the ship's length.", 0.02, 1),
		FcField.number("core_width", "Width of the core, as a share of the ship's length.", 0.01, 1),
		FcField.number("core_at", "How far the core sits ahead of the ship's middle, as a share of its length.", -0.5, 0.5),
		FcField.color("core_color", "Color of the core."),
		FcField.whole("core_ridges", "Ridges that wind along the core.", 0, 12),
		FcField.whole("layers", "Layers of ether around the core.", 0, 5),
		FcField.number("layer_width", "Width of the outermost layer, as a share of the ship's length.", 0, 2),
		FcField.number("layer_length", "How far aft the layers reach, as a share of the ship's length.", 0, 2),
		FcField.whole("tendrils", "Number of tendrils trailing behind, in pairs. An odd one trails in the middle.", 0, 16),
		FcField.number("tendril_length", "Length of the tendrils, as a multiple of the distance from the core to the ship's end.", 0.1, 4),
		FcField.number("train", "Length of the middle tendril, as a multiple of the others.", 0.1, 4),
		FcField.number("tendril_width", "Width of a tendril, as a share of the ship's length.", 0, 1),
		FcField.number("spread", "Distance between the outermost tendrils at rest, as a share of the ship's length.", 0, 2),
		FcField.number("widest", "Where along their length the tendrils are farthest apart. 0.9 looks like a swallow's tail, 0.4 like a leaf.", 0.1, 1),
		FcField.number("converge", "0 keeps the ends of the tendrils apart, 1 brings them together in a point.", 0, 1),
		FcField.whole("threads", "Number of hair-thin threads among the tendrils.", 0, 60),
		FcField.whole("motes", "Small lights in the ether. A ship with a bay shows one for each fighter aboard.", 0, 12),
		FcField.number("lag", "Time before the ends of the tendrils follow a turn.", 0, 10, "seconds"),
		FcField.number("sway", "How much the tendrils move by themselves. 1 is ordinary.", 0, 4),
		FcField.number("breath", "Time for one slow pulse.", 0.2, 60, "seconds"),
		FcField.choice("end", "What it does when destroyed.", FcEtherRecord.End, {
			"drift": "The tendrils come off and drift apart slowly.", "snap": "It contracts, then the tendrils snap and scatter as light."}),
	]


static func whirl() -> Array[FcField]:
	return [
		FcField.list("arms", "Arms of light, one for each pod, 6 at most. Defaults to three: ember, gold and blue-white.", FcField.object("", "", [
			FcField.color("near_color", "Color of the arm at the pod."),
			FcField.color("far_color", "Color of the arm at its end."),
		], func() -> FcWhirlRecord.FcArm: return FcWhirlRecord.FcArm.new())).from_to(1, FcWhirlModel.MOST),
		FcField.number("winds_for", "Time its pods take to speed up before it fires.", 0, 60, "seconds"),
		FcField.number("feeds_within", "Distance from the system's middle, in units, within which it glows. Farther out it is nearly dark. 0 glows everywhere.", 0, 100000),
	]


static func mount_kind() -> Array[FcField]:
	return [
		FcField.switch("turns", "Weapons on it turn, as far as the slot's `arc` allows."),
		FcField.switch("opening", "A hatch that things come out of. No weapon model stands on it.").fills("is_opening"),
		FcField.switch("counted", "The number of these mounts limits how many weapons a ship can take that fit nothing else. False for the four built-in kinds.").fills("is_counted"),
		FcField.switch("by_size", "Takes no weapon larger than the slot's `size`. Otherwise a larger one is only drawn smaller."),
	]


static func weapon() -> Array[FcField]:
	var particles: Array[FcField] = [
		FcField.number("count", "Number of particles. For a trail, per 1/30 second.", 0, 1000),
		FcField.number("speed", "Speed at which they fly apart.", 0, 3000, "units per second"),
		FcField.number("life_min", "Shortest lifetime.", 0, 60, "seconds"),
		FcField.number("life_max", "Longest lifetime.", 0, 60, "seconds").over("life_min"),
		FcField.color("color", "Color of the particles."),
	]
	return [
		FcField.tags(FcWeaponRecord.TAGS, FcTagHelp.WEAPON),
		FcField.choice("guidance", "How it aims and flies.", FcWeaponRecord.Guidance, GUIDANCE_HELP).need(),
		FcField.number("reload", "Time between shots of one mount.", 0, 3600, "seconds").need(),
		FcField.whole("burst_count", "Shots before the pause of `burst_reload`. 0 for no bursts.", 0, 10000),
		FcField.number("burst_reload", "Pause after a burst.", 0, 3600, "seconds"),
		FcField.number("life", "How long a shot flies or a beam lasts.", 0, 3600, "seconds"),
		FcField.number("speed", "Speed of a shot.", 0, 30000, "units per second"),
		FcField.number("turn_rate", "Turn rate of a homing shot.", 0, 3600, "degrees per second"),
		FcRuleTypes.field(&"shot_movement", "How its shots move. Defaults to what its `guidance` says.", &"movement"),
		FcField.number("mass_damage", "Damage to armor. A beam deals it 30 times a second.", 0, 1.0e6),
		FcField.number("energy_damage", "Damage to shields. A beam deals it 30 times a second.", 0, 1.0e6),
		FcField.number("ion_damage", "Ion charge added to the target, which slows it.", 0, 1.0e6),
		FcField.number("damage_decay", "Flight time after which a shot loses one point of each damage, again and again. 0 for never.", 0, 3600, "seconds"),
		FcField.number("impact", "Push on the target. 3000 moves a 100-ton ship at 30 units per second. Negative on a beam pulls.", -1.0e7, 1.0e7, "tons times units per second"),
		FcField.number("recoil", "Push back on the shooter. Negative pushes forward, on AI ships only.", -1.0e7, 1.0e7, "tons times units per second"),
		FcField.number("inaccuracy", "Largest random deviation of a shot, in whole degrees.", 0, 180),
		FcField.number("side_angle", "How far shots are turned outward, to the side of the ship their gun stands on, in degrees.", 0, 180),
		FcField.number("fuse_radius", "Distance from a target at which it explodes, in units. 0 needs contact.", 0, 10000),
		FcField.number("arm_delay", "Time before it can hit a ship or explode. Asteroids can stop it sooner.", 0, 3600, "seconds"),
		FcField.number("blast_radius", "Radius of its blast in units. 0 for no blast. The blast also hurts friendly ships, but not asteroids.", 0, 10000),
		FcField.number("durability", "Damage point defense must do to stop it, energy damage counting half. Below 1, any hit does.", 0, 1.0e6),
		FcField.list("jam_weakness", "How well each of the four jamming channels works against it, in percent.",
				FcField.whole("", "", 0, 100), 4),
		FcField.choice("ammo", "What firing uses.", FcWeaponRecord.Ammo, AMMO_HELP),
		FcField.ref("ammo_weapon", "Weapon whose rounds it shares. Defaults to its own.", FcRecord.WEAPON),
		FcField.number("fuel_per_shot", "Fuel each shot burns when `ammo` is `fuel`.", 0, 1.0e6),
		FcField.whole("max_rounds", "Most rounds one mount holds. 0 for no limit of its own.", 0, 100000),
		FcField.ref("carried_ship", "Ship a bay launches.", FcRecord.SHIP),
		FcField.whole("takes_rank", "Highest class rank of other ships from its group that a bay also takes aboard, while `max_rounds` has room. 0 for only its own.", 0, 100),
		FcField.whole("least_rank", "Smallest class rank it is meant for. The AI picks weapons and targets by it, and saves homing weapons for such ships. 0 for any.", 0, 100),
		FcField.whole("most_rank", "Largest class rank it is meant for. 0 for any.", 0, 100).over("least_rank", true),
		FcField.list("harm_by_rank", "Share of its damage done to ships of class rank 1, 2, 3 and so on, such as [0.2, 0.5, 1]. The last number covers all higher ranks. Defaults to full damage.",
				FcField.number("", "", 0, 100)),
		FcField.list("follow_by_rank", "How well turrets track ships of class rank 1, 2, 3 and so on: 1 leads them, 0 aims where they were a third of a second ago. The last number covers all higher ranks. Defaults to 1.",
				FcField.number("", "", 0, 1)),
		FcField.words("collision_mask", "Collision layers its shots, blasts and beams hit. Defaults to `ships` and `rocks`, unless the tags `planet_class` or `passes_rocks` say otherwise.", &"layer").from_to(1, FcCollisionLayers.MOST),
		FcField.choice("exit", "Which of the look's `exits` it fires from, on a ship without slots.", FcWeaponRecord.Exit, {
			"center": "Middle of the ship.", "gun": "Gun points.", "turret": "Turret points.",
			"guided": "Missile points.", "beam": "Beam points."}),
		FcField.ref("sub_weapon", "Weapon it splits into when its fuse goes off or its life ends.", FcRecord.WEAPON),
		FcField.whole("sub_count", "How many shots it splits into.", 0, 1000),
		FcField.number("sub_spread", "How far split shots scatter, in degrees. With `sub_fan`, the angle between them.", 0, 360),
		FcField.switch("sub_fan", "Split shots leave in an even fan instead of at random angles."),
		FcField.whole("sub_limit", "How often a weapon that splits into itself can do so. 0 stops after 8 times.", 0, 8),
		FcField.refs("mounts_on", "Mount kinds it fits, best first. Defaults by guidance: turret or gun for turrets, launcher or gun for missiles, rockets and bombs, bay for bays, gun or launcher for the rest.", FcRecord.MOUNT_KIND),
		FcField.choice("family", "Built-in weapon model shown on the ship.", FcWeaponRecord.Family, {
			"none": "Chosen by guidance.", "blaster": "Ringed energy gun.", "cannon": "Long barrel with a magazine.",
			"chain": "Rotary gun.", "rail": "Two open rails.", "fusion": "Wide barrel wrapped in coils.",
			"beam": "Lens in a hoop.", "rocket": "Round pod.", "missile": "Box of tubes.", "torpedo": "One large tube.",
			"defence": "Rapid-fire barrels around a mast.", "shed": "Bay standing on the deck."}),
		_make("Style of its built-in model."),
		FcField.choice("size", "Size of its built-in model, never larger than its slot allows. Defaults to one based on its damage.", FcShipRecord.SlotSize),
		FcField.model("model", "Model of its own instead of a built-in one, with the barrel toward +Z and an empty `muzzle_1` at its mouth."),
		_look("Sprites of the shot. Only their color and size are used."),
		FcField.number("frame_time", "Time each picture of an animated shot shows. No effect yet.", 0, 60, "seconds"),
		FcField.number("fade", "How fast a shot fades at the end. 0 for not at all, 1 for about a second, higher is faster. No effect yet.", 0, 100),
		FcField.sound("sound", "Firing sound."),
		FcField.ref("explosion", "Explosion where it hits.", FcRecord.EXPLOSION),
		FcField.switch("explosion_sparks", "Throws sparks where it hits. No effect yet."),
		FcField.choice("beam_nature", "Kind of beam, which sets its look.", FcWeaponRecord.Beam, {
			"auto": "Chosen from its damage, duration and lightning.",
			"laser": "Steady, straight light.", "pulse": "Strongest at first, then fading.",
			"stream": "A stream of charged particles.", "graviton": "Bends the picture behind it and hardly glows.",
			"weave": "Twisted space with light in its folds. A `beam_width` of 1, 2 or 3 picks the pattern.",
			"lance": "A column of burning gas.", "arc": "Lightning for as long as it fires.",
			"hammer": "A trail of vapor, then one large discharge along it.",
			"cutter": "A laser that throws sparks where it hits.", "tether": "Rings that run along it, for beams that pull or push."}),
		FcField.list("beam_strands", "Colors of light wound around a white core, for a `lance`. Defaults to burning gas.", FcField.color("", "")),
		FcField.number("beam_length", "Range of a beam, in units.", 0, 10000),
		FcField.number("beam_width", "Half the width of a beam, in units.", 0, 500),
		FcField.number("beam_falloff", "How tight its glow is, from 2 for wide to 16 for tight.", 2, 16),
		FcField.color("beam_color", "Color of the beam."),
		FcField.color("halo_color", "Color of the glow around the beam."),
		FcField.whole("lightning_density", "Bends per 100 units, for a beam that looks like lightning. 0 is straight.", 0, 100),
		FcField.number("lightning_size", "How far each bend strays, in units.", 0, 500),
		FcField.object("trail", "Particles left behind the shot. No effect yet.", particles),
		FcField.object("hit", "Particles thrown where it hits. No effect yet.", particles),
		FcField.color("ion_color", "Tint of ships it has ionized."),
	]


static func exhaust() -> Array[FcField]:
	return [
		FcField.choice("nature", "Kind of drive. Fields you leave out take the usual values of that kind.", FcExhaustRecord.Nature, {
			"flame": "A short white jet that thins into gas.", "torch": "Long, hard fire with shock diamonds. Leaves soot.",
			"ion": "Straight, pale jets from a white-hot nozzle.", "wash": "No fire: waves that distort what is behind them, and a wake.",
			"aura": "The outline of the whole ship glows.", "none": "Nothing."}).need(),
		FcField.color("color", "Color of the gas or glow."),
		FcField.color("core_color", "Color where it is hottest."),
		FcField.number("length", "Length, as a multiplier. For an `aura`, how much of the ship glows, from the stern on.", 0, 10),
		FcField.number("width", "Width, as a multiplier. For an `aura`, how far it stands off the hull.", 0, 10),
		FcField.number("bright", "Brightness, as a multiplier.", 0, 10),
		FcField.number("flicker", "How unsteady it is. 0 is steady, 1 is wild.", 0, 1),
		FcField.number("pulse", "How often it swells, or a `wash` sends out a wave. 0 for never.", 0, 20, "per second"),
		FcField.number("trail", "How long its trail stays visible. 0 for none.", 0, 20, "seconds"),
		FcField.number("idle", "Share of it that shows while the engines rest.", 0, 1),
	]


static func outfit() -> Array[FcField]:
	return [
		FcEffectTable.field(),
		FcField.choice("shield_type", "Shield look of a ship that carries it. With several, the last one in this list wins.", FcShieldLook.Type, FcKindTables.SHIELD_TYPES),
	]


static func look() -> Array[FcField]:
	var sheets: Array[StringName] = [&"hull", &"overlay", &"glow", &"lights", &"weapon", &"shield"]
	var exits: Array[StringName] = [&"gun", &"turret", &"guided", &"beam"]
	return [
		FcField.tags(FcWorldRecords.FcLook.TAGS, FcTagHelp.LOOK),
		FcField.map("sheets", "Sprite sheets with every heading in rows, starting at up and turning clockwise.",
				FcField.choice("", "", sheets, {
					"hull": "The object itself.", "overlay": "Animated, drawn over the hull.",
					"glow": "Engine glow.", "lights": "Running lights.",
					"weapon": "Shown when a weapon tagged `glows` fires.",
					"shield": "Shown when the shield is hit. No effect yet."}),
				FcField.picture("", "")),
		FcField.map("sets", "How many full turns each sheet holds.",
				FcField.choice("", "", sheets), FcField.whole("", "", 1, 100)),
		FcField.point("frame_size", "Width and height of one picture in pixels. Also the size in the game, in units, of whatever has no `play_size`."),
		FcField.whole("frames_per_turn", "Pictures in one full turn.", 1, 360),
		FcField.number("frame_time", "Time each step of an animation shows.", 0, 60, "seconds"),
		FcField.number("opacity", "1 is solid, 0 is invisible.", 0, 1),
		FcField.number("weapon_glow_fade", "How fast the weapon glow fades. 50 is ordinary.", 0, 1000),
		FcField.object("blink", "How the running lights blink.", [
			FcField.choice("mode", "Blink pattern.", [&"flash", &"pulse", &"random"], {
				"flash": "On and off in groups.", "pulse": "Slowly up and down.",
				"random": "Jumps between brightness levels."}).need(),
			FcField.number("on", "`flash`: seconds lit. `pulse`: seconds to brighten.", 0, 60),
			FcField.number("off", "`flash`: seconds between flashes. `pulse`: seconds to dim. `random`: seconds between changes.", 0, 60),
			FcField.whole("count", "`flash`: flashes in a group.", 1, 100),
			FcField.number("pause", "`flash`: seconds between groups.", 0, 60),
			FcField.number("low", "`pulse` and `random`: lowest brightness.", 0, 1),
			FcField.number("high", "`pulse` and `random`: highest brightness.", 0, 1),
		]).through(_blink),
		FcField.map("exits", "Points weapons fire from, by kind: [right, forward] in picture pixels with the ship pointing up. A third number moves the point up the screen.",
				FcField.choice("", "", exits), FcField.list("", "", FcField.point("", "", 3))),
		FcField.point("squash_up", "Scale of `exits`, [across, along], while heading up the screen."),
		FcField.point("squash_down", "Scale of `exits`, [across, along], while heading down the screen."),
	]


static func explosion() -> Array[FcField]:
	return [
		_look("Sprites, played once. No effect yet."),
		FcField.number("frame_rate", "Speed of those sprites. No effect yet.", 0.1, 240, "frames per second"),
		FcField.sound("sound", "Sound of the explosion."),
		FcField.choice("nature", "How the explosion looks. A ship's final explosion without one takes the look from its class, its faction or the `explosion` rule.", FcWorldRecords.FcExplosion.Nature, {
			"fire": "A flash, a short fireball, sparks and flying debris. Large ships burn in several places first.",
			"breach": "A reactor failure: cold light in the seams, a hard blast, and a blue ring that pulls the debris back in.",
			"magazine": "Ammunition cooks off: jets of fire from the hatches, then the hull breaks in two and shells burst all around.",
			"husk": "An organic ship bursts without fire into clear fluid, ice and shell.",
			"pulse": "No fire: threads of light run out, and lamps nearby go dark. For ion warheads.",
			"collapse": "A small, quick implosion in violet with a blue ring. For field warheads.",
			"glare": "An organic ship goes dark, then bursts into rays of light and leaves nothing.",
			"plasma": "An organic ship with a metal frame: light strains out of its cracks, then bursts out in long tongues. The hull plates and the bare frame are left.",
			"fold": "The ship folds in on itself: its arms close, its light runs to the center (`part_heart` in its model, or the middle), and nothing is left.",
			"cloud": "A slow reactor failure: a white cloud that cools through blue in a skin of light.",
			"bubble": "A dark ball that shrinks to a point of light, then one thin wave.",
			"burnout": "Ammunition burns out slowly: long white jets, brown smoke, and two halves that drift apart.",
			"spill": "An organic ship comes apart gently: clear fluid pulls out into ropes and freezes.",
			"smoulder": "A slow fire with black smoke, and a ring of burning gas from large ships."}),
		FcField.color("color", "Color of the light, ring, rays or threads, for a `nature` that has them."),
		FcField.choice("wave", "What the final explosion of a ship of 100 tons or more does to ships, asteroids and cargo nearby. The damage is the same either way. Defaults to `in` for `breach` and `fold`, else to `out`.", FcWorldRecords.FcExplosion.Wave, {
			"out": "Pushes them away.", "in": "Pulls them in.", "none": "Does not move them."}),
	]


static func asteroid() -> Array[FcField]:
	return [
		FcField.number("strength", "Energy damage it takes before breaking. Mass damage does nothing; collisions count too.", 0, 1.0e7).need(),
		FcField.choice("made_of", "Material, which sets its model (see the `rock_models` rule) and its debris.", FcWorldRecords.FcAsteroid.STUFF, {
			"dust": "Loose rubble and boulders.", "metal": "Broken iron.",
			"ice": "Clear ice under a dirty crust.", "crystal": "A dull shell with opal inside."}),
		FcField.whole("play_size", "Width in the game, in units. Below 30 it is drawn as a fragment of a larger one. Defaults to 0.8 of its picture's width, or 32 without one.", 0, 2000),
		FcField.number("mass", "Mass in tons, for how far hits push it.", 1, 1.0e7),
		FcField.number("spin", "Rotation speed.", -3600, 3600, "degrees per second"),
		FcRuleTypes.field(&"rock_movement", "How it moves. Defaults to drifting and turning.", &"movement"),
		FcField.ref("yield_good", "Good it leaves behind.", FcRecord.GOOD),
		FcField.whole("yield_count", "Tons it leaves behind, up to half more or less at random.", 0, 1000),
		FcField.refs("fragments", "Asteroids it breaks into, picked at random.", FcRecord.ASTEROID),
		FcField.whole("fragment_count", "Pieces it breaks into, up to half more or less at random.", 0, 100),
		FcField.ref("explosion", "Explosion when it breaks.", FcRecord.EXPLOSION),
		FcField.switch("explosion_sparks", "Throws sparks when it breaks. No effect yet."),
		FcField.whole("particles", "Dust particles when it breaks. No effect yet.", 0, 1000),
		FcField.color("particle_color", "Color of the dust. No effect yet."),
		_look("Sprites. Only their size is used, when there is no `play_size`."),
		FcField.model("model", "3D model. Each mesh `part_<name>` is a body, and `part_<name>_1`, `_2` and so on are the pieces it breaks into. Without such names the whole model is one body. `models/asteroids/<id>.glb` is used instead if it exists. Without either, the rule `rock_models` applies."),
	]


static func good() -> Array[FcField]:
	return [
		FcField.tags(FcWorldRecords.FcGood.TAGS, FcTagHelp.GOOD),
	]


static func _look(about: String) -> FcField:
	return FcField.ref("look", about, FcRecord.SPRITE)


## Converts a blink pattern to that of [member FcWorldRecords.FcLook.blink]: the mode and four
## numbers in ticks or 1/32 of full brightness.
static func _blink(written: Dictionary) -> PackedFloat32Array:
	var on: float = maxf(written.get("on", 0.5) * 30.0, 1.0)
	var off: float = maxf(written.get("off", 0.5) * 30.0, 1.0)
	var low: float = written.get("low", 0.0) * 32.0
	var high: float = written.get("high", 1.0) * 32.0
	match written.mode:
		&"flash":
			return [1.0, off, on, written.get("count", 1), written.get("pause", 1.0) * 30.0]
		&"pulse":
			return [2.0, low, (high - low) * 100.0 / on, high, (high - low) * 100.0 / off]
		_:
			return [3.0, low, high, off, 0.0]


static func finish() -> Array[FcField]:
	return [
		FcField.choice("nature", "Kind of surface. Fields you leave out take the usual values of that kind.", FcFinishRecord.Nature, {
			"plain": "As painted.", "satin": "Dark, brushed metal under clear lacquer.", "brushed": "Bare metal, brushed one way.",
			"polished": "Mirror-like lacquer.", "wet": "Under a film of water or oil.",
			"grown": "Shell or skin that lets light in and changes color at the edges.", "dead": "Absorbs light.",
			"rift": "A torn crack into another space, for a ribbon laid along it: u across, v along.",
			"seam": "A clean, straight cut with a thin line of light at its bottom, for such a ribbon."}).need(),
		FcField.number("gloss", "How much smoother it is than the model's textures say. 1 is a mirror.", 0, 1),
		FcField.number("grain", "How strongly it is brushed in one direction, which stretches highlights into lines.", 0, 1),
		FcField.number("grain_size", "Coarseness of the brushing, as a multiplier.", 0.1, 10),
		FcField.number("grain_angle", "Direction of the brushing, in degrees from the nose. The model can set it for each part.", 0, 180),
		FcField.number("bend", "How far flat parts seem to curve along the brushing, in degrees, so that highlights move across them.", 0, 45),
		FcField.number("coat", "Strength of the clear lacquer.", 0, 1),
		FcField.number("coat_rough", "Roughness of the lacquer.", 0.02, 1),
		FcField.number("ripple", "Unevenness of the lacquer.", 0, 1),
		FcField.number("shift", "How far the color turns to `shift_color` where the surface is seen edge-on.", 0, 1),
		FcField.color("shift_color", "Color of the surface seen edge-on."),
		FcField.number("soft", "How far light spreads below the surface.", 0, 1),
		FcField.number("dead", "How much light it absorbs.", 0, 1),
		FcField.number("worlds", "How clearly it reflects planets and moons.", 0, 1),
		FcField.color("color", "`rift`, `seam`: color of the haze inside."),
		FcField.color("edge_color", "`rift`, `seam`: color of the glow along its edges."),
		FcField.number("stars", "`rift`, `seam`: how many stars show inside.", 0, 1),
		FcField.number("depth", "`rift`, `seam`: thickness of its walls, as a multiple of its width.", 0, 10),
		FcField.number("pace", "`rift`, `seam`: speed of its animation.", 0, 10),
		FcField.number("torn", "`rift`, `seam`: how jagged it is. 0 is a clean, straight cut.", 0, 1),
		FcField.number("line", "`rift`, `seam`: strength of the line of light at its bottom, where the model does not open it wide.", 0, 1),
		FcField.number("drive", "`rift`, `seam`: share of that light that follows the engines. 0 is steady, 1 is dark while they rest.", 0, 1),
	]


## Returns the field [code]moves[/code]: how the parts of a model move by themselves. The extras of
## a node in the model can have the same fields. The campaign overrides them, and its entry
## [code]"*"[/code] applies to what neither of them sets.
static func moves() -> FcField:
	var doing := {"landing": "Landing, and just after takeoff.", "jump": "Preparing to jump, and just after.", "thrust": "Engines firing.",
			"fire": "Weapons firing.", "open": "A gate opening for a ship.", "cloak": "Cloaking, until it starts to reappear."}
	var itself := {"always": "All the time.", "wander": "Back and forth all the time, never the same way twice.", "random": "At random moments."}
	var flying := {"speed": "Speed, as a share of its top speed.", "brake": "Slowing down.", "turn": "Turning either way.", "port": "Turning to port.", "starboard": "Turning to starboard.",
			"dying": "Exploding with the nature `fold`. Defaults to 2.5 times the value for `cloak`."}
	return FcField.map("moves", "How parts of its model move, by part name. \"*\" covers every part that has no entry here or in the model.",
			FcField.text("", ""), FcField.object("", "", [
		FcField.choice("move", "Kind of movement.", [&"turn", &"swing", &"slide", &"breathe"] as Array[StringName], {
			"turn": "Rotates.", "swing": "Swings out and back.", "slide": "Slides out and back.", "breathe": "Grows and shrinks."}),
		FcField.list("axis", "Axis it moves around or along, through its own origin: [port, up, nose].", FcField.number("", "", -1, 1), 3),
		FcField.number("by", "How far: degrees for `turn` and `swing`, shares of the ship's length for `slide`, shares of its own size for `breathe`. A `turn` of 360 never ends.", -3600, 3600),
		FcField.list("when", "What starts it. `always`, `wander` and `random` run by themselves, the others while the ship does that.",
				_words("", "", itself.merged(doing))),
		FcField.map("leans", "Offsets added while the ship does something, in the units of `by`, such as {\"speed\": -14, \"turn\": 6, \"brake\": 20}. Several add up.",
				_words("", "", flying.merged(doing)), FcField.number("", "", -3600, 3600)),
		_time("settles", "Seconds to follow a change of `leans`. Default 0.6."),
		FcField.list("lingers", "Seconds it keeps an offset after the cause ends, and seconds it takes to return, such as [8, 4]. Speed, turning and braking are always followed at once. Defaults to no delay.",
				FcField.number("", "", 0, 10000), 2),
		FcField.number("falls", "Ships only: when it breaks off while the ship is breaking up, from 0 for the start to 1 for the final explosion. A part nearly as long as the ship breaks up with it. Defaults to 1.", 0, 1),
		FcField.text("on", "Name of another part it rides on. That one can ride on a third, but no further. Child nodes in the model need no entry."),
		_time("seconds", "Seconds for one cycle, or to get there. Defaults to 2."),
		FcField.list("gathers", "For an endless `turn`: seconds to reach full speed, and seconds to run down when the ship is disabled or `when` ends, such as [4, 9]. Defaults to at once.",
				FcField.number("", "", 0, 10000), 2),
		FcField.number("phase", "Where in its cycle it starts, or how much later than others it sets off, in cycles.", 0, 1000),
		FcField.list("pause", "Shortest and longest pause between two `random` moves, in seconds.", FcField.number("", "", 0, 10000), 2).going(1),
		FcField.choice("disabled", "What it does when the ship is disabled.", [&"stop", &"slow", &"sag", &"run"] as Array[StringName], {
			"stop": "Stops where it is.", "slow": "Slows down.", "sag": "Hangs limp.", "run": "Keeps going."}),
		_words("light", "What its lamps do.", {"blink": "Turn on and off.", "pulse": "Fade up and down.", "run": "Light up one after another, from nose to tail.",
				"signal": "Stay dark, except for a light that now and then runs from the part's far end to where it is attached. Works along the nose-to-tail axis.",
				"follow": "Get brighter the farther the part has moved."}),
		_time("light_seconds", "Seconds from one light to the next. Defaults to `seconds`."),
		_time("light_stirred", "`light_seconds` while its `leans` are at their fullest. Defaults to no change."),
		FcField.number("light_share", "`blink`: share of the time it is lit. `pulse`: how far it fades. `run`: distance between two lights, in ship lengths. `signal`: share of cycles that have a light.", 0, 1),
		FcField.number("light_shut", "`follow`: brightness while the part is at rest. 1 is as painted.", 0, 20),
		FcField.number("light_open", "`follow`: brightness at the far end of its movement.", 0, 20),
		FcField.ref("exhaust", "Stations and planets only: an exhaust that streams from the part's stern all the time, as wide as the part. Such a part needs no `move`.", FcRecord.EXHAUST),
	]))


## Returns a field that takes one of the words in [param meanings], each with its description.
static func _words(field_name: String, about: String, meanings: Dictionary) -> FcField:
	return FcField.choice(field_name, about, Array(meanings.keys(), TYPE_STRING_NAME, "", null), meanings)


static func _time(field_name: String, about: String) -> FcField:
	return FcField.number(field_name, about, 0.05, 10000)


static func collision() -> Array[FcField]:
	return [
		FcField.list("between", "The two layers that collide, or the same one twice. `rocks` is the layer of all asteroids.", FcField.word("", "").of(&"layer"), 2).need(),
		FcRuleTypes.field(&"response", "What happens on contact. Defaults to `bounce`. Two `godot_rigid` bodies bounce by their own settings instead."),
	]
