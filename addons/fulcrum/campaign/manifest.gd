class_name FcManifest
extends Object
## Reads [code]campaign.json[/code]: finds campaigns and plug-ins, makes the rules of a campaign and
## orders its plug-ins. [FcCampaigns] offers the parts that a game needs.

const FILE := "campaign.json"       ## Name of the file that makes a folder a campaign or plug-in.
## Extensions of the files that can be in a campaign.
const ALLOWED_TYPES: Array[String] = ["json", "txt", "png", "jpg", "jpeg", "webp", "ogg", "mp3", "wav", "glb"]
## Fields of the file, each with its description in the reference.
const HELP: Dictionary[String, String] = {
	"format": "Version of this file format. Always 1.",
	"id": "Short name for other files to refer to: a-z, 0-9, _ and -. Do not change it later; saved games contain it.",
	"name": "Name shown to players.",
	"version": "Your own version, such as \"1.0.0\".",
	"kind": "\"campaign\" stands alone, \"plugin\" changes a campaign.",
	"author": "Who made it.",
	"license": "License, such as \"CC0-1.0\".",
	"about": "Short description, or \"@text/about.txt\".",
	"rules": "Rules to change, listed under Rules.",
	"for": "Plug-ins only: ids of the campaigns it works with. Defaults to any.",
	"requires": "Ids of plug-ins that must also be on.",
	"conflicts": "Ids of plug-ins that cannot be on at the same time.",
	"after": "Ids of plug-ins that load before this one if they are on.",
}

