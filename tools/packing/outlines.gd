extends SceneTree
## Writes the outline of every ship's shield into the .json beside its model, so that nobody
## waits for it at load:   godot --headless --path . -s tools/packing/outlines.gd -- <folder of .glb files>


func _init() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	for name in DirAccess.get_files_at(folder):
		if name.get_extension() != "glb":
			continue
		var path := folder.path_join(name)
		var said := FcHullMarks._beside(path)
		var size := FcHullMarks._size_on_disk(path)
		if said.get("outline_of", 0) == size:
			continue
		said["outline"] = FcHullMarks.outline_of(path)
		said["outline_of"] = size
		FileAccess.open(path.get_basename() + ".json", FileAccess.WRITE).store_string(JSON.stringify(said))
		print("%s: %d points" % [name, said["outline"].size()])
	quit()
