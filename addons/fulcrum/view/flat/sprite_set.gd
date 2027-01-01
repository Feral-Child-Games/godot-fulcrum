class_name FcSpriteSet
extends RefCounted
## The sprites of a ship or stellar, seen from all sides. The frames are in rows on one sheet,
## clockwise from up. Further sets, such as a banking ship, follow the first. Every layer has the
## same rows and columns as the hull, but its frames can be larger.

const LAYERS: Array[StringName] = [&"hull", &"overlay", &"glow", &"lights", &"weapon"]
const BLINK_STEP := 1.0 / 30.0      ## Length of the frames in which blinking is counted, in seconds.

var look: FcWorldRecords.FcLook     ## The campaign entry.
var textures: Dictionary[StringName, Texture2D] = {} ## The sheet of each layer.
var size := Vector2.ONE             ## Size of a frame of the hull, in units.
var reach := Vector2.ONE            ## Size of the largest frame of any layer, in units.

# Shared by all ships with these sprites. FcFlatBody creates them.
var mesh: Mesh
var material: ShaderMaterial
var wreck_material: ShaderMaterial

var tone := Color.GRAY              ## Average color of the hull.
var glow := Color.WHITE             ## Color of its brightest part.
## Some positions on the hull that are not transparent: left (x) and forward (y) from the middle, in
## units.
var solid := PackedVector2Array()

var _world: FcPlanetPicture         ## The planet that it shows, once [method world] was called.

var _grid := Vector2i.ONE           ## Number of columns and rows on the sheet.


## Loads the sprites of a campaign entry. Returns [code]null[/code] if there is no sheet for the
## hull. This is slow, so call it on a worker thread.
##
## [param open_picture] loads an image by its name, see [member FcHullShop.open_picture]. With two
## parameters, it also receives the name of a mask. [param of_world] prepares the result of
## [method world] as well.
static func open(from: FcWorldRecords.FcLook, open_picture: Callable, of_world := false) -> FcSpriteSet:
	var made := FcSpriteSet.new()
	made.look = from
	var hull: Image
	for layer in LAYERS:
		if not from.sheets.has(layer):
			continue
		var mask: String = from.sheets.get(StringName("%s_mask" % layer), "")
		var image: Image = open_picture.call(from.sheets[layer], mask) if mask and open_picture.get_argument_count() > 1 \
				else open_picture.call(from.sheets[layer])
		if image and not image.is_empty():
			if not image.has_mipmaps():
				image.generate_mipmaps()
			made.textures[layer] = ImageTexture.create_from_image(image)
			if layer == &"hull":
				hull = image
	if hull is not Image:           # not `== null`: that can crash on several threads at once
		return null
	var sheet: Vector2 = made.textures[&"hull"].get_size()
	made.size = Vector2(from.frame_size) if from.frame_size.x > 0 and from.frame_size.y > 0 else sheet
	made._grid = Vector2i(maxi(int(sheet.x / made.size.x), 1), maxi(int(sheet.y / made.size.y), 1))
	for layer in made.textures:
		made.reach = made.reach.max(made.frame_of(layer))
	made._find_solid(hull)
	if of_world:                    # on this thread, because it takes a while
		made._world = FcPlanetPicture.new(made._first_frame(hull))
	return made


## Returns what kind of planet it shows.
func world() -> FcPlanetPicture:
	if not _world:
		_world = FcPlanetPicture.new(_first_frame(textures[&"hull"].get_image()))
	return _world


func _first_frame(sheet: Image) -> Image:
	return sheet.get_region(Rect2i(Vector2i.ZERO, Vector2i(size)))


## Samples the first frame, in which the ship points up, for [member solid], [member tone] and
## [member glow].
func _find_solid(sheet: Image) -> void:
	const STEPS := 14
	var sum := Vector3.ZERO
	var most := 0.0
	for row in STEPS:
		for column in STEPS:
			var share := (Vector2(column, row) + Vector2.ONE * 0.5) / STEPS
			var here := sheet.get_pixelv(Vector2i(share * size))
			if here.a > 0.5:
				solid.append(Vector2(0.5 - share.x, 0.5 - share.y) * size)
				sum += Vector3(here.r, here.g, here.b)
				if here.v * (0.4 + here.s) > most:
					most = here.v * (0.4 + here.s)
					glow = here
	if not solid.is_empty():
		sum /= solid.size()
		tone = Color(sum.x, sum.y, sum.z)


