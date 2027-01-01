class_name FcChaseCamera
extends FcSpaceCamera
## A third-person camera that follows behind and slightly above the watched ship.

const MIN_SIZE := 10.0              ## Smallest ship length used for the distances, in units.

var back := 2.4                     ## Distance behind the ship, in ship lengths.
var up := 0.55                      ## Height above the ship, in ship lengths.
var look_ahead := 2.0               ## How far ahead of the nose the camera looks, in ship lengths.
var smooth := 10.0                  ## How fast it follows, per second. Higher is tighter.

var _placed := false
var _focus := Vector3.ZERO
var _orient := Quaternion.IDENTITY


## Follows behind and above the ship, and turns with it.
func stand(seconds: float, is_new: bool) -> void:
	var orient := ship.basis
	if not orient.is_finite() or absf(orient.determinant()) < 1.0e-4:
		orient = Basis.IDENTITY
	else:
		orient = orient.orthonormalized()
	var origin := ship.origin if ship.origin.is_finite() else Vector3.ZERO
	var target_q := orient.get_rotation_quaternion().normalized()
	var size := maxf(ship_length, MIN_SIZE)
	if is_new or not _placed or seconds <= 0.0:
		_focus = origin
		_orient = target_q
		_placed = true
	else:
		var dt := clampf(seconds, 0.0, 0.25)
		var rate := maxf(smooth, 0.01)
		var orient_blend := 1.0 - exp(-rate * dt)
		var focus_blend := 1.0 - exp(-rate * 1.6 * dt)
		_focus = _focus.lerp(origin, focus_blend)
		if _focus.distance_squared_to(origin) > size * size * 0.25:
			_focus = origin + (_focus - origin).normalized() * (size * 0.5)
		if _orient.dot(target_q) < 0.0:
			target_q = -target_q
		_orient = _orient.slerp(target_q, orient_blend).normalized()
	var cam_orient := Basis(_orient)
	var at := _focus + cam_orient * Vector3(0.0, size * up, size * back)
	var aim := origin - orient.z * (size * look_ahead)
	var forward := aim - at
	var ahead := forward.normalized() if forward.length_squared() > 1.0e-8 else -cam_orient.z
	var ref_up := cam_orient.y
	if absf(ahead.dot(ref_up)) > 0.995:
		ref_up = Vector3.BACK if absf(ahead.dot(Vector3.UP)) > 0.99 else Vector3.UP
	transform = Transform3D(Basis.looking_at(ahead, ref_up).orthonormalized(), at)
	near = maxf(size * 0.04, 1.0)
	far = FAR_OUT * 1.5
