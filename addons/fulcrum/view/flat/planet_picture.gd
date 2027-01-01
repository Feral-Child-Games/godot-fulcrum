class_name FcPlanetPicture
extends RefCounted
## Finds out what kind of planet a sprite shows, and its colors. The planet is then drawn in 3D with
## that look, and the sprite itself is not shown.

const STEPS := 56                   ## Number of samples along each side of the sprite.

## If [code]false[/code], the sprite shows something other than a plain planet, such as a ring
## station, and is drawn as it is.
var is_ball := true
var inputs := {"ring_amount": 0.0}  ## What was found, by the names in [constant FcPlanetLook.INPUTS].

var _picture: Image
var _ball := 0.5                    ## Radius of the planet, as a share of the width of the sprite.


func _init(picture: Image) -> void:
	_picture = picture
	_measure()
	if not is_ball:
		return
	var lit := _lit_part()
	if lit.size() < 30:
		inputs["kind"] = "barren"
		return
	var middle := _middle(lit)
	var kind := _kind_of(middle, lit)
	inputs.merge({"kind": kind, "colours": _ground(lit) if kind == "living" else _row(lit)})
	if kind not in ["living", "barren", "molten"]:
		inputs["air"] = _vivid(middle)
	elif kind == "living":
		inputs["air"] = _vivid(_common(lit)[0])


## Returns the color at a position. The middle of the sprite is zero, and its width is 1.
func _at(place: Vector2) -> Color:
	return _picture.get_pixelv(Vector2i((place * _picture.get_width() + Vector2(_picture.get_size()) * 0.5) \
			.clamp(Vector2.ZERO, Vector2(_picture.get_size()) - Vector2.ONE)))


## Finds the largest round, opaque area in the middle. If too much around it is opaque as well, the
## sprite is not a plain planet.
func _measure() -> void:
	var high := float(_picture.get_height()) / _picture.get_width()
	_ball = minf(high, 1.0) * 0.5
	while _ball > 0.12:
		var solid := 0
		for i in 48:
			if _at(Vector2.from_angle(TAU * i / 48.0) * _ball * 0.93).a > 0.5:
				solid += 1
		if solid >= 46:
			break
		_ball -= 0.01
	if _ball > 0.40:
		return
	var filled := 0
	var room := 0
	for row in STEPS:
		for column in STEPS:
			var place := (Vector2(column, row) / (STEPS - 1.0) - Vector2.ONE * 0.5) * Vector2(1.0, high)
			if place.length() > _ball * 1.08:
				room += 1
				filled += 1 if _at(place).a > 0.5 else 0
	is_ball = _ball > 0.2 and filled < room * 0.34


## Returns the colors of the sunlit side, sorted from dark to light.
func _lit_part() -> Array[Color]:
	var kept: Array[Color] = []
	for row in STEPS:
		for column in STEPS:
			var place := (Vector2(column, row) / (STEPS - 1.0) - Vector2.ONE * 0.5) * 1.7 * _ball
			if place.length() < _ball * 0.8:
				var c := _at(place)
				if c.a > 0.9 and c.v > 0.12:
					kept.append(c)
	# The darkest third is left out, because it is the night side.
	kept.sort_custom(func(a: Color, b: Color) -> bool: return a.get_luminance() < b.get_luminance())
	return kept.slice(kept.size() / 3)


## Returns how much more the colors change from top to bottom than from side to side. A gas giant
## has a high value.
func _banded() -> float:
	var down := 0.0
	var across := 0.0
	var gap := _ball * 0.16
	for row in STEPS:
		for column in STEPS:
			var place := (Vector2(column, row) / (STEPS - 1.0) - Vector2.ONE * 0.5) * 1.5 * _ball
			if place.length() < _ball * 0.7:
				var here := _at(place)
				down += _apart(here, _at(place + Vector2(0.0, gap)))
				across += _apart(here, _at(place + Vector2(gap, 0.0)))
	return down / maxf(across, 0.001)


static func _apart(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


func _kind_of(middle: Color, lit: Array[Color]) -> String:
	if _banded() > 1.35:
		return "gas"
	var fresh := lit.filter(func(c: Color) -> bool: return c.s > 0.2 and c.h > 0.2 and c.h < 0.72).size()
	if middle.s < 0.17 and fresh < lit.size() / 4:
		return "ice" if middle.v > 0.6 else "barren"
	if middle.h < 0.16 or middle.h > 0.94:
		return "molten" if middle.v < 0.42 and middle.s > 0.5 else "desert" if middle.s > 0.3 else "barren"
	return "ice" if middle.s < 0.32 and middle.v > 0.75 else "living"


static func _middle(some: Array[Color]) -> Color:
	var sum := Vector3.ZERO
	for c in some:
		sum += Vector3(c.r, c.g, c.b)
	sum /= maxf(some.size(), 1.0)
	return Color(sum.x, sum.y, sum.z)


## Returns five colors, from dark to light. They are brightened, because the planet gets its shading
## from the sun of the scene.
static func _row(some: Array[Color]) -> Array:
	var row: Array = []
	for i in 5:
		row.append(_middle(some.slice(some.size() * i / 5, some.size() * (i + 1) / 5)))
	# Sprites are often dark. The planet gets its shading from the sun of the scene.
	var lift := clampf(0.8 / maxf(row[4].v, 0.01), 1.0, 2.2)
	return row.map(func(c: Color) -> Color: return Color(c.r * lift, c.g * lift, c.b * lift))


## Returns the average of the most common hue, and an array with the colors of other hues.
static func _common(lit: Array[Color]) -> Array:
	var hues := PackedFloat32Array()
	hues.resize(12)
	for c in lit:
		hues[int(c.h * 11.99)] += c.s
	var most := 0
	for i in 12:
		most = i if hues[i] > hues[most] else most
	var middle_hue := (most + 0.5) / 12.0
	var same: Array[Color] = []
	var other: Array[Color] = []
	for c in lit:
		if absf(wrapf(c.h - middle_hue, -0.5, 0.5)) < 0.085:
			same.append(c)
		elif c.s > 0.12:
			other.append(c)
	return [_middle(same), other]


## Returns the five colors of a living planet: the most common hue for the sea, the others for the
## land.
static func _ground(lit: Array[Color]) -> Array:
	var found := _common(lit)
	var sea: Color = found[0]
	var land: Array[Color] = found[1]
	var row: Array = FcViewLook.section("planets")["living"]["colours"].duplicate()
	row[0] = sea.darkened(0.72)
	row[1] = sea.darkened(0.30)
	if land.size() > lit.size() / 9:
		var steps := _row(land)
		row[2] = (steps[1] as Color).darkened(0.35)
		row[3] = (steps[3] as Color).darkened(0.1)
	elif sea.h < 0.5 or sea.h > 0.7:           # a planet with a single, unusual color
		row[2] = sea.darkened(0.45).lerp(Color(row[2]), 0.3)
		row[3] = sea.lightened(0.1).lerp(Color(row[3]), 0.4)
	return row


static func _vivid(colour: Color) -> Color:
	return Color.from_hsv(colour.h, clampf(colour.s * 1.2, 0.25, 0.75), 1.0)
