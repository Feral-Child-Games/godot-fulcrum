class_name FcAura
extends MeshInstance3D
## The light of a drive of the kind [code]aura[/code]: the outline of the whole ship glows and
## pulses. It lies slightly below the middle of the ship, so that the hull covers it. The outline is
## that of the shield, see [FcHullBoundary].

const MOST := 64                    ## Most corners of the outline. The shader has the same number.

static var _sheet: PlaneMesh

var _number := 0.0


## Creates the glow for a model. [param number], from 0 to 1, differs between ships so that they do
## not pulse together.
func _init(model: FcHullModel, look: FcExhaustRecord, number: float) -> void:
	if not _sheet:
		_sheet = PlaneMesh.new()
		_sheet.size = Vector2(2.0, 2.0)
	var reach := model.size.z * 0.5
	if not model.aura:
		model.aura = _paint(model.boundary().outline)
	mesh = _sheet
	material_override = model.aura
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-reach, -1.0, -reach) * 2.0, Vector3(reach, 0.5, reach) * 4.0)
	position.y = model.size.y * -0.25
	visible = false
	_number = number
	var tone := FcStage.linear(look.color)
	var core := FcStage.linear(look.core_color)
	set_instance_shader_parameter(&"tone", Vector4(tone.r, tone.g, tone.b, look.flicker))
	set_instance_shader_parameter(&"core", Vector4(core.r, core.g, core.b, look.bright))
	set_instance_shader_parameter(&"form", Vector3(model.size.z, look.length, look.width))


static func _paint(outline: PackedVector2Array) -> ShaderMaterial:
	var corners := PackedVector2Array()
	var step := maxi(ceili(outline.size() / float(MOST)), 1)
	var box := Rect2(outline[0], Vector2.ZERO)
	for i in range(0, outline.size(), step):
		corners.append(outline[i])
		box = box.expand(outline[i])
	var many := corners.size()
	corners.resize(MOST)
	var made := FcViewMaterials.make(preload("shaders/aura.gdshader"))
	made.set_shader_parameter(&"noise", FcViewMaterials.noise())
	made.set_shader_parameter(&"corners", corners)
	made.set_shader_parameter(&"many", many)
	made.set_shader_parameter(&"box", Vector4(box.get_center().x, box.get_center().y, box.size.x * 0.5, box.size.y * 0.5))
	made.render_priority = 3
	return made


## Shows the glow. [param shown] is its strength and [param burner] that of the afterburner, each
## from 0 to 1. [param beats] is how often it has pulsed so far.
func burn(shown: float, burner: float, beats: float) -> void:
	visible = true
	set_instance_shader_parameter(&"state", Vector4(shown, burner, beats, _number))
