class_name FcCampaignRules
extends RefCounted
## The rules of a game or campaign, each with a default that suits an ordinary space game.
##
## A campaign changes them in [code]rules[/code] in its [code]campaign.json[/code]. Classes and ships
## can override the ones in [code]FcManifest.class_rules[/code] for themselves; see [method with].
## Times are in ticks of 1/30 second unless stated otherwise, and a step is half a tick.

const TICKS_PER_SECOND := 30.0      ## Rules, weapons and the AI count time in ticks.
const STEPS_PER_SECOND := 60.0      ## The simulation advances in steps.
const TICKS_PER_STEP := TICKS_PER_SECOND / STEPS_PER_SECOND ## A step is half a tick.

# Damage
var damage: FcDamage = FcShieldAndArmor.new()      ## How a ship takes a hit.
var single_pool := false            ## Shield and armor drain as one total.
var shield_mass_share := 0.0        ## Share of [code]mass_damage[/code] that also hurts shields.
var armor_energy_share := 0.0       ## Share of [code]energy_damage[/code] that also hurts armor.
var shield_floor := 0.0             ## How far a shield can be beaten below zero, as a share of its maximum. It must recover that before it holds again.
var disable_below := 0.0            ## Share of armor left at which a ship is disabled. 0 for never.
var tough_disable_below := 0.0      ## Share of armor left at which a ship tagged [code]tough[/code] is disabled.
var player_can_be_disabled := true  ## The player's ship can be disabled. Otherwise it can only be destroyed.
var npc_shield_regen := 1.0         ## Multiplies the shield regeneration of AI ships outside the player's group.
var shield_type: StringName = &"glass"      ## Shield look of ships when neither they, their faction nor an outfit sets one.
var own_outlines := false           ## Shots, beams and blasts hit each ship at its shield's outline. Otherwise ships longer than 32 units are hit as a capsule, 0.9 of their length long and 0.44 wide.
var blast_radius_per_ton := 0.05    ## Radius added to a ship's final blast per ton of its mass, in units.
var blast_damage_per_ton := 0.05    ## Damage added to a ship's final blast per ton of its mass.
var blast_push := 500.0             ## Push of a ship's final blast, like the [code]impact[/code] of a weapon. The explosion's [code]wave[/code] sets its direction.
var blast_fades := true             ## Blasts get weaker toward their edge, down to nothing. Otherwise they are equally strong everywhere, in a square.
var blast_from := 100               ## Mass, in tons, from which a ship's final blast damages and pushes what is near: ships and actors on the layer [code]ships[/code], asteroids and cargo.
var blast_reach := 50.0             ## Base radius of a ship's final blast, in units.
var blast_harm := 25.0              ## Base damage of a ship's final blast.
var murk_dims := 4.0e-7             ## How fast fog hides things: the share lost one unit away per percent of [code]murk[/code]. It grows with the square of the distance: at 0.0000004, a [code]murk[/code] of 5 hides things 700 units away.
var repair_chance := 0.002          ## Chance per tick that a disabled ship with the [code]repair[/code] effect recovers.
var armor_pause := 300.0            ## Ticks after being disabled in which the player's armor does not regenerate and [code]repair[/code] does not work.
var player_death := 3.0             ## How many times longer the player's ship takes to break up, to leave time to eject.
var bomb_ticks := 300.0             ## Ticks from entering a system until a [code]bomb[/code] or [code]lethal_bomb[/code] the player carries goes off, less up to 100 at random.

