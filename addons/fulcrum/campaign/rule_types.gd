class_name FcRuleTypes
extends Object
## The rules whose value is a behavior instead of a number, such as how ships move or take damage.
##
## Each rule has several types: the built-in ones, and those a game adds with [method add]. A
## campaign names one and sets its fields, which are variables of the script of that type:
## [codeblock lang=text]
## "movement": { "type": "drift", "max_speed": 600 }
## [/codeblock]
## The rules are [code]movement[/code], [code]damage[/code], [code]physics[/code],
## [code]pilot[/code], [code]response[/code], [code]shot_movement[/code], [code]rock_movement[/code]
## and [code]actor_movement[/code]. The files of weapons, asteroids and actors call the last three
## [code]movement[/code] as well.


## One type of a rule, as registered with [method FcRuleTypes.add].
class FcType:
	var its_script: GDScript        ## The script that does the work.
	var about := ""                 ## What it does, for the field reference.
	var figures: Array[FcField] = [] ## The fields that a campaign can set.


## All types, by rule and then by the name of the type.
static var all: Dictionary[StringName, Dictionary] = {}


static func _static_init() -> void:
	add(&"movement", &"arcade", FcFlight, "Turns, thrusts along its nose up to its top speed, and drifts in between. The default.")
	add(&"movement", &"drift", FcDrift, "Newtonian. Speed stays until the ship thrusts the other way. AI ships still keep to their top speed, or to their leader's.", [
		FcField.number("max_speed", "Fastest it can go. 0 for no limit.", 0, 30000, "units per second")])
	add(&"movement", &"directional", FcDirectional, "Twin-stick. Moves where the stick points and faces the pointer or right stick, else its target, else the way it goes. The player's ship stops when the stick is released, AI ships glide on. Its engines work against pushes and gravity.", [
		FcField.number("grip", "How fast it changes its motion, as a multiple of its thrust. Held by a tractor beam, it has only its thrust.", 0.1, 100)])
	add(&"movement", &"space_6dof", FcSpaceFlight, "Full 3D flight with pitch, yaw, roll and strafe.", [
		FcField.number("roll", "Roll rate, as a multiple of the turn rate.", 0, 10),
		FcField.number("slide", "Share of its thrust and top speed available sideways, up and backward.", 0, 2),
		FcField.number("grip", "How fast it loses sideways motion, as a multiple of its thrust. With 0, or its engines off, it drifts on.", 0, 100),
		FcField.number("level", "How fast it levels itself when nobody rolls it, as a multiple of the turn rate. 0 for never.", 0, 10),
		FcField.number("climbs", "Steepest angle its nose can point up or down. 0 keeps it on the plane.", 0, 90, "degrees")])
	add(&"movement", &"godot_rigid", FcGodotRigid, "A Godot rigid body. Such ships bounce off each other and roll, where `collisions/` makes them solid.",
			_rigid([_tumbles(), FcField.number("max_speed", "Fastest it can go. 0 for no limit.", 0, 30000, "units per second")]))
	add(&"shot_movement", &"arcade", FcFlight, "Moves as its `guidance` says. The default.")
	add(&"shot_movement", &"drift", FcDrift, "Newtonian. It keeps the speed it has, so it swings wide and can overshoot. Only for `homing` and `rocket`.", [
		_gathers(), FcField.number("max_speed", "Fastest it can go. 0 for the weapon's `speed`, or for its speed when fired if that is higher.", 0, 30000, "units per second")])
	add(&"shot_movement", &"directional", FcDirectional, "Flies straight at its target, without a turning circle. Only for `homing`.", [_gathers()])
	add(&"shot_movement", &"godot_rigid", FcGodotRigid, "Bounces off `godot_rigid` ships and asteroids until it hits something in its `collision_mask` or its life ends. It does not push them. For a grenade, make `arm_delay` as long as `life` and add the tag `explodes_at_end`.", _rigid())
	add(&"rock_movement", &"arcade", FcFlight, "Drifts and turns. The default.")
	add(&"rock_movement", &"godot_rigid", FcGodotRigid, "A round Godot rigid body. It bounces off `godot_rigid` ships and asteroids where `collisions/` names `rocks`.", _rigid([_tumbles()]))
	add(&"actor_movement", &"still", FcFlight, "Turns as its pilot wants and stays in place. A push sets it drifting, up to its `top_speed`, until its thrust stops it. The default.")
	add(&"actor_movement", &"body", FcBodyMovement, "Moved by the script of a `CharacterBody3D`, `VehicleBody3D` or `RigidBody3D` in your level, which has an `FcActorBody` node under it. Shots hit its collision shapes. A push reaches it only through that script, up to its `top_speed`.")
	add(&"pilot", &"sentry", FcSentry, "Turns to the nearest enemy in range and fires every weapon that can hit it. Enemies are those of its faction, the player and escorts if its faction is hostile to them, and anyone who shot at it in the last ten seconds. It ignores disabled and cloaked ships.")
	add(&"pilot", &"hunter", FcHunter, "For actors with the movement `body`. Goes for the nearest enemy at any distance until it sees it within 0.6 of its guns' reach. Fires as a `sentry` does. Its goal is `intent.station_at` while `intent.station` is not -1; the script of the body goes there.")
	add(&"damage", &"shield_and_armor", FcShieldAndArmor, "`energy_damage` wears down the shield, `mass_damage` the armor behind it. The default.")
	add(&"physics", &"plain", FcPhysics, "The engine's own. The default.")
	add(&"response", &"bounce", FcBounce, "Pushes the two apart, the lighter one more. Damage grows with the square of the impact speed and with the lighter one's mass.", [
		FcField.number("keeps", "Share of the impact speed with which they part.", 0, 1),
		FcField.number("harm_first", "Damage to the one on the first layer when two of 100 tons meet at 100 units per second.", 0, 1.0e6),
		FcField.number("harm_second", "Damage to the one on the second layer when two of 100 tons meet at 100 units per second. If both are on both layers, each takes the higher damage.", 0, 1.0e6)])


