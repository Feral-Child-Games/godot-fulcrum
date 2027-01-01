class_name FcShieldSkin
extends MeshInstance3D
## Draws the shield of a ship. It lies closely around the hull and is invisible except where it is
## hit. The hits are stored in the ship's row of the [FcBlowTable]. [code]shield.gdshader[/code]
## draws them on the shield, and the shader of the hull draws their light on the plating.

## Hits less than this many seconds apart, at nearly the same place, are shown as one.
const GAP := 0.05
## Distance that a beam moves before the next part of its trail is stored, as a share of the ship's
## length.
const TRAIL := 0.05
const BACK_AT := 0.08               ## Share of the shield from which it counts as restored.
const BEAM := FcBlowLook.Kind.BEAM

## The look that the player chose for all shields, or [code]NONE[/code] for those of the campaign.
## [FcPlayerView] sets it.
static var chosen := FcShieldLook.Type.NONE
## If [code]true[/code], shields have the colors that the campaign gives them. [FcPlayerView] sets
## it.
static var own_colours := false
static var _material: ShaderMaterial

## If [code]true[/code], the shield has collapsed and is not restored yet.
var is_down := false
## If [code]true[/code], it also lies around the parts that come out in a fight.
var is_out := false
var type := FcShieldLook.Type.GLASS ## How it looks.
var colour := Color.WHITE           ## Color of the sparks that fly off it, in linear space.

var _model: FcHullModel
var _table: FcBlowTable
var _row := -1
var _length := 40.0
var _weight := 0.0
var _left := 1.0
var _down_at := -1000.0
var _back_at := -1000.0
var _quiet := -1000.0
var _latest := -10.0
var _last := Vector3.ZERO           ## Position of the last hit.
var _force := 0.0
var _slot := 0
var _look: FcShieldLook
var _runs := 1.0                    ## Factor on the size of hits, from its look.
var _worn := Vector2i.ZERO          ## The values of [member chosen] and [member own_colours] that it shows.
var _ends := PackedFloat32Array()   ## For each hit in the row, the time at which it is over.
## The last stored point of each beam's trail (x, y, z) and its place in the row (w), by the id of
## the ship that fires it.
var _beams: Dictionary[int, Vector4] = {}


func _init(table: FcBlowTable, row: int, model: FcHullModel, length: float, weight: float) -> void:
	if not _material:
		_material = FcViewMaterials.make(preload("shaders/shield.gdshader"))
		_material.set_shader_parameter(&"noise", FcViewMaterials.noise())
		_material.render_priority = 2
	material_override = _material
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	visible = false
	set_instance_shader_parameter(&"row", row)
	_model = model
	_table = table
	_row = row
	_length = length
	_weight = weight
	_ends.resize(FcBlowTable.BLOWS)
	_ends.fill(-1000.0)


## Sets the look of the shield. What the campaign leaves out comes from [code]shields[/code] in
## [code]look.json[/code].
func wear(look: FcShieldLook) -> void:
	_look = look
	_worn = Vector2i(chosen, int(own_colours))
	type = chosen if chosen else look.type if look.type else FcShieldLook.Type.GLASS
	_runs = FcBlowLook.shield(type).get("reach", 1.0)
	var usual := FcStage.linear(Color(FcBlowLook.shield(type)["color"]))
	var own := FcStage.linear(look.color) if own_colours and look.color != Color.WHITE else usual
	var low := FcStage.linear(look.low_color) if own_colours and look.low_color != Color.WHITE else own * 0.8
	colour = own.lerp(Color.WHITE, 0.4)
	_table.write(_row, 1, Vector4(own.r, own.g, own.b, clampf(_length * 0.034, 2.0 * FcStage.grain, 4.0)))
	_table.write(_row, 2, Vector4(type - 1, 0.0, 0.0, 0.0))
	_table.write(_row, 3, Vector4(low.r, low.g, low.b, _length))


## Shows a hit. Returns [code]false[/code] if it was added to one that is still shown.
## [codeblock lang=text]
## at      Position on the shield, relative to the body of the ship.
## way     Direction of the shot, relative to the body.
## along   0 if it hits straight on, 1 if it flies along the hull.
## force   Square root of the damage.
## share   Damage as a share of the whole shield.
## light   Color, in linear space.
## by      Id of the ship that fired.
## [/codeblock]
func strike(blow: FcBlowLook.Kind, at: Vector3, way: Vector3, along: float, force: float, share: float, now: float, light: Color, by: int) -> bool:
	if blow == BEAM:
		return _burn(at, way, along, force, now, light, by)
	var adds := now - _latest < GAP and at.distance_to(_last) < _length * 0.08
	if adds:
		force = sqrt(force * force + _force * _force)
	else:
		_latest = now
		_last = at
		_slot = _free(now)
	_force = force
	var entry := FcBlowLook.on_shield(blow, type)
	var reach := _reach(force) * _runs
	var lasts := clampf(0.9 + force * 0.02, 0.9, 1.2)
	if FcBlowLook.shield(type).has("by_ship"):
		# The whole shield of a small ship lights up. On a large one, a harder hit lights up more of it.
		reach = lerpf(minf(9.0 + force * 2.6 + _length * 0.10, _length * 0.85), _length * 0.9,
				maxf(smoothstep(0.04, 0.16, share), smoothstep(48.0, 28.0, _length)))
		lasts = lerpf(0.75, 1.5, _weight)
	_light(_slot, blow, _last, Vector4(way.x, way.y, way.z, along), light, reach * entry.reach, entry.lasts * lasts, entry.bright, _inset(way), _latest)
	return not adds


