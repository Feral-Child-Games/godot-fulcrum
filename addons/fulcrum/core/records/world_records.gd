class_name FcWorldRecords
extends Object
## Holds the smaller kinds of campaign entry as inner classes. The constants of [FcRecord] name the
## kind of each. Members are the fields of the file; those without a description here are described
## in [code]campaign/schema/fields.md[/code].


## A text of the campaign: an entry of [code]text/[/code].
class FcText extends FcRecord:
	var body := ""


## Sprites of a ship, shot or other object: an entry of [code]looks/[/code]. Its frames turn
## clockwise from up.
class FcLook extends FcRecord:
	## The tags that an entry can have.
	const TAGS: Array[StringName] = [
		&"banks", &"folds", &"shows_key_fighter", &"animates", &"glow_when_turning",
		&"still_when_disabled", &"hide_overlay_disabled", &"hide_lights_disabled",
		&"unfolds_to_fire",
	]
	## Image files by sheet: [code]hull[/code], [code]overlay[/code], [code]glow[/code],
	## [code]lights[/code], [code]weapon[/code] or [code]shield[/code].
	var sheets: Dictionary[StringName, String] = {}
	var sets: Dictionary[StringName, int] = {}  ## Full turns in each sheet.
	## Size of a frame in pixels. Also the size in units of anything without a
	## [code]play_size[/code].
	var frame_size := Vector2i.ZERO
	var frames_per_turn := 36
	var frame_time := 0.0           ## Ticks that each step of an animation shows.
	var opacity := 1.0
	var weapon_glow_fade := 0.0
	## How the running lights blink: the mode, then its four settings.
	var blink := PackedFloat32Array()
	## Points that weapons fire from, by [code]gun[/code], [code]turret[/code], [code]guided[/code]
	## or [code]beam[/code].
	var exits: Dictionary[StringName, PackedVector3Array] = {}
	var squash_up := Vector2.ONE    ## Scale of [member exits] while heading up the screen.
	var squash_down := Vector2.ONE  ## Scale of [member exits] while heading down the screen.


## An explosion: an entry of [code]explosions/[/code]. Every campaign has one for each
## [enum Nature], such as [code]fire[/code].
class FcExplosion extends FcRecord:
	## Kinds of explosion.
	enum Nature { FIRE, BREACH, MAGAZINE, HUSK, PULSE, COLLAPSE, CLOUD, BUBBLE, BURNOUT, SPILL, SMOULDER, GLARE, PLASMA, FOLD }
	## How the final explosion of a heavy ship moves what is near: away, toward it or not at all.
	enum Wave { OUT, IN, NONE }

	const UNSAID := -1              ## Value of a word that the file does not set.
	const NO_COLOR := Color(0.0, 0.0, 0.0, 0.0)  ## Value of a color that the file does not set.

	var look: StringName
	var frame_rate := 1.0
	var sound: StringName
	var nature := UNSAID            ## One of [enum Nature], or [constant UNSAID].
	var color := NO_COLOR
	## One of [enum Wave], or [constant UNSAID]. See [method wave_of].
	var wave := UNSAID

	## Returns a new entry for each kind. Each campaign gets its own, because its files can change
	## them.
	static func natures() -> Array[FcExplosion]:
		var made: Array[FcExplosion] = []
		for word: String in FcWorldRecords.FcExplosion.Nature:
			var one := FcExplosion.new(EXPLOSION, StringName(word.to_lower()))
			one.name = word.capitalize()
			one.source = "the engine"
			one.nature = Nature[word]
			made.append(one)
		return made

	## Returns the final explosion of a ship: its own, else that of its class if it is a combat
	## ship, else that of the faction that builds it, else that of the campaign's rules, else
	## [code]fire[/code]. Entries without a [member nature] are skipped.
	static func of(campaign: FcCampaignDb, ship: FcActorRecord) -> FcExplosion:
		var people: FcFactionRecord = campaign.find(FACTION, ship.makers())
		var its := FcShipClasses.of(campaign, ship)
		if its and (ship.ether or not FcShipClasses.fights(campaign, ship)):
			its = null
		for word: StringName in [ship.final_explosion, its.explosion if its else &"", people.explosion if people else &"", campaign.rules.explosion]:
			var said: FcExplosion = campaign.find(EXPLOSION, word)
			if said and said.nature != UNSAID:
				return said
		return campaign.find(EXPLOSION, &"fire")

	## Returns how the final explosion of a ship moves what is near. If neither entry sets it, that
	## is [constant IN] for a [constant BREACH] or [constant FOLD], else [constant OUT].
	static func wave_of(campaign: FcCampaignDb, ship: FcActorRecord) -> FcWorldRecords.FcExplosion.Wave:
		var last: FcExplosion = campaign.find(EXPLOSION, ship.final_explosion)
		if not last or last.wave == UNSAID:
			last = of(campaign, ship)
		if last.wave != UNSAID:
			return last.wave as FcWorldRecords.FcExplosion.Wave
		return Wave.IN if last.nature in [FcWorldRecords.FcExplosion.Nature.BREACH, FcWorldRecords.FcExplosion.Nature.FOLD] else Wave.OUT