## Class of the rules. A game with rules of its own sets a class here that extends
## [FcCampaignRules], and adds each rule to [member rule_help] and, where it applies, to
## [member rule_limits], [member rule_words] or [member rule_entries].
static var rules_class: GDScript = FcCampaignRules
## Description of each rule in the reference.
static var rule_help: Dictionary[String, String] = {
	"damage": "How a ship takes a hit.",
	"single_pool": "Shield and armor drain as one total.",
	"shield_mass_share": "Share of `mass_damage` that also hurts shields.",
	"armor_energy_share": "Share of `energy_damage` that also hurts armor.",
	"shield_floor": "How far a shield can be beaten below zero, as a share of its maximum. It must recover that before it holds again.",
	"disable_below": "Share of armor left at which a ship is disabled.",
	"tough_disable_below": "Share of armor left at which a ship tagged `tough` is disabled.",
	"player_can_be_disabled": "The player's ship can be disabled. Otherwise it can only be destroyed.",
	"npc_shield_regen": "Multiplies the shield regeneration of AI ships outside the player's group.",
	"shield_type": "Shield look of ships when neither they, their faction nor an outfit sets one.",
	"own_outlines": "Shots, beams and blasts hit each ship at its shield's outline. Otherwise ships longer than 32 units are hit as a capsule, 0.9 of their length long and 0.44 wide.",
	"blast_radius_per_ton": "Radius added to a ship's final blast per ton of its mass, in units.",
	"blast_damage_per_ton": "Damage added to a ship's final blast per ton of its mass.",
	"blast_push": "Push of a ship's final blast, like the `impact` of a weapon. The explosion's `wave` sets its direction.",
	"blast_fades": "Blasts get weaker toward their edge, down to nothing. Otherwise they are equally strong everywhere, in a square.",
	"blast_from": "Mass, in tons, from which a ship's final blast damages and pushes what is near: ships and actors on the layer `ships`, asteroids and cargo.",
	"blast_reach": "Base radius of a ship's final blast, in units.",
	"blast_harm": "Base damage of a ship's final blast.",
	"murk_dims": "How fast fog hides things: the share lost one unit away per percent of `murk`. It grows with the square of the distance: at 0.0000004, a `murk` of 5 hides things 700 units away.",
	"repair_chance": "Chance per tick that a disabled ship with the `repair` effect recovers.",
	"armor_pause": "Ticks after being disabled in which the player's armor does not regenerate and `repair` does not work.",
	"player_death": "How many times longer the player's ship takes to break up, to leave time to eject.",
	"bomb_ticks": "Ticks from entering a system until a `bomb` or `lethal_bomb` the player carries goes off, less up to 100 at random.",
	"loop_ticks": "Ticks in one turn of the game loop. Rules with a chance per turn use it.",
	"whole_turns": "Weapons reload in whole turns of the loop, only one of each kind fires per turn, and beams deal damage once per turn. Otherwise reloads are exact and beams deal damage every tick.",
	"mercy": "Pairs of a combat rating and how many times slower the AI fires at a player below it. Empty for never.",
	"quarter": "Half the angle of the front and rear arcs, in degrees. Weapons tagged `blind_front` cannot fire within it.",
	"wastes_rounds": "AI ships lose a round every turn in which they pull the trigger while the target is out of range or arc. Otherwise only shots use rounds.",
	"whole_aim": "AI shots are aimed in whole degrees, rounded down. Otherwise they are aimed exactly.",
	"blind_from": "Degrees off the bow from which weapons tagged `blind_rear` cannot fire.",
	"defense_reach": "Multiplies the range at which point defense fires.",
	"exclusive_wait": "Extra ticks that other weapons wait after one tagged `exclusive`.",
	"guns_stay": "Ticks that folding guns stay out after the last shot.",
	"bomb_carry": "Share of the ship's speed that a bomb dropped by the player keeps.",
	"most_shots": "Most shots in flight at once. Further shots are lost, with their ammunition.",
	"most_beams": "Most beams at once. Further beams are lost, with their ammunition.",
	"fuse_share": "Share of a ship's width added to the fuse radius of shots aimed at it.",
	"lock_cone": "Degrees off its nose at which a shot tagged `needs_target_ahead` loses a target within `lock_box`.",
	"lock_box": "Distance along each axis, in units, within which a shot tagged `needs_target_ahead` can lose its target.",
	"decoy_box": "Distance along each axis, in units, within which an asteroid can draw off a shot tagged `decoyed_by_rocks`.",
	"decoy_cone": "Degrees off its nose within which an asteroid can draw off a shot tagged `decoyed_by_rocks`.",
	"decoy_chance": "Chance per turn that an asteroid draws off a shot tagged `decoyed_by_rocks`.",
	"treason_jammed": "Chance per turn that a jammed shot tagged `may_turn_on_owner` turns on the ship that fired it.",
	"treason_lost": "Chance per turn that a shot tagged `may_turn_on_owner` turns on the ship that fired it when static confuses it or its target has cloaked.",
	"weave_turns": "Turns a shot confused by static flies to one side before it flies to the other.",
	"mining": "Multiplies the damage that weapons tagged `breaks_rocks` do to asteroids.",
	"held_mass": "How heavy a ship a tractor beam can hold, as a multiple of its own ship's mass. Toward a heavier one, it pulls its own ship instead.",
	"pull_from": "Distance along each axis, in units, below which a tractor beam stops pulling and only holds.",
	"hold_ticks": "Ticks a ship stays held after the tractor beam lets go.",
	"relaxed_speed_bonus": "Multiplies the top speed of the player and escorts, unless strict play is on.",
	"each_axis": "The player's top speed applies to each axis separately, so diagonal flight is up to 1.4 times as fast, and AI ships only slow down to theirs when hit. Otherwise one top speed holds in every direction.",
	"movement": "How ships move. Gates, jumps, gravity, tractor beams and wrecks work the same for all types.",
	"physics": "How hits, recoil and tractor beams push ships. How hits push asteroids, how missiles turn and how wide shots are to small ships always follow the campaign's rule.",
	"whole_degrees": "The player's ship turns in whole degrees per tick, rounded down.",
	"burner_push": "Afterburner thrust, as a multiple of the ship's thrust. The player's is added every turn, an AI ship's replaces its thrust every tick.",
	"burner_cap": "Top speed with an afterburner, as a multiple of the ship's top speed.",
	"burner_fall": "How fast a ship loses the extra speed of its afterburner after the burn, as a multiple of its thrust per turn.",
	"burner_keeps": "Share of its speed the player's ship keeps each step while it is faster than its afterburner allows.",
	"brake_keeps": "Share of its speed a ship keeps each step while it brakes and has almost stopped. Lower stops harder.",
	"call_keeps": "Share of its speed a ship keeps each step while it brakes at a destination, on top of `brake_keeps`.",
	"stand_keeps": "Share of its speed a ship keeps each step while it stands still and shoots.",
	"crippled_drift": "Share of its speed a disabled ship keeps each step.",
	"crippled_glide": "Share of its speed the player's disabled ship keeps each step if it is `inertialess`.",
	"arrival_slows": "Speed an AI ship loses each tick after jumping in, in units per tick, until it is down to its top speed.",
	"held_speed": "Share of its speed and turn rate left to a ship held by a tractor beam.",
	"held_thrust": "Share of its thrust left to a ship held by a tractor beam.",
	"held_tug": "How hard a tractor beam brings a ship to its holder's motion, as a multiple of the thrust of the player's ship per turn.",
	"ion_most": "Largest share of its thrust and turn rate a ship loses to ion charge.",
	"ion_slows": "Speed an ionized ship loses each tick, in units per tick, while it is faster than its charge allows.",
	"gravity_near": "Square of the distance, in hundreds of units, within which gravity grows no stronger. 25 is 500 units.",
	"wrap_at": "Distance from the system's middle along each axis, in units, beyond which the player reappears on the other side.",
	"wrap_by": "How far the player is moved at `wrap_at`, in units, with everything nearby. 0 for endless space.",
	"most_rocks": "Most asteroids at once, including fragments. Beyond that, asteroids break without leaving pieces.",
	"rock_speed": "Top speed of an asteroid along each axis, in units per tick.",
	"piece_speed": "Top speed along each axis of a fragment that breaks off an asteroid, in units per tick.",
	"jump_fuel": "Fuel used by one jump.",
	"jump_spin_up": "Time AI ships take to enter a jump, in 1/60 seconds.",
	"jump_lasts": "Time the player's ship takes to enter a jump, in 1/60 seconds.",
	"jump_rate": "How fast every ship enters a jump. Higher is faster.",
	"jump_ramp_divisor": "How gently a ship accelerates into a jump. Higher is gentler.",
	"jump_holds": "How long the jump drive charges before it moves the ship. Higher is later.",
	"jump_holds_followers": "How long the jump drive of ships that jump with the player charges before it moves them. Higher is later.",
	"jump_fastest": "Top speed during a jump, in units per tick.",
	"jump_aligned": "How far off course the player's ship may point for its drive to move it, in degrees.",
	"jump_stopped": "Speed along each axis, in units per tick, below which the player's ship counts as stopped, so its drive starts.",
	"jump_arrives": "How far beyond the system's `jump_from` the player arrives, in units.",
	"jump_brakes": "Share of its speed the player's ship keeps each step while it stops for a jump.",
	"jump_settles": "Share of its speed the player's ship keeps each step while its jump drive runs.",
	"jump_settles_others": "Share of its speed an AI ship keeps each step while its jump drive runs.",
	"jump_tank": "A ship whose own tank, without outfits, holds less than one jump needs cannot jump.",
	"jump_lines_up": "Share of the time to enter a jump in which the player's ship must turn onto its course. If its class makes it need longer, the drive waits. 0 never waits.",
	"cloak_fades": "Share of the fade a cloak completes each tick. `quick_fade` doubles it.",
	"cloak_slips": "Share of the fade that an interrupted cloak loses each tick.",
	"cloak_hides": "How far a cloaking ship must have faded to be hidden, 0 to 1.",
	"cloak_shows": "How far faded a reappearing ship may still be when it is seen again, 0 to 1.",
	"cloak_needs_fuel": "Cloaks need fuel in the tank even if they use none, and never end for lack of shield. Otherwise a cloak ends when what it uses runs out.",
	"pod_ticks": "Ticks the player's escape pod flies before it is found.",
	"pods_every": "Pause between two escape pods, as a share of the ship's breakup time divided among its pods.",
	"pods_least": "Shortest pause between two escape pods, in ticks.",
	"eject_when_whole": "The player can eject from a ship that is neither disabled nor breaking up.",
	"lifeboat_least": "Least shield, armor and fuel of a fighter the player escapes in, in percent.",
	"lifeboat_most": "Most shield, armor and fuel of a fighter the player escapes in, in percent.",
	"rocket_keeps": "Share of its speed a rocket keeps each step while it accelerates. Lower is faster.",
	"npc_shot_life": "Multiplies how long AI shots fly.",
	"homing_delay": "Ticks a missile flies straight before it turns.",
	"gate_opens": "Ticks a gate takes to open for an AI ship. For the player it is always open.",
	"gate_dive": "Ticks a ship takes from an open gate's front to its mouth.",
	"gate_dive_length": "Extra ticks for `gate_dive` per unit of the ship's length.",
	"gate_pace": "Speed of ships through a gate, in units per tick. 0 for instant gates.",
	"gate_rests": "Ticks the player sees the gate after entering and before leaving.",
	"world_edge": "Distance from the system's middle to its edge, in units. Ships beyond it are turned back, at most 256 units past it. The player's `directional` ship is only stopped there. 0 for no edge.",
	"min_turn": "Lowest turn rate of any ship, in degrees per tick, before its class changes it.",
	"turn_weight": "Seconds a ship of 1,000 tons takes to reach its full turn rate, and to stop turning. Lighter ships take less, heavier ones more; `turn_time` overrides it. 0 for instant turns.",
	"class_turning": "The `turning` of a class applies to its ships.",
	"built_scale": "Multiplies the size of stations and gates.",
	"hull_to_hull": "Distances for range and AI count from hull to hull, a turret's range from its slot, and small ships fly around large ones. Otherwise distances count from middle to middle and ships fly over each other.",
	"stray_weight": "Annoyance a pilot gains from a stray hit by the player, per tick of the weapon's reload.",
	"stray_fades": "Annoyance a pilot loses each tick.",
	"stray_patience": "Annoyance above which the next stray hit turns a pilot on the player.",
	"stray_chance": "Chance that a stray hit above `stray_patience` turns a pilot on the player, if its faction's `shoot_penalty` is 0. For others it always does.",
	"keep_angle": "A pilot hit by someone else keeps its target if its ship points this close to where it wants, in degrees.",
	"keep_distance": "A pilot hit by someone else switches in any case if its target is this many times farther away than the attacker.",
	"keep_ticks": "Ticks after choosing a target in which a pilot never switches. 0 for none.",
	"hit_pause": "Most ticks a waiting or coasting pilot takes to react to a hit.",
	"fighter_cover": "Distance from the player, in units, within which the player's fighters cannot draw an attacker off.",
	"garrison_reach": "A port's defenders only answer attackers nearer than this share of their way home.",
	"brave_range": "Distance, in units, within which a brave trader fights an attacker. It flees from one farther away.",
	"boarding_calm": "How close to its prize a boarder stops, slides over and ignores all shots but the player's: this many units for each degree per tick that its turn rate is below 10.",
	"boarding_pace": "Speed at which a boarder slides over to its prize, in units per tick.",
	"mining_calm": "How close to its asteroid a miner drifts along and shoots: this many units for each degree per tick that its turn rate is below 10.",
	"missile_noticed": "Ticks a homing shot of the player's flies before its target turns on the player.",
	"crowded_victim": "AI ships look for another target once attackers have this many times its strength. 0 for never.",
	"losers_below": "Share of shield below which outmatched pilots flee, if their faction `retreats`.",
	"cowards_below": "Share of shield below which moderately brave pilots flee at any odds.",
	"help_counts": "Multiplies the `max_odds` of a pilot while help is on its way.",
	"calls_from": "Share of the help fleet's `max_odds` at which a fight calls it in.",
	"chased_within": "Distance, in units, within which a fleeing ship turns away from its chaser. Beyond it, the ship heads for where it can jump.",
	"newcomers_after": "Average ticks between two attempts to bring in a ship, while a system has fewer than its `average_ships`.",
	"fleets_among": "Percent of attempts to bring in a ship that look for a roaming fleet. The rest pick from the system's `traffic`.",
	"ship_limit": "Number of ships in a system, with the player's, at which no more arrive, except for missions.",
	"scan_range": "Distance along each axis, in units, from which an interceptor scans a ship.",
	"always_defended": "Point defense of AI ships always fires, like the player's. Otherwise only while they fight.",
	"pilots_lead": "AI ships aim fixed guns ahead of moving targets at any distance. Otherwise only when close.",
	"stand_off": "Share of its longest weapon range at which a ship tagged `keeps_distance` stops.",
	"missile_reach": "Share of a missile's range that counts for `stand_off`.",
	"rocket_reach": "Share of a rocket's range that counts for `stand_off`.",
	"carrier_reach": "Range that fighters aboard count as for `stand_off`, in units. 0 to ignore them.",
	"reach_margin": "Distance beyond a weapon's range at which the AI still fires it, in units.",
	"overkill": "The AI stops sending missiles at a ship once those on their way would do this many times the damage it can take.",
	"agile_turn": "Turn rate, in degrees per tick, from which a ship is too agile for missiles slower than `tracking_turn`.",
	"tracking_turn": "Turn rate a missile must exceed to be fired at an agile ship, in degrees per tick.",
	"close_fight": "Distance along each axis, in units, within which pilots stop approaching and circle or back off.",
	"dodge_within": "Distance, in units, within which a light warship may dodge a head-on enemy.",
	"dodge_mass": "Mass, in tons, from which a warship never dodges.",
	"dodge_angle": "Two ships are head-on when each points at the other within this many degrees.",
	"dodge_rating": "Combat rating of the player from which AI ships start to dodge.",
	"dodge_rating_span": "How far above `dodge_rating` the player's rating must be for all AI ships to dodge.",
	"dodge_turn": "Degrees a pilot turns away to dodge.",
	"burner_beyond": "Distance along each axis, in units, beyond which a pilot approaches with its afterburner.",
	"burner_ends": "Chance per tick that an AI ship stops using its afterburner.",
	"slides": "`space_6dof`: share of a fight that a pilot who can dodge spends sliding to a side, up or down.",
	"slide_time": "`space_6dof`: ticks it holds a slide at full speed, from half to one and a half times as long.",
	"breaks_after": "`space_6dof`: ticks close to an enemy without facing it after which a pilot breaks off and comes in again.",
	"chase_mass": "Mass, in tons, from which a pilot does not chase targets it cannot catch, but stands and shoots.",
	"rocket_berth": "The AI fires no rocket at a ship nearer than this many times its fuse radius along each axis.",
	"defend_within": "Distance, in units, from the ship it defends within which a follower attacks an enemy.",
	"defend_until": "Distance, in units, from the ship it defends at which a follower breaks off an attack.",
	"guard_close": "Distance, in units, within which an enemy shooting at a leader keeps the leader's fighters close.",
	"hurt_below": "Share of shield below which a leader calls everyone back to defend it.",
	"worn_below": "Share of shield below which a leader calls its fighters and warships back to defend it.",
	"bold_below": "Odds against it, 0 to 1, below which a leader sends its warships to attack too.",
	"escorts_spare_disabled": "The player's escorts stop attacking a ship once it is disabled. Otherwise they destroy it.",
	"escorts_fire_holding": "Escorts ordered to hold position fire their turrets. Otherwise they do not shoot.",
	"orphans_rejoin": "Fighters whose carrier is lost join its leader, which can be the player. Otherwise the heaviest one leads the rest.",
	"foresees_attack": "Ships that would attack the player on sight show as hostile. Otherwise only those already attacking the player or an escort do.",
	"board_speed": "Highest speed between two ships at which one can board the other, along each axis, in units per tick.",
	"board_angle": "How far off the other ship's axis a ship can point to board it, in degrees.",
	"loot_hold": "Least share of its hold that a ship with cargo has filled.",
	"fleets_carry": "The fleet tag `traders_carry_cargo` works. Otherwise it does nothing.",
	"cripples_drop_out": "A disabled escort leaves the player's fleet, a freighter with its share of the cargo, until it is repaired or the player boards it. Otherwise it stays, and boarding only plunders it.",
	"rating_from_crew": "Combat rating grows by the victim's crew. Otherwise by a fifth of its `strength`.",
	"landing_speed": "Highest speed at which a ship can land, along each axis, in units per tick.",
	"escape_pod_ship": "Ship the player flies after ejecting.",
	"scoops_stack": "All fuel scoops add up. Otherwise only one of each kind counts.",
	"exhaust": "Exhaust of ships when neither they nor their faction set one. Without it, creatures show none, inertialess ships `wash` and all others `flame`.",
	"explosion": "Final explosion of ships when neither they, their class nor their faction set one. Without it, `fire`.",
	"weapon_models": "Folder with the models of weapons that have none of their own, such as models/weapons. It holds `arms.glb`, with parts named by family and size such as `turret_rail_l`, and `arms_people.glb` for the styles in `make`. Empty for plain blocks.",
	"rock_models": "Folder with the models of asteroids that have none of their own, one file per `made_of`, such as `ice.glb`. Empty for plain spheres.",
	"choose_guns": "The player can fire one kind of primary weapon alone. Otherwise all of them fire together.",
}
## Lowest and highest value of each rule that is a number, if it is not from 0 up.
static var rule_limits: Dictionary[String, Vector2] = {
	"shield_mass_share": Vector2(0, 1), "armor_energy_share": Vector2(0, 1), "disable_below": Vector2(0, 1), "tough_disable_below": Vector2(0, 1),
	"shield_floor": Vector2(0, 1), "repair_chance": Vector2(0, 1), "loop_ticks": Vector2(0.1, INF), "quarter": Vector2(0, 180),
	"blind_from": Vector2(0, 180), "lock_cone": Vector2(0, 180), "decoy_cone": Vector2(0, 180), "decoy_chance": Vector2(0, 1),
	"treason_jammed": Vector2(0, 1), "treason_lost": Vector2(0, 1), "bomb_carry": Vector2(0, 1), "weave_turns": Vector2(1, INF),
	"stray_chance": Vector2(0, 1), "garrison_reach": Vector2(0, 1), "hurt_below": Vector2(0, 1), "worn_below": Vector2(0, 1),
	"bold_below": Vector2(0, 1), "losers_below": Vector2(0, 1), "cowards_below": Vector2(0, 1), "stand_off": Vector2(0, 1),
	"missile_reach": Vector2(0, 1), "rocket_reach": Vector2(0, 1), "burner_ends": Vector2(0, 1), "slides": Vector2(0, 1), "dodge_angle": Vector2(0, 180),
	"dodge_turn": Vector2(0, 180), "dodge_rating_span": Vector2(1, INF), "fleets_among": Vector2(0, 100), "newcomers_after": Vector2(1, INF),
	"jump_ramp_divisor": Vector2(0.5, INF), "burner_keeps": Vector2(0, 1), "brake_keeps": Vector2(0, 1), "call_keeps": Vector2(0, 1), "stand_keeps": Vector2(0, 1),
	"rocket_keeps": Vector2(0, 1), "crippled_drift": Vector2(0, 1), "crippled_glide": Vector2(0, 1), "held_speed": Vector2(0, 1),
	"held_thrust": Vector2(0, 1), "ion_most": Vector2(0, 1), "gravity_near": Vector2(0.01, INF), "jump_fuel": Vector2(1, INF),
	"jump_brakes": Vector2(0, 1), "jump_settles": Vector2(0, 1), "jump_settles_others": Vector2(0, 1), "cloak_fades": Vector2(0.0001, 1),
	"cloak_slips": Vector2(0, 1), "cloak_hides": Vector2(0, 1), "cloak_shows": Vector2(0, 1), "lifeboat_least": Vector2(0, 100),
	"pods_least": Vector2(0.1, INF), "lifeboat_most": Vector2(0, 100), "landing_speed": Vector2(0.01, INF), "loot_hold": Vector2(0, 1),
}
## Rules that hold a word or a list of words, and the words that are allowed.
static var rule_words: Dictionary[String, Array] = {
	"shield_type": ["glass", "lattice", "smooth", "threads", "hexagons"],
}
## Rules that name an entry, and its kind. They are empty in a campaign that does not set them.
static var rule_entries: Dictionary[String, StringName] = {
	"escape_pod_ship": FcRecord.SHIP, "exhaust": FcRecord.EXHAUST, "explosion": FcRecord.EXPLOSION,
}


