extends FcSpaceCamera
## A camera in the cockpit. It stands near the nose of the player's ship and turns with it.

const MIN_SIZE := 10.0

## Distance ahead of the middle of the ship, in ship lengths. It keeps the hull out of view.
var forward_offset := 0.56
var up_offset := 0.14               ## Height above the middle of the ship, in ship lengths.


func _init() -> void:
	super()
	fov = 64.0


func stand(_seconds: float, _is_new: bool) -> void:
	var orient := ship.basis
	if not orient.is_finite() or absf(orient.determinant()) < 1.0e-4:
		orient = Basis.IDENTITY
	else:
		orient = orient.orthonormalized()
	var origin := ship.origin if ship.origin.is_finite() else Vector3.ZERO
	var size := maxf(ship_length, MIN_SIZE)
	var at := origin + orient * Vector3(0.0, size * up_offset, -size * forward_offset)
	transform = Transform3D(orient, at)
	near = maxf(size * 0.04, 1.0)
	far = FAR_OUT * 1.5
