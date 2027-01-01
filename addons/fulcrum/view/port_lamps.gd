class_name FcPortLamps
extends MultiMeshInstance3D
## The lights of a port on the ground of a planet, seen from space: a ring and two rows, or a single
## lamp on an uninhabited planet.

const MOST := 256
const RING := 8
const ROW := 5
const WIDE := 11.0                  ## Radius of the ring, in units.
const ALONE := 0.55                 ## Brightness of the single lamp.

var _count := 0


func _init() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6)
	var paint := FcViewMaterials.make(preload("shaders/port_lamps.gdshader"))
	paint.render_priority = -8          # on the world, which is drawn before them
	material_override = paint
	cast_shadow = SHADOW_CASTING_SETTING_OFF


## Sets the brightness of all lamps, from 0 to 1.
func burn(share: float) -> void:
	visible = share > 0.0
	(material_override as ShaderMaterial).set_shader_parameter(&"burning", share)


## Removes all lamps.
func clear() -> void:
	_count = 0
	multimesh.visible_instance_count = 0


## Adds the lamps of a port. [param up] points away from the ground. [param is_empty] is for an
## uninhabited planet.
func add(at: Vector3, up: Vector3, is_empty: bool) -> void:
	var across := up.cross(Vector3.BACK).normalized()
	var along := across.cross(up)
	if is_empty:
		_lamp(at, 2.2, ALONE)
		return
	for i in RING:
		var turn := TAU * i / RING
		_lamp(at + (across * cos(turn) + along * sin(turn)) * WIDE, 1.5, 0.7)
	for i in ROW:
		for side: float in [-1.0, 1.0]:
			_lamp(at + across * side * WIDE * 0.22 + along * WIDE * (i - (ROW - 1) * 0.5) * 0.34, 1.1, 1.0)


func _lamp(at: Vector3, size: float, bright: float) -> void:
	if _count >= MOST:
		return
	multimesh.set_instance_transform(_count, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), at))
	multimesh.set_instance_color(_count, Color(bright, bright, bright))
	_count += 1
	multimesh.visible_instance_count = _count
