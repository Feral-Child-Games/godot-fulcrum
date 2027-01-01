class_name FcMountMarks
extends RefCounted
## Marks weapons on a ship that stands still, for example on an outfitter's screen. A marked weapon
## has an outline, and the part of it that the hull hides is hatched. It can also show where it
## fires: a line from the muzzle of a fixed weapon, or the arcs of a turret.
## [method FcShipBody.mark] uses it.

## Copies of a weapon that form its outline. [code]mark_line.gdshader[/code] uses the same number.
const SIDES := 8
const LINE := 2.0                   ## Width of the outline, in pixels on a screen that is 1080 pixels high.
const EDGE := 3.6                   ## The same with its dark border.
## Radius of the arcs, as a multiple of the distance from the weapon's origin to its muzzle.
const ARC_OUT := 1.45
const ARC_CLEAR := 1.35             ## Smallest radius of the arcs, as a multiple of half the weapon's size.
## Length of the line, as a multiple of the distance from the weapon's origin to its muzzle.
const SIGHT := 2.4
const SIGHT_LEAST := 0.1            ## Smallest length of the line, as a share of the ship's length.
## Number of marked weapons above which no arcs are shown, because they would overlap.
const FIELDS := 2
const TICK := 30.0                  ## Degrees between two ticks on an arc.
const OPENS := 0.28                 ## Seconds in which the marks appear.

static var _materials: Dictionary[StringName, ShaderMaterial] = {}

var _nodes: Array[GeometryInstance3D] = []
var _tween: Tween


## Removes all marks.
func clear() -> void:
	if _tween:
		_tween.kill()
	for node in _nodes:
		if is_instance_valid(node):
			node.queue_free()
	_nodes.clear()


## Marks the weapon on [param mount]. [param weapon] is the weapon as drawn, or [code]null[/code] if
## it is part of the hull. That has no outline. With [param with_field], also shows where it fires.
##
## [param on] is the node of the hull, [param long] the length of the ship in units and [param tone]
## the color.
func add(mount: FcShipMount, weapon: FcTurret, on: Node3D, tone: Color, with_field: bool, ship: FcActorRecord, long: float,
		rules: FcCampaignRules) -> void:
	if weapon:
		var shape := MeshInstance3D.new()
		shape.mesh = weapon.mesh
		_put(shape, weapon, _material(&"shape"), tone)
		var line := MultiMeshInstance3D.new()
		line.multimesh = _line_round(weapon.mesh)
		_put(line, weapon, _material(&"line"), tone)
	if with_field and mount.weapon and not mount.slot.type.is_opening:
		var field := MeshInstance3D.new()
		field.mesh = _field_of(mount, weapon, ship, long, rules)
		field.position = weapon.position if weapon else FcHullMarks.swap(mount.slot.at)
		_put(field, weapon.get_parent() if weapon else on, _material(&"fire"), tone)


func _put(node: GeometryInstance3D, on: Node3D, material: ShaderMaterial, tone: Color) -> void:
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_instance_shader_parameter(&"tone", tone)
	node.set_instance_shader_parameter(&"open", 0.0)
	on.add_child(node)
	_nodes.append(node)


