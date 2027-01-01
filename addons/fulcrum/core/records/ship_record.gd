class_name FcShipRecord
extends FcActorRecord
## A type of ship: an entry of [code]ships/[/code]. Adds what only ships have to [FcActorRecord].
##
## Get one by its id:
## [codeblock]
## var scout := campaign.find(FcRecord.SHIP, &"scout") as FcShipRecord
## [/codeblock]
## What one ship in flight has left is in [FcShipState].

## What its AI does.[br]
## [constant TIMID_TRADER] trades and flees when attacked.[br]
## [constant BRAVE_TRADER] trades and fights back.[br]
## [constant WARSHIP] seeks out and fights enemies.[br]
## [constant INTERCEPTOR] patrols, scans ships and chases enemies.
enum Ai { NONE, TIMID_TRADER, BRAVE_TRADER, WARSHIP, INTERCEPTOR }
## Special orders for a ship that a game brings in.
enum Conduct { NORMAL, ATTACK_PLAYER, PROTECT_PLAYER, ATTACK_STELLARS }
## How the player's escort orders group it.
enum Role { FIGHTER, MEDIUM, WARSHIP, FREIGHTER }
## Quality of its built-in radar.
enum Scope { SWEPT, SMOOTH, FINE }

## The words that [member roles] can contain.
const ROLES: Array[StringName] = [&"fighter", &"gunship", &"warship", &"carrier", &"scout", &"freighter",
	&"courier", &"liner", &"miner", &"lifeboat", &"creature"]

## The words that [code]tags[/code] can contain. Ask for one with [method FcRecord.has].
const TAGS: Array[StringName] = [
	&"player_fuel_regen", &"tough", &"burner_when_rated", &"burner", &"show_armor",
	&"hide_condition", &"planet_class", &"blind_front", &"blind_sides", &"blind_rear",
	&"escape_ship", &"swarms", &"keeps_distance", &"untargetable", &"point_defense_target",
	&"never_speaks", &"quick_jump", &"inertialess", &"leaves_when_empty",
	&"cloaks_reloading", &"cloaks_fleeing", &"cloaks_jumping", &"cloaks_idle",
	&"cloaks_until_close", &"cloaks_docking", &"cloaks_when_attacked", &"mines", &"scoops",
	&"ignores_gravity", &"ignores_deadly",
	&"living", &"quick_fade",
]


## Length in the game in units that its class does not change, or 0 for none.
var fixed_size := 0
## What it is for, the main role first. Empty if its file does not say; see
## [method FcShipClasses.roles].
var roles: Array[StringName] = []
var exhaust: StringName             ## Id of the exhaust of its engines. See [FcExhaustRecord].
## Quality of its built-in radar. Outfits can improve it; see [method FcSensors.scope].
var scope := Scope.SWEPT
## Fuel capacity. A jump uses [member FcCampaignRules.jump_fuel].
var fuel := 0.0
var fuel_regen := 0.0               ## Fuel regained per tick.
var ion_capacity := 0.0             ## Ionization at which it is fully ionized. 0 if it is immune.
var ion_decay := 1.0                ## Ionization lost per tick.
var jump_rate := 1.0                ## How fast it enters a jump. 1 is ordinary.
var cargo := 0                      ## Cargo capacity in tons.
## Size of its crew. A ship without crew cannot be boarded and does not board others.
var crew := 0
var skill_variance := 1             ## How much its pilots differ in skill, in percent.
var outfits: Dictionary[StringName, int] = {} ## The outfits it comes with, and how many of each.
## Id of the fighter that weapons with the tag [code]needs_key_fighter[/code] need aboard.
var key_fighter: StringName
var ai := Ai.NONE                   ## The AI it has if nothing else sets one when it appears.
var role := Role.MEDIUM             ## How the player's escort orders group it.
var fights_for: StringName          ## Id of the faction whose enemies attack it.
var behaves_as: StringName          ## Id of the faction whose voice, jamming and looks it uses.
var pod_count := 0                  ## Escape pods it launches when it is destroyed.
## Condition under which AI ships of this type appear. Your game decides what it means; see
## [method FcSpawner.passes].
var appears_if := ""
var subtitle := ""                  ## Second line of its name.


## Returns [code]true[/code] if it is organic: it has the tag [code]living[/code] or the role
## [code]creature[/code].
func is_living() -> bool:
	return has(&"living") or &"creature" in roles


## Returns the id of the faction whose looks it uses where its file sets none: [member behaves_as],
## else [member fights_for].
func makers() -> StringName:
	return behaves_as if behaves_as else fights_for
