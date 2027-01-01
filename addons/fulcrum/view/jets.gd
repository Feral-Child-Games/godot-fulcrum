class_name FcJets
extends MultiMeshInstance3D
## Draws the flames of the engines of one ship. It is a child of the body of the ship. The shader
## works out their shape, so a ship with many engines costs no more than one with a single engine.
## See [FcDrive].

static var _quad: QuadMesh          ## The mesh of a flame, for all ships.
static var _paint: ShaderMaterial   ## The material of all flames.


## The nozzle of an engine.
class FcNozzle:
	var at := Vector3.ZERO          ## Its position on the ship.
	var radius := 1.0               ## In units.
	var look: FcExhaustRecord


## [param length] is the length of the ship, in units.
func _init(nozzles: Array[FcNozzle], length: float) -> void:
	if not _quad:
		_quad = QuadMesh.new()
		_quad.size = Vector2(2.0, 2.0)
		_paint = FcViewMaterials.make(preload("shaders/exhaust.gdshader"))
		_paint.set_shader_parameter(&"noise", FcViewMaterials.noise())
		_paint.render_priority = 3
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = _quad
	multimesh.instance_count = nozzles.size()
	var reach := length * 2.5 + 40.0
	multimesh.custom_aabb = AABB(Vector3.ONE * -reach, Vector3.ONE * reach * 2.0)
	material_override = _paint
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	visible = false
	for i in nozzles.size():
		var look := nozzles[i].look
		var tone := FcStage.linear(look.color)
		var core := FcStage.linear(look.core_color)
		# The shader reads the scale of an instance as radius, brightness and length.
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(nozzles[i].radius,
				maxf(look.bright, 0.001), maxf(look.length, 0.001))), nozzles[i].at))
		multimesh.set_instance_color(i, Color(tone.r, tone.g, tone.b, look.nature + minf(look.flicker, 0.98)))
		multimesh.set_instance_custom_data(i, Color(core.r, core.g, core.b, look.width))
	set_instance_shader_parameter(&"ship", length)


## Shows the flames. [param shown] and [param burner] are from 0 to 1, for the engines and the
## afterburner. [param beats] is how often they have pulsed, and [param number] a number from 0 to
## 1, so that ships do not flicker together.
func burn(shown: float, burner: float, beats: float, number: float) -> void:
	visible = true
	set_instance_shader_parameter(&"state", Vector4(shown, burner, beats, number))
