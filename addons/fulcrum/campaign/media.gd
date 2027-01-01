class_name FcMedia
extends Object
## Opens the pictures and sounds of campaigns, and checks the files of all media. It decodes them
## from bytes and does not use Godot's resource loaders, because a resource file can contain scripts.

const PICTURE_TYPES: Array[String] = ["png", "jpg", "jpeg", "webp"]
const SOUND_TYPES: Array[String] = ["ogg", "mp3", "wav"]
const MODEL_TYPES: Array[String] = ["glb"]
## Number of bytes at the start of a file that usually contain the size of a picture.
const HEAD := 65536
const LARGEST_PICTURE := 8192       ## Greatest width and height in pixels.


## Returns a picture, or [code]null[/code] if it cannot be read.
static func picture(path: String) -> Image:
	if check(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	var image := Image.new()
	var failed := ERR_FILE_UNRECOGNIZED
	match _format(bytes):
		"png": failed = image.load_png_from_buffer(bytes)
		"jpg": failed = image.load_jpg_from_buffer(bytes)
		"webp": failed = image.load_webp_from_buffer(bytes)
	return image if failed == OK else null


## Returns a sound, or [code]null[/code] if it cannot be read.
static func sound(path: String) -> AudioStream:
	if check(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	match _format(bytes):
		"ogg": return AudioStreamOggVorbis.load_from_buffer(bytes)
		"wav": return AudioStreamWAV.load_from_buffer(bytes)
		_: return AudioStreamMP3.load_from_buffer(bytes)


## Returns what is wrong with the [code].json[/code] file beside a model, or an empty string.
static func settings_problem(settings: Dictionary) -> String:
	for name: String in settings:
		var value: Variant = settings[name]
		match name:
			"yaw", "scale":
				if value is not float:
					return "\"%s\" must be a number" % name
			"offset":
				if not _is_vector(value):
					return "\"offset\" must be three numbers"
			"points":
				if value is not Dictionary or not value.values().all(_is_vector):
					return "\"points\" must give each name three numbers"
			"shield_off":
				if value is not float and value != "none":
					return "\"shield_off\" must be a number, a share of the ship's length, or \"none\""
			"outline_of", "outline":        # by tools/packing/outlines.gd
				if (value is not float) if name == "outline_of" else (value is not Array):
					return "\"%s\" is written by a tool; take it out" % name
			_:
				if not name.begins_with("_"):
					return "\"%s\" is not a model setting. It can be yaw, scale, offset, points or shield_off" % name
	return ""


## Returns what is wrong with a file by its first bytes, or an empty string.
static func check(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file is not FileAccess:          # several threads run this; see the game's media reader
		return "cannot be opened"
	var start := file.get_buffer(HEAD)
	var type := path.get_extension().to_lower()
	var found := _format(start)
	if found == "":
		return "is not a %s file, whatever its name says" % type
	if found != ("jpg" if type == "jpeg" else type):
		return "is really a %s file. Rename it to end in .%s" % [found, found]
	if type in PICTURE_TYPES:
		var size := size_of(path)
		if size == Vector2i.ZERO:
			return "is damaged: its size cannot be read"
		if size.x > LARGEST_PICTURE or size.y > LARGEST_PICTURE:
			return "is %d x %d pixels. The largest allowed is %d x %d" \
					% [size.x, size.y, LARGEST_PICTURE, LARGEST_PICTURE]
	return ""


## Returns the width and height of a picture without decoding it, or zero if they cannot be read.
static func size_of(path: String) -> Vector2i:
	var file := FileAccess.open(path, FileAccess.READ)
	var size := picture_size(file.get_buffer(HEAD)) if file else Vector2i.ZERO
	return size if size or not file or file.get_length() <= HEAD else picture_size(FileAccess.get_file_as_bytes(path))


## Returns the width and height of a picture from the start of its data, or zero if they cannot be
## read.
static func picture_size(start: PackedByteArray) -> Vector2i:
	match _format(start):
		"png":
			return Vector2i(_big(start, 16, 4), _big(start, 20, 4)) if start.size() >= 24 else Vector2i.ZERO
		"jpg":
			return _jpg_size(start)
		"webp":
			return _webp_size(start)
	return Vector2i.ZERO


static func _format(start: PackedByteArray) -> String:
	if start.size() < 12:
		return ""
	var word := start.slice(0, 4).hex_encode()
	var kind := start.slice(8, 12).hex_encode()
	match word:
		"89504e47": return "png"
		"52494646": return "webp" if kind == "57454250" else "wav" if kind == "57415645" else ""
		"4f676753": return "ogg"
		"676c5446": return "glb"
	if word.begins_with("ffd8"):
		return "jpg"
	if word.begins_with("494433") or (start[0] == 0xFF and start[1] & 0xE0 == 0xE0):
		return "mp3"
	return ""


static func _big(bytes: PackedByteArray, at: int, count: int) -> int:
	var value := 0
	for i in count:
		value = value << 8 | bytes[at + i]
	return value


static func _jpg_size(bytes: PackedByteArray) -> Vector2i:
	var at := 2
	while at + 9 < bytes.size():
		if bytes[at] != 0xFF:
			return Vector2i.ZERO
		var marker := bytes[at + 1]
		if marker == 0xFF:
			at += 1
		elif marker >= 0xC0 and marker <= 0xCF and marker not in [0xC4, 0xC8, 0xCC]:
			return Vector2i(_big(bytes, at + 7, 2), _big(bytes, at + 5, 2))
		else:
			at += 2 + _big(bytes, at + 2, 2)
	return Vector2i.ZERO


static func _webp_size(bytes: PackedByteArray) -> Vector2i:
	if bytes.size() < 30:
		return Vector2i.ZERO
	match bytes.slice(12, 16).get_string_from_ascii():
		"VP8 ":
			return Vector2i(bytes.decode_u16(26) & 0x3FFF, bytes.decode_u16(28) & 0x3FFF)
		"VP8L":
			var packed := bytes.decode_u32(21)
			return Vector2i((packed & 0x3FFF) + 1, (packed >> 14 & 0x3FFF) + 1)
		"VP8X":
			return Vector2i((bytes.decode_u32(24) & 0xFFFFFF) + 1,
					(bytes.decode_u16(27) | bytes[29] << 16) + 1)
	return Vector2i.ZERO


static func _is_vector(value: Variant) -> bool:
	return value is Array and value.size() == 3 \
			and value.all(func(part: Variant) -> bool: return part is float)
