class_name FcFlatBody
extends FcShipBody
## Draws a ship from sprites: a flat picture that faces the camera and shows the frame for its
## heading. Used for a ship without a 3D model.

const FULL_SPIN_UP := 135.0         ## Ticks in which a normal ship prepares a jump.
const LEAN := 14.0                  ## Rate at which the frames for a banking ship appear, per second.

var pictures: FcSpriteSet

var _picture := MeshInstance3D.new()
var _cell := Vector4(0.0, 0.0, 1.0, 1.0)
var _turn := 0.0
var _lean := 0.0
var _firing := 0.0                  ## Brightness of the layer that shows weapon glow, 0 to 1.
var _number := 0
var _now := 0.0
var _is_dead := false


func _init(from: FcHullModel, mass: float, tint: Color) -> void:
	model = from
	pictures = from.pictures
	weight = FcFlightPose.new(from.size.z, mass).weight
	if not pictures.mesh:
		_make_shared(pictures)
	_picture.mesh = pictures.mesh
	_picture.material_override = pictures.material
	_picture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_picture.set_instance_shader_parameter(&"tint", tint)
	add_child(_picture)


## Creates the mesh and the two materials that all ships with these sprites share.
static func _make_shared(from: FcSpriteSet) -> void:
	var plane := PlaneMesh.new()
	plane.size = from.reach
	from.mesh = plane
	from.material = _painted(from, preload("flat.gdshader"))
	from.wreck_material = _painted(from, preload("flat_wreck.gdshader"))


static func _painted(from: FcSpriteSet, shader: Shader) -> ShaderMaterial:
	var made := FcViewMaterials.make(shader)
	made.set_shader_parameter(&"noise", FcViewMaterials.noise())
	made.set_shader_parameter(&"opacity", from.look.opacity)
	for layer in from.textures:
		made.set_shader_parameter(layer, from.textures[layer])
		made.set_shader_parameter(StringName("%s_span" % layer), from.reach / from.frame_of(layer))
	return made


func fly(ship: FcActor, turn: float, _push: float, _climb: float, stage: FcStage) -> void:
	var now := stage.now
	var seconds := stage.seconds
	_number = ship.id
	_now = now
	_is_dead = ship.disabled
	_lean = lerpf(_lean, turn, 1.0 - exp(-LEAN * seconds))
	var jumps := ship as FcShipState
	var folded := clampf(jumps.jump_time / FULL_SPIN_UP * 4.0, 0.0, 1.0) if jumps else 0.0
	_face(heading, pictures.hull_set(ship, _lean, folded, now), pictures.overlay_set(ship, now))
	var fade := pictures.look.weapon_glow_fade * 0.1 if pictures.look.weapon_glow_fade > 0.0 else 5.0
	_firing = maxf(_firing - fade * seconds, 0.0)
	_picture.set_instance_shader_parameter(&"firing", _firing)


## Chooses the frame for a heading and turns the picture by the remaining degrees.
func _face(way: float, hull_set: int, overlay_set: int) -> void:
	var frame := pictures.facing(way)
	var turn := pictures.look.frames_per_turn
	_cell = pictures.cell(&"hull", int(frame.x) + hull_set * turn)
	_turn = deg_to_rad(frame.x * 360.0 / maxi(turn, 1)) - PI
	# The parent is turned to the heading. This undoes it and tilts the picture toward the camera.
	_picture.basis = Basis(Vector3.UP, deg_to_rad(way) - PI) * FcViewCamera.facing(_turn + PI - deg_to_rad(way)) \
			* Basis.from_scale(Vector3.ONE * model.grown)
	_picture.set_instance_shader_parameter(&"cell", _cell)
	_picture.set_instance_shader_parameter(&"turn", _turn)
	if pictures.textures.has(&"overlay"):
		_picture.set_instance_shader_parameter(&"overlay_cell", pictures.cell(&"overlay", int(frame.x) + overlay_set * turn))


func show_value(key: StringName, value: Variant) -> void:
	if key == &"power":
		var power: Vector4 = value
		var lamps := 1.0 if _is_dead and not pictures.look.has(&"hide_lights_disabled") else power.y
		power.y = lamps * pictures.lamp_level(_now, _number)
		if pictures.look.has(&"glow_when_turning"):
			power.x = maxf(power.x, absf(_lean))
		value = power
	_picture.set_instance_shader_parameter(key, value)


func cut(mouth: Plane) -> bool:
	show_value(&"mouth", Vector4(mouth.normal.x, mouth.normal.y, mouth.normal.z, mouth.d))
	return true


## Returns [code]false[/code], because its lamps blink and their brightness must be set in every
## frame.
func has_own_lights() -> bool:
	return false


func glow_from_firing() -> void:
	_firing = 1.0


func cast(_is_shadow: bool) -> void:
	pass


func muzzle_of(_mount: int, _barrel: int, place: Vector2, _way: float, _now_at: float) -> FcMuzzle:
	return FcMuzzle.on(self, on_body(place, 1.0))


## Returns a random position on the hull that is not transparent. The arguments are used only if
## there is none.
func spot_at(out: float, angle: float) -> Vector3:
	if pictures.solid.is_empty():
		return Vector3(cos(angle) * model.size.x, 0.0, sin(angle) * model.size.z) * out * 0.5
	var place := pictures.solid[randi() % pictures.solid.size()]
	return Vector3(place.x * model.grown, 1.0, place.y * model.grown)


## Returns pieces that all draw the same picture. The shader shows a different part of it for each.
func break_up(share: float) -> Array[FcWrecks.FcPart]:
	var count := clampi(roundi(9.0 * share), 3, 9)
	var size := model.size
	var hearts: Array[Vector2] = []
	for i in count:
		var side := -1.0 if i % 2 else 1.0
		hearts.append(Vector2(side * randf_range(0.05, 0.34) * size.x, ((i + randf_range(0.3, 0.7)) / count - 0.5) * size.z))
	var parts: Array[FcWrecks.FcPart] = []
	for i in count:
		var values := {&"cell": _cell, &"turn": _turn, &"shard": Vector4(i, count, _now, size.x)}
		for pair in range(0, count, 2):
			var b := hearts[pair + 1] if pair + 1 < count else Vector2(1e6, 1e6)
			values[StringName("hearts%d" % (pair / 2))] = Vector4(hearts[pair].x, hearts[pair].y, b.x, b.y)
		var middle := Vector3(hearts[i].x, 0.0, hearts[i].y)
		var part := FcWrecks.FcPart.make(pictures.mesh, pictures.wreck_material, Transform3D(Basis.IDENTITY, middle), size.z / count, values)
		part.within = Transform3D(Basis.IDENTITY, -middle) * _picture.transform
		parts.append(part)
	return parts