# How weapons fire.
var loop_ticks := 1.0               ## Ticks in one turn of the game loop. Rules with a chance per turn use it.
var whole_turns := false            ## Weapons reload in whole turns of the loop, only one of each kind fires per turn, and beams deal damage once per turn. Otherwise reloads are exact and beams deal damage every tick.
var mercy: Array[float] = []        ## Pairs of a combat rating and how many times slower the AI fires at a player below it. Empty for never.
var whole_aim := false              ## AI shots are aimed in whole degrees, rounded down. Otherwise they are aimed exactly.
var wastes_rounds := false          ## AI ships lose a round every turn in which they pull the trigger while the target is out of range or arc. Otherwise only shots use rounds.
var quarter := 45.0                 ## Half the angle of the front and rear arcs, in degrees. Weapons tagged [code]blind_front[/code] cannot fire within it.
var blind_from := 135.0             ## Degrees off the bow from which weapons tagged [code]blind_rear[/code] cannot fire.
var defense_reach := 1.0            ## Multiplies the range at which point defense fires.
var exclusive_wait := 2.0           ## Extra ticks that other weapons wait after one tagged [code]exclusive[/code].
var guns_stay := 30.0               ## Ticks that folding guns stay out after the last shot.
var bomb_carry := 0.8               ## Share of the ship's speed that a bomb dropped by the player keeps.
var most_shots := 1024              ## Most shots in flight at once. Further shots are lost, with their ammunition.
var most_beams := 256               ## Most beams at once. Further beams are lost, with their ammunition.

# How shots fly.
var fuse_share := 0.5               ## Share of a ship's width added to the fuse radius of shots aimed at it.
var lock_cone := 45.0               ## Degrees off its nose at which a shot tagged [code]needs_target_ahead[/code] loses a target within [member lock_box].
var lock_box := 250.0               ## Distance along each axis, in units, within which a shot tagged [code]needs_target_ahead[/code] can lose its target.
var decoy_box := 200.0              ## Distance along each axis, in units, within which an asteroid can draw off a shot tagged [code]decoyed_by_rocks[/code].
var decoy_cone := 15.0              ## Degrees off its nose within which an asteroid can draw off a shot tagged [code]decoyed_by_rocks[/code].
var decoy_chance := 0.1             ## Chance per turn that an asteroid draws off a shot tagged [code]decoyed_by_rocks[/code].
var treason_jammed := 0.002         ## Chance per turn that a jammed shot tagged [code]may_turn_on_owner[/code] turns on the ship that fired it.
var treason_lost := 0.001           ## Chance per turn that a shot tagged [code]may_turn_on_owner[/code] turns on the ship that fired it when static confuses it or its target has cloaked.
var weave_turns := 90               ## Turns a shot confused by static flies to one side before it flies to the other.
var mining := 10.0                  ## Multiplies the damage that weapons tagged [code]breaks_rocks[/code] do to asteroids.
var held_mass := 1.0                ## How heavy a ship a tractor beam can hold, as a multiple of its own ship's mass. Toward a heavier one, it pulls its own ship instead.
var pull_from := 50.0               ## Distance along each axis, in units, below which a tractor beam stops pulling and only holds.
var hold_ticks := 15.0              ## Ticks a ship stays held after the tractor beam lets go.
var rocket_keeps := 0.96            ## Share of its speed a rocket keeps each step while it accelerates. Lower is faster.
var npc_shot_life := 1.0            ## Multiplies how long AI shots fly.
var homing_delay := 10.0            ## Ticks a missile flies straight before it turns.

