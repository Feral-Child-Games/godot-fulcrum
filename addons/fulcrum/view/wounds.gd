class_name FcWounds
extends RefCounted
## The marks of hits on the plating of a ship. They glow, cool, and stay until the armor is
## repaired. They are stored in the ship's row of the [FcBlowTable], and the shader of the hull
## draws them.

const KEPT := FcBlowTable.WOUNDS    ## Largest number of marks. A new one then replaces the oldest.
const EVERY := 0.05                 ## Shortest time between two bursts of sparks from a beam, in seconds.
const LONGEST := 0.25               ## Longest straight cut of a beam, as a share of the ship's length.


## The cut that a beam is making now.
class FcCut:
	var from := Vector3.ZERO
	var last := Vector3.INF
	var slot := 0


var _table: FcBlowTable
var _row := -1
var _length := 40.0
var _next := 0
var _began := PackedFloat32Array()  ## Time at which each mark was made, or -1000 for none.
## The cut that each beam is making, by the id of the ship that fires it.
var _cuts: Dictionary[int, FcCut] = {}
var _sparked := -1.0
var _worst := 0.0                   ## Largest share of the armor that was gone since the last repair.


func _init(table: FcBlowTable, row: int, length: float) -> void:
	_table = table
	_row = row
	_length = length
	_began.resize(KEPT)
	_began.fill(-1000.0)


## Returns the radius of the mark from a hit with this damage, in units.
func size_of(blow: FcBlowLook.Kind, harm: float) -> float:
	return clampf(sqrt(harm) * FcBlowLook.entry(blow).wide, maxf(1.2 * FcStage.grain, _length * 0.014), _length * 0.22)


## Adds a mark. [param at] and [param way] are the position and direction of the hit, relative to
## the body, and [param by] is the id of the ship that fired. Returns [code]true[/code] if sparks
## should fly off.
func strike(blow: FcBlowLook.Kind, at: Vector3, way: Vector3, harm: float, now: float, colour: Color, by: int) -> bool:
	if blow == FcBlowLook.Kind.TRACTOR:
		return false
	if blow == FcBlowLook.Kind.BEAM:
		return _cut(at, harm, now, colour, by)
	_write(_next, blow, at, way, colour, size_of(blow, harm), FcBlowLook.entry(blow).glows, now)
	_next = (_next + 1) % KEPT
	return true


## Extends the cut of a beam, or starts a new one.
func _cut(at: Vector3, harm: float, now: float, colour: Color, by: int) -> bool:
	var cut: FcCut = _cuts.get(by)
	if not cut or now - _began[cut.slot] > 0.2:
		cut = FcCut.new()
		cut.from = at
		_cuts[by] = cut
	elif at.distance_to(cut.from) > _length * LONGEST:
		cut.from = cut.last
	if cut.from == at or cut.from == cut.last:
		cut.slot = _next
		_next = (_next + 1) % KEPT
	cut.last = at
	_write(cut.slot, FcBlowLook.Kind.BEAM, cut.from, at - cut.from, colour, size_of(FcBlowLook.Kind.BEAM, harm) * 0.6,
			FcBlowLook.entry(FcBlowLook.Kind.BEAM).glows, now)
	if now - _sparked < EVERY:
		return false
	_sparked = now
	return true


func _write(slot: int, blow: FcBlowLook.Kind, at: Vector3, way: Vector3, colour: Color, size: float, glows: float, now: float) -> void:
	var first := FcBlowTable.FIRST_WOUND + slot * FcBlowTable.EACH
	_began[slot] = now
	_table.write(_row, first, Vector4(at.x, at.y, at.z, now))
	_table.write(_row, first + 1, Vector4(way.x, way.y, way.z, 0.0))
	_table.write(_row, first + 2, Vector4(colour.r, colour.g, colour.b, blow))
	_table.write(_row, first + 3, Vector4(size, glows, 1.0, fmod(now * 7.31 + slot * 0.137, 1.0)))


## Removes the oldest marks as the armor is repaired. [param hurt] is the share of the armor that is
## gone.
func heal(hurt: float) -> void:
	_worst = maxf(_worst, hurt)
	var allowed := ceili(KEPT * hurt / maxf(_worst, 0.001))
	if allowed >= KEPT:
		return
	for back in KEPT:
		var slot := posmod(_next - 1 - back, KEPT)
		if _began[slot] > -900.0:
			allowed -= 1
			if allowed < 0:
				_began[slot] = -1000.0
				_table.write(_row, FcBlowTable.FIRST_WOUND + slot * FcBlowTable.EACH, Vector4(0.0, 0.0, 0.0, -1000.0))
