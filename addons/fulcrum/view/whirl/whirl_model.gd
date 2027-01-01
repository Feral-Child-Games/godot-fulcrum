class_name FcWhirlModel
extends RefCounted
## The meshes and colors for a ship drawn as pods that circle a seed, with one look and length. The
## hull of the ship's model is the seed, and each moving part [code]part_...[/code] is a pod, placed
## where its arm begins. A ship without a model gets simple shapes.

const MOST := 6                     ## Largest number of arms.
## Angles at which the pods of a ship without a model rest, in degrees, if there are three.
const AT := [78.0, 201.0, 316.0]

var record: FcWhirlRecord
var solid: FcHullModel              ## The model from the file, or [code]null[/code].
## Size of one unit of the shaders, in units of the scene. The pods circle at 0.6 of it.
var measure := 32.0
var tones: Array[Color] = []        ## Color of each arm at half its length.


## Creates the model for a look and a length in units. [param solid] is the model from the file of
## the ship, or [code]null[/code].
static func build(from: FcWhirlRecord, length: float, solid: FcHullModel) -> FcHullModel:
	var made := FcWhirlModel.new()
	made.record = from
	made.solid = solid
	made.measure = FcWhirlRecord.PODS * length / 0.6
	for arm in from.arms.slice(0, MOST):
		made.tones.append(arm.far_color.lerp(arm.near_color, 0.5))
	var model := FcHullModel.new()
	model.whirl = made
	model.size = Vector3(1.0, FcWhirlRecord.FLAT, 1.0) * 2.0 * FcWhirlRecord.EDGE * length
	model.size.z = length
	model.shape = [from.solid(length)]
	model.keep_corners(model.shape)      # including the pods, not only the seed
	if solid and solid.moving:
		model.mesh = solid.mesh
		model.moving = solid.moving
	else:
		model.mesh = solid.mesh if solid else _plain_seed(length)
		for i in made.tones.size():
			var pod := FcMovingParts.FcPart.new()
			var angle := deg_to_rad(AT[i] if made.tones.size() == 3 else 78.0 + 360.0 * i / made.tones.size())
			pod.name = "part_pod_%d" % (i + 1)
			pod.mesh = _plain_pod(length)
			pod.place = Transform3D(Basis(Vector3.UP, angle), Vector3(-cos(angle), 0.0, sin(angle)) * FcWhirlRecord.PODS * length)
			model.moving.append(pod)
	return model


static func _plain_seed(length: float) -> Mesh:
	var made := TorusMesh.new()
	made.outer_radius = FcWhirlRecord.SEED * length * 0.5
	made.inner_radius = made.outer_radius * 0.38
	made.material = _dark()
	return made


static func _plain_pod(length: float) -> Mesh:
	var made := SphereMesh.new()
	made.radius = length * 0.075
	made.height = length * 0.13
	made.material = _dark()
	return made


static func _dark() -> ShaderMaterial:
	var made := FcViewMaterials.make(preload("../shaders/hull.gdshader"))
	made.set_shader_parameter(&"noise", FcViewMaterials.noise())
	made.set_shader_parameter(&"has_picture", true)
	made.set_shader_parameter(&"has_surface", true)
	made.set_shader_parameter(&"base", Color("#2A2627"))
	made.set_shader_parameter(&"finish", Vector4(0.42, 0.6, 1.0, 1.0))
	return made


## Passes the colors of the arms to a shader, in linear space.
static func give_tones(paint: ShaderMaterial, colours: Array[Color]) -> void:
	var made := PackedVector3Array()
	for i in MOST:
		var tone := FcStage.linear(colours[mini(i, colours.size() - 1)])
		made.append(Vector3(tone.r, tone.g, tone.b))
	paint.set_shader_parameter(&"tones", made)
	paint.set_shader_parameter(&"many", mini(colours.size(), MOST))
