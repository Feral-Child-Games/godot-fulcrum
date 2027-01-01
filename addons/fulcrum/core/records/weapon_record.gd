class_name FcWeaponRecord
extends FcRecord
## A weapon of the campaign: an entry of [code]weapons/[/code].
##
## Its members are the fields of the file, which [code]campaign/schema/fields.md[/code] describes in
## full. In code, times are in ticks of 1/30 second, speeds in units per tick and turn rates in
## degrees per tick. Get a weapon by its id with [method FcCampaignDb.find], or from
## [member FcActor.FcBank.weapon]:
## [codeblock]
## var gun := campaign.find(FcRecord.WEAPON, &"pulse_gun") as FcWeaponRecord
## [/codeblock]
## All ships share these objects. Do not change them during a fight.

## How a weapon aims and how its shots fly.[br]
## [constant GUN] fires straight ahead.[br]
## [constant ROCKET] fires straight ahead and speeds up.[br]
## [constant BOMB] is dropped and drifts.[br]
## [constant FRONT_ARC] and [constant REAR_ARC] lead a target within 45 degrees of the bow or
## stern.[br]
## [constant TURRET] leads a target in any direction.[br]
## [constant HOMING] chases its target.[br]
## [constant FIXED_BEAM] is a beam straight ahead, [constant TURRET_BEAM] one toward the target.[br]
## [constant POINT_DEFENSE] and [constant POINT_DEFENSE_BEAM] shoot down missiles by themselves.[br]
## [constant BAY] launches ships.
enum Guidance {
	GUN, FIXED_BEAM, HOMING, TURRET_BEAM, TURRET, BOMB, ROCKET, FRONT_ARC, REAR_ARC,
	POINT_DEFENSE, POINT_DEFENSE_BEAM, BAY,
}
## What a shot uses: nothing, a round, [member fuel_per_shot] of the ship's fuel, or the ship
## itself, which is destroyed.
enum Ammo { FREE, ROUNDS, FUEL, SACRIFICE }
## The look of a beam. [constant AUTO] chooses one from its damage, duration and lightning.
enum Beam { AUTO, LASER, PULSE, STREAM, GRAVITON, WEAVE, LANCE, ARC, HAMMER, CUTTER, TETHER }
## The place on the hull from which it fires, on a ship without slots.
enum Exit { CENTER, GUN, TURRET, GUIDED, BEAM }
## The built-in model shown on the ship. [constant NONE] chooses one by [member guidance].
enum Family { NONE, BLASTER, CANNON, CHAIN, RAIL, FUSION, BEAM, ROCKET, MISSILE, TORPEDO, DEFENCE, SHED }
## The style of the built-in model. [constant ANY] is the standard one.
enum Make { ANY, FORGED, PATCHED, GROWN }

## The kinds of guidance that aim at the target by themselves.
const TURNING: Array[FcWeaponRecord.Guidance] = [FcWeaponRecord.Guidance.TURRET, FcWeaponRecord.Guidance.TURRET_BEAM, FcWeaponRecord.Guidance.FRONT_ARC, FcWeaponRecord.Guidance.REAR_ARC,
		FcWeaponRecord.Guidance.POINT_DEFENSE, FcWeaponRecord.Guidance.POINT_DEFENSE_BEAM]

## The words that [code]tags[/code] can contain. Ask for one with [method FcRecord.has].
const TAGS: Array[StringName] = [
	&"spins", &"secondary", &"starts_first_frame", &"ai_avoids_agile", &"sound_loops",
	&"pierces_shield", &"fires_together", &"ignored_by_point_defense", &"blast_spares_player",
	&"small_smoke", &"big_smoke", &"long_smoke", &"blind_front", &"blind_sides", &"blind_rear",
	&"explodes_at_end", &"passes_rocks", &"decoyed_by_rocks", &"confused_by_static",
	&"flees_when_jammed", &"blocked_by_ion", &"needs_target_ahead", &"may_turn_on_owner",
	&"still_until_armed", &"stops_last_frame", &"fuse_ignores_rocks", &"fuse_any_ship",
	&"subs_seek_nearest", &"no_subs_at_end", &"needs_key_fighter", &"ai_never",
	&"glows", &"planet_class", &"cannot_kill", &"under_ships",
	&"fires_cloaked", &"breaks_rocks", &"ammo_per_burst", &"translucent", &"one_in_flight",
	&"nearest_exit", &"exclusive", &"decoy", &"decoyed_by_shots",
]

