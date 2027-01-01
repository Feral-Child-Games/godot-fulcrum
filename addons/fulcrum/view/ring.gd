class_name FcRing
extends MeshInstance3D
## A thin ring of burning gas that spreads from an explosion and breaks into arcs. [FcEffects] draws
## it.

var _velocity := Vector3.ZERO
var _reach := 100.0
var _born := 0.0
var _life := 1.0

static var _plane: PlaneMesh
static var _paint: ShaderMaterial


## The ring grows to the radius [param reach], in units, within [param life] seconds from the time
## [param born].
func _init(reach: float, born: float, life: float, velocity: Vector3, colour: Color) -> void:
	if not _plane:
		_plane = PlaneMesh.new()
		_plane.size = Vector2(2.0, 2.0)
		_paint = FcViewMaterials.make(preload("shaders/ring.gdshader"))
		_paint.set_shader_parameter(&"noise", FcViewMaterials.noise())
		_paint.render_priority = 2
	mesh = _plane
	material_override = _paint
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	_reach = reach
	lie(Basis.IDENTITY)
	visible = false
	_velocity = velocity
	_born = born
	_life = life
	set_instance_shader_parameter(&"times", Vector4(born, life, randf(), reach))
	set_instance_shader_parameter(&"tone", Vector3(colour.r, colour.g, colour.b))


## Lays the ring into the horizontal plane of this basis.
func lie(plane: Basis) -> void:
	basis = plane.orthonormalized().scaled(Vector3.ONE * _reach)


## Moves the ring. Returns [code]true[/code] once it is over.
func fly(now: float, seconds: float) -> bool:
	visible = now >= _born
	position += _velocity * seconds
	return now > _born + _life
