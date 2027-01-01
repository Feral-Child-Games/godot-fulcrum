class_name FcTumblingView
extends FcShipView
## Draws a ship that Godot's physics can turn around all axes: one with the movement [FcGodotRigid]
## and its [code]tumbles[/code] turned on.

var _stood: Basis                   ## Its last orientation in Godot's physics.
var _heading := NAN                 ## The heading that belongs to that orientation, in degrees.


## Returns [code]true[/code] if bodies with this movement can turn around all axes.
static func tumbles(movement: FcMovement) -> bool:
	return movement is FcGodotRigid and (movement as FcGodotRigid).tumbles


## Uses the orientation from Godot's physics. While the ship has no body there, before its first
## step and when it breaks up, it keeps the last one.
func place(any: FcActor, blend: float) -> void:
	var ship := any as FcShipState
	super(ship, blend)
	if ship.rigid:
		_stood = ship.rigid.drawn(blend) * Basis(Vector3.UP, PI)
		_heading = body.heading
	elif is_nan(_heading):
		_stood = Basis(Vector3.UP, -deg_to_rad(body.heading)) * FcGodotBody.askew(ship.id) * Basis(Vector3.UP, PI)
		_heading = body.heading
	basis = Basis(Vector3.UP, deg_to_rad(_heading - body.heading)) * _stood
