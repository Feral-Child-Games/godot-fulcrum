class_name FcViewCamera
extends Camera3D
## The camera of an [FcWorldView]. It looks down on a point of the plane at a fixed angle, from the
## south.
##
## One unit of the simulation is one unit of the 3D scene. Get it from [member FcWorldView.camera],
## for example to turn a mouse position into a place on the plane. The view moves it every frame; to
## change how close it is, set [member FcWorldView.zoom]. For a camera that you place yourself, see
## [FcSpaceCamera].

const TILT := 62.0                  ## Angle in degrees at which it looks down on the plane.
const AWAY := Vector3(0.0, -0.88294759, -0.46947156) ## Direction in which it looks.
## Height of the screen, in pixels, on which a unit is one pixel at zoom 1.
const SCREEN_HEIGHT := 1080.0
const DEFAULT_ZOOM := 3.2           ## Zoom for a ship whose class sets none.
const ZOOM_MIN := 0.6               ## Smallest zoom, if the class of the ship sets none.
const ZOOM_MAX := 5.0               ## Largest zoom, if the class of the ship sets none.
const AT_ONCE := 10.0               ## Value of [member pace] when the player changes the zoom.
## Value of [member pace] when the player gets a ship of another class.
const UNHURRIED := 2.2
## Largest distance by which it shakes, in pixels of a screen that is 1080 pixels high.
const SHAKE_PIXELS := 14.0
## Factor by which [method reach] is larger than what is visible.
const SPARE := 1.2
const SHAKE_FADE := 4.0             ## How much shaking fades per second.

## The zoom it moves to. Set [member FcWorldView.zoom] instead, which stays in range.
var wanted_zoom := DEFAULT_ZOOM
## Zoom at this moment. At 1 a unit is one pixel on a screen 1080 pixels high, at 2 it is two.
var zoom := DEFAULT_ZOOM
var pace := AT_ONCE                 ## How fast it moves to [member wanted_zoom], per second.
var shake_scale := 1.0              ## Multiplies how much it shakes. 0 for never.
## If [code]false[/code], the explosion of the player's own actor is not drawn. Meant for first
## person, where it would fill the whole screen.
var shows_own_explosion := true
var centre := Vector2.ZERO          ## The point on the plane it looks at.
## Moves it closer to the plane without a change of zoom, as a share of its distance. Used while
## landing.
var lean := 0.0

var _shake := 0.0
var _shake_time := 0.0


func _init() -> void:
	fov = 24.0
	keep_aspect = Camera3D.KEEP_HEIGHT


## Shakes it. [param strength] is from 0 to 1. Kicks do not add up: the strongest one counts.
func kick(strength: float) -> void:
	_shake = minf(maxf(_shake, strength), 1.0)


## Returns its distance from [member centre] at the current zoom, in units.
func distance() -> float:
	return SCREEN_HEIGHT / zoom * 0.5 / tan(deg_to_rad(fov * 0.5))


## Returns the size of a pixel of the 3D picture on the plane, in units.
func pixel() -> float:
	var view := get_viewport()
	return SCREEN_HEIGHT / zoom / (view.get_visible_rect().size.y * view.scaling_3d_scale)


## Returns half the width and height of the visible part of the plane in units, and a fifth more.
func reach() -> Vector2:
	var half := SCREEN_HEIGHT / zoom * 0.5
	var view := get_viewport().get_visible_rect().size
	return Vector2(half * view.x / view.y, half / sin(deg_to_rad(TILT))) * SPARE


## Moves it to look at a point on the plane. Called by the view every frame. [param seconds] is the
## time since the last frame.
func look_at_point(where: Vector2, seconds: float) -> void:
	centre = where
	zoom *= pow(wanted_zoom / zoom, 1.0 - exp(-pace * seconds))
	var sway := shaken(seconds) / zoom
	var angle := deg_to_rad(TILT)
	var away := distance() * (1.0 - lean)
	rotation = Vector3(-angle, 0.0, 0.0)
	position = Vector3(where.x + sway.x, 0.0, where.y + sway.y) \
			+ Vector3(0.0, sin(angle), cos(angle)) * away
	near = away * 0.45
	far = away * 1.8 + 6000.0        # what circles a planet is far below


## Returns the point toward which the view raises what flies above the plane.
func eye() -> Vector3:
	return position


## Returns how far from its position on the plane something at this height appears, in units.
func beneath(height: float) -> Vector2:
	return Vector2(0.0, -height / tan(deg_to_rad(TILT)))


## Lets the shaking go on for this time and returns the offset, in pixels of a screen 1080 pixels
## high.
func shaken(seconds: float) -> Vector2:
	_shake = maxf(_shake - SHAKE_FADE * seconds, 0.0)
	_shake_time += seconds
	return Vector2(sin(_shake_time * 71.0), sin(_shake_time * 89.0 + 1.3)) * (_shake * _shake * shake_scale * SHAKE_PIXELS)


## Returns a basis that tilts a flat object on the plane so that it faces the camera. [param turn]
## is its rotation in radians.
static func facing(turn: float) -> Basis:
	return Basis(Vector3.RIGHT, deg_to_rad(90.0 - TILT)) * Basis(Vector3.UP, turn)


## Returns the screen position of a point on the plane.
func to_screen(where: Vector2) -> Vector2:
	return unproject_position(Vector3(where.x, 0.0, where.y))


## Returns the point on the plane under a screen position.
func to_world(screen: Vector2) -> Vector2:
	var from := project_ray_origin(screen)
	var along := project_ray_normal(screen)
	var hit := from - along * (from.y / along.y)
	return Vector2(hit.x, hit.z)
