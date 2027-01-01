@tool
extends EditorPlugin
## The Fulcrum plugin. While it is enabled, the project has the global shader parameters that the
## shaders in [code]view/[/code] need, and an exported game contains the campaign files that Fulcrum
## reads as plain files. Disabling it removes the parameters.

## The global shader parameters: for each name its type, as in [code]project.godot[/code], and its
## value until a view sets it.
const SHARED := {
	fc_now = ["float", 0.0],
	fc_simple = ["bool", false],
	fc_in_port = ["bool", false],
	fc_toward_sun = ["vec3", Vector3(0, 1, 0)],
	fc_sun_way = ["vec2", Vector2(-0.7, -0.7)],
	fc_sun = ["vec3", Vector3(1, 1, 1)],
	fc_sun_strength = ["float", 1.9],
	fc_world_light = ["float", 1.0],
	fc_worlds = ["mat4", Projection(Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO)],
	fc_world_tones = ["mat4", Projection(Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO)],
	fc_world_count = ["int", 0],
	fc_night_sky = ["vec3", Vector3(0.02, 0.02, 0.02)],
	fc_sky_tone = ["vec3", Vector3(0, 0, 0)],
	fc_haze = ["vec3", Vector3(0, 0, 0)],
	fc_bounce = ["vec3", Vector3(0.006, 0.005, 0.017)],
	fc_mouth_light = ["vec3", Vector3(0.5, 0.75, 1)],
	fc_blows = ["sampler2D", ""],
	fc_sun_share = ["float", 1.0],
	fc_edge_light = ["float", 0.0],
	fc_has_around = ["bool", false],
	fc_ground_dust = ["vec4", Vector4(0, 0, 0, 0)],
	fc_around_ship = ["mat3", Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)],
	fc_around_ship_more = ["mat3", Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)],
}

var _packing := FcPacking.new()


func _enter_tree() -> void:
	add_export_plugin(_packing)
	var missing := SHARED.keys().filter(func(name: String) -> bool: return not ProjectSettings.has_setting("shader_globals/" + name))
	for name: String in missing:
		var type: String = SHARED[name][0]
		ProjectSettings.set_setting("shader_globals/" + name, {"type": type, "value": SHARED[name][1]})
		# The editor reads the settings only when it starts, so a new parameter is added here too.
		RenderingServer.global_shader_parameter_add(name, ClassDB.class_get_integer_constant(&"RenderingServer", "GLOBAL_VAR_TYPE_" + type.to_upper()),
				null if type == "sampler2D" else SHARED[name][1])
	if missing:
		ProjectSettings.save()


func _exit_tree() -> void:
	remove_export_plugin(_packing)


func _disable_plugin() -> void:
	for name: String in SHARED:
		ProjectSettings.set_setting("shader_globals/" + name, null)
		RenderingServer.global_shader_parameter_remove(name)
	ProjectSettings.save()


## Adds the data, models, pictures and sounds from every folder with a [code]campaign.json[/code] to
## an exported game, because Fulcrum reads them as plain files. Scenes and scripts in these folders
## are exported as usual.
class FcPacking extends EditorExportPlugin:
	## Folder of the fonts. Their licenses are added too.
	const FONTS := "res://addons/fulcrum/ui/kit/fonts"
	## Extensions of the files that are added.
	const CAMPAIGN_FILES: Array[String] = [
		"json", "txt", "png", "jpg", "jpeg", "webp", "ogg", "mp3", "wav", "glb",
	]

	var _campaigns: Array[String] = [] ## The folders that hold a [code]campaign.json[/code].


	func _get_name() -> String:
		return "Fulcrum"


	func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
		_campaigns.clear()
		_find_campaigns("res://")
		for folder in _campaigns:
			_add_folder(folder, CAMPAIGN_FILES)
		_add_folder(FONTS, ["txt"])       # their licenses


	func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
		if path.get_extension().to_lower() in CAMPAIGN_FILES and _campaigns.any(func(folder: String) -> bool: return path.begins_with(folder + "/")):
			skip()


	func _find_campaigns(folder: String) -> void:
		var here := DirAccess.open(folder)
		for name in here.get_directories():
			var inside := folder.path_join(name)
			if name.begins_with(".") or here.is_link(name):
				continue
			if FileAccess.file_exists(inside.path_join("campaign.json")):
				_campaigns.append(inside)
			else:
				_find_campaigns(inside)


	func _add_folder(folder: String, kinds: Array[String]) -> void:
		var here := DirAccess.open(folder)
		for name in here.get_files():
			if name.get_extension().to_lower() in kinds and not here.is_link(name):
				add_file(folder.path_join(name), FileAccess.get_file_as_bytes(folder.path_join(name)), false)
		for name in here.get_directories():
			if not name.begins_with(".") and not here.is_link(name):
				_add_folder(folder.path_join(name), kinds)
