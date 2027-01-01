class_name FcPackedPicture
extends ImageTexture
## Texture that is only saved, never drawn. It holds an [Image] in memory, so [ResourceSaver] does
## not have to read it back from the graphics card. [FcModelReader] uses it when it writes models
## for a build.

var _packed: Image


## Creates a texture that holds this image.
static func of(image: Image) -> FcPackedPicture:
	var made := FcPackedPicture.new()
	made._packed = image
	return made


func _get(property: StringName) -> Variant:
	return _packed if property == &"image" else null
