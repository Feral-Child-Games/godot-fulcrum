class_name FcBlackHole
extends MeshInstance3D
## Draws a wormhole that has no model: a hole that bends the light around it, with a disk of glowing
## gas. Its colors and proportions are in [code]wormhole[/code] in [code]look.json[/code].

## Half the side of the square it is drawn on, in radii of the hole. The shader has the same number.
const WIDE := 11.0
const DISK := 9.6                   ## Radius of the disk, in radii of the hole.
## Radius within which arcs of its own light lie, in radii of the hole. Light from behind is bent
## into a ring there.
const HALO := 5.5
const REACH := HALO * 3.0           ## Radius within which the background looks bent, in radii of the hole.
const STIRS := 0.15                 ## Share by which the bending gets stronger and weaker over time.

var _paint: ShaderMaterial
var _wide := 100.0                  ## Its width in the campaign, in units.
var _hole := 9.0                    ## Radius of the hole in units.
var _bends := 1.0
var _glow := Color.WHITE
var _stir := FastNoiseLite.new()


## Creates it. [param wide] is its width in units, that of the bright part of the disk.
func _init(wide: float, level: FcViewSettings.Level) -> void:
	var look := FcViewLook.section("wormhole")
	_wide = wide
	_stir.frequency = 0.12          # a second
	var square := QuadMesh.new()
	square.size = Vector2(2, 2)
	mesh = square
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -wide * WIDE, Vector3.ONE * wide * WIDE * 2.0)
	var tilt := deg_to_rad(look["tilt"])
	var axis := Vector3(0.0, cos(tilt), sin(tilt)).rotated(Vector3.BACK, deg_to_rad(look["roll"]))
	_glow = FcStage.linear(Color(look["cool"]))
	_paint = FcViewMaterials.make(preload("shaders/black_hole.gdshader"))
	_paint.set_shader_parameter(&"noise", FcViewMaterials.noise())
	_hole = wide * float(look["size"]) * 0.5 / DISK
	_bends = look["bends"]
	_paint.set_shader_parameter(&"hole", _hole)
	_paint.set_shader_parameter(&"axis", axis)
	_paint.set_shader_parameter(&"hot", Color(look["hot"]))
	_paint.set_shader_parameter(&"cool", Color(look["cool"]))
	_paint.set_shader_parameter(&"bright", look["bright"])
	_paint.set_shader_parameter(&"beams", look["beams"])
	_paint.set_shader_parameter(&"fine", level == FcViewSettings.Level.HIGH)
	_paint.render_priority = -6
	material_override = _paint


## Draws it for this frame.
func draw(stage: FcStage) -> void:
	stage.lights.glow(global_position, _wide * 1.8, 0.10, _glow)
	# The strength changes slowly and never repeats.
	var bends := _bends * (1.0 + STIRS * clampf(_stir.get_noise_1d(stage.now + global_position.x) * 2.0, -1.0, 1.0))
	_paint.set_shader_parameter(&"bends", bends)
	if stage.camera.is_position_in_frustum(global_position) or global_position.distance_to(Vector3(stage.camera.centre.x, 0.0, stage.camera.centre.y)) < stage.camera.reach().length() + REACH * _hole:
		stage.effects.bend_round(global_position, REACH * _hole, HALO * _hole, bends)