# Flight. What a ship keeps of its speed is said for each step.
var relaxed_speed_bonus := 1.0      ## Multiplies the top speed of the player and escorts, unless strict play is on.
var each_axis := false              ## The player's top speed applies to each axis separately, so diagonal flight is up to 1.4 times as fast, and AI ships only slow down to theirs when hit. Otherwise one top speed holds in every direction.
var movement: FcMovement = FcFlight.new()        ## How ships move. Gates, jumps, gravity, tractor beams and wrecks work the same for all types.
var physics := FcPhysics.new()        ## How hits, recoil and tractor beams push ships. How hits push asteroids, how missiles turn and how wide shots are to small ships always follow the campaign's rule.
var whole_degrees := false          ## The player's ship turns in whole degrees per tick, rounded down.
var burner_push := 2.5              ## Afterburner thrust, as a multiple of the ship's thrust. The player's is added every turn, an AI ship's replaces its thrust every tick.
var burner_cap := 2.0               ## Top speed with an afterburner, as a multiple of the ship's top speed.
var burner_fall := 1.0              ## How fast a ship loses the extra speed of its afterburner after the burn, as a multiple of its thrust per turn.
var burner_keeps := 0.99            ## Share of its speed the player's ship keeps each step while it is faster than its afterburner allows.
var brake_keeps := 0.95             ## Share of its speed a ship keeps each step while it brakes and has almost stopped. Lower stops harder.
var call_keeps := 0.98              ## Share of its speed a ship keeps each step while it brakes at a destination, on top of [member brake_keeps].
var stand_keeps := 0.96             ## Share of its speed a ship keeps each step while it stands still and shoots.
var crippled_drift := 0.996         ## Share of its speed a disabled ship keeps each step.
var crippled_glide := 0.996         ## Share of its speed the player's disabled ship keeps each step if it is [code]inertialess[/code].
var arrival_slows := 2.0            ## Speed an AI ship loses each tick after jumping in, in units per tick, until it is down to its top speed.
var held_speed := 0.3               ## Share of its speed and turn rate left to a ship held by a tractor beam.
var held_thrust := 0.2              ## Share of its thrust left to a ship held by a tractor beam.
var held_tug := 0.5                 ## How hard a tractor beam brings a ship to its holder's motion, as a multiple of the thrust of the player's ship per turn.
var ion_most := 0.7                 ## Largest share of its thrust and turn rate a ship loses to ion charge.
var ion_slows := 0.025              ## Speed an ionized ship loses each tick, in units per tick, while it is faster than its charge allows.
var gravity_near := 25.0            ## Square of the distance, in hundreds of units, within which gravity grows no stronger. 25 is 500 units.
var wrap_at := 15000.0              ## Distance from the system's middle along each axis, in units, beyond which the player reappears on the other side.
var wrap_by := 0.0                  ## How far the player is moved at [member wrap_at], in units, with everything nearby. 0 for endless space.

# Asteroids.
var most_rocks := 64                ## Most asteroids at once, including fragments. Beyond that, asteroids break without leaving pieces.
var rock_speed := 2.0               ## Top speed of an asteroid along each axis, in units per tick.
var piece_speed := 1.0              ## Top speed along each axis of a fragment that breaks off an asteroid, in units per tick.

# Jumps
var jump_fuel := 100.0              ## Fuel used by one jump.
var jump_spin_up := 270.0           ## Time AI ships take to enter a jump, in 1/60 seconds.
var jump_lasts := 270.0             ## Time the player's ship takes to enter a jump, in 1/60 seconds.
var jump_rate := 1.0                ## How fast every ship enters a jump. Higher is faster.
var jump_ramp_divisor := 2.5        ## How gently a ship accelerates into a jump. Higher is gentler.
var jump_holds := 25.0              ## How long the jump drive charges before it moves the ship. Higher is later.
var jump_holds_followers := 35.0    ## How long the jump drive of ships that jump with the player charges before it moves them. Higher is later.
var jump_fastest := 50.0            ## Top speed during a jump, in units per tick.
var jump_aligned := 30.0            ## How far off course the player's ship may point for its drive to move it, in degrees.
var jump_stopped := 2.0             ## Speed along each axis, in units per tick, below which the player's ship counts as stopped, so its drive starts.
var jump_arrives := 350.0           ## How far beyond the system's [code]jump_from[/code] the player arrives, in units.
var jump_brakes := 0.995            ## Share of its speed the player's ship keeps each step while it stops for a jump.
var jump_settles := 0.99            ## Share of its speed the player's ship keeps each step while its jump drive runs.
var jump_settles_others := 0.85     ## Share of its speed an AI ship keeps each step while its jump drive runs.
var jump_tank := false              ## A ship whose own tank, without outfits, holds less than one jump needs cannot jump.
var jump_lines_up := 0.6            ## Share of the time to enter a jump in which the player's ship must turn onto its course. If its class makes it need longer, the drive waits. 0 never waits.

# Cloaks.
var cloak_fades := 0.025            ## Share of the fade a cloak completes each tick. [code]quick_fade[/code] doubles it.
var cloak_slips := 0.05             ## Share of the fade that an interrupted cloak loses each tick.
var cloak_hides := 0.5              ## How far a cloaking ship must have faded to be hidden, 0 to 1.
var cloak_shows := 0.25             ## How far faded a reappearing ship may still be when it is seen again, 0 to 1.
var cloak_needs_fuel := false       ## Cloaks need fuel in the tank even if they use none, and never end for lack of shield. Otherwise a cloak ends when what it uses runs out.

