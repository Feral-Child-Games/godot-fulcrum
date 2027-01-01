class_name FcHullLights
extends MeshInstance3D
## Draws the lamps of a hull as soft points of light, and its lit windows once they are smaller than
## a pixel. The shader does all the work in each frame. Call [method burn] only to turn them on or
## off.

const LIFT := 0.3                   ## Height of a point above its window, in units.
const REACH := 16.0                 ## How far beyond the hull a point can be seen, in units.

static var _paint: ShaderMaterial   ## The material of all lights.
static var _pixel := 1.0            ## Size of a pixel on the plane, in units.

var _state := Vector2(-1.0, 0.0)    ## Brightness (x) and number (y) from the last [method burn].


func _init(model: FcHullModel) -> void:
	if not model.lights:
		model.lights = _points_of(model)
	mesh = model.lights
	cast_shadow = SHADOW_CASTING_SETTING_OFF


## Sets the brightness, from 0 for off to 1. [param number] is the id of the ship, so that the lamps
## of ships do not blink together.
func burn(bright: float, number: int) -> void:
	var state := Vector2(bright, number)
	if state != _state:
		_state = state
		visible = bright > 0.0 and mesh.get_surface_count() > 0
		if visible:
			set_instance_shader_parameter(&"state", state)


## Sets the size of a pixel on the plane, in units, for all hulls.
static func look_at_scale(pixel: float) -> void:
	if pixel != _pixel:
		_pixel = pixel
		if _paint:
			_paint.set_shader_parameter(&"pixel", pixel)


## Returns the material of all lights.
static func _material() -> ShaderMaterial:
	if not _paint:
		_paint = FcViewMaterials.make(preload("shaders/hull_lights.gdshader"))
		_paint.render_priority = 3              # with the strokes
		_paint.set_shader_parameter(&"pixel", _pixel)
	return _paint


## Returns the lamps and windows of a model as a mesh with four vertices for each.
static func _points_of(model: FcHullModel) -> ArrayMesh:
	var places := PackedVector3Array()
	var corners := PackedVector2Array()
	var looks := PackedFloat32Array()           # color and width, negative for a lamp
	var order := PackedInt32Array()
	var add := func(place: Vector3, tone: Color, wide: float) -> void:
		for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			places.append(place)
			corners.append(corner)
			looks.append_array([tone.r, tone.g, tone.b, wide])
		for i: int in [0, 1, 2, 0, 2, 3]:
			order.append(places.size() - 4 + i)
	for i in model.windows.size():
		var window := model.windows[i]
		var tone := model.window_tones[i]
		add.call(Vector3(window.x, window.y + LIFT, window.z), tone / maxf(tone.get_luminance() * 1.6 + 0.2, 0.3), window.w)
	var lamps := {&"lamp_port": model.lamp_port, &"lamp_starboard": model.lamp_starboard, &"lamp_stern": model.lamp_stern}
	for lamp: StringName in lamps:
		if (lamps[lamp] as Vector3).is_finite():
			add.call(lamps[lamp], FcStage.linear(FcViewLook.colour(lamp)), -clampf(model.size.z * 0.028, 2.2, 5.0))
	var made := ArrayMesh.new()
	if places:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = places
		arrays[Mesh.ARRAY_TEX_UV] = corners
		arrays[Mesh.ARRAY_CUSTOM0] = looks
		arrays[Mesh.ARRAY_INDEX] = order
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		made.custom_aabb = made.get_aabb().grow(REACH)
		made.surface_set_material(0, _material())
	return made