## Rules that a class or ship can replace for itself in its [code]rules[/code]. A game can add its
## own.
static var class_rules: Array[String] = [
	"min_turn", "turn_weight", "class_turning", "relaxed_speed_bonus", "each_axis", "whole_degrees",
	"burner_push", "burner_cap", "burner_fall", "burner_keeps", "brake_keeps", "call_keeps", "stand_keeps",
	"crippled_drift", "crippled_glide", "arrival_slows", "ion_most", "ion_slows", "gravity_near",
	"held_speed", "held_thrust", "held_tug", "held_mass", "pull_from", "hold_ticks",
	"jump_spin_up", "jump_lasts", "jump_rate", "jump_ramp_divisor", "jump_holds", "jump_holds_followers", "jump_fastest",
	"jump_aligned", "jump_stopped", "jump_brakes", "jump_settles", "jump_settles_others", "jump_lines_up", "landing_speed",
	"cloak_fades", "cloak_slips", "cloak_hides", "cloak_shows", "cloak_needs_fuel",
	"movement", "physics",
	"damage", "single_pool", "shield_mass_share", "armor_energy_share", "shield_floor", "disable_below", "tough_disable_below",
	"repair_chance", "armor_pause", "npc_shield_regen",
	"blast_from", "blast_reach", "blast_radius_per_ton", "blast_harm", "blast_damage_per_ton", "blast_push",
]


