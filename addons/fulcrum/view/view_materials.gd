class_name FcViewMaterials
extends RefCounted
## Creates shader materials for the view, and the noise textures that they share.
##
## Values that all shaders need, such as the time [code]fc_now[/code], are global shader parameters
## from [code][shader_globals][/code] in [code]project.godot[/code]. Shaders do not use
## [code]TIME[/code], because it continues while the game is paused.

const SOLID := 64
## Name of the metadata with the materials for a mesh, one for each surface.
const TO_WEAR := &"to_wear"

static var _noise: ImageTexture
static var _solid: Array[ImageTexture3D] = []


## Creates a material with a shader.
static func make(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


## Stores materials with a mesh, without assigning them. Use it when a thread creates a mesh. In
## Godot 4.8, using a material on another thread while one is freed can freeze the game
## (godotengine/godot#125309, fixed in 4.9). Call [method put_on] on the main thread later.
static func lay_beside(mesh: ArrayMesh, worn: Array[ShaderMaterial]) -> void:
	mesh.set_meta(TO_WEAR, worn)


## Returns the materials that were stored with a mesh.
static func beside(mesh: Mesh) -> Array:
	return mesh.get_meta(TO_WEAR, [])


## Assigns the stored materials to the surfaces of these meshes. Call it only on the main thread.
static func put_on(meshes: Array) -> void:
	for mesh: Mesh in meshes:
		var worn := beside(mesh)
		for i in worn.size():
			mesh.surface_set_material(i, worn[i])
		mesh.remove_meta(TO_WEAR)


## Returns a texture with four kinds of noise that tiles: large and soft (red), fine (green), ridges
## (blue) and cells (alpha).
static func noise() -> ImageTexture:
	if _noise:
		return _noise
	const SIZE := 512
	var layers: Array[PackedByteArray] = []
	for layer in 4:
		var source := FastNoiseLite.new()
		source.seed = 40 + layer
		source.frequency = [4.0, 24.0, 5.0, 12.0][layer] / SIZE
		source.fractal_octaves = [5, 3, 5, 1][layer]
		source.noise_type = FastNoiseLite.TYPE_CELLULAR if layer == 3 else FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		if layer == 2:
			source.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		layers.append(source.get_seamless_image(SIZE, SIZE).get_data())
	var mixed := PackedByteArray()
	mixed.resize(SIZE * SIZE * 4)
	for i in SIZE * SIZE:
		mixed[i * 4] = layers[0][i]
		mixed[i * 4 + 1] = layers[1][i]
		mixed[i * 4 + 2] = layers[2][i]
		mixed[i * 4 + 3] = layers[3][i]
	var image := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, mixed)
	image.generate_mipmaps()
	_noise = ImageTexture.create_from_image(image)
	return _noise


## Returns a 3D texture with fine noise, or ridges with [param is_rough]. It tiles. Any thread may
## call it.
static func solid_noise(is_rough: bool) -> ImageTexture3D:
	var both := _solid
	if both.is_empty():
		both = []
		for rough: bool in [false, true]:
			var source := FastNoiseLite.new()
			source.seed = 51
			source.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			source.fractal_type = FastNoiseLite.FRACTAL_RIDGED if rough else FastNoiseLite.FRACTAL_FBM
			source.frequency = (3.0 if rough else 8.0) / SOLID
			source.fractal_octaves = 4 if rough else 2
			var made := ImageTexture3D.new()
			made.create(Image.FORMAT_L8, SOLID, SOLID, SOLID, false, source.get_seamless_image_3d(SOLID, SOLID, SOLID))
			both.append(made)
		_solid = both
	return both[int(is_rough)]
