class_name FcEtherModel
extends RefCounted
## The meshes and materials for a ship of gas with one look and length. All such ships share them.
## [FcEtherBody] draws them.

var record: FcEtherRecord
var core: ArrayMesh
var gas: ArrayMesh
var core_material: ShaderMaterial
var gas_material: ShaderMaterial
var tail := 28.0                    ## Distance from the core to the end of the ship, in units.
var core_at := 8.0                  ## Distance of the core ahead of the ship's middle, in units.
var reach := 1.0                    ## Length of the longest tendril, as a multiple of [member tail].


## Creates the model for a look and a length in units.
static func build(from: FcEtherRecord, length: float) -> FcHullModel:
	var made := FcEtherModel.new()
	made.record = from
	made.core_at = from.core_at * length
	made.tail = (0.5 + from.core_at) * length
	made.reach = maxf(from.tendril_length * maxf(from.train if from.tendrils % 2 else 1.0, 1.0), 1.0)
	var wide := from.core_width * length
	var core := Vector3(wide, wide * 0.8, from.core_length * length)
	made.core = FcEtherMesh.core(core, from.core_ridges)
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(from.face())
	var bow := (from.core_at - 0.5) * length / made.tail
	var end := bow + from.layer_length * length / made.tail
	made.gas = FcEtherMesh.gas(from, bow, end, core.z * 0.5 / made.tail, dice)
	made.gas.custom_aabb = AABB(Vector3(-1.3, -0.8, -1.0 - made.reach) * length, Vector3(2.6, 1.6, 2.2 + made.reach) * length)
	var values := {&"noise": FcViewMaterials.noise(), &"solid": FcViewMaterials.solid_noise(false), &"rough": FcViewMaterials.solid_noise(true),
			&"whole_length": length, &"tail": made.tail, &"known": made.reach, &"core_half": core * 0.5,
			&"layer_width": from.layer_width * length, &"tendril_width": from.tendril_width * length, &"spread": from.spread * length,
			&"breath": from.breath / FcCampaignRules.TICKS_PER_SECOND, &"widest_at": from.widest,
			&"colour": from.color, &"near_colour": from.near_color, &"far_colour": from.far_color}
	for key: StringName in [&"converge", &"sway", &"bright", &"dark", &"layers"]:
		values[key] = from.get(key)
	made.gas_material = FcViewMaterials.make(preload("ether_flow.gdshader"))
	made.gas_material.render_priority = 1
	made.core_material = FcViewMaterials.make(preload("ether_core.gdshader"))
	made.core_material.set_shader_parameter(&"core_colour", from.core_color)
	for paint: ShaderMaterial in [made.gas_material, made.core_material]:
		for key: StringName in values:
			paint.set_shader_parameter(key, values[key])
	var model := FcHullModel.new()
	model.ether = made
	model.size = Vector3(maxf(from.spread, from.layer_width) * length, maxf(wide, from.layer_width * length * 0.5), length)
	model.mesh = made.core
	model.shape = [from.solid(length)]
	model.keep_corners(model.shape)      # including the cloud, not only the core
	return model
