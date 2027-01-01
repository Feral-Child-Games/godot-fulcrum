class_name FcCloseUp
extends RefCounted
## Gives a ship that is seen from a few meters away, for example in a menu, materials with more
## detail. The first one prepares the shaders, unless a campaign with [code]close-up/[/code] models
## has done so. The larger textures belong to a model of its own for this, see
## [method FcHullShop.order_of_close_up].

## The detailed shader for each shader of a hull.
const SHADERS: Dictionary[Shader, Shader] = {
	preload("shaders/hull.gdshader"): preload("shaders/hull_close.gdshader"),
	preload("shaders/part.gdshader"): preload("shaders/part_close.gdshader"),
	preload("shaders/hull_finish.gdshader"): preload("shaders/hull_finish_close.gdshader"),
	preload("shaders/part_finish.gdshader"): preload("shaders/part_finish_close.gdshader"),
}

## If [code]true[/code], it dresses the model for close views, not the one used in flight.
var is_sharp := false

var _is_grown: bool
## The detailed material for each material.
var _made: Dictionary[ShaderMaterial, ShaderMaterial] = {}


func _init(record: FcActorRecord, shop: FcHullShop) -> void:
	_is_grown = shop.is_grown(record)
	FcRehearsal.need(preload("shaders/hull_close.gdshader"))


## Returns the materials for a mesh, one for each surface. [param worn] holds the materials that
## replace those of the mesh, with [code]null[/code] where none does.
func dress(mesh: Mesh, worn: Array[ShaderMaterial]) -> Array[ShaderMaterial]:
	var made: Array[ShaderMaterial] = []
	for i in mesh.get_surface_count():
		var from := worn[i] if worn and worn[i] else mesh.surface_get_material(i) as ShaderMaterial
		made.append(_close(from) if from and from.shader in SHADERS else from)
	return made


func _close(from: ShaderMaterial) -> ShaderMaterial:
	if not _made.has(from):
		var made := FcHullFinish.copy(from, SHADERS[from.shader])
		made.set_shader_parameter(&"grown", 1.0 if _is_grown else 0.0)
		made.set_shader_parameter(&"own_shade", is_sharp)
		_made[from] = made
	return _made[from]
