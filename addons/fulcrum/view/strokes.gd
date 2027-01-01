class_name FcStrokes
extends MultiMeshInstance3D
## Draws bolts, beams, lamps and other bright shapes that must be exactly where a moving object is.
## All of them are drawn in one draw call and are added again in every frame: call [method begin],
## then [method add] for each, then [method finish].
##
## Guest layers add their shapes to [member FcStage.strokes] in [method FcGuestLayer.sync_stage].

## The shapes that [code]strokes.gdshader[/code] draws.
enum Shape { BOLT, BEAM, LAMP = 3, ARC, WAKE, SCAR, PULSE, STREAM, WEAVE, LANCE, TETHER, FLAME, PLUME, SHAFT }

const FLOATS := 16                  ## Number of floats for each shape in the buffer.

var _data := PackedFloat32Array()
var _count := 0


func _init(shader: Shader = preload("shaders/strokes.gdshader"), order := 3) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6)
	var material := FcViewMaterials.make(shader)
	material.set_shader_parameter(&"noise", FcViewMaterials.noise())
	material.render_priority = order
	material_override = material
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	_grow(512)


func _grow(room: int) -> void:
	multimesh.instance_count = room
	_data.resize(room * FLOATS)


## Removes all shapes. [FcWorldView] calls it at the start of a frame.
func begin() -> void:
	_count = 0


## Adds a shape for this frame. [param half] is the vector from the middle to the front end, or zero
## for a round lamp. [param half_width] is in units. [param colour] is in linear space, and
## [param bright] multiplies it. The meaning of the last three values depends on the shape; see
## [code]strokes.gdshader[/code].
func add(shape: FcStrokes.Shape, middle: Vector3, half: Vector3, half_width: float, colour: Color, bright: float,
		extra := 0.0, second := 0.0, third := 0.0) -> void:
	if (_count + 1) * FLOATS > _data.size():
		_grow(multimesh.instance_count * 2)
	var i := _count * FLOATS
	_count += 1
	# Three rows of four: columns are half, (width, shape, bright), (extra, second, third), middle.
	_data[i] = half.x
	_data[i + 1] = half_width
	_data[i + 2] = extra
	_data[i + 3] = middle.x
	_data[i + 4] = half.y
	_data[i + 5] = shape
	_data[i + 6] = second
	_data[i + 7] = middle.y
	_data[i + 8] = half.z
	_data[i + 9] = bright
	_data[i + 10] = third
	_data[i + 11] = middle.z
	_data[i + 12] = colour.r
	_data[i + 13] = colour.g
	_data[i + 14] = colour.b
	_data[i + 15] = colour.a


## Sends the shapes to the graphics card. [FcWorldView] calls it at the end of a frame.
func finish() -> void:
	visible = _count > 0            # a shader that reads the screen makes Godot copy it even if there is nothing to draw
	multimesh.visible_instance_count = _count
	if _count:
		multimesh.buffer = _data
