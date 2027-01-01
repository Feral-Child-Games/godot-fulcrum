class_name FcViewSettings
extends RefCounted
## How much work the view gives the graphics card, and how strongly it shakes and flashes. Get one
## with [method of], change it if needed, and pass it to [method FcWorldView.apply_settings].

enum Level { LOW, MEDIUM, HIGH }

const SAMPLES := "rendering/anti_aliasing/quality/msaa_3d" ## Name of the project setting for antialiasing.

var level := Level.HIGH
var shake := 1.0                    ## How strongly the camera shakes, 0 to 1.
var flash := 1.0                    ## Strength of flashes of light, 0.3 to 1.

var lines := 1440                   ## Largest height of the 3D picture, in pixels.
var shadow_size := 4096             ## Size of the shadow map, in pixels.
var shadow_softness := RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
var msaa := Viewport.MSAA_4X        ## Antialiasing.
var hull_occlusion := true          ## If [code]true[/code], ambient occlusion is used.
var event_lights := 32              ## Largest number of lights from explosions and other events at once.
var sky_size := 2048                ## Width of the texture of the sky, in pixels.
var planet_size := 1280             ## Width of each of the six faces of a planet's texture, in pixels.
var pieces := 90                    ## Largest number of pieces of wreckage at once.
var particles := 16384              ## Largest number of sparks and similar particles at once.
var particle_share := 1.0           ## Share of the particles of each effect that is drawn.
var blast_steps := 22               ## Number of samples along a line of sight through an explosion.

static var _told: Array = []


## Returns the level with this name: [code]low[/code], [code]medium[/code] or [code]high[/code]. For
## any other name, returns one that suits the graphics card.
static func level_called(name: String) -> FcViewSettings.Level:
	return {"low": FcViewSettings.Level.LOW, "medium": FcViewSettings.Level.MEDIUM, "high": FcViewSettings.Level.HIGH}.get(name,
			FcViewSettings.Level.MEDIUM if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU else Level.HIGH)


## Passes the settings for shadows to Godot, which then compiles all its shaders again. Does nothing
## if they have not changed. Returns [code]true[/code] if they have.
func tell_engine() -> bool:
	if _told == [shadow_size, shadow_softness] or DisplayServer.get_name() == "headless":
		return false
	_told = [shadow_size, shadow_softness]
	FcRehearsal.while_none_is_made(func() -> void:
		RenderingServer.directional_shadow_atlas_set_size(shadow_size, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(shadow_softness)
		RenderingServer.positional_soft_shadow_filter_set_quality(shadow_softness))
	return true


## Lets the next [method tell_engine] return [code]true[/code] even if nothing has changed.
static func tell_again() -> void:
	_told = []


## Returns the settings for a level.
static func of(chosen: FcViewSettings.Level) -> FcViewSettings:
	var s := FcViewSettings.new()
	s.level = chosen
	if chosen == Level.HIGH:
		return s
	s.lines = 1080
	s.msaa = Viewport.MSAA_2X
	s.event_lights = 16
	s.shadow_size = 2048
	s.sky_size = 1536
	s.planet_size = 864
	s.shadow_softness = RenderingServer.SHADOW_QUALITY_SOFT_LOW
	s.pieces = 50
	s.particles = 8192
	s.particle_share = 0.6
	s.blast_steps = 14
	if chosen == Level.MEDIUM:
		return s
	s.lines = 900
	s.msaa = Viewport.MSAA_DISABLED
	s.hull_occlusion = false
	s.event_lights = 6
	s.shadow_size = 1024
	s.sky_size = 1024
	s.planet_size = 432
	s.shadow_softness = RenderingServer.SHADOW_QUALITY_HARD
	s.pieces = 24
	s.particles = 2048
	s.particle_share = 0.3
	s.blast_steps = 8
	return s
