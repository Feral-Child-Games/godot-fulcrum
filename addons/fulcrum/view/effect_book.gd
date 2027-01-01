class_name FcEffectBook
extends RefCounted
## Reads the effects in [code]effects[/code] in [code]look.json[/code]. An effect is a list of
## layers, and [FcEffects] plays them.
##
## In the file, times are in milliseconds. A size or speed is one number or two: from birth to end
## for a size, lowest and highest for a speed. Those that end in [code]_l[/code] are in lengths of
## the ship and are added to the others, which are in units.
## [codeblock lang=text]
## draw             What the layer draws, see below.
## start, life      When it begins and how long it lasts.
## count, over      How many there are, and the time in which they begin one after another.
## size, size_l     Half width.
## speed, speed_l   Speed outward per second.
## cone             Angle around the direction of the effect in which they fly, in degrees.
## lift             How far they fly up out of the plane. For a light, its height in ship lengths.
## scatter          Greatest distance from the middle at the start, in ship lengths.
## drag             How fast they slow down, per second.
## ride             Keeps the velocity of the ship.
## timed            Lasts longer on larger ships.
## colour, alpha    Color and opacity. For explosions, alpha is the amount of black smoke.
## bright           Brightness. For a chip or crumb, how hot it is at first.
## data             Uses the color of the weapon or ship instead of colour.
## burns            Uses the color of the light that leaks from the ship, if it leaks light.
## back             Share of the life after which everything is drawn back into the middle.
##                  For sparks and chips, speed_l is then the distance they fly.
## then             The effect at the end of a streamer or in the middle of a fold.
## [/codeblock]
## Some values are for certain layers only:
## [codeblock lang=text]
## rise, hold       light: time until it is brightest, and time it stays so.
## gas              light: also lights the gas around it.
## hard             light: can be brighter than other large lights. For very short ones.
## arms             blast: number of burning arms, 0 to 6.
## swallows         breach, collapse, glare: removes smoke, sparks and debris nearby.
## stretch          spark, jet: seconds of flight that its streak covers.
## gleam            chip, crumb: how strongly its faces flash as they turn.
## [/codeblock]
## A layer can draw one of these:
## [codeblock lang=text]
## spark, ember, glint, flash, flare, halo, jet      Particles of light.
## puff, vapour                                      Particles of smoke.
## chip, crumb       Scraps of metal and of stone.
## streamer          Burning pieces that fly off and leave a trail.
## light             A light on hulls nearby.
## ring              A ring that spreads.
## blast, breach, cloud, pulse, collapse, bubble, glare      Explosions.
## spout             A jet of fire out of the hull.
## tongue            Plasma out of the cracks of the hull. size_l is the longest and the shortest.
## fluid, splash     The liquid inside an organic hull, calm or thrown out.
## fold              The ship folds into its middle.
## eye               The light into which it folds.
## pieces            The pieces of the hull. With a count of 2, it breaks into two halves first.
##                   speed_l multiplies how fast the pieces part. With bright, their edges glow in the color.
## [/codeblock]


## One layer of an effect. The description of [FcEffectBook] explains the values. Here, times are in
## seconds, [member cone] is in radians and [member colour] is in linear space.
class FcLayer:
	var draw := ""
	var start := 0.0
	var life := Vector2.ONE
	var count := Vector2i.ONE
	var over := 0.0
	var size := Vector2.ZERO
	var size_l := Vector2.ZERO
	var speed := Vector2.ZERO
	var speed_l := Vector2.ZERO
	var cone := TAU
	var lift := 0.0
	var scatter := 0.0
	var drag := 0.0
	var back := 0.0
	var stretch := 0.0
	var bright := 0.0
	var gleam := 0.25
	var alpha := 1.0
	var colour := Color.WHITE
	var data := false
	var burns := false
	var ride := false
	var timed := false
	var rise := 0.0
	var hold := 0.0
	var share := 1.0
	var arms := 0
	var gas := false
	var hard := false
	var swallows := false
	var then := ""


static var _open: Dictionary[StringName, Array] = {} ## The effects that have been read, by name.
static var _grain := 1.0            ## Value of [member FcStage.grain] when they were read.


## Returns the layers of an effect. Sizes and speeds in units are multiplied by
## [member FcStage.grain].
static func layers(effect: StringName) -> Array:
	if _grain != FcStage.grain:
		_grain = FcStage.grain
		_open.clear()
	if not _open.has(effect):
		var list: Array[FcLayer] = []
		for entry: Dictionary in FcViewLook.section("effects")[effect]:
			list.append(_layer(entry))
		_open[effect] = list
	return _open[effect]


static func _layer(entry: Dictionary) -> FcLayer:
	var made := FcLayer.new()
	if entry["draw"] == "pieces":
		made.speed_l = Vector2.ONE
	for key: String in entry:
		var value: Variant = entry[key]
		match key:
			"start", "over", "rise", "hold":
				made.set(key, value / 1000.0)
			"life":
				made.life = _pair(value) / 1000.0
			"count":
				made.count = Vector2i(_pair(value))
			"cone":
				made.cone = deg_to_rad(value)
			"colour":
				made.colour = Color(value).srgb_to_linear()
			"size", "size_l", "speed", "speed_l":
				made.set(key, _pair(value))
			_:
				made.set(key, value)
	made.size *= _grain
	made.speed *= _grain
	return made


static func _pair(value: Variant) -> Vector2:
	return Vector2(value[0], value[1]) if value is Array else Vector2(value, value)
