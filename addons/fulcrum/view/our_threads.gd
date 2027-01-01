class_name FcOurThreads
extends RefCounted
## Waits for other threads on the main thread when the game closes.
##
## A thread that loads something can need the main thread, for example for a call to the renderer.
## Godot handles such calls only between frames and while the main thread itself waits for a
## resource. With a plain wait, both threads would wait for each other forever.

## A small file that is loaded again and again during the wait.
const LITTLE := "res://addons/fulcrum/app/start.tscn"


## Waits until [param is_done] returns [code]true[/code]. Call it only on the main thread.
static func wait_until(is_done: Callable) -> void:
	while not is_done.call():
		ResourceLoader.load_threaded_request(LITTLE, "", false, ResourceLoader.CACHE_MODE_IGNORE)
		ResourceLoader.load_threaded_get(LITTLE)


## Waits until a thread has ended and joins it. Call it only on the main thread.
static func wait_for(thread: Thread) -> void:
	wait_until(func() -> bool: return not thread.is_alive())
	if thread.is_started():
		thread.wait_to_finish()
