class_name FcHullFinish
extends RefCounted
## Gives the material of a hull a finish, such as brushed metal or clear lacquer. The textures stay
## the same, only the shader changes. See [FcFinishRecord].

## Shader parameters that a finish sets. A rift has others.
const SAID: Array[StringName] = [&"by_part", &"brushed", &"bend", &"coated", &"shift_color", &"deadened"]
## Distance between the streaks of brushed metal, in units, at a [member FcFinishRecord.grain_size]
## of 1.
const STREAK := 1.3
## Metadata of a material whose model names a finish. The finish of a ship does not replace it.
const NAMED := &"finish_named"


## Returns the finish that a material in a model names, or an empty name.
static func word_of(material: Dictionary) -> StringName:
	var extras: Variant = material.get("extras")
	return StringName(str(extras["finish"])) if extras is Dictionary and extras.has("finish") else &""


## Returns the shader for a finish. [code]null[/code] gives the plain one. [param is_moving] is for
## parts that move on their own.
static func shader_of(finish: FcFinishRecord, is_moving: bool) -> Shader:
	if finish and finish.is_opening():
		return preload("shaders/rift.gdshader")
	if finish and finish.nature != FcFinishRecord.Nature.PLAIN:
		return preload("shaders/part_finish.gdshader") if is_moving else preload("shaders/hull_finish.gdshader")
	return preload("shaders/part.gdshader") if is_moving else preload("shaders/hull.gdshader")


## Sets the shader parameters of a finish. With [param by_part], each part of the model says how it
## is brushed.
static func fill_in(material: ShaderMaterial, finish: FcFinishRecord, by_part: bool) -> void:
	var said := func(field: StringName) -> float: return finish.value(field)
	if finish.is_opening():
		material.set_shader_parameter(&"haze", finish.value(&"color"))
		material.set_shader_parameter(&"edge", finish.value(&"edge_color"))
		material.set_shader_parameter(&"cut", Vector3(said.call(&"torn"), said.call(&"line"), said.call(&"drive")))
		material.set_shader_parameter(&"life", Vector3(said.call(&"stars"), said.call(&"depth"), said.call(&"pace")))
		return
	material.set_shader_parameter(&"by_part", by_part)
	material.set_shader_parameter(&"brushed", Vector4(said.call(&"grain"), STREAK * said.call(&"grain_size"),
			maxf(deg_to_rad(said.call(&"grain_angle")), 0.01), said.call(&"ripple")))
	material.set_shader_parameter(&"bend", deg_to_rad(said.call(&"bend")))
	material.set_shader_parameter(&"coated", Vector4(said.call(&"coat"), said.call(&"coat_rough"), said.call(&"shift"), said.call(&"soft")))
	material.set_shader_parameter(&"shift_color", finish.value(&"shift_color"))
	material.set_shader_parameter(&"deadened", Vector3(said.call(&"dead"), said.call(&"worlds"), said.call(&"gloss")))


## Returns [code]true[/code] if a material has a finish other than plain or a rift.
static func is_on(material: ShaderMaterial) -> bool:
	return material != null and material.shader in [preload("shaders/hull_finish.gdshader"), preload("shaders/part_finish.gdshader")]


## Returns a copy of a material with a finish. Both use the same textures.
static func dressed(from: ShaderMaterial, finish: FcFinishRecord, is_moving: bool) -> ShaderMaterial:
	var made := copy(from, shader_of(finish, is_moving))
	fill_in(made, finish, false)
	return made


## Returns a copy of a material with another shader.
static func copy(from: ShaderMaterial, shader: Shader) -> ShaderMaterial:
	var made := FcViewMaterials.make(shader)
	made.resource_name = from.resource_name
	for each: Dictionary in from.shader.get_shader_uniform_list():
		var value: Variant = from.get_shader_parameter(each["name"])
		if value != null:
			made.set_shader_parameter(each["name"], value)
	return made