var guidance := Guidance.GUN        ## How it aims and flies.
## How its shots move, or [code]null[/code] for the usual way of its [member guidance].
var movement: FcMovement
var reload := 1.0                   ## Ticks between two shots of one mount.
## Shots before the pause of [member burst_reload]. 0 for no bursts.
var burst_count := 0
var burst_reload := 0.0             ## Ticks between two bursts.
var life := 0.0                     ## Ticks that a shot flies or a beam lasts.
var speed := 0.0                    ## Speed of a shot in units per tick.
var turn_rate := 0.0                ## Turn rate of a homing shot in degrees per tick.
var mass_damage := 0.0              ## Damage to armor. A beam deals it every tick.
var energy_damage := 0.0            ## Damage to the shield. A beam deals it every tick.
var ion_damage := 0.0               ## Ionization added to the target, which slows it down.
## Ticks of flight after which a shot loses one point of each damage, again and again. 0 for never.
var damage_decay := 0.0
## Push on the target, in tons times units per tick. A beam with a negative value pulls.
var impact := 0.0
## Push back on the ship that fires, in tons times units per tick. A negative value pushes it
## forward, on AI ships only.
var recoil := 0.0
var inaccuracy := 0.0               ## Largest random deviation of a shot, in whole degrees.
## Degrees by which shots are turned outward, to the side on which their gun stands.
var side_angle := 0.0
## Distance from a target at which a shot explodes, in units. 0 if it has to touch it.
var fuse_radius := 0.0
var arm_delay := 0.0                ## Ticks before a shot can hit a ship or explode.
var blast_radius := 0.0             ## Radius of the blast in units. 0 for no blast.
## Damage that point defense must do to stop a shot, energy damage counting half. Below 1, any hit
## does.
var durability := 0.0
## How well each of the four jamming channels works against its shots, in percent.
var jam_weakness := PackedInt32Array([0, 0, 0, 0])
var ammo := Ammo.FREE               ## What a shot uses.
## Id of the weapon whose rounds it uses, its own if the file names none. See [method pool].
var ammo_weapon: StringName
var fuel_per_shot := 0.0            ## Fuel that a shot uses if [member ammo] is [constant FUEL].
var max_rounds := 0                 ## Most rounds that one mount holds. 0 for no limit of its own.
var carried_ship: StringName        ## Id of the ship that a bay launches.
var exit := Exit.CENTER             ## Where it fires from on a ship without slots.
## Id of the weapon it splits into when its fuse goes off or its life ends, or empty.
var sub_weapon: StringName
var sub_count := 0                  ## Number of shots it splits into.
## How far these shots scatter, in degrees. With [member sub_fan], the angle between them.
var sub_spread := 0.0
## If [code]true[/code], these shots leave in an even fan, not at random angles.
var sub_fan := false
## How often a weapon that splits into itself can do so. 0 stops after 8 times.
var sub_limit := 0
## Names of the collision layers that its shots, blasts and beams hit. Empty for ships and
## asteroids, or what its tags say.
var collision_mask: Array[StringName] = []
## The same layers as bits, worked out when the campaign is loaded. See [FcCollisionLayers].
var mask_bits := FcCollisionLayers.SHIPS | FcCollisionLayers.ROCKS
## Ids of the mount kinds it fits, best first. Empty for the usual ones of its [member guidance];
## see [method places].
var mounts_on: Array[StringName] = []
var family := Family.NONE           ## Its built-in model.
var make := Make.ANY                ## Style of its built-in model.
## Size of its model, a value of [enum FcActorRecord.SlotSize], or -1 to choose one by its damage.
## See [method shown_size].
var size := -1
var model := ""                     ## Path of a model of its own, or empty for a built-in one.
## Id of the entry of [code]looks/[/code] with the sprites of its shots. Only their color and size
## are used.
var look: StringName
## Ticks that each picture of an animated shot shows. Has no effect yet.
var frame_time := 0.0
var fade := 0.0                     ## How fast a shot fades at the end. Has no effect yet.
var sound: StringName               ## Name of the sound when it fires, or empty.
var explosion: StringName           ## Id of the explosion where it hits, or empty.
## If [code]true[/code], it throws sparks where it hits. Has no effect yet.
var explosion_sparks := false
var beam_nature := Beam.AUTO        ## Look of the beam.
## Colors of the light that is wound around a [constant LANCE]. Empty for burning gas.
var beam_strands: Array[Color] = []
var beam_length := 0.0              ## Range of a beam in units.
var beam_width := 0.0               ## Half the width of a beam in units.
var beam_falloff := 16.0            ## How tight the glow of a beam is, from 2 (wide) to 16 (tight).
var beam_color := Color.WHITE       ## Color of the beam.
var halo_color := Color.WHITE       ## Color of the glow around the beam.
## Bends per 100 units of a beam that looks like lightning. 0 for a straight beam.
var lightning_density := 0
var lightning_size := 0.0           ## How far each bend strays, in units.
var trail := FcParticles.new()      ## Particles behind a shot. Has no effect yet.
var hit := FcParticles.new()        ## Particles where a shot hits. Has no effect yet.
## Color of its shots if they mostly ionize and neither [member halo_color] nor [member beam_color]
## is set.
var ion_color := Color(0.4, 0.6, 1.0)
## Range in units, with that of the shots it splits into. Worked out when the campaign is loaded.
var reach := 0.0

