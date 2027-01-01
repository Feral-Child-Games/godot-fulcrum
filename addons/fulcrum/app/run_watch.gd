class_name FcRunWatch
extends Logger
## Counts the errors that occur while a play script runs. [FcMain] adds it to Godot's loggers when
## the game starts with [code]--script[/code], and [FcStepPlayer] ends the run at the first script
## error.
##
## It also finds games that are not freed. When a game is over, its mode can pass the parts to
## [method put_away]. The run fails if one of them still exists at the end.

const PATIENCE := 20000             ## Longest time that [method waits_out] waits, in milliseconds.

var _lock := Mutex.new()
var _first := ""
var _engine_errors := 0
var _put_away: Array[WeakRef] = []  ## The parts of games that are over.


## Returns the first script error or [method @GlobalScope.push_error] with its file and line, or an
## empty string. Any thread may call it.
func first_error() -> String:
	_lock.lock()
	var error := _first
	_lock.unlock()
	return error


## Returns the number of other errors, which come from the engine itself. They do not fail a run,
## because a headless run causes some of them.
func engine_errors() -> int:
	_lock.lock()
	var count := _engine_errors
	_lock.unlock()
	return count


## Registers the parts of a game that is over, such as its simulation. Release your own references
## to them.
func put_away(parts: Array[RefCounted]) -> void:
	for part in parts:
		_put_away.append(weakref(part))


## Returns the script file names of the registered parts that still exist, except those in
## [param open].
func still_held(open: Array[RefCounted]) -> PackedStringArray:
	var found := PackedStringArray()
	for part in _put_away:
		var held: RefCounted = part.get_ref()
		if held and held not in open:
			found.append((held.get_script() as Script).resource_path.get_file())
	return found


## Waits until the registered parts are freed, for at most [constant PATIENCE]. Returns the script
## file names of those that still exist, separated by commas, or an empty string.
##
## [param ticked] is [signal FcMain.ticked]. [param open] returns the parts that may still exist, as
## an array for [method still_held].
func waits_out(ticked: Signal, open: Callable) -> String:
	# Real time: a thread can still hold a part, and a headless run goes much faster than real time.
	var give_up := Time.get_ticks_msec() + PATIENCE
	while still_held(open.call()) and Time.get_ticks_msec() < give_up:
		await ticked
	return ", ".join(still_held(open.call()))


func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	if error_type == ERROR_TYPE_WARNING:
		return
	_lock.lock()
	if error_type == ERROR_TYPE_SCRIPT or function == "push_error":
		if _first.is_empty():
			var trace := script_backtraces[0] if script_backtraces else null
			if trace and trace.get_frame_count() > 0:
				file = trace.get_frame_file(0)
				line = trace.get_frame_line(0)
			_first = "%s (%s:%d)" % [rationale if rationale else code, file, line]
	else:
		_engine_errors += 1
	_lock.unlock()
