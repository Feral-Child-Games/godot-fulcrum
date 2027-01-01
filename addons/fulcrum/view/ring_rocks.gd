class_name FcRingRocks
extends Node3D
## The ice and rocks in the rings of a planet, for a camera near them. They use the models of
## asteroids. The pattern repeats; see [code]ring_rock.gdshader[/code].

const TILE := 1200.0                ## Distance after which the pattern repeats, in units.
const COUNT := 11000                ## Number of rocks in one tile, at the highest graphics level.
## Standard deviation of the distance from the middle of the rings, in units.
const THICK := 5.0
const SHAPES := 3                   ## Number of models of each material.
const FACES := 90                   ## Largest number of triangles in a rock.
const ICY := 0.6                    ## Share of the rocks that is ice.

var _paints: Array[ShaderMaterial] = []


## [param ring] and [param tone] are the edges, density and color of the rings, [param turn] is
## their turn rate in radians per second, and [param share] is the share of [constant COUNT] to
## draw.
func _init(radius: float, ring: Vector4, tone: Color, turn: float, share: float, shop: FcHullShop) -> void:
	top_level = true
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(ring)
	for stuff: StringName in [&"ice", &"dust"]:
		var kind := FcRockBodies.usual(stuff, shop)
		if not kind:
			continue
		var paint := kind.new_paint(preload("shaders/ring_rock.gdshader"))
		paint.set_shader_parameter(&"tile", TILE)
		paint.set_shader_parameter(&"radius", radius)
		paint.set_shader_parameter(&"ring", ring)
		paint.set_shader_parameter(&"turning_round", turn)
		_paints.append(paint)
		var shapes := kind.pieces if kind.pieces else kind.bodies
		for i in SHAPES:
			_scatter(kind, shapes[i * 2 % shapes.size()], paint, FcStage.linear(tone), dice,
					roundi(COUNT * share * (ICY if stuff == &"ice" else 1.0 - ICY) / SHAPES))


func _scatter(kind: FcRockBodies, body: FcRockBodies.FcShape, paint: ShaderMaterial, tone: Color, dice: RandomNumberGenerator, many: int) -> void:
	var some := MultiMeshInstance3D.new()
	some.material_override = paint
	some.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	some.multimesh = MultiMesh.new()
	some.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	some.multimesh.use_colors = true
	some.multimesh.use_custom_data = true
	some.multimesh.mesh = kind.simple(body, FACES)
	some.multimesh.instance_count = many
	some.multimesh.custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6)
	# Same brightness and color as the disc that they replace.
	var tint := tone.lerp(Color.WHITE * maxf(tone.get_luminance(), 0.05), 0.5) * 2.2
	for i in many:
		var size := lerpf(0.5, 8.0, pow(dice.randf(), 9.0)) / body.wide
		var way := Basis.from_euler(Vector3(dice.randf(), dice.randf(), dice.randf()) * TAU).scaled(Vector3.ONE * size)
		some.multimesh.set_instance_transform(i, Transform3D(way, Vector3(dice.randf() * TILE, dice.randfn(0.0, THICK), dice.randf() * TILE)))
		some.multimesh.set_instance_color(i, tint * dice.randf_range(0.5, 1.4))
		var axis := Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized()
		some.multimesh.set_instance_custom_data(i, Color(axis.x, axis.y, axis.z, dice.randf_range(0.05, 0.6)))
	add_child(some)


## Moves the rocks to the rings of a planet at [param middle]. In [param level], Y points to its
## north pole.
func stand(middle: Vector3, level: Basis) -> void:
	for paint in _paints:
		paint.set_shader_parameter(&"heart", middle)
		paint.set_shader_parameter(&"level", level)
