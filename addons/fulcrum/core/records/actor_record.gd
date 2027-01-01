class_name FcActorRecord
extends FcRecord
## A type of actor: an entry of [code]actors/[/code], or of [code]ships/[/code] for an
## [FcShipRecord].
##
## Its members are the fields of the file, which [code]campaign/schema/fields.md[/code] describes in
## full. In code, times are in ticks of 1/30 second, speeds in units per tick, thrust in units per
## tick gained each tick, and angles in degrees. All actors of a type share one object, so do not
## change it during a fight. What one of them has left is in [FcActor].

## Sizes of slots, and of the weapon models that fit in them.
enum SlotSize { SMALL, MEDIUM, LARGE }

const ACTOR_TAGS: Array[StringName] = [ ## The tags that an entry of [code]actors/[/code] can have.
	&"tough", &"show_armor", &"hide_condition", &"blind_front", &"blind_sides", &"blind_rear", &"untargetable", &"living",
]
## Length of a plain barrel in units, by [enum SlotSize].
const BARREL: Array[float] = [3.0, 4.5, 7.5]


## A weapon that a ship or actor carries, and how many of it.
class FcMount:
	var weapon: StringName          ## Id of the weapon.
	var count := 0                  ## How many are mounted.
	var rounds := 0                 ## Rounds or fighters aboard for it.


## A place on the hull where a weapon stands. Positions are right, forward and up from the middle of
## the ship in units, angles in degrees clockwise from the nose.
class FcSlot:
	## Id of its mount kind, such as [code]gun[/code] or [code]turret[/code].
	var kind: StringName = &"gun"
	var type: FcWorldRecords.FcMountKind ## Its mount kind, found when the campaign is loaded.
	var at := Vector3.ZERO          ## Its position. On a ring, counted from the ring.
	var facing := 0.0               ## Direction it faces at rest. On a ring, counted from the ring.
	var arc := 180.0                ## How far a turret can turn to either side of [member facing].
	var size := SlotSize.MEDIUM     ## Largest weapon model shown here.
	## The mouth of each barrel, counted from [member at] and facing forward. Empty for one plain
	## barrel.
	var muzzles := PackedVector3Array()
	var part: StringName            ## Part of the ship's model that is its own weapon here.
	## If [code]true[/code], the barrel is part of the hull, and no weapon model is added.
	var built_in := false
	## Id of the weapon that takes this slot first. If [member built_in], the only one that can.
	var made_for: StringName
	## Seconds per turn of a rotary gun while it fires. Below 0 it turns the other way. 0 for none.
	var spins := 0.0
	var group: StringName           ## Slots with the same word fire their beams as one.
	## What carries it: the [member part] of a ring, or a moving part of the model.
	var on: StringName
	## The ring that carries it, found when the campaign is loaded, or [code]null[/code].
	var ring: FcSlot
	## For a ring: seconds per turn while it has no target. Below 0 it turns the other way. 0 to
	## stand still.
	var circles := 0.0

	## Returns its position from the middle of the ship, with its ring at rest.
	func place() -> Vector3:
		if not ring:
			return at
		var turned := Vector2(at.x, -at.y).rotated(deg_to_rad(ring.facing))
		return ring.at + Vector3(turned.x, -turned.y, at.z)

	## Returns the mouth of the barrel that fires shot number [param turn], counted from [member at]
	## and facing forward. Barrels take turns.
	func muzzle(turn: int) -> Vector3:
		if muzzles:
			return muzzles[turn % muzzles.size()]
		return Vector3.ZERO if built_in or type.is_opening else Vector3(0.0, BARREL[size], 0.0)