## Rules that an actor that is not a ship can replace for itself.
static var actor_rules: Array[String] = [
	"damage", "single_pool", "shield_mass_share", "armor_energy_share", "shield_floor", "disable_below", "tough_disable_below",
	"blast_from", "blast_reach", "blast_radius_per_ton", "blast_harm", "blast_damage_per_ton", "blast_push",
]


## Returns the campaigns and plug-ins in these folders. Each folder is one itself or holds some. If
## two in the same folder have the same id, the second cannot be used. One in a later folder
## replaces that in an earlier one.
static func scan(folders: PackedStringArray) -> Array[FcCampaignInfo]:
	var found: Array[FcCampaignInfo] = []
	var seen: Dictionary[String, FcCampaignInfo] = {}
	for folder in folders:
		var here: Array[FcCampaignInfo] = []
		if FileAccess.file_exists(folder.path_join(FILE)):
			here.append(read(folder))
		else:
			var names := Array(DirAccess.get_directories_at(folder)) if DirAccess.dir_exists_absolute(folder) else []
			names.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
			for name: String in names:
				if FileAccess.file_exists(folder.path_join(name).path_join(FILE)):
					here.append(read(folder.path_join(name)))
		for info in here:
			var other: FcCampaignInfo = seen.get(info.id)
			if other and other.folder == info.folder:       # the same folder was asked for twice
				continue
			if info.id and info.usable and other and other.folder.get_base_dir() == info.folder.get_base_dir():
				info.findings.error(FILE, 0, "the id \"%s\" is also used by %s." % [info.id, other.folder],
						"Give one of them another id, or remove it.")
				info.usable = false
			elif info.id and info.usable and info.findings.errors().is_empty():
				if other:
					info.hides = other
					found.erase(other)
				seen[info.id] = info
			found.append(info)
	return found


