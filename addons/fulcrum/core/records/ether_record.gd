class_name FcEtherRecord
extends FcRecord
## The look of a ship that is drawn as glowing gas: an entry of [code]ethers/[/code].
##
## It has a small core, layers of ether and trailing tendrils. Lengths and widths are shares of the
## length of the ship. Its members are the fields of the file, which
## [code]campaign/schema/fields.md[/code] describes. In code, times are in ticks of 1/30 second and
## speeds in units per tick.

## What it does when destroyed: the tendrils drift apart, or it contracts and they scatter.
enum End { DRIFT, SNAP }

var color := Color("#2F6BFF")               ## Main color of the ether.
var near_color := Color("#FFE0A8")          ## Color near the core.
var far_color := Color("#7A3CFF")           ## Color at the edges.
var bright := 1.0                   ## Brightness, as a multiplier.
var dark := 0.6                     ## How much it dims what is behind it, from 0 to 1.

var core_length := 0.32
var core_width := 0.10
var core_at := 0.20                 ## How far the core sits ahead of the ship's middle.
var core_color := Color("#1B1C2C")
var core_ridges := 3                ## Number of ridges that wind along the core.

var layers := 2                     ## Layers of ether around the core.
var layer_width := 0.28             ## Width of the outermost layer.
var layer_length := 0.90

## Number of tendrils, in pairs. An odd one trails in the middle.
var tendrils := 5
## Length of the tendrils, as a multiple of the distance from the core to the ship's end.
var tendril_length := 1.0
var train := 1.2                    ## Length of the middle tendril, as a multiple of the others.
var tendril_width := 0.08
var spread := 0.45                  ## Distance between the outermost tendrils at rest.
## Where along their length the tendrils are farthest apart, from 0 to 1.
var widest := 0.45
## How far the ends of the tendrils come together, from 0 (not at all) to 1 (in a point).
var converge := 0.8
var threads := 6                    ## Number of hair-thin threads among the tendrils.
## Number of small lights in the ether. A ship with a bay shows one for each fighter aboard.
var motes := 0

var lag := 27.0                     ## Ticks until the ends of the tendrils follow a turn.
var sway := 1.0                     ## How much the tendrils move by themselves. 1 is ordinary.
var breath := 150.0                 ## Ticks for one slow pulse.
var end := End.DRIFT                ## What it does when destroyed.


const SKIN := 0.85                  ## Share of the width of the ether that counts for hits.
const RINGS := 24                   ## Number of rings in the shape for hits.
const ROUND := 14                   ## Number of points in each ring.


## Returns how wide the ether is at a point along it, from 0 to 1. [param along] is 0 at the bow and
## 1 at the stern. [code]ether_flow.gdshader[/code] has the same function.
static func lens(along: float) -> float:
	return pow(maxf(sin(PI * pow(clampf(along, 0.0, 1.0), 0.72)), 0.0), 1.7)


## Returns how thick the core is at a point along it, from 0 to 1. [param along] is 0 at its front
## end and 1 at its rear end. [code]ether_flow.gdshader[/code] has the same function.
static func fullness(along: float) -> float:
	return pow(maxf(sin(PI * pow(clampf(along, 0.0, 1.0), 0.78)), 0.0), 0.82)


## Returns the shape for hits from the bow to the stern: half its width (x) and the distance ahead
## of the ship's middle (y), in units. It covers the core and the ether, but not the tendrils.
func _profile(length: float) -> PackedVector2Array:
	var made := PackedVector2Array()
	for i in RINGS + 1:
		var ahead := 0.5 - layer_length * i / RINGS
		var core := fullness((core_at + core_length * 0.5 - ahead) / core_length) * core_width * 0.5
		made.append(Vector2(maxf(lens(float(i) / RINGS) * layer_width * 0.5 * SKIN, core), ahead) * length)
	return made


## Returns its outline from above for a ship of this length in units, as in
## [member FcActorRecord.outline].
func outline(length: float) -> PackedVector2Array:
	var half := _profile(length)
	var made := half.duplicate()
	for i in range(half.size() - 2, 0, -1):
		made.append(Vector2(-half[i].x, half[i].y))
	return made


## Returns its shape for hits as mesh arrays, for [method FcHullBoundary.around]. The nose is along
## +Z and up is +Y.
func solid(length: float) -> Array:
	var points := PackedVector3Array()
	var order := PackedInt32Array()
	for ring in _profile(length):
		for j in ROUND:
			var a := TAU * j / ROUND
			points.append(Vector3(cos(a) * ring.x, sin(a) * ring.x * 0.8, ring.y))
	for i in RINGS:
		for j in ROUND:
			var a := i * ROUND + j
			var b := i * ROUND + (j + 1) % ROUND
			order.append_array([a, b, a + ROUND, b, b + ROUND, a + ROUND])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = order
	return arrays
