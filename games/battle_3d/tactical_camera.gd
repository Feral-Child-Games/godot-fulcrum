extends FcSpaceCamera
## A camera that circles the fight from above, for an overview.

var orbit_radius := 440.0
var orbit_height := 220.0
var orbit_speed := 0.14             ## Speed at which it circles, in radians per second.
var smooth := 4.5

var _placed := false
var _focus := Vector3.ZERO
var _angle := 0.65


func _init() -> void:
	super()
	fov = 52.0


func stand(seconds: float, is_new: bool) -> void:
	var origin := ship.origin if ship.origin.is_finite() else Vector3.ZERO
	var ahead := -ship.basis.z if ship.basis.is_finite() else Vector3.FORWARD
	var target_focus := origin + ahead * 240.0
	if is_new or not _placed or seconds <= 0.0:
		_focus = target_focus
		_placed = true
	else:
		var dt := clampf(seconds, 0.0, 0.25)
		_angle = wrapf(_angle + orbit_speed * dt, -PI, PI)
		_focus = _focus.lerp(target_focus, 1.0 - exp(-smooth * dt))
	var offset := Vector3(sin(_angle) * orbit_radius, orbit_height, cos(_angle) * orbit_radius)
	var at := _focus + offset
	transform = Transform3D(Basis.looking_at((_focus - at).normalized(), Vector3.UP).orthonormalized(), at)
	near = 2.0
	far = FAR_OUT * 1.5