## A class of ships, such as corvettes: an entry of [code]classes/[/code]. Its ships share a rank
## and, where their files do not say otherwise, handling, zoom and rules. See [FcShipClasses].
class FcShipClass extends FcRecord:
	## Its place in the order of size, 1 for the smallest. Classes can share a rank.
	var rank := 0
	var least_length := 0           ## Length in units of its shortest ship.
	var most_length := 0            ## Length in units of its longest ship. 0 for no limit.
	## Least mass in tons of a ship that gets this class without naming it.
	var least_mass := 0
	## Roles of the ships that get this class without naming it. Empty for any.
	var roles: Array[StringName] = []
	var explosion: StringName       ## Id of the final explosion of its combat ships.
	## Name for the freighters among them, such as "Light freighter". Empty for the name of the
	## class.
	var civil_name := ""
	## Resizes its ships to this shortest and longest length, in units. Empty for no change.
	var play_lengths: Array[float] = []
	## Closest, usual and farthest zoom of the camera, see [member FcViewCamera.zoom]. Empty for the
	## same as other ships.
	var zoom: Array[float] = []
	var turning := 1.0              ## Multiplies the turn rate of its ships.
	## Ticks its ships take to reach the full turn rate. -1 for a time based on their mass.
	var turn_time := -1.0
	var shot_size := 1.0            ## Multiplies the drawn size of their shots and hits.
	var beam_width := 1.0           ## Multiplies the drawn width of their beams.
	## How much wider several beams drawn as one get: their number to this power.
	var beam_growth := 0.5
	## Names of the collision layers its ships are on. See [FcCollisionLayers].
	var collision_layer: Array[StringName] = []
	## Rules in its file, which replace those of the campaign for its ships.
	var own_rules: Dictionary[String, Variant] = {}
	## All rules of its ships together, or [code]null[/code] if they are those of the campaign.
	var rules: FcCampaignRules


## A kind of place for weapons: an entry of [code]mount_kinds/[/code]. Every campaign has
## [code]gun[/code], [code]turret[/code], [code]launcher[/code] and [code]bay[/code].
class FcMountKind extends FcRecord:
	## If [code]true[/code], weapons on it turn within the arc of the slot.
	var turns := false
	## If [code]true[/code], it is a hatch, and no weapon model stands on it.
	var is_opening := false
	## If [code]true[/code], a ship takes no more weapons for it than it has free mounts of this
	## kind.
	var is_counted := true
	## If [code]true[/code], it takes no weapon larger than the slot.
	var by_size := false


	## Returns the four kinds that every campaign has. They are not counted, because
	## [code]max_guns[/code], [code]max_turrets[/code] and the tags of outfits limit their weapons.
	static func standard() -> Array[FcMountKind]:
		var made: Array[FcMountKind] = []
		for id: StringName in [&"gun", &"turret", &"launcher", &"bay"]:
			var kind := FcMountKind.new(FcRecord.MOUNT_KIND, id)
			kind.name = "%s mount" % id if id != &"bay" else "bay"
			kind.source = "the engine"
			kind.turns = id == &"turret"
			kind.is_opening = id == &"bay"
			kind.is_counted = false
			made.append(kind)
		return made


