class_name FcPlaceGuns
extends RefCounted
## The turrets on a station, or on a model around a planet. They turn and fire like the turrets of a
## ship. The simulation fires the weapon of a stellar from its middle; this picks a turret that
## shows the shot.

const REST := 0.25                  ## Seconds before a turret that has fired is picked again.

var _guns: Array[FcTurret] = []
var _fired: Dictionary[FcTurret, float] = {}
var _shots := 0
var _prey := -1                     ## Id of the ship they point at, or -1.


## Creates the turrets of [param model] as children of [param node]. Returns [code]null[/code] if it
## has none.
static func on(node: Node3D, model: FcHullModel) -> FcPlaceGuns:
	var made := FcPlaceGuns.new()
	for slot in model.slots:
		if model.parts.has(slot.part):
			var gun := FcTurret.new(slot, model.parts[slot.part], model.mouths[slot.part], slot.arc)
			gun.set_instance_shader_parameter(&"paint", Color.WHITE)
			node.add_child(gun)
			made._guns.append(gun)
	return made if made._guns else null


## Turns the turrets toward [param prey], or lets them rest if it is [code]null[/code]. Call it
## every frame.
func live(prey: FcShipState, stage: FcStage) -> void:
	var is_new := prey != null and prey.id != _prey
	_prey = prey.id if prey else -1
	for gun in _guns:
		var bearing := _bearing(gun, prey.drawn_position(stage.blend)) if prey else NAN
		if is_new:
			gun.aim(bearing)
		gun.follow(bearing, stage.now, stage.seconds)


## Returns the bearing from a turret to a point on the plane, in radians clockwise from the front of
## its model. It allows for the height of the turret, so that the barrels point at the target on the
## screen.
static func _bearing(gun: FcTurret, to: Vector2) -> float:
	var from := FcStage.grounded(gun.global_position)
	var stands: Basis = (gun.get_parent() as Node3D).global_basis.orthonormalized()
	var way := stands.inverse() * stands.y.cross(FcViewCamera.AWAY.cross(Vector3(to.x - from.x, 0.0, to.y - from.z)))
	return atan2(-way.x, way.z)


## Fires a turret at a point on the plane and returns the position of its muzzle in the scene. It
## picks the one closest to the target that can turn there and has not fired just now.
func fire(to: Vector2, now: float) -> Vector3:
	var middle := FcStage.grounded((_guns[0].get_parent() as Node3D).global_position)
	var ahead := (to - Vector2(middle.x, middle.z)).normalized()
	var best := _guns[0]
	var most := -INF
	for gun in _guns:
		var off := rad_to_deg(absf(angle_difference(deg_to_rad(gun.slot.facing), _bearing(gun, to))))
		var seen := FcStage.grounded(gun.global_position)
		var worth := seen.x * ahead.x + seen.z * ahead.y - 10000.0 * float(off > gun.slot.arc) \
				- 1000.0 * float(now - _fired.get(gun, -10.0) < REST)
		if worth > most:
			most = worth
			best = gun
	_fired[best] = now
	_shots += 1
	best.fire(_bearing(best, to), now)
	return best.global_transform * best.mouths[_shots % best.mouths.size()]
