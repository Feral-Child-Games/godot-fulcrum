class_name FcFlatPlace
extends MeshInstance3D
## Draws a station or gate from sprites, facing the camera. Used for a stellar without a 3D model.

var _pictures: FcSpriteSet
var _paint: ShaderMaterial


func _init(pictures: FcSpriteSet, wide: float) -> void:
	_pictures = pictures
	var plane := PlaneMesh.new()
	plane.size = pictures.size * wide / pictures.size.x
	mesh = plane
	basis = FcViewCamera.facing(0.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_paint = ShaderMaterial.new()
	_paint.shader = preload("flat_place.gdshader")
	_paint.set_shader_parameter(&"sheet", pictures.textures[&"hull"])
	_paint.render_priority = -6
	material_override = _paint
	show_frame(0)


## Shows a frame of its animation.
func show_frame(number: int) -> void:
	_paint.set_shader_parameter(&"cell", _pictures.cell(&"hull", number))