## Returns how far the light of a hit spreads over the shield, in units. It depends on the shot and
## not on the ship.
static func _reach(force: float) -> float:
	return 30.0 * FcStage.grain * pow(force, 0.6)


## Returns the distance from the last hit to the hull, along the direction of the shot, in units.
func _inset(way: Vector3) -> float:
	var edge := _model.boundary(is_out)
	return clampf((edge.plating(_last, way, 1.0) - _last).dot(way), 0.0, _length * 0.5) if edge and edge.outline and way != Vector3.ZERO else 0.0


## Shows a beam: a point that moves along with it, and the trail that it leaves.
func _burn(at: Vector3, way: Vector3, along: float, force: float, now: float, light: Color, by: int) -> bool:
	var entry := FcBlowLook.on_shield(BEAM, type)
	var was: Vector4 = _beams.get(by, Vector4(0.0, 0.0, 0.0, -1.0))
	var slot := int(was.w)
	var is_new := slot < 0 or _ends[slot] < now
	# Each hit of a beam is a thirtieth of a second.
	var reach := (7.0 + force * 3.0 + _length * 0.05 if FcBlowLook.shield(type).has("by_ship") else _reach(force * 2.0) * _runs) * entry.reach
	if is_new:
		slot = _free(now)
		was = Vector4(at.x, at.y, at.z, slot)
	_last = at
	_light(slot, BEAM, at, Vector4(way.x, way.y, way.z, along), light, reach, entry.lasts, entry.bright, _inset(way), now)
	var from := Vector3(was.x, was.y, was.z)
	if at.distance_to(from) > maxf(_length * TRAIL, 1.5):
		var left := FcBlowLook.on_shield(FcBlowLook.Kind.TRAIL, type)
		var went := at - from
		_light(_free(now), FcBlowLook.Kind.TRAIL, from, Vector4(went.x, went.y, went.z, 0.0), light, reach, left.lasts, left.bright, 0.0, now)
		was = Vector4(at.x, at.y, at.z, slot)
	_beams[by] = was
	return is_new


func _free(now: float) -> int:
	var best := 0
	for i in _ends.size():
		if _ends[i] < _ends[best]:
			best = i
	return best


func _light(slot: int, blow: FcBlowLook.Kind, at: Vector3, way: Vector4, light: Color, reach: float, lasts: float, bright: float, inset: float, now: float) -> void:
	var first := FcBlowTable.FIRST + slot * FcBlowTable.EACH
	_table.write(_row, first, Vector4(at.x, at.y, at.z, now))
	_table.write(_row, first + 1, way)
	_table.write(_row, first + 2, Vector4(light.r, light.g, light.b, blow))
	_table.write(_row, first + 3, Vector4(reach, lasts, bright, inset))
	_ends[slot] = now + lasts
	_show_until(now + lasts)


func _show_until(then: float) -> void:
	_quiet = maxf(_quiet, then)
	_table.write(_row, 0, Vector4(_quiet, _left, _down_at, _back_at))
	mesh = _model.shield(is_out)
	visible = mesh != null


## Updates the shield. Call it every frame. [param left] is the share of the shield that is left.
func watch(left: float, now: float) -> void:
	if _worn != Vector2i(chosen, int(own_colours)):
		wear(_look)
	if visible and absf(left - _left) > 0.01:
		_left = left
		_table.write(_row, 0, Vector4(_quiet, _left, _down_at, _back_at))
	_left = left
	if is_down and left >= BACK_AT:
		is_down = false
		_back_at = now
		_show_until(now + 1.1)
	if visible and now > _quiet:
		visible = false


## Shows that the shield collapses after a hit at [param at]. Returns [code]false[/code] if it had
## collapsed already.
func give_out(at: Vector3, now: float) -> bool:
	if is_down:
		return false
	is_down = true
	_down_at = now
	_table.write(_row, 2, Vector4(_table.read(_row, 2).x, at.x, at.y, at.z))
	_show_until(now + 0.9)
	return true
