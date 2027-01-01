class_name FcMotes
extends MultiMeshInstance3D
## Draws many small particles of one kind, such as sparks, smoke or scraps of plating. [FcEffects]
## holds one object for each kind.
##
## A particle is written once, when it is added. The shader works out its position and size from its
## age, so a living particle needs no script. If all places are taken, the oldest particle is
## replaced.

## Shapes that [code]fire.gdshader[/code] draws.
enum Fire { SPARK, FLASH, FLARE, EMBER, HALO, JET, STREAK, GLINT }
## Shapes that [code]smoke.gdshader[/code] draws.
enum Smoke { PUFF, VAPOUR, TRAIL }

## Transform of an empty place: a particle whose life is long over.
const NEVER := Transform3D(Vector3.ZERO, Vector3(-1000.0, 0.001, 1.0), Vector3.ZERO, Vector3.ZERO)

var _next := 0
var _nothing := PackedFloat32Array() ## The buffer of the [MultiMesh] when all places are empty.
var _births := PackedFloat64Array() ## Start time of the particle in each place, in seconds.


## [param most] is the number of particles that can exist at once, and [param order] the render
## priority. [param solid] is the mesh of each particle, or [code]null[/code] for a square that
## faces the camera.
func _init(shader: Shader, most: int, order: int, solid: Mesh = null) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = solid if solid else quad
	multimesh.instance_count = most
	_births.resize(most)
	var none := PackedFloat32Array([0.0, NEVER.basis.y.x, 0.0, 0.0,  0.0, NEVER.basis.y.y, 0.0, 0.0,  0.0, NEVER.basis.y.z, 0.0, 0.0])
	none.resize(20)                 # and color and custom data
	for i in most:
		_nothing.append_array(none)
	multimesh.custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6)
	var material := FcViewMaterials.make(shader)
	material.set_shader_parameter(&"noise", FcViewMaterials.noise())
	material.render_priority = order
	material_override = material
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	clear()


## Returns the mesh of a torn piece of plating, about 2 units wide.
static func scrap() -> Mesh:
	const EDGE: Array[Vector2] = [Vector2(-1.0, -0.35), Vector2(-0.45, -0.9), Vector2(0.35, -0.7), Vector2(1.0, -0.2),
			Vector2(0.55, 0.45), Vector2(0.1, 0.95), Vector2(-0.6, 0.6)]
	const THICK := 0.09
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	made.set_smooth_group(-1)
	for i in EDGE.size():
		var a := EDGE[i]
		var b := EDGE[(i + 1) % EDGE.size()]
		var top := [Vector3(0.0, 0.16, 0.0), Vector3(a.x, THICK, a.y), Vector3(b.x, THICK, b.y)]
		var low := [Vector3(0.0, 0.16 - THICK * 2.0, 0.0), Vector3(b.x, -THICK, b.y), Vector3(a.x, -THICK, a.y)]
		for point: Vector3 in top + low + [top[1], low[2], top[2], top[2], low[2], low[1]]:
			made.add_vertex(point)
	made.generate_normals()
	return made.commit()


## Returns the mesh of a small stone, about 2 units wide.
static func crumb() -> Mesh:
	var ball := SphereMesh.new()
	ball.radial_segments = 5
	ball.rings = 2
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	made.set_smooth_group(-1)
	var corners := ball.get_faces()
	for point in corners:
		var at := point.snapped(Vector3.ONE * 0.01)
		made.add_vertex(point * (1.5 + 0.9 * sin(at.x * 23.0 + at.y * 31.0 + at.z * 17.0)))
	made.generate_normals()
	return made.commit()


## Removes all particles.
func clear() -> void:
	multimesh.buffer = _nothing


## Removes the particle in the place [param slot], if it is still the one that was added with the
## start time [param born]. Use it for a particle that has not appeared yet.
func take_back(slot: int, born: float) -> void:
	if _births[slot] == born:
		multimesh.set_instance_transform(slot, NEVER)


## Adds a particle and returns its place, for [method take_back].
## [codeblock lang=text]
## shape      Value of Fire or Smoke. Shaders with only one shape ignore it.
## born       Start time, on the clock of FcStage.now. It can be in the future.
## life       Seconds until it is gone.
## velocity   Units per second.
## sizes      Half its width at the start (x) and at the end (y), in units.
## bright     Multiplies the color.
## drag       Slows it down: its speed falls by exp(-drag * seconds). Below 0 it flies out by
##            velocity, in units, and returns to its start.
## stretch    Seconds of travel that a streak covers, or 0 for a round particle. Below 0
##            it covers exactly that much and has square ends, as a piece of a trail.
## spin       Turn rate in radians per second. For a piece of a trail: half the seconds
##            in which it was laid.
## [/codeblock]
func add(shape: int, born: float, life: float, at: Vector3, velocity: Vector3, sizes: Vector2,
		colour: Color, bright: float, drag := 0.0, stretch := 0.0, spin := 0.0) -> int:
	var slot := _next
	_births[slot] = born
	_next = (_next + 1) % multimesh.instance_count
	multimesh.set_instance_transform(slot, Transform3D(Basis(velocity,
			Vector3(born, maxf(life, 0.001), drag), Vector3(sizes.x, sizes.y, spin)), at))
	multimesh.set_instance_color(slot, colour)
	multimesh.set_instance_custom_data(slot, Color(shape, randf(), bright, stretch))
	return slot
