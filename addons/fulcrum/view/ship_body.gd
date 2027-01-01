@abstract class_name FcShipBody
extends Node3D
## Base class for what an actor is drawn with: [FcSolidBody] for a 3D model, [FcFlatBody] for
## sprites, [FcEtherBody] for a ship of light and [FcWhirlBody] for one with pods that circle a
## seed. [FcActorView] owns it and uses only the methods here. By default, a method for something
## that a kind of body does not have does nothing.

var model: FcHullModel
var heading := 0.0                  ## Heading as drawn, in degrees.
## How heavy the ship looks when it moves, from 0 for a fighter to 1 for a carrier.
var weight := 0.0
var is_mine := false                ## If [code]true[/code], the player controls it.


## How it is turning in the scene. The direction is the axis and the length the rate, in radians per
## second.
var tumble := Vector3.ZERO


## Leans the body and turns its turrets for this frame. [param turn] and [param push] are how hard
## the ship turns and accelerates, as shares of what it can do. [param climb] is in degrees.
@abstract func fly(ship: FcActor, turn: float, push: float, climb: float, stage: FcStage) -> void
@abstract func show_value(key: StringName, value: Variant) -> void
@abstract func cast(is_shadow: bool) -> void ## Turns its shadow on or off.
## Returns where a shot leaves the ship and shows that the weapon fires. [param place] is where the
## simulation fires it, relative to the center of the ship on the plane, and [param way] the heading
## of the shot in degrees.
@abstract func muzzle_of(mount: int, barrel: int, place: Vector2, way: float, now: float) -> FcMuzzle
## Returns a muzzle that fits a shot better than [param from]. A ring turns more slowly here than in
## the simulation, so another weapon of the same type on it can be closer to [param place]. A muzzle
## whose shot would cross the ring counts as farther away.
func nearest_mouth(from: FcMuzzle, _place: Vector2, _way: float) -> FcMuzzle: return from
## Returns a position on the hull, relative to the body. [param out] is the way from the middle (0)
## to the edge (1), and [param angle] the direction in radians.
@abstract func spot_at(out: float, angle: float) -> Vector3
## Returns the pieces it breaks into. A [param share] below 1 leaves some of them out.
@abstract func break_up(share: float) -> Array[FcWrecks.FcPart]


## Returns the parts that come off while the ship is still breaking up. [param done] is the share of
## that time that has passed.
func shed(_done: float, _now: float) -> Array[FcWrecks.FcPart]:
	return []


## Shows the weapons on its mounts.
func arm(_ship: FcActor, _shop: FcHullShop) -> void:
	pass


## Returns how the ship or its faction wants the weapon on a mount to look, or [code]null[/code].
func look_at_mount(_mount: int) -> FcWeaponLook:
	return null


## Marks mounts by their index, for example in an outfitter. An empty list removes the marks. With
## [param are_full] they have another color, for mounts that are in the way, and do not show where
## they fire.
func mark(_which: PackedInt32Array, _are_full: bool, _rules: FcCampaignRules) -> void:
	pass


## Returns the corners of the box around the weapon on a mount, in the scene.
func corners_of(_mount: int) -> PackedVector3Array:
	return []


## Sets how its surfaces reflect light, unless its model says so. Call it before [method arm] and
## [method give_moves].
func give_finish(_said: FcFinishRecord, _shop: FcHullShop) -> void:
	pass


## Prepares it for a camera a few metres away, such as in a port, and starts to load its more
## detailed model.
func come_close(_record: FcActorRecord, _shop: FcHullShop) -> void:
	pass


## Changes to the more detailed model once that is loaded. Call it every frame after
## [method come_close]. Returns [code]true[/code] in the frame in which the model changes.
func sharpen() -> bool:
	return false


## Adds the moving parts of its model. [param said] is the [code]moves[/code] of the campaign entry.
func give_moves(_said: Dictionary) -> void:
	pass


## Returns [code]true[/code] if the parts that come out in a fight are out. The shield then lies
## around them too.
func is_out() -> bool:
	return false


## Returns points that its moving parts can reach. See [method FcMovingParts.reaches].
func reaches(_step: float) -> PackedVector3Array:
	return PackedVector3Array()


## Updates its moving parts. Call it every frame. The arguments are those of
## [method FcMovingParts.live].
func move_parts(_doing: int, _flight: Vector3, _is_dead: bool, _now: float) -> void:
	pass


## Lets it rock from a hit at a position on the body. [param share] is the strength.
func knock(_where: Vector3, _share: float) -> void:
	pass


## Called when a weapon with the tag [code]glows[/code] fires.
func glow_from_firing() -> void:
	pass


## Returns [code]true[/code] for a metal hull, on which [FcActorView] draws lamps, flames, damage,
## smoke and a shield. Returns [code]false[/code] for a body that shows thrust and damage itself.
func is_built() -> bool:
	return true


## Shows a hit on a body for which [method is_built] is [code]false[/code]. Returns
## [code]false[/code] if the hit was added to one that is still shown.
func take_blow(_at: Vector3, _harm: float, _now: float) -> bool:
	return false


## Returns the effect that this body has instead of [param effect], or an empty name for none.
func effect_for(effect: StringName) -> StringName:
	return effect


## Returns the color of the light that it gives off, in linear space, for effects.
func own_colour() -> Color:
	return Color.WHITE


## Called when the ship takes off, leaves a bay or arrives by a jump.
func form(_by_jump: bool) -> void:
	pass


## Draws it after the ship is lost. [param _since] is the time since then, in seconds. Returns
## [code]true[/code] once nothing is left to draw.
func let_go(_since: float) -> bool:
	return true


## Draws only what is on one side of a plane, the opening of a gate. A plane without a normal draws
## all of it again. Returns [code]false[/code] if the body cannot do this.
func cut(_mouth: Plane) -> bool:
	return false


## Like [method fly], for a ship that flies in 3D. It does not lean, and its turrets also aim up and
## down.
func fly_in_space(ship: FcActor, stage: FcStage) -> void:
	fly(ship, 0.0, 0.0, 0.0, stage)


## Pulls the hull into a point on it, for an explosion that collapses. [param by] is how far it has
## been pulled, in units, and at [param reach] nothing is left. Below 0 nothing is pulled yet: the
## last light on the hull then runs toward the point, and is still that far from it.
func fold(_eye: Vector3, by: float, reach: float) -> void:
	scale = Vector3.ONE * maxf(1.0 - maxf(by, 0.0) / reach, 0.001)


## Sets the brightness of its lamps and windows. [param _number] shifts the time at which they
## blink.
func light(_bright: float, _number: int) -> void:
	pass


## Returns [code]false[/code] if its lamps are part of its pictures or shader. Then
## [method show_value] receives [code]power[/code] in every frame.
func has_own_lights() -> bool:
	return true


## Converts a heading on the plane, in degrees, to a bearing from the nose, in radians clockwise.
func bearing_of(way: float) -> float:
	return deg_to_rad(wrapf(way - heading, -180.0, 180.0))


## Converts an offset from the center of the ship on the plane to a position on the body at this
## height.
func on_body(place: Vector2, height: float) -> Vector3:
	var turned := place.rotated(-deg_to_rad(heading))
	return Vector3(-turned.x, height, -turned.y)
