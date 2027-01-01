class_name FcSystemRecipe
extends RefCounted
## The light and the sky of a system. They follow from its campaign entry, and from the colors and
## strengths in [code]skies[/code] of [code]look.json[/code].

var sun := Color.WHITE              ## Color of the sunlight.
## Color of the star itself, for ports in orbit. In flight, all systems have the light of
## [member sun].
var star := Color.WHITE
var sun_height := 29.0              ## Height of the sun above the plane, in degrees.
var sun_bearing := 315.0            ## Direction of the sun, in degrees clockwise from up.
var on_planets := 1.0               ## Strength of the sunlight on planets.
var on_hulls := 1.0                 ## Strength of the sunlight on ships.
## Energy of the light in the scene that stands for the sun. Ships and planets use [member on_hulls]
## and [member on_planets] instead.
var strength := 1.0
var deep: Color                     ## Color of the darkest part of the sky.
var cloud: Color                    ## Color of the clouds.
var other: Color                    ## A second color in the thin clouds.
var bright: Color                   ## Color of clouds in sunlight.
var ember: Color                    ## Color of the bright edges of clouds.
var amount := 0.5                   ## Share of the sky that clouds cover.
var stars := 0.9                    ## Brightness of the stars, 0 to 1.
var dust := 0.0                     ## Amount of dust that passes the camera, 0 to 1.
var fill := 0.4                     ## Strength of the light from all sides.
var veil := 0.0                     ## Amount of gas in front of the ships, 0 to 1.
## How strongly the view is dimmed with distance: the share of light lost at a distance of 1 unit.
## It grows with the square of the distance.
var murk := 0.0
var storm := 0.0                    ## Amount of lightning, 0 to 1.
var seed := 0.0


## Returns the light and sky of a system. [param murk_change] is added to the [code]murk[/code] of
## its entry, in percent. The sun is in the same place in every system, so that it fits sprites that
## were painted with light from the upper left.
static func of_system(system: FcSystemRecord, campaign: FcCampaignDb, murk_change: int) -> FcSystemRecipe:
	var skies := FcViewLook.section("skies")
	var pick := absi(hash(system.id))
	var pairs: Array = skies["pairs"]
	var pair: Array = pairs[pick % pairs.size()]
	if system.sky.has("hues"):
		pair = system.sky["hues"]
	elif system.background.get_luminance() > 0.004 and system.background.s > 0.1:
		var wanted := system.background.h * 360.0
		for each: Array in pairs:
			if _apart(each[0], wanted) < _apart(pair[0], wanted):
				pair = each
	var r := FcSystemRecipe.new()
	r.seed = pick % 1000 * 0.37
	r.sun = Color(skies["sun"])
	r.star = Color(system.sky.get("star", skies["star_colours"][pick / 7 % skies["star_colours"].size()]))
	r.on_planets = FcViewLook.light("sun_on_planets")
	r.on_hulls = FcViewLook.light("sun_on_hulls")
	r.sun_height = skies["sun_height"]
	r.sun_bearing = skies["sun_bearing"]
	var turn := (pick / 13 % 17 - 8) * 0.8
	r.deep = _shade(pair[1] + turn, 0.85, skies["deep"])
	r.cloud = _shade(pair[0] + turn, 0.86, skies["cloud"])
	r.other = _shade(pair[1] + turn, 0.80, skies["other"])
	r.bright = _shade(pair[0] + turn, 0.50, skies["bright"])
	r.ember = _shade(pair[1] - turn, 0.55, skies["ember"])
	r.amount = system.sky.get("clouds", lerpf(skies["least"], skies["most"], absi(hash("%s sky" % system.id)) % 100 / 99.0))
	r.fill = FcViewLook.light("fill")
	var percent := clampf(system.murk + murk_change, 0.0, 100.0)
	r.murk = percent * campaign.rules.murk_dims
	var thick := percent * 0.01
	for nebula: FcWorldRecords.FcNebula in campaign.all(FcRecord.NEBULA):
		if nebula.map_area.has_point(system.map_position):
			r.amount += skies["in_nebula"]
			thick = maxf(thick, skies["nebula_thick"])
			break
	r.amount = clampf(r.amount + thick * 0.2, 0.0, 0.85)
	r.storm = clampf(system.interference * 0.01, 0.0, 1.0)
	# In a cloud the sunlight is weaker and takes on its color, and more light comes from all sides.
	r.veil = clampf(thick * 0.75 + r.storm * 0.35, 0.0, 1.0)
	r.on_hulls *= 1.0 - 0.42 * r.veil
	r.fill *= 1.0 + 1.7 * r.veil
	r.sun = r.sun.lerp(r.bright, 0.38 * r.veil)
	var rocks: Array = skies["dusty_rocks"]
	r.dust = system.sky.get("dust", clampf(inverse_lerp(rocks[0], rocks[1], system.asteroid_count), 0.0, 1.0))
	var bright: Array = skies["stars"]
	r.stars = system.sky.get("stars", lerpf(bright[0], bright[1], absi(hash("%s stars" % system.id)) % 100 / 99.0)) if system.starfield and system.murk >= 0 else 0.0
	return r


static func _apart(a: float, b: float) -> float:
	return absf(wrapf(a - b, -180.0, 180.0))


## Returns a color with this hue and saturation and exactly the luminance [param bright].
static func _shade(hue: float, strength: float, bright: float) -> Color:
	var c := Color.from_hsv(fposmod(hue, 360.0) / 360.0, strength, 1.0).srgb_to_linear()
	return (c * (bright / c.get_luminance())).linear_to_srgb()


## Moves the sun to the direction of this vector.
func put_sun(toward: Vector3) -> void:
	toward = toward.normalized()
	sun_height = rad_to_deg(asin(toward.y))
	sun_bearing = rad_to_deg(atan2(toward.x, -toward.z))


## Returns the direction to the sun, with length 1.
func toward_sun() -> Vector3:
	var flat_way := FcBody.direction(sun_bearing) * cos(deg_to_rad(sun_height))
	return Vector3(flat_way.x, sin(deg_to_rad(sun_height)), flat_way.y)


## Returns the direction to the sun on the screen of the default camera, with length 1.
func sun_on_screen() -> Vector2:
	var toward := toward_sun()
	return Vector2(toward.x, toward.z * sin(deg_to_rad(FcViewCamera.TILT))).normalized()