## Reads the [code]campaign.json[/code] of a folder. If the campaign cannot be used,
## [member FcCampaignInfo.usable] is [code]false[/code], and its findings say why.
static func read(folder: String) -> FcCampaignInfo:
	var info := FcCampaignInfo.new()
	info.folder = folder.simplify_path().trim_suffix("/")
	var path := folder.path_join(FILE)
	if not FileAccess.file_exists(path):
		info.findings.error(FILE, 0, "there is no campaign.json in %s." % info.folder,
				"Every campaign and plug-in needs one.")
		info.usable = false
		return info
	var file := FcJsonFile.read(path, FILE, info.findings)
	if not file.ok:
		info.usable = false
		return info
	for name: String in file.data:
		if name not in HELP and not name.begins_with("_") and not name.begins_with("$"):
			_wrong(info, file, name, "\"%s\" is not a campaign.json field." % name,
					FcRecordFiller.suggest(name, HELP.keys()))
	var format: Variant = file.data.get("format", 0)
	if (format is float or format is int) and format > FcCampaignInfo.FORMAT:
		_wrong(info, file, "format", "this campaign needs a newer version of the game.",
				"It uses format %s and this version reads up to %d." % [format, FcCampaignInfo.FORMAT])
		info.usable = false
		return info
	if format is not float or format < 1 or format != floorf(format):
		_wrong(info, file, "format", "\"format\" must be a whole number.", "Write \"format\": 1.")
	info.title = _text(info, file, "name", true)
	info.version = _text(info, file, "version", true)
	info.author = _text(info, file, "author")
	info.license = _text(info, file, "license")
	info.about = _text(info, file, "about")
	if info.about.begins_with("@"):
		var about := info.folder.path_join(info.about.substr(1))
		if info.about.begins_with("@text/") and ".." not in info.about and FileAccess.file_exists(about):
			info.about = FileAccess.get_file_as_string(about).strip_edges()
		else:
			_wrong(info, file, "about", "%s does not exist." % info.about.substr(1), "Long text goes in the text folder.")
			info.about = ""
	info.id = _text(info, file, "id", true)
	if info.id and not FcRecordFiller.is_id(info.id):
		_wrong(info, file, "id", "\"id\" is \"%s\". Names use only a-z, 0-9, _ and -." % info.id,
				"Did you mean \"%s\"?" % FcRecordFiller.as_id(info.id))
	var kind := _text(info, file, "kind", true)
	if kind and kind not in ["campaign", "plugin"]:
		_wrong(info, file, "kind", "\"kind\" cannot be \"%s\"." % kind, "It can be \"campaign\" or \"plugin\".")
	info.is_plugin = kind == "plugin"
	info.usable = FcRecordFiller.is_id(info.id) and kind in ["campaign", "plugin"]
	info.made_for = _names(info, file, "for")
	info.requires = _names(info, file, "requires")
	info.conflicts = _names(info, file, "conflicts")
	info.after = _names(info, file, "after")
	var rules: Variant = file.data.get("rules", {})
	if rules is Dictionary:
		info.rules = rules
		make_rules(info, file)
	else:
		_wrong(info, file, "rules", "\"rules\" must be a group of fields in { }.")
	return info