# By the rank of the ship it meets; see FcShipClasses. All of it does nothing when left out.
## Smallest class rank it is meant for. The AI chooses weapons and targets by it. 0 for any. See
## [method suits].
var least_rank := 0
var most_rank := 0                  ## Largest class rank it is meant for. 0 for any.
## Share of its damage done to ships of class rank 1, 2, 3 and so on. The last value applies to all
## higher ranks. Empty for full damage.
var harm_by_rank: Array[float] = []
## How well a turret follows ships of class rank 1, 2, 3 and so on, from 0 to 1. The last value
## applies to all higher ranks. Empty for 1.
var follow_by_rank: Array[float] = []
## Highest class rank of other ships of its group that a bay takes aboard. 0 if it only takes its
## own.
var takes_rank := 0


## Particles that a shot throws.
class FcParticles:
	var count := 0                  ## Number of particles. For a trail, per tick.
	var speed := 0.0                ## Speed at which they fly apart, in units per tick.
	var life_min := 0.0             ## Shortest lifetime in ticks.
	var life_max := 0.0             ## Longest lifetime in ticks.
	var color := Color.WHITE        ## Color of the particles.


## Returns [code]true[/code] if it is meant for ships of this class rank, or if [param rank] is 0.
func suits(rank: int) -> bool:
	return rank < 1 or rank >= least_rank and (most_rank < 1 or rank <= most_rank)


## Returns the value for a class rank from a list such as [member harm_by_rank], or 1 if the list is
## empty or [param rank] is 0.
static func share(by_rank: Array[float], rank: int) -> float:
	return by_rank[mini(rank, by_rank.size()) - 1] if by_rank and rank > 0 else 1.0


## Returns the damage of one hit, or of a beam in one tick, to the shield or else to armor, by the
## rules for [FcShieldAndArmor].
func harm(rules: FcCampaignRules, to_shield: bool) -> float:
	return energy_damage + mass_damage * rules.shield_mass_share if to_shield else mass_damage + energy_damage * rules.armor_energy_share


## Returns the damage of one shot, or of a beam for as long as it lasts, to the shield or else to
## armor.
func harm_a_shot(rules: FcCampaignRules, to_shield: bool) -> float:
	return harm(rules, to_shield) * (life if is_beam() else 1.0)


## Returns the average time between two shots of one mount in ticks, with the pauses between bursts.
func ticks_a_shot(rules: FcCampaignRules) -> float:
	var wait := rules.wait_of(maxf(reload, rules.beam_ticks()))
	return wait + (rules.wait_of(burst_reload) - wait) / burst_count if burst_count > 0 else wait


## Returns [code]true[/code] if it fires a beam instead of shots.
func is_beam() -> bool:
	return guidance in [FcWeaponRecord.Guidance.FIXED_BEAM, FcWeaponRecord.Guidance.TURRET_BEAM, FcWeaponRecord.Guidance.POINT_DEFENSE_BEAM]


## Returns the ids of the mount kinds it fits, best first.
func places() -> Array[StringName]:
	if mounts_on:
		return mounts_on
	if guidance == Guidance.BAY:
		return [&"bay"]
	if guidance in FcShipMount.TURNING:
		return [&"turret", &"gun"]
	return [&"launcher", &"gun"] if flies_itself() else [&"gun", &"launcher"]


## Returns [code]true[/code] for missiles, rockets and bombs.
func flies_itself() -> bool:
	return guidance in [FcWeaponRecord.Guidance.HOMING, FcWeaponRecord.Guidance.ROCKET, FcWeaponRecord.Guidance.BOMB]


## Returns the id of the weapon whose rounds it uses. For a bay, these are its own fighters.
func pool() -> StringName:
	return id if guidance == Guidance.BAY or ammo_weapon.is_empty() else ammo_weapon


## Returns the built-in model it is shown with: [member family], or one chosen by [member guidance].
func shown_family() -> FcWeaponRecord.Family:
	if family != Family.NONE:
		return family
	match guidance:
		FcWeaponRecord.Guidance.BAY: return Family.SHED
		Guidance.ROCKET: return Family.ROCKET
		Guidance.HOMING: return Family.MISSILE
		Guidance.BOMB: return Family.TORPEDO
		Guidance.FIXED_BEAM, FcWeaponRecord.Guidance.TURRET_BEAM: return Family.BEAM
		Guidance.POINT_DEFENSE, FcWeaponRecord.Guidance.POINT_DEFENSE_BEAM: return Family.DEFENCE
	return Family.CANNON if mass_damage > energy_damage else Family.BLASTER


## Returns the size of its model: [member size], or one chosen by its damage.
func shown_size() -> FcShipRecord.SlotSize:
	if size >= 0:
		return size as FcShipRecord.SlotSize
	var harm := (mass_damage + energy_damage) * (life if is_beam() else 1.0)
	return FcShipRecord.SlotSize.SMALL if harm < 10.0 else FcShipRecord.SlotSize.MEDIUM if harm < 45.0 else FcShipRecord.SlotSize.LARGE