# Leaving a ship.
var pod_ticks := 240.0              ## Ticks the player's escape pod flies before it is found.
var pods_every := 0.4               ## Pause between two escape pods, as a share of the ship's breakup time divided among its pods.
var pods_least := 6.0               ## Shortest pause between two escape pods, in ticks.
var eject_when_whole := true        ## The player can eject from a ship that is neither disabled nor breaking up.
var lifeboat_least := 50            ## Least shield, armor and fuel of a fighter the player escapes in, in percent.
var lifeboat_most := 80             ## Most shield, armor and fuel of a fighter the player escapes in, in percent.

# Gates, the edge of a system and turning.
var gate_opens := 80.0              ## Ticks a gate takes to open for an AI ship. For the player it is always open.
var gate_dive := 22.0               ## Ticks a ship takes from an open gate's front to its mouth.
var gate_dive_length := 0.1         ## Extra ticks for [member gate_dive] per unit of the ship's length.
var gate_pace := 7.0                ## Speed of ships through a gate, in units per tick. 0 for instant gates.
var gate_rests := 8.0               ## Ticks the player sees the gate after entering and before leaving.
var world_edge := 0.0               ## Distance from the system's middle to its edge, in units. Ships beyond it are turned back, at most 256 units past it. The player's [code]directional[/code] ship is only stopped there. 0 for no edge.
var min_turn := 0.0                 ## Lowest turn rate of any ship, in degrees per tick, before its class changes it.
var turn_weight := 0.3              ## Seconds a ship of 1,000 tons takes to reach its full turn rate, and to stop turning. Lighter ships take less, heavier ones more; [code]turn_time[/code] overrides it. 0 for instant turns.
var class_turning := true           ## The [code]turning[/code] of a class applies to its ships.

# Sizes and distances.
var built_scale := 1.0              ## Multiplies the size of stations and gates.
var hull_to_hull := false           ## Distances for range and AI count from hull to hull, a turret's range from its slot, and small ships fly around large ones. Otherwise distances count from middle to middle and ships fly over each other.

var _apart_is_plain := true         ## Set by the simulation: how [code]FcHullEdge.apart()[/code] measures distances. True for middle to middle on the plane.
var _apart_in_space := false        ## Set by the simulation: some ship of this campaign flies in 3D, so that heights count.

# What a pilot does when hit.
var stray_weight := 2.0             ## Annoyance a pilot gains from a stray hit by the player, per tick of the weapon's reload.
var stray_fades := 0.5              ## Annoyance a pilot loses each tick.
var stray_patience := 50.0          ## Annoyance above which the next stray hit turns a pilot on the player.
var stray_chance := 0.25            ## Chance that a stray hit above [member stray_patience] turns a pilot on the player, if its faction's [code]shoot_penalty[/code] is 0. For others it always does.
## A pilot hit by a ship other than its target keeps its target if its ship points this close to
## where it wants, in degrees.
var keep_angle := 45.0
## A pilot hit by a ship other than its target switches in any case if its target is this many times
## farther away than the attacker.
var keep_distance := 2.0
var keep_ticks := 60.0              ## Ticks after choosing a target in which a pilot never switches. 0 for none.
var hit_pause := 20.0               ## Most ticks a waiting or coasting pilot takes to react to a hit.
var fighter_cover := 300.0          ## Distance from the player, in units, within which the player's fighters cannot draw an attacker off.
var garrison_reach := 0.7           ## A port's defenders only answer attackers nearer than this share of their way home.
var brave_range := 1250.0           ## Distance, in units, within which a brave trader fights an attacker. It flees from one farther away.
var boarding_calm := 30.0           ## How close to its prize a boarder stops, slides over and ignores all shots but the player's: this many units for each degree per tick that its turn rate is below 10.
var boarding_pace := 1.0            ## Speed at which a boarder slides over to its prize, in units per tick.
var mining_calm := 15.0             ## How close to its asteroid a miner drifts along and shoots: this many units for each degree per tick that its turn rate is below 10.
var missile_noticed := 20.0         ## Ticks a homing shot of the player's flies before its target turns on the player.

