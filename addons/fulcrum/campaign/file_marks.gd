class_name FcFileMarks
extends Object
## Hashes of large files. A hash is stored with the size and date of its file, and only calculated
## again if one of them has changed.

const KEPT := "user://file_marks.json"  ## File in which the hashes are stored.
## Seconds that a file must be old before its hash is stored, because it could change again without
## a new date.
const SETTLED := 3

static var _kept := {}              ## Size, date and hash of each file, by path.
static var _lock := Mutex.new()


## Returns the hash of each of these files, by path. Reads every file that is new or has changed,
## which takes seconds for large files, so do not call it on the main thread.
static func of(paths: Array[String]) -> Dictionary[String, String]:
	_lock.lock()
	var json := JSON.new()
	if _kept.is_empty() and FileAccess.file_exists(KEPT) and json.parse(FileAccess.get_file_as_string(KEPT)) == OK and json.data is Dictionary:
		_kept = json.data
	var known := _kept.duplicate()
	_lock.unlock()
	var marks: Dictionary[String, String] = {}
	var unknown: Array[String] = []
	var facts := {}
	for path in paths:
		facts[path] = [FileAccess.get_size(path), _date_of(path)]
		var one: Variant = known.get(path)
		if one is Array and one.size() == 3 and one[0] == facts[path][0] and one[1] == facts[path][1]:
			marks[path] = str(one[2])
		else:
			unknown.append(path)
	if unknown.is_empty():
		return marks
	var found: Array[String] = []
	found.resize(unknown.size())
	# Single tasks, because a caller that is itself a task of the pool can help with those. For a group, it could
	# wait forever.
	for task: int in range(unknown.size()).map(func(i: int) -> int:
			return WorkerThreadPool.add_task(func() -> void: found[i] = FileAccess.get_md5(unknown[i]))):
		WorkerThreadPool.wait_for_task_completion(task)
	for i in unknown.size():
		marks[unknown[i]] = found[i]
	_keep(unknown, facts, marks)
	return marks


static func _keep(paths: Array[String], facts: Dictionary, marks: Dictionary[String, String]) -> void:
	_lock.lock()
	for path in paths:
		if facts[path][1] < Time.get_unix_time_from_system() - SETTLED:
			_kept[path] = facts[path] + [marks[path]]
	for path: String in _kept.keys():
		if not FileAccess.file_exists(path):
			_kept.erase(path)
	var file := FileAccess.open(KEPT, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(_kept))
	_lock.unlock()


## Returns the modification date of a file, or that of the exported game for a file packed into it.
static func _date_of(path: String) -> int:
	var date := FileAccess.get_modified_time(path)
	return date if date else FileAccess.get_modified_time(OS.get_executable_path())
