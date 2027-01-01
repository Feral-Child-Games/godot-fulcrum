class_name FcActor
extends FcBody
## Anything that aims, fires and can be destroyed: a ship, a turret, a creature, a tank.
##
## [FcShipState] extends it for ships. Get an actor by its id from [method FcWorldState.actor].


## All mounts of one weapon on an actor.
class FcBank:
	var weapon: FcWeaponRecord      ## The weapon.
	var count := 0                  ## How many mounts there are.
	var rounds := 0                 ## Rounds left, or fighters in a bay.
	var wait := 0.0                 ## Ticks until it can fire again.
	var volleys := 0                ## Shots fired in the current burst.
	var next_exit := 0              ## Counts its shots, so that its mounts and barrels take turns.
	var guests: Array[FcShipState] = []       ## Other ships in a bay, besides the fighters counted in [member rounds].
	var mounts: PackedInt32Array    ## Indices of its places in [member FcActor.mounts]. Empty if the hull has no slots.
	var spare: PackedInt32Array     ## Other places it can fire from if none of its own can turn to the target.

	## Returns the number of ships in the bay.
	func aboard() -> int:
		return rounds + guests.size()


var record: FcActorRecord           ## Its entry in the campaign.
## The rules that apply to it: those of the campaign, with the changes made by its class and its own
## entry.
var rules: FcCampaignRules
var rank := 0                       ## Rank of its class, 1 for the smallest. 0 if the campaign has no classes.
var name := ""                      ## Name shown to the player.
var faction: StringName             ## Id of the faction it fights for.
var is_player := false              ## If [code]true[/code], the player controls it.
var garrison_of: StringName         ## Id of the stellar it defends, or empty.
var leader := -1                    ## Id of the actor it follows, or -1.
var group := -1                     ## Id of the leader at the top of its group. Its own id if it has no leader.
var player_side := false            ## If [code]true[/code], it is the player or belongs to the player's group.
var cannot_be_hurt := false         ## If [code]true[/code], hits do no damage to it.
## If [code]true[/code], its shots and beams and those of the player's group pass through each
## other.
var spares_player := false
## If [code]true[/code], shots of the player's group pass through it. Set by the tags of its
## faction.
var lets_player_pass := false
## Memory of its AI: an [FcBrain] for a ship, and whatever the [FcActorPilot] stores here for other
## actors.
var brain: RefCounted
var notes: RefCounted               ## For your game to use. The framework does not read it.

# Control and movement
var intent := FcIntent.new()        ## What its pilot wants it to do. Your controls or an AI fill it in; the simulation carries it out.
var target := -1                    ## Id of the actor it aims at, or -1.
var space: FcInSpace                  ## Height and orientation in 3D, or [code]null[/code] if it stays on the plane.
var top_speed := 0.0                ## Top speed in units per tick. A second has 30 ticks.
var thrust := 0.0                   ## Speed gained per tick at full thrust.
var turn_rate := 0.0                ## Highest turn rate, in degrees per tick.
## Ticks to reach the highest turn rate, and to stop turning. With 0 it turns at once.
var turn_time := 0.0
var spin := 0.0                     ## Current turn rate, in degrees per tick. Positive is clockwise.
var blown_to := 0.0                 ## Speed up to which a push can accelerate it, in units per tick.

# Shield and armor
var max_shield := 0.0               ## Full shield.
var max_armor := 0.0                ## Full armor.
var shield_regen := 0.0             ## Shield regained per tick.
var armor_regen := 0.0              ## Armor regained per tick.
var shield_type := FcShieldLook.Type.NONE     ## Look of its shield. A ship has the best one among its outfits.
var shield := 0.0                   ## Shield left.
var armor := 0.0                    ## Armor left. At 0 it breaks up.
## If [code]true[/code], it cannot move or fire. See [member FcCampaignRules.disable_below].
var disabled := false
## If [code]true[/code], a weapon that cannot destroy it has left it with 1 armor. It stays disabled
## until its armor is repaired.
var crippled := false
var hit_by := -1                    ## Id of the actor that damaged it last, or -1.
var dying := 0.0                    ## Ticks until it explodes, once its armor is gone. 0 before that.
var gone := false                   ## If [code]true[/code], it is removed from the world at the end of the step.
## If [code]true[/code], others cannot see it, unless they can see through its cloak.
var hidden := false