# Which target a pilot chooses without an order.
var crowded_victim := 2.0           ## AI ships look for another target once attackers have this many times its strength. 0 for never.

# When a pilot runs, and calls for a fleet.
var losers_below := 0.5             ## Share of shield below which outmatched pilots flee, if their faction [code]retreats[/code].
var cowards_below := 0.15           ## Share of shield below which moderately brave pilots flee at any odds.
var help_counts := 2.0              ## Multiplies the [code]max_odds[/code] of a pilot while help is on its way.
var calls_from := 0.5               ## Share of the help fleet's [code]max_odds[/code] at which a fight calls it in.
var chased_within := 250.0          ## Distance, in units, within which a fleeing ship turns away from its chaser. Beyond it, the ship heads for where it can jump.

# Who appears.
var newcomers_after := 150.0        ## Average ticks between two attempts to bring in a ship, while a system has fewer than its [code]average_ships[/code].
var fleets_among := 15.0            ## Percent of attempts to bring in a ship that look for a roaming fleet. The rest pick from the system's [code]traffic[/code].
var ship_limit := 64                ## Number of ships in a system, with the player's, at which no more arrive, except for missions.

# How interceptors look into ships.
var scan_range := 100.0             ## Distance along each axis, in units, from which an interceptor scans a ship.

# How pilots use their weapons.
var pilots_lead := true             ## AI ships aim fixed guns ahead of moving targets at any distance. Otherwise only when close.
var stand_off := 0.85               ## Share of its longest weapon range at which a ship tagged [code]keeps_distance[/code] stops.
var missile_reach := 0.85           ## Share of a missile's range that counts for [member stand_off].
var rocket_reach := 0.5             ## Share of a rocket's range that counts for [member stand_off].
var carrier_reach := 1000.0         ## Range that fighters aboard count as for [member stand_off], in units. 0 to ignore them.
var always_defended := true         ## Point defense of AI ships always fires, like the player's. Otherwise only while they fight.
var rocket_berth := 2.5             ## The AI fires no rocket at a ship nearer than this many times its fuse radius along each axis.
var reach_margin := 0.0             ## Distance beyond a weapon's range at which the AI still fires it, in units.
var overkill := 1.05                ## The AI stops sending missiles at a ship once those on their way would do this many times the damage it can take.
var agile_turn := 4.0               ## Turn rate, in degrees per tick, from which a ship is too agile for missiles slower than [member tracking_turn].
var tracking_turn := 2.0            ## Turn rate a missile must exceed to be fired at an agile ship, in degrees per tick.

# How pilots move in a fight.
var close_fight := 150.0            ## Distance along each axis, in units, within which pilots stop approaching and circle or back off.
var dodge_within := 120.0           ## Distance, in units, within which a light warship may dodge a head-on enemy.
var dodge_mass := 200.0             ## Mass, in tons, from which a warship never dodges.
var dodge_angle := 30.0             ## Two ships are head-on when each points at the other within this many degrees.
var dodge_rating := 0.0             ## Combat rating of the player from which AI ships start to dodge.
var dodge_rating_span := 1.0        ## How far above [member dodge_rating] the player's rating must be for all AI ships to dodge.
var dodge_turn := 135.0             ## Degrees a pilot turns away to dodge.
var burner_beyond := 80.0           ## Distance along each axis, in units, beyond which a pilot approaches with its afterburner.
var burner_ends := 0.02             ## Chance per tick that an AI ship stops using its afterburner.
var slides := 0.6                   ## [code]space_6dof[/code]: share of a fight that a pilot who can dodge spends sliding to a side, up or down.
var slide_time := 60.0              ## [code]space_6dof[/code]: ticks it holds a slide at full speed, from half to one and a half times as long.
var breaks_after := 90.0            ## [code]space_6dof[/code]: ticks close to an enemy without facing it after which a pilot breaks off and comes in again.
var chase_mass := 100.0             ## Mass, in tons, from which a pilot does not chase targets it cannot catch, but stands and shoots.

