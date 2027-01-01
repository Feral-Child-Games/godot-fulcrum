class_name FcLanes
extends RefCounted
## Raises or lowers ships whose paths cross, so that they pass over and under each other. A ship
## moves along the line from the camera to its position on the plane, so it stays at the same place
## on the screen. Nothing changes in the simulation.

const LOOK_AHEAD := 1.3             ## How far ahead it looks for ships that meet, in seconds.
const EVERY := 0.06                 ## Seconds between two checks.
const GAP := 5.0                    ## Space left between two hulls, in units.
const HIGHEST := 130.0              ## Highest [member FcActorView.lift], in units.
const LOWEST := -110.0              ## Lowest [member FcActorView.lift], in units.
const HOME := 0.06                  ## Share of its lift that a ship gives up at each check.
const QUICK := Vector2(4.5, 1.7)    ## How fast the lightest (x) and the heaviest ship (y) move, per second.

var _next := 0.0


## Lets the next call of [method draw] check at once.
func clear() -> void:
	_next = 0.0


## Updates the lift of all ships. With [param in_space], it goes back to 0, because ships then have
## real heights.
func draw(views: Array[FcActorView], now: float, seconds: float, in_space: bool) -> void:
	if now >= _next or now < _next - EVERY:
		_next = now + EVERY
		if in_space:                # heights are real there
			for view in views:
				view.wanted_lift = 0.0
		else:
			_sort_out(views)
	var step := minf(seconds, 0.1)
	for view in views:
		var quick := lerpf(QUICK.x, QUICK.y, view.weight)
		view.climb += ((view.wanted_lift - view.lift) * quick - 2.0 * view.climb) * quick * step
		view.lift += view.climb * step


## Moves all ships to their lift at once, for ships that appear together.
func settle(views: Array[FcActorView], in_space: bool) -> void:
	for i in 0 if in_space else 24:
		_sort_out(views)
	for view in views:
		view.lift = view.wanted_lift
		view.climb = 0.0


## Chooses the lift that each ship needs.
func _sort_out(views: Array[FcActorView]) -> void:
	for view in views:
		view.wanted_lift *= 1.0 - HOME
	for i in views.size():
		var a := views[i]
		var length := a.length
		var ground := a.ground
		var velocity := a.velocity
		for j in range(i + 1, views.size()):
			var b := views[j]
			var near := (length + b.length) * 0.5
			var apart := b.ground - ground
			var closing := b.velocity - velocity
			var speed := closing.length_squared()
			var soon := clampf(-apart.dot(closing) / speed, 0.0, LOOK_AHEAD) if speed > 1.0 else 0.0
			if (apart + closing * soon).length_squared() > near * near:
				continue
			_part(a, b)


## Moves two ships apart, the lighter one farther. The upper one stays above. At the same height,
## the shorter one goes over the longer one, so that it stays visible.
static func _part(a: FcActorView, b: FcActorView) -> void:
	var need := (a.thick + b.thick) * 0.5 + GAP
	var gap := a.wanted_lift - b.wanted_lift
	if absf(gap) >= need:
		return
	if absf(gap) < 1.0:
		gap = 1.0 if a.length < b.length or (a.length == b.length and a.id < b.id) else -1.0
	var short := (need - absf(gap)) * signf(gap)
	var share := clampf(0.5 + (b.weight - a.weight), 0.08, 0.92)
	a.wanted_lift = clampf(a.wanted_lift + short * share, LOWEST, HIGHEST)
	b.wanted_lift = clampf(b.wanted_lift - short * (1.0 - share), LOWEST, HIGHEST)