## Returns the default rules, or those of the profile that the campaign names, with its own values
## on top. With [param file], mistakes are reported.
static func make_rules(info: FcCampaignInfo, file: FcJsonFile = null) -> FcCampaignRules:
	var profile := StringName(str(info.rules.get("profile", "")))
	var is_known := profile and FcGameReader.known().has(profile)
	var rules: FcCampaignRules = FcGameReader.rules_of(profile) if is_known else rules_class.new()
	if profile and not is_known and file:
		_wrong(info, file, "rules.profile", "\"profile\" cannot be \"%s\"." % profile,
				"It can be left out, or one of these: %s." % ", ".join(FcGameReader.known().keys()))
	for name in rule_entries:
		rules.set(name, &"")
	apply_rules(rules, info, file)
	return rules


## Sets the rules that a campaign or plug-in lists, and leaves the others as they are. With
## [param file], mistakes are reported.
static func apply_rules(rules: FcCampaignRules, info: FcCampaignInfo, file: FcJsonFile = null) -> void:
	var values := rule_values()
	for name: String in info.rules:
		if name == "profile" or name.begins_with("_"):
			continue
		var value: Variant = info.rules[name]
		if name not in values:
			if file:
				_wrong(info, file, "rules." + name, "\"%s\" is not a rule." % name,
						FcRecordFiller.suggest(name, values))
			continue
		if FcRuleTypes.all.has(name):
			var its: Variant = FcRecordFiller.new(null, info.findings if file else FcCampaignReport.new()).rule_of(name, value, file if file else FcJsonFile.new())
			if its:
				rules.set(name, its)
			continue
		var usual: Variant = rules.get(name)
		var wanted := "a number"
		var right: bool = value is float
		if usual is bool:
			wanted = "true or false"
			right = value is bool
		elif name in rule_entries:
			wanted = "the id of %s, or empty for none" % FcRecordFiller.article(FcKindTables.of(rule_entries[name]).spoken)
			right = value is String and (value == "" or FcRecordFiller.is_id(value))
		elif usual is int:
			wanted = "a whole number"
			right = value is float and value == floorf(value)
		elif usual is Array and name not in rule_words:
			wanted = "a list of numbers"
			right = value is Array and value.all(func(number: Variant) -> bool: return number is float)
			if right:
				value = Array(value, TYPE_FLOAT, &"", null)
		elif usual is Array:
			wanted = "a list of any of %s" % ", ".join(rule_words[name])
			right = value is Array and value.all(func(word: Variant) -> bool: return word in rule_words[name])
			if right:
				value = Array(value.map(func(word: String) -> StringName: return word), TYPE_STRING_NAME, &"", null)
		elif name in rule_words:
			wanted = "one of %s" % ", ".join(rule_words[name])
			right = value in rule_words[name]
		elif usual is String:
			wanted = "a folder that is there, or empty for none"
			right = value is String and (value == "" or not file or DirAccess.dir_exists_absolute(value if value.is_absolute_path() else info.folder.path_join(value)))      # looked for once, where it is told and whose folder it is is known
		if right and value is float:
			var limits := limits_of(name)
			right = value >= limits.x and value <= limits.y
			wanted += " from %s" % (str(limits.x) + (" up" if limits.y == INF else " to %s" % limits.y)).replace(".0", "")
		if right:
			rules.set(name, int(value) if usual is int else value)
		elif file:
			_wrong(info, file, "rules." + name, "\"%s\" must be %s." % [name, wanted])


