class_name FcEffectTable
extends Object
## The fields of an outfit's effects, by type. They fill an [FcOutfitRecord.FcEffect].

const CLOAK: Array[StringName] = [&"quick_fade", &"on_radar", &"drops_shield",
		&"drops_when_hit", &"covers_formation", &"uses_shield"]
const CLOAK_SCAN: Array[StringName] = [&"radar", &"screen", &"untargetable", &"target"]


## Returns the field [code]effects[/code] of an outfit. [param help] describes each type, and
## [param variants] holds its fields. A game can pass its own.
static func field(help := HELP, variants := _variants()) -> FcField:
	var words := {}
	for effect in variants:
		words[String(effect)] = help.get(effect, "")
	var one := FcField.object("", "", [FcField.choice("type", "Kind of effect.", variants.keys(), words).need()],
			func() -> FcOutfitRecord.FcEffect: return FcOutfitRecord.FcEffect.new())
	one.variants = variants
	return FcField.list("effects", "What it does. Most outfits need one line.", one)


const HELP: Dictionary[StringName, String] = {
	&"weapon": "Adds a weapon.",
	&"rounds": "Adds one round for a weapon, or one fighter for a bay.",
	&"cargo": "Changes the cargo capacity.",
	&"shield": "Changes the shield points.",
	&"armor": "Changes the armor points.",
	&"shield_regen": "Changes the shield regeneration.",
	&"armor_regen": "Changes the armor regeneration.",
	&"thrust": "Changes the acceleration.",
	&"top_speed": "Changes the top speed.",
	&"turn_rate": "Changes the turn rate.",
	&"escape_pod": "Lets the player escape from a lost ship.",
	&"fuel": "Changes the fuel capacity.",
	&"density_scanner": "The radar shows heavy ships larger.",
	&"iff": "The radar colors friends and foes.",
	&"scanner": "Improves the radar; see `scope` in `ships/`.",
	&"afterburner": "Adds an afterburner.",
	&"cloak": "Adds a cloak.",
	&"fuel_scoop": "Makes fuel. A negative amount drains it.",
	&"auto_eject": "Uses the escape pod automatically.",
	&"jump_distance": "Changes how far from the system's middle a jump can begin. Negative is nearer.",
	&"static_filter": "Reduces radar interference.",
	&"murk": "Changes how thick fog is. Negative clears it.",
	&"cloak_scanner": "Reveals cloaked ships.",
	&"mining_scoop": "Collects what asteroids leave behind.",
	&"multi_jump": "One jump covers several systems of the route.",
	&"jamming": "Jams homing shots.",
	&"quick_jump": "Jumps without stopping first.",
	&"inertialess": "The ship goes where it points, without drifting.",
	&"ion_decay": "Changes how fast ion charge is lost.",
	&"ion_capacity": "Changes how much ion charge the ship can take.",
	&"gravity_proof": "Gravity does not pull the ship.",
	&"deadly_proof": "`deadly` stellars do not destroy the ship.",
	&"block_reinforcements": "Keeps a class of factions from calling for help.",
	&"lethal_bomb": "Destroys the ship some seconds after it enters a system (rule `bomb_ticks`).",
	&"bomb": "Damages the ship some seconds after it enters a system (rule `bomb_ticks`), and is then used up.",
	&"shield_period": "Changes the time in which the shield regains a hundredth of its strength. Negative is faster.",
	&"repair": "Sometimes repairs the ship when it is disabled (rule `repair_chance`).",
}


static func _variants() -> Dictionary[StringName, Array]:
	var on: Array[FcField] = []
	return {
		&"weapon": [FcField.ref("weapon", "Weapon to add.", FcRecord.WEAPON).fills("target").need(),
			FcField.whole("mounts", "Mounts per outfit.", 1, 100).fills("amount").otherwise(1)],
		&"rounds": [FcField.ref("weapon", "Weapon the round is for.", FcRecord.WEAPON).fills("target").need()],
		&"cargo": [_amount("Tons added.")],
		&"shield": [_amount("Points added.")],
		&"armor": [_amount("Points added.")],
		&"shield_regen": [_amount("Regeneration added.", "points per second")],
		&"armor_regen": [_amount("Regeneration added.", "points per second")],
		&"thrust": [_amount("Acceleration added.", "units per second squared")],
		&"top_speed": [_amount("Speed added.", "units per second")],
		&"turn_rate": [_amount("Turn rate added.", "degrees per second")],
		&"escape_pod": on,
		&"fuel": [_amount("Fuel added. A jump uses 100 (rule `jump_fuel`).")],
		&"density_scanner": on,
		&"iff": on,
		&"scanner": on,
		&"afterburner": [_amount("Fuel burned while it is on.", "fuel per second")],
		&"cloak": [
			_amount("Fuel, or shield points with `uses_shield`, used while cloaked.", "per second"),
			FcField.list("options", "How it behaves.", FcField.choice("", "", CLOAK, {
				"quick_fade": "Fades in and out twice as fast.",
				"on_radar": "The ship still shows on radar.",
				"drops_shield": "The shield is down while cloaked.",
				"drops_when_hit": "Taking damage ends the cloak.",
				"covers_formation": "Also hides ships in formation.",
				"uses_shield": "This effect uses shield points instead of fuel. To use both, add two `cloak` effects."})),
		],
		&"fuel_scoop": [_amount("Fuel made.", "fuel per second")],
		&"auto_eject": on,
		&"jump_distance": [_amount("Units added.")],
		&"static_filter": [_amount("Interference removed, in percent.")],
		&"murk": [_amount("Fog added, in percent.")],
		&"cloak_scanner": [FcField.list("options", "What it reveals.", FcField.choice("", "", CLOAK_SCAN, {
			"radar": "Cloaked ships show on radar.", "screen": "Cloaked ships show on screen when near.",
			"untargetable": "Ships tagged `untargetable` can be targeted.",
			"target": "Cloaked ships can be targeted."})).need()],
		&"mining_scoop": on,
		&"multi_jump": [_amount("Systems per jump.")],
		&"jamming": [
			FcField.whole("channel", "Jamming channel; see `jam_weakness` in `weapons/`.", 1, 4).fills("target").through(str).need(),
			_amount("Jamming added, in percent.")],
		&"quick_jump": on,
		&"inertialess": on,
		&"ion_decay": [_amount("Charge lost.", "points per second")],
		&"ion_capacity": [_amount("Points added.")],
		&"gravity_proof": on,
		&"deadly_proof": on,
		&"block_reinforcements": [FcField.word("class", "Faction class it works on. Defaults to everyone.").fills("target").of(&"class")],
		&"lethal_bomb": [FcField.prose("text", "Text shown when it goes off.").fills("target")],
		&"bomb": [FcField.ref("explosion", "Explosion when it goes off.", FcRecord.EXPLOSION).fills("target")],
		&"shield_period": [_amount("Time added.", "seconds")],
		&"repair": on,
	}


static func _amount(about: String, measured_in := "") -> FcField:
	return FcField.number("amount", about, -1.0e6, 1.0e6, measured_in).need()
