class_name FcRounds
extends Node3D
## Draws the solid shots: missiles, torpedoes, rockets, mines and canisters. Their models are
## generated and 1 unit long. All shots of one kind are drawn in one draw call.
##
## In every frame, call [method begin], then [method add] for each shot, then [method finish].

const ROOM := 256                   ## Largest number of shots of one kind.
const SIDES := 12                   ## Number of sides of the round models.
const PALE := Color("#D9D2C3")
const DARK := Color("#34343A")
const STEEL := Color("#8C8A86")
const RED := Color("#A03A28")
const GOLD := Color("#C99A2E")
const LIT := 0.6                    ## Vertex alpha that the hull shader draws as a lamp.

static var _shapes: Dictionary[int, ArrayMesh] = {}

var _swarms: Dictionary[int, MultiMeshInstance3D] = {} ## The multimesh of each kind.
var _counts: Dictionary[int, int] = {}


## Starts a frame.
func begin() -> void:
	for kind in _counts:
		_counts[kind] = 0


## Draws a shot. [param ahead] is the direction it points to, [param turn] its roll in radians and
## [param size] its length in units.
func add(kind: FcShotLook.Kind, at: Vector3, ahead: Vector3, turn: float, size: float) -> void:
	if not _swarms.has(kind):
		_make(kind)
	var i := _counts[kind]
	if i >= ROOM:
		return
	_counts[kind] = i + 1
	var way := Basis.looking_at(-ahead, Vector3.UP) * Basis(Vector3.BACK, turn)
	_swarms[kind].multimesh.set_instance_transform(i, Transform3D(way.scaled(Vector3.ONE * size), at))


## Shows the shots added since [method begin].
func finish() -> void:
	for kind in _swarms:
		_swarms[kind].multimesh.visible_instance_count = _counts[kind]


func _make(kind: FcShotLook.Kind) -> void:
	var swarm := MultiMeshInstance3D.new()
	swarm.multimesh = MultiMesh.new()
	swarm.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	swarm.multimesh.mesh = shape(kind)
	swarm.multimesh.instance_count = ROOM
	swarm.multimesh.visible_instance_count = 0
	swarm.multimesh.custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6)
	swarm.material_override = FcHullShop.plain_material()
	add_child(swarm)
	_swarms[kind] = swarm
	_counts[kind] = 0


