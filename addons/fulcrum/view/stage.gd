class_name FcStage
extends RefCounted
## What everything that is drawn shares in a frame: the camera, lights, effects and time. A guest
## layer receives it in [method FcGuestLayer.sync_stage].
##
## The static functions convert positions on the plane to the 3D scene, where Y is up:
## [codeblock]
## ring.position = FcStage.at(player.position)
## [/codeblock]

const TICKS := FcCampaignRules.TICKS_PER_SECOND ## Ticks in one second.
## Value of [member grain] in a level, where one unit is one metre.
const METRES := 0.15
## Size on the screen, in pixels, below which details are left out of a model that has simpler
## versions.
const DOT := 1.6

var settings: FcViewSettings        ## The graphics settings.
var shop: FcHullShop                ## The models and pictures of the campaign.
var camera: FcViewCamera            ## The camera.
## Draws bolts, beams and lamps. They have to be added in every frame.
var strokes: FcStrokes
var lights: FcEventLights           ## Lights of short events such as explosions.
var effects: FcEffects              ## Plays effects such as explosions.
var places: FcScenery               ## The planets, stations and asteroids as drawn.
## The latest hits on each ship, for the shaders of hulls and shields.
var blows := FcBlowTable.new()
var views: Dictionary[int, FcActorView] = {} ## All ships and actors as drawn, by their id.
var world: FcWorldState             ## The world that is drawn.
## Id of the planet the player wants to land on, or empty. See [member FcWorldView.bound_for].
var bound_for: StringName
## Seconds drawn since the visit began. It stands still while the game is paused.
var now := 0.0
var seconds := 0.0                  ## Seconds since the last frame, or 0 while the game is paused.
## How far the frame lies between the last two steps, from 0 to 1.
var blend := 1.0
var pixel := 1.0                    ## Size of a pixel of the 3D picture on the plane, in units.


## Point toward which [method raised] moves objects: the position of the camera, or a point far
## above the plane with an [FcSpaceCamera].
static var eye := Vector3(0.0, 1000.0, 500.0)
## Multiplies the sizes of effects, which are chosen for ships about 40 units long. 1, or
## [constant METRES] in a level.
static var grain := 1.0


## Returns the position in the scene of a point on the plane, or [param height] units above it.
static func at(place: Vector2, height := 0.0) -> Vector3:
	return Vector3(place.x, height, place.y)


## Returns the point that is [param lift] units closer to the camera than a point on the plane, but
## at the same position on the screen. Ships that pass each other are drawn at different heights in
## this way.
static func raised(place: Vector2, lift: float) -> Vector3:
	var ground := Vector3(place.x, 0.0, place.y)
	return ground + (eye - ground).normalized() * lift


## Reverses [method raised]: returns the point on the plane that is seen at the same position on the
## screen as [param where] (x, z), and how far [param where] is raised above it (y).
static func grounded(where: Vector3) -> Vector3:
	var ground := eye + (where - eye) * (eye.y / maxf(eye.y - where.y, 1.0))
	return Vector3(ground.x, (where - ground).length() * signf(where.y), ground.z)


## Returns the velocity of a body on the plane, in units per second.
static func speed(body: FcBody) -> Vector3:
	return Vector3(body.velocity.x, 0.0, body.velocity.y) * TICKS


## Returns a color in linear space, as shaders and lights need it.
static func linear(colour: Color) -> Color:
	return colour.srgb_to_linear()