# Weapons
var banks: Array[FcBank] = []       ## Its weapons, one entry for all mounts of the same weapon.
## The places of its weapons on the hull. Replaced by new ones when its equipment changes.
var mounts: Array[FcShipMount] = []
var guards: Array[FcBank] = []        ## Its point defense weapons, which fire by themselves.
## Ticks that its folding guns have been unfolding, up to [member FcActorRecord.unfold_time].
var guns_out := 0.0
var guns_idle := 0.0                ## Ticks since a trigger was last held. Folding guns fold in after a while.
var guard_wait := 0.0               ## Ticks until its point defense looks for a target again.
## Ticks until its AI can pull a trigger again, with the rule [member FcCampaignRules.whole_turns].
var trigger_wait := 0.0
## Number of its shots in flight by weapon id, for weapons that allow one at a time.
var in_flight: Dictionary[StringName, int] = {}
var look: FcWorldRecords.FcLook     ## Its sprites, for a game that draws it flat, or [code]null[/code].
var grown := 1.0                    ## Length of the hull divided by that of its sprite.

# Shape: a line along the hull with this much around it. Small ones are round
var width := 32.0                   ## Length of the hull in units.
## Half the length of the line in the middle of its shape for hits. 0 if the shape is a circle.
var spine := 0.0
var girth := 16.0                   ## Half the width of its shape for hits.
var reach := 16.0                   ## Radius of a circle around it that contains the whole shape.
var axis := Vector2.ZERO            ## The line of its shape in this step, from the middle to the front end.
## Outline of its shield, relative to its middle with the nose up. Used for hits instead of the
## shape, if the rule [member FcCampaignRules.own_outlines] is on.
var edge := PackedVector2Array()
var edge_box := Rect2()             ## Bounds of [member edge].
## Size, up to 100. Turret shots from a larger ship sometimes pass through a smaller one, unless it
## is disabled.
var size_rating := 100
var danger := 0.0                   ## Squared distance beyond which no shot can hit it in this step.
var mark := 0                       ## Number of the last beam search that found it.


## Sets its rules, size and shape from its record.
func take_shape(campaign: FcCampaignDb) -> void:
	rules = FcShipClasses.rules_of(campaign, record)
	look = campaign.find(FcRecord.SPRITE, record.look)
	var pictured := maxf(look.frame_size.x, look.frame_size.y) if look else 0.0
	width = campaign.length_of(record)
	grown = width / pictured if pictured > 0.0 else 1.0
	rank = FcShipClasses.rank(campaign, record)
	# A picture has room for the hull at every heading, so the hull is a little smaller.
	if width <= 32.0:
		spine = 0.0
		girth = width * 0.5
	else:
		spine = width * 0.23
		girth = width * 0.22
	reach = spine + girth
	edge.clear()
	if campaign.rules.own_outlines:
		reach = 0.0 if record.outline else reach
		for at in record.outline:
			edge.append(Vector2(at.x, -at.y))
			reach = maxf(reach, at.length())
			edge_box = Rect2(edge[0], Vector2.ZERO) if edge.size() == 1 else edge_box.expand(edge[-1])


## Returns the armor below which it is disabled.
func disable_line() -> float:
	return max_armor * (rules.tough_disable_below if record.has(&"tough") else rules.disable_below)


## Returns [code]true[/code] if nothing can affect it and it can affect nothing: it is gone or, for
## a ship, inside a gate.
func is_away() -> bool:
	return gone


## Returns [code]true[/code] if hits still affect it.
func can_be_struck() -> bool:
	return dying <= 0.0 and not is_away()


## Returns [code]true[/code] if it can act, for example fire.
func is_able() -> bool:
	return not gone and not disabled and dying <= 0.0


## Returns a word for what keeps it from firing this weapon, such as [code]cloaked[/code], or an
## empty name. Ammunition and reloading are not checked here.
func holds_fire(_weapon: FcWeaponRecord) -> StringName:
	return &""


## Returns [code]true[/code] if its jamming keeps this homing shot from following it.
func confuses(_shot: FcShotState) -> bool:
	return false


## Returns [code]true[/code] if others can collide with it.
func is_in_the_way() -> bool:
	return dying <= 0.0


## Called when it is hit, after the damage was applied. Override it to add effects.
func struck(_hit: FcImpact, _is_direct: bool) -> void:
	pass


## Pushes it in the direction [param way]. A negative [param push] pulls it back.
func blown(way: Vector2, push: float) -> void:
	rules.physics.blow_actor(self, way, push)


## Pushes it back by the recoil of its own gun.
func kicked(push: float) -> void:
	blown(-direction(heading), push)