## Returns the model of a kind of shot.
static func shape(kind: FcShotLook.Kind) -> ArrayMesh:
	if not _shapes.has(kind):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		match kind:
			FcShotLook.Kind.TORPEDO:
				_lathe(tool, [[-0.5, 0.06, DARK], [-0.42, 0.085, DARK], [-0.40, 0.12, STEEL], [-0.30, 0.13, STEEL], [-0.29, 0.115, PALE],
						[0.05, 0.115, PALE], [0.06, 0.135, RED], [0.13, 0.135, RED], [0.14, 0.115, PALE], [0.30, 0.112, PALE], [0.31, 0.10, DARK],
						[0.42, 0.08, STEEL], [0.48, 0.045, DARK], [0.5, 0.0, DARK]])
				_fins(tool, 4, -0.47, -0.24, 0.10, 0.21, 0.02, DARK)
			FcShotLook.Kind.ROCKET:
				_lathe(tool, [[-0.5, 0.07, DARK], [-0.44, 0.10, DARK], [-0.42, 0.095, STEEL], [0.14, 0.095, STEEL], [0.15, 0.115, GOLD],
						[0.24, 0.12, GOLD], [0.38, 0.075, RED], [0.5, 0.0, DARK]])
				_fins(tool, 3, -0.5, -0.2, 0.08, 0.20, 0.018, RED)
			FcShotLook.Kind.MINE:
				_lathe(tool, [[-0.40, 0.0, DARK], [-0.36, 0.17, DARK], [-0.22, 0.33, STEEL], [-0.07, 0.40, STEEL], [-0.05, 0.43, DARK],
						[-0.02, 0.43, Color(1.0, 0.45, 0.2, LIT)], [0.02, 0.43, Color(1.0, 0.45, 0.2, LIT)], [0.05, 0.43, DARK], [0.07, 0.40, STEEL],
						[0.22, 0.33, STEEL], [0.36, 0.17, DARK], [0.40, 0.0, DARK]])
				_fins(tool, 6, -0.05, 0.05, 0.36, 0.52, 0.05, PALE)
			FcShotLook.Kind.CANISTER:
				_lathe(tool, [[-0.40, 0.0, DARK], [-0.40, 0.20, DARK], [-0.34, 0.25, STEEL], [-0.1, 0.25, STEEL], [-0.09, 0.22, GOLD],
						[0.09, 0.22, GOLD], [0.1, 0.25, STEEL], [0.34, 0.25, STEEL], [0.40, 0.20, DARK], [0.40, 0.0, DARK]])
			_:
				_lathe(tool, [[-0.5, 0.034, DARK], [-0.46, 0.05, DARK], [-0.44, 0.055, PALE], [0.10, 0.055, PALE], [0.105, 0.06, RED],
						[0.16, 0.06, RED], [0.165, 0.055, PALE], [0.29, 0.055, PALE], [0.30, 0.058, DARK], [0.36, 0.052, DARK], [0.44, 0.034, STEEL], [0.5, 0.0, STEEL]])
				_fins(tool, 4, -0.49, -0.30, 0.04, 0.17, 0.012, DARK)
				_fins(tool, 4, 0.18, 0.28, 0.04, 0.11, 0.010, STEEL)
		_shapes[kind] = tool.commit()
	return _shapes[kind]


## Creates a round body from a list of [code][position along the axis, radius, color][/code].
static func _lathe(tool: SurfaceTool, line: Array) -> void:
	for i in line.size() - 1:
		var a := Vector2(line[i][0], line[i][1])
		var b := Vector2(line[i + 1][0], line[i + 1][1])
		var out := Vector2(-(b.y - a.y), b.x - a.x).normalized()         # along, outward
		for side in SIDES:
			var from := Vector2.from_angle(TAU * side / SIDES)
			var to := Vector2.from_angle(TAU * (side + 1) / SIDES)
			var corners: Array[Vector3] = [_at(a, from), _at(b, from), _at(b, to), _at(a, to)]
			var ways: Array[Vector3] = [_at(out, from), _at(out, from), _at(out, to), _at(out, to)]
			for corner: int in [0, 1, 2, 0, 2, 3]:
				tool.set_color(line[i][2])
				tool.set_normal(ways[corner])
				tool.add_vertex(corners[corner])


static func _at(p: Vector2, round_it: Vector2) -> Vector3:
	return Vector3(round_it.x * p.y, round_it.y * p.y, p.x)


## Adds flat fins around the axis. They reach from [param near] to [param far] away from it.
static func _fins(tool: SurfaceTool, many: int, back: float, front: float, near: float, far: float, thick: float, colour: Color) -> void:
	for i in many:
		var out := Vector2.from_angle(TAU * (i + 0.5) / many)
		var side := Vector3(-out.y, out.x, 0.0)
		var tip := lerpf(back, front, 0.45)
		for face: float in [-1.0, 1.0]:
			var shift := side * thick * 0.5 * face
			var corners: Array[Vector3] = [_at(Vector2(back, near), out) + shift, _at(Vector2(front, near), out) + shift,
					_at(Vector2(tip, far), out) + shift * 0.4, _at(Vector2(back, far), out) + shift * 0.4]
			for corner: int in ([0, 1, 2, 0, 2, 3] if face > 0.0 else [0, 2, 1, 0, 3, 2]):
				tool.set_color(colour)
				tool.set_normal(side * face)
				tool.add_vertex(corners[corner])
