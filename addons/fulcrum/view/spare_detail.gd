class_name FcSpareDetail
extends Node
## Finds the resolution at which the graphics card can draw the 3D picture. It starts low, then
## tries the resolution of the window, then a higher one that is scaled down. It takes each step
## only if the measured time of the last frames leaves room for it.

signal changed                      ## Emitted when [member scale] or [member is_settled] has changed.

const LARGER := 1.5                 ## The highest resolution, as a multiple of the window's.
## A higher resolution is tried if a frame would take less than this many milliseconds.
const ROOM := 9.0
## If a frame takes longer than this many milliseconds, it goes back one step and stays there.
const HARD := 11.0
## Factor on the expected time, because a frame takes longer than its number of pixels suggests.
const COSTS := 1.1
const FRAMES := 90                  ## Number of frames over which the time is averaged.

var scale := 1.0                    ## The resolution as a multiple of the window's, along each side.
## If [code]true[/code], the time has been measured and the resolution stays for now.
var is_settled := false

var _steps: Array[float] = [1.0]
var _at := 0
var _is_open := false               ## If [code]true[/code], it can still go up.
var _spent := 0.0
var _count := 0


## Starts at the resolution [param least], which is also the lowest. With [param is_allowed], it
## goes up from there, if the graphics card reports how long a frame takes.
func start(is_allowed: bool, least: float) -> void:
	_steps = [least]
	if is_allowed:
		_steps.append_array([1.0, LARGER] if least < 1.0 else [LARGER])
	_at = 0
	scale = least
	_is_open = is_allowed
	is_settled = not is_allowed
	_forget()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), is_allowed)
	set_process(is_allowed)


## Sets the resolution and keeps it, for example for test pictures.
func hold(size: float) -> void:
	set_process(false)
	scale = size
	is_settled = true
	changed.emit()


func _process(_delta: float) -> void:
	if get_viewport().disable_3d:
		_forget()
		return
	_spent += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	_count += 1
	if _count < FRAMES:
		return
	var each := _spent / _count
	_forget()
	if _at > 0 and each > HARD:
		_go(_at - 1)
		_is_open = false
	elif _is_open and _at < _steps.size() - 1 and each > 0.0:          # 0 if the graphics card does not report it
		if each * pow(_steps[_at + 1] / scale, 2.0) * COSTS < ROOM:
			_go(_at + 1)
			return
	if not is_settled:
		is_settled = true
		changed.emit()


func _go(to: int) -> void:
	_at = to
	scale = _steps[to]
	is_settled = false
	changed.emit()


func _forget() -> void:
	_spent = 0.0
	_count = 0
