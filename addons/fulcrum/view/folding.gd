class_name FcFolding
extends Node3D
## Draws ships that fold in on themselves when they are destroyed: the arms close, light runs to the
## middle, and the whole ship is pulled in after it.

const RUNS := 0.46                  ## Share of the time after which the light has reached the middle.
const OPENS := 0.34                 ## Share of the time after which the effect in the middle starts.
const DYING := 64                   ## The bit for a dying ship in [constant FcMovingParts.DOING].


## A ship that is folding.
class FcSwallowed:
	var body: FcShipBody
	var eye := Vector3.ZERO         ## The point into which it folds, relative to the body.
	var reach := 0.0                ## Distance from there to its farthest end, in units.
	var scene: FcEffects.FcScene
	var then: StringName            ## The effect that is played in the middle.
	var born := 0.0
	var life := 1.0


var _folds: Array[FcSwallowed] = []


## Removes all ships.
func clear() -> void:
	for fold in _folds:
		fold.body.queue_free()
	_folds.clear()


## Takes the body of a destroyed ship from its view and folds it within [param life] seconds.
## [param then] is the effect that is played in its middle.
func add(scene: FcEffects.FcScene, now: float, life: float, then: StringName) -> void:
	var made := FcSwallowed.new()
	made.body = scene.hull.body
	made.eye = made.body.model.eye()
	made.reach = made.body.model.reach_from(made.eye)
	made.scene = scene
	made.then = then
	made.born = now
	made.life = life
	made.body.reparent(self)
	_folds.append(made)


## Updates all ships for this frame.
func draw(now: float, seconds: float, effects: FcEffects) -> void:
	for i in range(_folds.size() - 1, -1, -1):
		var fold := _folds[i]
		var share := (now - fold.born) / fold.life
		if share >= 1.0:
			fold.body.queue_free()
			_folds.remove_at(i)
			continue
		fold.body.global_position += fold.scene.velocity * seconds
		fold.body.move_parts(DYING, Vector3.ZERO, true, now)
		fold.body.fold(fold.eye, fold.reach * (minf(share / RUNS - 1.0, -0.001) if share < RUNS
				else maxf(1.04 * pow((share - RUNS) / (1.0 - RUNS), 1.8), 0.001)), fold.reach)
		if share >= OPENS and fold.then:
			fold.scene.at = fold.body.global_transform * fold.eye
			fold.scene.hull = null
			fold.scene.turn = fold.body.global_basis.orthonormalized()
			effects.play(fold.then, fold.scene)
			fold.then = &""
