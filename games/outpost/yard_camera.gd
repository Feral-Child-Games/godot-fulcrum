extends FcSpaceCamera
## A camera behind and above the player, on foot or in the tank.

const STANDS := Vector3(0.0, 25.0, 22.0)
const FOLLOWS := 5.0                ## How fast it follows, per second.

var _on := Vector3.ZERO


func stand(seconds: float, is_new: bool) -> void:
	_on = ship.origin if is_new else _on.lerp(ship.origin, 1.0 - exp(-FOLLOWS * seconds))
	look_at_from_position(_on + STANDS, _on)
