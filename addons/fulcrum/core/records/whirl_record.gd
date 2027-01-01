class_name FcWhirlRecord
extends FcRecord
## The look of a ship that is drawn as pods circling a seed: an entry of [code]whirls/[/code].
##
## Each pod draws an arm of light behind it. Before the ship fires, the pods run faster and closer.
## Its members are the fields of the file, which [code]campaign/schema/fields.md[/code] describes.
## In code, times are in ticks of 1/30 second and speeds in units per tick.


## Colors of the arm of light behind a pod.
class FcArm:
	var near_color := Color("#FF8029")      ## Color at the pod.
	var far_color := Color("#FF330B")       ## Color at the end.

	static func make(near: Color, far: Color) -> FcArm:
		var made := FcArm.new()
		made.near_color = near
		made.far_color = far
		return made


## One for each pod.
var arms: Array[FcArm] = [FcArm.make(Color("#FF8029"), Color("#FF330B")), FcArm.make(Color("#FFDB80"), Color("#FF8F24")),
		FcArm.make(Color("#DBEDFF"), Color("#6B9EFF"))]
var winds_for := 120.0              ## Ticks that its pods take to speed up before it fires.
## Distance from the middle of a system, in units, within which it glows. 0 for everywhere.
var feeds_within := 2500.0

const SEED := 0.40                  ## Length of the seed, as a share of the ship's length.
## Distance of the pods from the middle, as a share of the ship's length.
const PODS := 0.40
const EDGE := 0.44                  ## Radius for hits, as a share of the ship's length.
const FLAT := 0.22                  ## Half the height for hits, as a share of the ship's length.
const ROUND := 20                   ## Corners of the outline.


## Returns its outline from above for a ship of this length in units, as in
## [member FcActorRecord.outline].
func outline(length: float) -> PackedVector2Array:
	var made := PackedVector2Array()
	for i in ROUND:
		made.append(Vector2.from_angle(TAU * i / ROUND) * EDGE * length)
	return made


## Returns its shape for hits as mesh arrays, for [method FcHullBoundary.around].
func solid(length: float) -> Array:
	var ball := SphereMesh.new()
	ball.radius = EDGE * length
	ball.height = 2.0 * FLAT * length
	ball.radial_segments = ROUND
	ball.rings = 8
	return ball.get_mesh_arrays()