## Returns the size of a frame of a layer.
func frame_of(layer: StringName) -> Vector2:
	return size if layer in [&"hull", &"overlay"] else textures[layer].get_size() / Vector2(_grid)


## Returns the position (x, y) and size (z, w) of a frame on the sheet, as shares of the sheet.
func cell(layer: StringName, frame: int) -> Vector4:
	var sheet: Vector2 = textures[layer].get_size()
	var frame_size := frame_of(layer)
	var across := maxi(int(sheet.x / frame_size.x), 1)
	frame = posmod(frame, across * maxi(int(sheet.y / frame_size.y), 1))
	return Vector4(frame % across, frame / across, 1.0, 1.0) * Vector4(frame_size.x / sheet.x,
			frame_size.y / sheet.y, frame_size.x / sheet.x, frame_size.y / sheet.y)


## Returns how many frames fit on the sheet. The last ones can be empty.
func frames(layer: StringName) -> int:
	var room := (textures[layer].get_size() / frame_of(layer)).floor()
	return maxi(int(room.x * room.y), 1)


## Returns the frame for a heading in degrees (x), and by how many degrees the picture still has to
## be turned (y).
func facing(heading: float) -> Vector2:
	var turn := 360.0 / maxi(look.frames_per_turn, 1)
	var frame := roundi(heading / turn)
	return Vector2(posmod(frame, look.frames_per_turn), heading - frame * turn)


## Returns the set of frames that fits what the ship is doing. [param lean] is from -1 (left) to 1
## (right), and [param folded] from 0 to 1.
func hull_set(ship: FcActor, lean: float, folded: float, now: float) -> int:
	var sets: int = look.sets.get(&"hull", 1)
	if sets < 2:
		return 0
	if look.has(&"banks") or look.has(&"glow_when_turning"):
		return 0 if absf(lean) < 0.3 or sets < 3 else (1 if lean < 0.0 else 2)
	if look.has(&"unfolds_to_fire"):        # the last set at rest, the first when its guns are out
		return roundi((1.0 - clampf(ship.guns_out / maxf(ship.record.unfold_time, 1.0), 0.0, 1.0)) * (sets - 1))
	if look.has(&"folds"):
		return roundi(folded * (sets - 1))
	if look.has(&"shows_key_fighter"):
		for bank in ship.banks:
			if bank.rounds > 0 and bank.weapon.carried_ship and bank.weapon.carried_ship == (ship.record as FcShipRecord).key_fighter:
				return 1
		return 0
	if look.has(&"animates") and not (ship.disabled and look.has(&"still_when_disabled")):
		return _step(now) % sets
	return 0


## Returns the set of frames for the overlay, which is animated.
func overlay_set(ship: FcActor, now: float) -> int:
	return 0 if ship.disabled and look.has(&"still_when_disabled") else _step(now) % maxi(look.sets.get(&"overlay", 1), 1)


func _step(now: float) -> int:
	return int(now * FcCampaignRules.TICKS_PER_SECOND / maxf(look.frame_time, 1.0))


## Returns the brightness of the running lights, by the [code]blink[/code] of the entry.
## [param seed_value] shifts the time at which they blink.
func lamp_level(now: float, seed_value: int) -> float:
	if look.blink.size() < 5:
		return 1.0
	var frame := now / BLINK_STEP + seed_value * 7.0
	var a := look.blink[1]
	var b := look.blink[2]
	var c := look.blink[3]
	var d := look.blink[4]
	match int(look.blink[0]):
		1:
			var beat := maxf(a + b, 1.0)
			var group := beat * maxf(c, 1.0)
			var t := fmod(frame, group + maxf(d, 0.0))
			return 1.0 if t < group and fmod(t, beat) < b else 0.0
		2:
			var rise := maxf(c - a, 0.01) / maxf(b * 0.01, 0.01)
			var fall := maxf(c - a, 0.01) / maxf(d * 0.01, 0.01)
			var t := fmod(frame, rise + fall)
			return lerpf(a, c, t / rise if t < rise else 1.0 - (t - rise) / fall) / 32.0
		3:
			return lerpf(a, b, float(hash(int(frame / maxf(c, 1.0))) % 1000) / 1000.0) / 32.0
	return 1.0