## Lets the marks appear. An arc grows from its middle to both sides.
func open(on: Node) -> void:
	if _nodes:
		_tween = on.create_tween()
		_tween.tween_method(func(share: float) -> void:
			for node in _nodes:
				node.set_instance_shader_parameter(&"open", share), 0.0, 1.0, OPENS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


static func _line_round(mesh: Mesh) -> MultiMesh:
	var made := MultiMesh.new()
	made.transform_format = MultiMesh.TRANSFORM_3D
	made.mesh = mesh
	made.instance_count = SIDES
	for i in SIDES:
		made.set_instance_transform(i, Transform3D.IDENTITY)
	return made


## Returns a shared material. The render priorities draw the arcs first, then the visible part of
## the weapon, its hidden part, the outline and the dark border.
static func _material(name: StringName) -> ShaderMaterial:
	if _materials.is_empty():
		var made := func(shader: Shader, order: int) -> ShaderMaterial:
			var material := ShaderMaterial.new()
			material.shader = shader
			material.render_priority = order
			return material
		_materials[&"shape"] = made.call(preload("shaders/mark_shape.gdshader"), 10)
		_materials[&"shape"].next_pass = made.call(preload("shaders/mark_hidden.gdshader"), 11)
		_materials[&"line"] = made.call(preload("shaders/mark_line.gdshader"), 12)
		_materials[&"line"].set_shader_parameter(&"wide", LINE)
		var edge: ShaderMaterial = made.call(preload("shaders/mark_line.gdshader"), 13)
		edge.set_shader_parameter(&"wide", EDGE)
		edge.set_shader_parameter(&"dark", 1.0)
		_materials[&"line"].next_pass = edge
		_materials[&"fire"] = made.call(preload("shaders/mark_fire.gdshader"), 9)
	return _materials[name]


## Returns the mesh of the line or arcs, flat at the height of the muzzle. Its origin is that of the
## weapon.
static func _field_of(mount: FcShipMount, weapon: FcTurret, ship: FcActorRecord, long: float, rules: FcCampaignRules) -> ArrayMesh:
	var slot := mount.slot
	var mouth := FcHullMarks.swap(slot.muzzle(0))
	if weapon and weapon.mouths:
		mouth = weapon.mouths[0] * weapon.scale.x
	var reach := maxf(mouth.z, FcShipRecord.BARREL[0])
	var out := reach * ARC_OUT
	if weapon:
		var box := weapon.mesh.get_aabb()
		out = maxf(out, maxf(maxf(-box.position.x, box.end.x), maxf(-box.position.z, box.end.z)) * weapon.scale.x * ARC_CLEAR)
	var up := Vector3.UP * mouth.y
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arcs := arcs_of(mount, ship, rules)
	if arcs.is_empty():
		var ahead := _way(slot.facing)
		var from := Vector3(mouth.x, mouth.y, 0.0) + ahead * (reach * 1.08)
		_stroke(tool, from, from + ahead * maxf(reach * SIGHT, long * SIGHT_LEAST), Vector2(0.0, 1.0), Vector2.ZERO)
	for arc in arcs:
		_fan(tool, up, arc.x, arc.y, out)
	return tool.commit()


## Returns the arcs in which a turret can fire: the middle of each in degrees clockwise from the
## nose (x), and how far it reaches to either side (y). Blind spots are left out, as in [FcGunnery].
## Returns an empty array for a fixed weapon.
static func arcs_of(mount: FcShipMount, ship: FcActorRecord, rules: FcCampaignRules) -> Array[Vector2]:
	var weapon := mount.weapon
	if weapon.guidance == FcWeaponRecord.Guidance.FRONT_ARC:
		return [Vector2(0.0, rules.quarter)]
	if weapon.guidance == FcWeaponRecord.Guidance.REAR_ARC:
		return [Vector2(180.0, rules.quarter)]
	var arcs: Array[Vector2] = []
	if weapon.guidance not in FcShipMount.TURNING:
		return arcs
	var is_blind := func(bearing: float) -> bool:
		var off := absf(wrapf(bearing, -180.0, 180.0))
		var sector := &"blind_front" if off < rules.quarter else &"blind_rear" if off >= rules.blind_from else &"blind_sides"
		return weapon.has(sector) or ship.has(sector)
	var half := FcWeaponModels.arc_of(mount.slot, weapon)
	var from := mount.slot.facing - half
	if half >= 180.0:                   # all round: begin in a blind spot, if there is one
		for i in 360:
			if is_blind.call(from + i):
				from += i
				break
	var wide := roundi(half * 2.0)
	var began := -1
	for i in wide + 2:                  # one past the end, to close the last arc
		var is_open: bool = i <= wide and not is_blind.call(from + i)
		if is_open and began < 0:
			began = i
		elif not is_open and began >= 0:
			arcs.append(Vector2(from + (began + i - 1) / 2.0, (i - 1 - began) / 2.0))
			began = -1
	return arcs


static func _way(degrees: float) -> Vector3:
	return Vector3.BACK.rotated(Vector3.UP, -deg_to_rad(degrees))


static func _fan(tool: SurfaceTool, up: Vector3, middle: float, half: float, out: float) -> void:
	var steps := maxi(ceili(half / 5.0), 1)
	for side: float in [-1.0, 1.0]:
		for i in steps:
			var share := Vector2(i, i + 1) / steps
			var a := _way(middle + half * share.x * side) * out
			var b := _way(middle + half * share.y * side) * out
			_stroke(tool, up + a, up + b, Vector2.ZERO, share)
			_wedge(tool, up, a, b, share)
		if half < 179.0:
			var end := _way(middle + half * side) * out
			_stroke(tool, up + end, up + end * 0.35, Vector2(0.0, 1.0), Vector2.ONE)
	for i in range(-floori(half / TICK), floori(half / TICK) + 1):
		var to := _way(middle + i * TICK) * out
		_stroke(tool, up + to, up + to * (0.84 if i % 3 == 0 else 0.92), Vector2.ZERO, Vector2.ONE * absf(i * TICK) / half)


static func _stroke(tool: SurfaceTool, a: Vector3, b: Vector3, along: Vector2, round_: Vector2) -> void:
	var way := a.direction_to(b)
	for corner: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1)]:
		tool.set_normal(way)
		tool.set_uv(Vector2(along[corner.x], corner.y))
		tool.set_uv2(Vector2(round_[corner.x], 0.0))
		tool.add_vertex(b if corner.x else a)


static func _wedge(tool: SurfaceTool, from: Vector3, a: Vector3, b: Vector3, round_: Vector2) -> void:
	for corner: Array in [[from, 0.0, round_.x], [from + a, 1.0, round_.x], [from + b, 1.0, round_.y]]:
		tool.set_normal(Vector3.UP)
		tool.set_uv(Vector2(corner[1], 0.0))
		tool.set_uv2(Vector2(corner[2], 0.0))
		tool.add_vertex(corner[0])