static func _rigid(more: Array[FcField] = []) -> Array[FcField]:
	var figures: Array[FcField] = [
		FcField.number("bounce", "Share of the impact speed with which it parts from another body. The values of both add up, to 1 at most.", 0, 1),
		FcField.number("friction", "Friction against other bodies. The lower value of the two counts.", 0, 1)]
	return figures + more


static func _tumbles() -> FcField:
	return FcField.switch("tumbles", "It can turn around any axis. Otherwise it only turns on the plane.")


static func _gathers() -> FcField:
	return FcField.number("gathers", "Time to reach the weapon's `speed`.", 0.02, 60, "seconds")


## Registers a type under the name [param word]. A type that has this name already is replaced. Call
## it before a campaign is loaded, in [code]say()[/code] of the game's [code]data[/code] script.
##
## Each of the [param figures] sets the variable of the same name in the script. It can be a number,
## a switch or a choice.
static func add(rule: StringName, word: StringName, script: GDScript, about: String, figures: Array[FcField] = []) -> void:
	var type := FcType.new()
	type.its_script = script
	type.about = about
	type.figures = figures
	all.get_or_add(rule, {})[String(word)] = type


## Returns a field that sets this rule under the name [param called]. [param base_fields] are fields
## that every type has.
static func field(rule: StringName, about := "", called := rule, base_fields: Array[FcField] = []) -> FcField:
	var one := FcField.object(called, about if about else FcManifest.rule_help.get(rule, ""), [])
	one.rule_type = rule
	one.base_fields = base_fields
	return one


## Returns the types of a rule by name, or an empty dictionary if it has none.
static func types_of(rule: StringName) -> Dictionary:
	return all.get(rule, {})


## Returns the field [code]type[/code] for a rule, with all its types as choices.
static func type_field(rule: StringName) -> FcField:
	var entries := types_of(rule)
	var scripts := {}
	var words := {}
	for word: String in entries:
		var type: FcType = entries[word]
		scripts[word] = type.its_script
		words[word] = type.about
	return FcField.choice("type", "One of these: %s." % ", ".join(scripts.keys()), scripts, words).need()


## Returns the fields of each type of a rule, starting with [param base_fields].
static func variants_of(rule: StringName, base_fields: Array[FcField] = []) -> Dictionary[StringName, Array]:
	var entries := types_of(rule)
	var figures: Dictionary[StringName, Array] = {}
	for word: String in entries:
		var type: FcType = entries[word]
		if base_fields.is_empty():
			figures[StringName(word)] = type.figures
		else:
			var merged: Array[FcField] = base_fields.duplicate()
			for fig in type.figures:
				var idx := merged.find_custom(func(one: FcField) -> bool: return one.name == fig.name)
				if idx < 0:
					merged.append(fig)
				else:
					merged[idx] = fig
			figures[StringName(word)] = merged
	return figures


## Returns the name of the type of [param holds], or an empty string if it is not registered.
static func type_of(rule: StringName, holds: RefCounted) -> String:
	for word: String in all.get(rule, {}):
		if all[rule][word].its_script == holds.get_script():
			return word
	return ""