## Returns the fields of [code]rules[/code] in a class or ship, or in an actor with
## [member actor_rules].
static func class_fields(names := class_rules) -> Array[FcField]:
	var usual: FcCampaignRules = rules_class.new()
	var fields: Array[FcField] = []
	for name in names:
		if FcRuleTypes.all.has(name):
			fields.append(FcRuleTypes.field(name))
			continue
		var limits := limits_of(name)
		var least := snappedf(limits.x, 0.0001)
		var most := minf(limits.y, 1.0e9)
		var usually: Variant = usual.get(name)
		fields.append(FcField.switch(name, rule_help[name]) if usually is bool else FcField.whole(name, rule_help[name], least, most) if usually is int \
				else FcField.number(name, rule_help[name], least, most))
	return fields


## Returns the lowest and highest value of a rule.
static func limits_of(rule: String) -> Vector2:
	return rule_limits.get(rule, Vector2(0, INF))


## Returns the names of all rules.
static func rule_values() -> Array[String]:
	var names: Array[String] = []
	for property in rules_class.new().get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not property.name.begins_with("_"):
			names.append(property.name)
	return names


## Sorts plug-ins by title, but each after those it requires or names in [code]after[/code].
static func default_order(plugins: Array[FcCampaignInfo]) -> Array[FcCampaignInfo]:
	var left := plugins.duplicate()
	left.sort_custom(func(a: FcCampaignInfo, b: FcCampaignInfo) -> bool:
		return a.title.naturalnocasecmp_to(b.title) < 0)
	var ordered: Array[FcCampaignInfo] = []
	while left:
		var next: FcCampaignInfo = left[0]             # when they wait on each other in a ring, name decides
		for plugin: FcCampaignInfo in left:
			var waits := left.any(func(other: FcCampaignInfo) -> bool:
				return other != plugin and (other.id in plugin.requires or other.id in plugin.after))
			if not waits:
				next = plugin
				break
		left.erase(next)
		ordered.append(next)
	return ordered


