class_name FcMuzzle
extends RefCounted
## The point on a ship where a shot appears: the muzzle of a weapon on it, or a place on the hull.
## [method FcShipBody.muzzle_of] returns it.

var body: FcShipBody                ## The ship.
var turret: FcTurret                ## The weapon, or [code]null[/code] for a place on the hull.
## Position on [member turret], or on [member body] if there is no weapon.
var at := Vector3.ZERO


## Creates a muzzle. [param where] is a position on [param weapon], or on [param ship] without one.
static func on(ship: FcShipBody, where: Vector3, weapon: FcTurret = null) -> FcMuzzle:
	var made := FcMuzzle.new()
	made.body = ship
	made.turret = weapon
	made.at = where
	return made


## Returns its position in the scene, as last drawn.
func tip() -> Vector3:
	return turret.global_transform * at if turret else body.global_transform * at


## Keeps the weapon pointed along [param heading], in degrees on the plane, while its beam fires.
## Does nothing without a weapon.
func hold(heading: float) -> void:
	if is_instance_valid(turret):
		turret.aim(body.bearing_of(heading))