# What followers do: fleets, fighters and the player's escorts.
var defend_within := 550.0          ## Distance, in units, from the ship it defends within which a follower attacks an enemy.
var defend_until := 650.0           ## Distance, in units, from the ship it defends at which a follower breaks off an attack.
var guard_close := 400.0            ## Distance, in units, within which an enemy shooting at a leader keeps the leader's fighters close.
var hurt_below := 0.33              ## Share of shield below which a leader calls everyone back to defend it.
var worn_below := 0.66              ## Share of shield below which a leader calls its fighters and warships back to defend it.
var bold_below := 0.5               ## Odds against it, 0 to 1, below which a leader sends its warships to attack too.
var escorts_spare_disabled := true  ## The player's escorts stop attacking a ship once it is disabled. Otherwise they destroy it.
var escorts_fire_holding := true    ## Escorts ordered to hold position fire their turrets. Otherwise they do not shoot.
var orphans_rejoin := true          ## Fighters whose carrier is lost join its leader, which can be the player. Otherwise the heaviest one leads the rest.

# What the display calls hostile
var foresees_attack := true         ## Ships that would attack the player on sight show as hostile. Otherwise only those already attacking the player or an escort do.

# Boarding.
var board_speed := 0.5              ## Highest speed between two ships at which one can board the other, along each axis, in units per tick.
var board_angle := 30.0             ## How far off the other ship's axis a ship can point to board it, in degrees.
var loot_hold := 0.5                ## Least share of its hold that a ship with cargo has filled.
var fleets_carry := true            ## The fleet tag [code]traders_carry_cargo[/code] works. Otherwise it does nothing.
var cripples_drop_out := false      ## A disabled escort leaves the player's fleet, a freighter with its share of the cargo, until it is repaired or the player boards it. Otherwise it stays, and boarding only plunders it.
var rating_from_crew := false       ## Combat rating grows by the victim's crew. Otherwise by a fifth of its [code]strength[/code].

# Leave to land.
var landing_speed := 0.75           ## Highest speed at which a ship can land, along each axis, in units per tick.

# Entries the game looks for by itself. Any campaign may name its own; empty for none.
var escape_pod_ship: StringName = &"" ## Ship the player flies after ejecting.

# Outfits, and the looks of engines, explosions, weapons and asteroids that set none.
var scoops_stack := true            ## All fuel scoops add up. Otherwise only one of each kind counts.
var exhaust: StringName = &""       ## Exhaust of ships when neither they nor their faction set one. Without it, creatures show none, inertialess ships [code]wash[/code] and all others [code]flame[/code].
var explosion: StringName = &""     ## Final explosion of ships when neither they, their class nor their faction set one. Without it, [code]fire[/code].
var weapon_models := ""             ## Folder with the models of weapons that have none of their own, such as models/weapons. It holds [code]arms.glb[/code], with parts named by family and size such as [code]turret_rail_l[/code], and [code]arms_people.glb[/code] for the styles in [code]make[/code]. Empty for plain blocks.
var rock_models := ""               ## Folder with the models of asteroids that have none of their own, one file per [code]made_of[/code], such as [code]ice.glb[/code]. Empty for plain spheres.

# The player's own guns.
var choose_guns := true             ## The player can fire one kind of primary weapon alone. Otherwise all of them fire together.


## Returns a copy in which [param values] replace the rules of the same name. Used for the rules of a
## class or a ship.
func with(values: Dictionary) -> FcCampaignRules:
	var made: FcCampaignRules = get_script().new()
	for property in get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = values.get(property.name, get(property.name))
			made.set(property.name, value.duplicate() if value is Array else value)
	return made


## Returns a reload time in ticks, rounded up to whole turns if [member whole_turns] is on.
func wait_of(ticks: float) -> float:
	return maxf(ceilf(ticks / loop_ticks - 0.0001), 1.0) * loop_ticks if whole_turns else ticks


## Returns the ticks between two hits of a beam.
func beam_ticks() -> float:
	return loop_ticks if whole_turns else 1.0


## Converts a chance per turn into percent per step. [param steps] is how many steps pass between two
## tries.
func percent_a_step(chance_a_turn: float, steps := 1) -> float:
	return 100.0 * (1.0 - pow(1.0 - chance_a_turn, steps * TICKS_PER_STEP / loop_ticks))
