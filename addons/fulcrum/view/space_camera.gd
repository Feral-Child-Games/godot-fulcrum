class_name FcSpaceCamera
extends FcViewCamera
## Base class for cameras that can stand anywhere, such as a chase camera or a cockpit.
##
## Override [method stand] to place it, and pass the camera to [method FcWorldView.use_camera].

const FAR_OUT := 20000.0            ## Length of a line of sight that never meets the plane.
const FAR_UP := 1.0e6               ## Height of the point returned by [method eye].
const SEES := 900.0                 ## Radius around the watched point that counts as visible, in units.

## Transform of the watched ship as drawn in this frame, with its nose toward -Z and up as Y. Keeps
## the last value when the ship is gone.
var ship := Transform3D.IDENTITY
var ship_length := 40.0             ## Length of the watched ship in units. Keeps the last value when the ship is gone.


func _init() -> void:
	super()
	fov = 56.0
	near = 1.0
	far = FAR_OUT * 1.5


## Called every frame. Set the transform of the camera here. [param _is_new] is [code]true[/code] when
## there is no earlier position to move from smoothly.
func stand(_seconds: float, _is_new: bool) -> void:
	pass


## Called by the view every frame. Override [method stand] instead.
func look_at_point(where: Vector2, seconds: float) -> void:
	var is_new := seconds <= 0.0 or centre.distance_to(where) > SEES
	centre = where
	var world_view := get_parent() as FcWorldView
	ship = world_view.followed(ship)
	ship_length = world_view.followed_length(ship_length)
	stand(seconds, is_new)
	var sway := shaken(seconds)
	position += (basis.x * sway.x + basis.y * sway.y) * distance() / SCREEN_HEIGHT


## Returns the point toward which objects are raised above the plane. It lies far above, so that they
## stay directly over their position whatever way the camera looks.
func eye() -> Vector3:
	return Vector3(centre.x, FAR_UP, centre.y)


## Returns how far something at this height is drawn from its position on the plane: not at all.
func beneath(_height: float) -> Vector2:
	return Vector2.ZERO


## Returns the distance to the watched ship.
func distance() -> float:
	return maxf(position.distance_to(ship.origin), near)


## Returns the size of a screen pixel at the distance of the watched ship, in units.
func pixel() -> float:
	var view := get_viewport()
	return 2.0 * distance() * tan(deg_to_rad(fov * 0.5)) / (view.get_visible_rect().size.y * view.scaling_3d_scale)


## Returns how far from the watched point objects are drawn, in units.
func reach() -> Vector2:
	return Vector2(SEES * get_viewport().get_visible_rect().size.aspect(), SEES) * SPARE


## Returns the screen position of a point on the plane.
func to_screen(where: Vector2) -> Vector2:
	return on_screen(Vector3(where.x, 0.0, where.y))


## Returns the screen position of a point in space. Points behind the camera end up far off screen, on
## the side to turn to.
func on_screen(where: Vector3) -> Vector2:
	if not is_position_behind(where):
		return unproject_position(where)
	var screen := get_viewport().get_visible_rect().size
	var off := (where - position) * basis
	var way := Vector2(off.x, -off.y)
	return screen * 0.5 + (way.normalized() if way else Vector2.DOWN) * screen.length() * 2.0


## Returns the point on the plane under a screen position.
func to_world(screen: Vector2) -> Vector2:
	var from := project_ray_origin(screen)
	var along := project_ray_normal(screen)
	var out := -from.y / along.y if absf(along.y) > 0.0001 else INF
	var hit := from + along * (out if out > 0.0 and out < FAR_OUT else FAR_OUT)
	return Vector2(hit.x, hit.z)