var top_speed := 0.0                ## Top speed in units per tick.
var thrust := 0.0                   ## Acceleration: speed gained per tick.
var turn_rate := 0.0                ## Turn rate in degrees per tick.
var turning := 0.0                  ## Multiplies [member turn_rate].
## Ticks to reach the full turn rate. -1 for a time based on its mass; see
## [method FcShipClasses.turn_time].
var turn_time := -1.0
## How an actor moves, or [code]null[/code] to stay in place. For ships, the rule
## [code]movement[/code] decides.
var movement: FcMovement
## What controls an actor when the player does not, or [code]null[/code]. Ships have their AI
## instead.
var pilot: FcActorPilot
## Rules in its file, which replace those of its class and of the campaign.
var own_rules: Dictionary[String, Variant] = {}
## All its rules together, or [code]null[/code] if they are those of the campaign. See
## [method FcShipClasses.rules_of].
var rules: FcCampaignRules
## Names of the collision layers it is on. Empty for those of its class.
var collision_layer: Array[StringName] = []
## The same layers as bits, with those of its class. See [FcCollisionLayers].
var layer_bits := FcCollisionLayers.SHIPS
var mass := 0                       ## Mass in tons.
var length := 0                     ## Length in metres, for display.
## Length in the game in units, or 0 if its file does not say. See [method FcCampaignDb.length_of].
var play_size := 0
## Id of its class, or empty if its file names none. See [method FcShipClasses.of].
var ship_class: StringName
## How parts of its model move, by the name of the part.
var moves: Dictionary[StringName, Dictionary] = {}
var finish: StringName              ## Id of the finish of its hull. See [FcFinishRecord].
var shield := 0.0                   ## Shield points.
var shield_regen := 0.0             ## Shield points regained per tick.
var armor := 0.0                    ## Armor points.
var armor_regen := 0.0              ## Armor points regained per tick.
var strength := 0                   ## Combat strength, by which the AI judges its odds.
var mounts: Array[FcMount] = []     ## The weapons it comes with.
## Where its weapons stand, from its file or from markers in its model.
var slots: Array[FcSlot] = []
## Outline of its shield seen from above, as points right and forward of its middle in units. From
## its file or made from its model.
var outline := PackedVector2Array()
## If [code]true[/code], [member outline] was made from its model.
var outline_is_from_model := false
## Parts of the hull that turn toward the target and carry slots.
var rings: Array[FcSlot] = []
var weapon_looks: Array[FcWeaponLook] = [] ## How weapons look on it.
## Multiplies the drawn width of its beams. 0 for the value of its class.
var beam_width := 0.0
## How much wider several beams drawn as one get: their number to this power. Below 0 for the value
## of its class.
var beam_growth := -1.0
var shot_size := 0.0                ## Multiplies the drawn size of its shots and hits.
## Closest, usual and farthest zoom of the camera while the player controls it. Empty for those of
## [FcViewCamera].
var zoom: Array[float] = []
## Id of the ship or class that sets [member zoom]. The zoom a player chooses is kept for all ships
## with the same id.
var zoom_of: StringName
var shield_look := FcShieldLook.new() ## How its shield looks when it is hit.
var death_delay := 0.0              ## Ticks for which it breaks up before the final explosion.
var unfold_time := 0.0              ## Ticks its guns take to deploy before the first shot.
var break_up_explosion: StringName  ## Id of the small explosions while it breaks up.
var final_explosion: StringName     ## Id of its final explosion.
## Id of an entry of [code]ethers/[/code], to draw it as glowing gas.
var ether: StringName
## Id of an entry of [code]whirls/[/code], to draw it as pods that circle a seed.
var whirl: StringName
var look: StringName                ## Id of an entry of [code]looks/[/code] with its sprites.
var model := ""                     ## Path of its 3D model inside the campaign, or empty.


## Returns the slot size that suits a ship of this length in units.
static func size_for(length: float) -> FcActorRecord.SlotSize:
	return SlotSize.SMALL if length < 40.0 else SlotSize.MEDIUM if length < 100.0 else SlotSize.LARGE


## Returns how many of each weapon it comes with, by the id of the weapon.
func stock() -> Dictionary[StringName, int]:
	var counts: Dictionary[StringName, int] = {}
	for mount in mounts:
		counts[mount.weapon] = counts.get(mount.weapon, 0) + mount.count
	return counts


## Returns [code]true[/code] if it is organic, so that its wreck shows no decks.
func is_living() -> bool:
	return has(&"living")


## Returns the id of the faction whose looks it uses where its file sets none. Empty for actors.
func makers() -> StringName:
	return &""