## A stellar or system, or a rule for choosing one.
class FcPlace:
	enum Rule {
		NONE, ANY_INHABITED, RANDOM_INHABITED, RANDOM_UNINHABITED, EXACT, NEXT_TO,
		INDEPENDENT, OWNED_BY, ALLY_OF, NOT_OWNED_BY, ENEMY_OF, CLASS_OF, NOT_CLASS_OF,
		ORIGIN, DESTINATION, RETURN, NEAR_ORIGIN, WITH_PLAYER, RANDOM, NEVER,
	}
	var rule := Rule.NONE
	## Id of a stellar, system or faction, depending on [member rule].
	var id: StringName


## A mix of ships from which some are chosen at random: an entry of [code]ship_groups/[/code].
class FcShipGroup extends FcRecord:
	## The tags that an entry can have.
	const TAGS: Array[StringName] = [&"no_friendly_fire", &"repels_boarders"]


	## A ship or a whole fleet in the mix, which can depend on a condition.
	class FcMember:
		var ship: StringName        ## Id of the ship, or empty for a fleet.
		var fleet: StringName       ## Id of the fleet, or empty for a ship.
		var weight := 0             ## How often it is picked, relative to the others.
		var appears_if := ""        ## Condition under which it is in the mix. Empty for always.


	## AI of these ships. With [constant FcShipRecord.NONE], each ship uses its own.
	var ai := FcShipRecord.Ai.NONE
	var faction: StringName
	## How often each ship is picked relative to the others, by id.
	var ships: Dictionary[StringName, int] = {}
	## More members of the mix. Missions and garrisons skip the fleets among them.
	var members: Array[FcMember] = []
	var loot: Array[StringName] = []  ## Ids of the goods they can carry.


## A leader with escorts that appear together: an entry of [code]fleets/[/code].
class FcFleet extends FcRecord:
	const TAGS: Array[StringName] = [&"traders_carry_cargo"]  ## The tags that an entry can have.
	var leader: StringName
	## The ships that follow, each with the keys [code]ship[/code], [code]min[/code] and
	## [code]max[/code].
	var escorts: Array[Dictionary] = []
	var faction: StringName
	var where := FcPlace.new()
	var appears_if := ""
	var quotes: Array[String] = []


## A type of asteroid: an entry of [code]asteroids/[/code].
class FcAsteroid extends FcRecord:
	## Values of [member made_of].
	const STUFF: Array[StringName] = [&"dust", &"metal", &"ice", &"crystal"]
	var made_of: StringName = &"dust"
	var movement: FcMovement          ## How it moves, or [code]null[/code] to drift and turn.
	var play_size := 0              ## Width in units. 0 for a size based on its sprites.
	var strength := 0.0             ## Energy damage it takes before it breaks.
	var mass := 1.0                 ## Mass in tons.
	var spin := 0.0                 ## Turn rate in degrees per tick.
	var yield_good: StringName
	var yield_count := 0
	var fragments: Array[StringName] = []
	var fragment_count := 0
	var explosion: StringName
	var explosion_sparks := false
	var particles := 0
	var particle_color := Color.WHITE
	var look: StringName
	var model := ""


## Makes two collision layers solid for each other: an entry of [code]collisions/[/code].
class FcCollision extends FcRecord:
	## The two collision layers. To make a layer collide with itself, it is listed twice.
	var between: Array[StringName] = []
	var response: FcCollisionResponse = FcBounce.new()  ## What happens on contact.


## Something that ships can carry: an entry of [code]goods/[/code].
class FcGood extends FcRecord:
	const TAGS: Array[StringName] = [&"common"]  ## The tags that an entry can have.


## A nebula on the map: an entry of [code]nebulae/[/code].
class FcNebula extends FcRecord:
	var map_area := Rect2()
