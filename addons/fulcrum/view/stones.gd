class_name FcStones
extends Node3D
## Draws hundreds of asteroids below those of the simulation, and pebbles around the ships. They are
## only scenery, and nothing can hit them. The pattern repeats without end.

const TILE := 3400.0                ## Distance after which the pattern repeats, in units.
const PER_ROCK := 26                ## Number of distant asteroids for each one in the simulation.
const MOST := 420                   ## Largest number of distant asteroids.
const CHIPS := 900                  ## Number of pebbles in a system with asteroids.
const FEW_CHIPS := 260              ## Number of pebbles in other systems.
## Smallest and largest distance of the asteroids below the plane, in units.
const DEEP := Vector2(130.0, 1500.0)
## Largest number of stations to keep clear of. The shader uses the same value.
const MOST_BUILT := 16

var _field: Array[MultiMeshInstance3D] = []


## Creates the field for a system and removes the last one. [param count] is the number of asteroids
## in the simulation, [param kinds] their models and [param share] the share of the pebbles to draw.
func fill(count: int, kinds: Array[FcRockBodies], seed_value: int, share: float) -> void:
	for old in _field:
		old.queue_free()
	_field.clear()
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_value
	var many := mini(count * PER_ROCK, MOST) if count else 0
	var chips := roundi((CHIPS if count else FEW_CHIPS) * share)
	for kind in kinds:
		for body in kind.bodies if many else [] as Array[FcRockBodies.FcShape]:
			_scatter(kind, body, FcRockBodies.FAR, many / kinds.size() / kind.bodies.size(), dice, func(one: Vector3) -> Vector4:
				var deep := lerpf(DEEP.x, DEEP.y, one.x * one.x)
				# Most are small. The large ones are far down, so that they do not look like obstacles.
				return Vector4(one.y, -deep, one.z, lerpf(5.0, 34.0 + deep * 0.09, pow(dice.randf(), 3.0))))
		var shapes := kind.pebbles()
		for shape in shapes:
			_scatter(kind, shape, FcRockBodies.FINEST, chips / kinds.size() / shapes.size(), dice, func(one: Vector3) -> Vector4:
				return Vector4(one.y, lerpf(-420.0, 110.0, one.x), one.z, lerpf(0.5, 2.6, pow(dice.randf(), 4.0))))


## Keeps the rocks away from stations and gates. [param built] holds the center (x, y, z) and radius
## (w) of each.
func keep_out_of(built: PackedVector4Array) -> void:
	built.resize(mini(built.size(), MOST_BUILT))
	for some in _field:
		var look := some.material_override as ShaderMaterial
		look.set_shader_parameter(&"built_count", built.size())
		look.set_shader_parameter(&"built", built)


## Adds rocks with one model. [param place] converts three random numbers from 0 to 1 into the
## position as a share of the tile (x, z), the height (y) and the size (w).
func _scatter(kind: FcRockBodies, body: FcRockBodies.FcShape, faces: int, many: int, dice: RandomNumberGenerator, place: Callable) -> void:
	var some := MultiMeshInstance3D.new()
	some.multimesh = MultiMesh.new()
	some.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	some.multimesh.use_colors = true
	some.multimesh.use_custom_data = true
	some.multimesh.mesh = kind.simple(body, faces)
	some.multimesh.instance_count = many
	some.multimesh.custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6)
	some.material_override = kind.paint(preload("shaders/rock_field.gdshader"))
	(some.material_override as ShaderMaterial).set_shader_parameter(&"tile", TILE)
	some.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in many:
		var at: Vector4 = place.call(Vector3(dice.randf(), dice.randf(), dice.randf()))
		var way := Basis.from_euler(Vector3(dice.randf(), dice.randf(), dice.randf()) * TAU)
		some.multimesh.set_instance_transform(i, Transform3D(way.scaled(Vector3.ONE * at.w / body.wide), Vector3(at.x * TILE, at.y, at.z * TILE)))
		some.multimesh.set_instance_color(i, shade_of(dice))
		var axis := Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized()
		some.multimesh.set_instance_custom_data(i, Color(axis.x, axis.y, axis.z, dice.randf_range(0.02, 0.5) / maxf(sqrt(at.w), 1.0)))
	add_child(some)
	_field.append(some)


## Returns a random tint, so that the rocks differ slightly in color.
static func shade_of(dice: RandomNumberGenerator) -> Color:
	var light := dice.randf_range(0.72, 1.18)
	var warm := dice.randf_range(-0.07, 0.07)
	return Color(light * (1.0 + warm), light, light * (1.0 - warm))
