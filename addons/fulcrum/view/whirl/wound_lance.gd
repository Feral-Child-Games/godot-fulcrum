class_name FcWoundLance
extends MeshInstance3D
## Draws a beam with strands: a white core, and one strand for each color in
## [code]beam_strands[/code] of the weapon, wound around it. When the ship stops firing, the strands
## open and fade. [FcBeamLayer] uses it.

const CLOSES := 0.20                ## Seconds in which it fades after the ship has stopped firing.
## Size of one unit of its shader, in units of the scene, for a ship 60 units long.
const WIDE := 40.0

var _paint: ShaderMaterial
var _is_new := true


## Creates a beam with strands in these colors.
static func made_of(strands: Array[Color]) -> FcWoundLance:
	var made := FcWoundLance.new()
	made.mesh = FcWhirlMesh.lance(mini(strands.size(), FcWhirlMesh.CORE))
	made._paint = FcViewMaterials.make(preload("lance.gdshader"))
	made._paint.set_shader_parameter(&"noise", FcViewMaterials.noise())
	FcWhirlModel.give_tones(made._paint, strands)
	made.material_override = made._paint
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


## Places it between two points in the scene. [param wide] scales its width, [param age] is the time
## since it began and [param dies] how far it has faded. With [param ends_on], it hits something.
func lie(from: Vector3, to: Vector3, wide: float, age: float, dies: float, ends_on: bool) -> void:
	var way := to - from
	var measure := WIDE * wide
	if way.length() < 0.5:
		return
	global_transform = Transform3D(Basis.looking_at(-way, Vector3.UP).scaled(Vector3.ONE * measure), from)
	_paint.set_shader_parameter(&"reach", way.length() / measure)
	_paint.set_shader_parameter(&"age", age)
	_paint.set_shader_parameter(&"dies", dies)
	_paint.set_shader_parameter(&"ends_on", ends_on)
