class_name FcModuleRegistry
extends Object
## Loads optional modules.
##
## A module is [code]modules/<name>/module.gd[/code] in the game's folder, or else in
## [code]addons/fulcrum/[/code]. It loads only if [code]modules[/code] in [code]game.json[/code] lists
## it, or if [method enable] is called. A module that is not enabled costs nothing.

const FILE := "modules/%s/module.gd" ## Where the script of a module lies, by its name.

static var _enabled: Array[StringName] = []
static var _scripts: Dictionary[StringName, GDScript] = {}


## Loads and enables the named modules. Returns an empty string, or an error message if a name is
## invalid or a script fails to load. In that case nothing is enabled.
static func enable(names: Array) -> String:
	if names.is_empty():
		return ""
	var pending_names: Array[StringName] = []
	var pending_scripts: Array[GDScript] = []
	for entry: Variant in names:
		if entry is not String and entry is not StringName:
			return "module entry %s must be a string." % [entry]
		var raw := String(entry).strip_edges()
		if raw.is_empty() or raw.contains("/") or raw.contains("\\") or raw.contains(".."):
			return "invalid module name \"%s\"." % raw
		var mod_name := StringName(raw)
		if _scripts.has(mod_name) or mod_name in pending_names:
			continue
		var own := FcModeRegistry.path(FILE % raw)
		var path := own if ResourceLoader.exists(own) else "res://addons/fulcrum/" + FILE % raw
		if not ResourceLoader.exists(path):
			return "there is no module \"%s\": neither %s nor %s." % [raw, own, path]
		var script := load(path) as GDScript
		if script == null or not script.can_instantiate():
			return "module \"%s\" failed to load at %s." % [raw, path]
		pending_names.append(mod_name)
		pending_scripts.append(script)
	for i in pending_names.size():
		add(pending_names[i], pending_scripts[i])
	return ""


## Enables a module from a script that is not in a [code]modules/[/code] folder. Every simulation created
## afterwards has it.
static func add(mod_name: StringName, script: GDScript) -> void:
	_enabled.append(mod_name)
	_scripts[mod_name] = script
	if _has_static_method(script, &"register_data"):
		script.call(&"register_data")


## Returns [code]true[/code] if the module is enabled.
static func is_enabled(mod_name: StringName) -> bool:
	return _scripts.has(mod_name)


## Returns the names of the enabled modules, in the order they were enabled.
static func enabled_names() -> Array[StringName]:
	return _enabled.duplicate()


## Creates one [FcSimModule] for each enabled module with a static [code]create_sim_module()[/code].
static func create_sim_modules() -> Array[FcSimModule]:
	var result: Array[FcSimModule] = []
	if _enabled.is_empty():
		return result
	for mod_name in _enabled:
		var script := _scripts[mod_name]
		if _has_static_method(script, &"create_sim_module"):
			var instance: Variant = script.call(&"create_sim_module")
			if instance is FcSimModule:
				result.append(instance)
	return result


static func _has_static_method(script: GDScript, method_name: StringName) -> bool:
	for info: Dictionary in script.get_script_method_list():
		if StringName(info.get("name", "")) == method_name and (info.get("flags", 0) & METHOD_FLAG_STATIC) != 0:
			return true
	return false