## Returns [code]false[/code] if these plug-ins cannot be used together or with the campaign, and
## reports why. A wrong order is only a warning.
static func check_set(campaign_id: String, plugins: Array[FcCampaignInfo], report: FcCampaignReport) -> bool:
	var before := report.errors().size()
	var names: Dictionary[String, String] = {}
	for plugin in plugins:
		names[plugin.id] = plugin.title
	for i in plugins.size():
		var plugin := plugins[i]
		var shown := plugin.folder.get_file().path_join(FILE)
		if not plugin.is_plugin:
			report.error(shown, 0, "%s is a campaign, not a plug-in." % plugin.title, "Play it by itself.")
		if campaign_id and plugin.made_for and campaign_id not in plugin.made_for:
			report.error(shown, 0, "%s is made for %s, not for %s." % [plugin.title,
					" or ".join(plugin.made_for), campaign_id], "Switch it off.")
		for id in plugin.requires:
			if id not in names:
				report.error(shown, 0, "%s needs the plug-in \"%s\"." % [plugin.title, id], "Switch that on too.")
		for id in plugin.conflicts:
			if id in names:
				report.error(shown, 0, "%s cannot be used with %s." % [plugin.title, names[id]],
						"Switch one of them off.")
		for id in plugin.requires + plugin.after:
			for later in plugins.slice(i + 1):
				if later.id == id:
					report.warn(shown, 0, "%s should load after %s." % [plugin.title, later.title],
							"Move it lower in the list.")
	return report.errors().size() == before


static func _wrong(info: FcCampaignInfo, file: FcJsonFile, path: String, what: String, fix := "") -> void:
	info.findings.error(FILE, file.line_of(path), what, fix)


static func _text(info: FcCampaignInfo, file: FcJsonFile, name: String, required := false) -> String:
	var value: Variant = file.data.get(name)
	if value is String and value != "":
		return value
	if value != null and value is not String:
		_wrong(info, file, name, "\"%s\" must be text in double quotes." % name)
	elif required:
		_wrong(info, file, name, "campaign.json needs \"%s\"." % name, HELP[name])
	return ""


static func _names(info: FcCampaignInfo, file: FcJsonFile, name: String) -> Array[String]:
	var names: Array[String] = []
	var value: Variant = file.data.get(name, [])
	if value is Array and value.all(func(item: Variant) -> bool: return item is String):
		names.assign(value)
	else:
		_wrong(info, file, name, "\"%s\" must be a list of ids." % name, "For example [\"some_plugin\"].")
	return names
