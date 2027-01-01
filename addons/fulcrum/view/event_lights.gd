class_name FcEventLights
extends Node3D
## The lights of short events such as explosions and shots. The strongest of them get a real light,
## as many as the graphics settings allow. Large flashes are limited, so that the screen does not
## flicker.

## Height of a light above its event, in units, so that it reaches the upper sides of hulls.
const HEIGHT := 16.0
const BIG_SHARE := 0.15             ## Share of the screen above which a flash counts as large.
const BIG_PER_SECOND := 2           ## Most large flashes per second. Further ones are made smaller.
const BIG_PEAK := 0.5               ## Greatest strength of a large flash.
const TOGETHER := 0.22              ## Seconds within which flashes at the same place become one.


## A light that brightens, stays and fades.
class FcFlash:
	var at := Vector3.ZERO
	var velocity := Vector3.ZERO
	var radius := 0.0               ## How far it reaches, in units.
	var peak := 0.0                 ## Its greatest strength.
	var colour := Color.WHITE
	var born := 0.0
	var rise := 0.0                 ## Seconds until it is brightest.
	var hold := 0.0                 ## Seconds for which it stays so.
	var half := 0.05                ## Seconds in which it then loses half its strength.
	var in_gas := false             ## If [code]true[/code], it also lights the gas around it.

	## Returns its strength at a time.
	func strength(now: float) -> float:
		var age := now - born
		if age < 0.0:
			return 0.0
		if age < rise:
			return peak * age / rise
		return peak * pow(0.5, maxf(age - rise - hold, 0.0) / half)


const IN_GAS := 16                  ## Most lights in one frame that light the gas.

var strength := 1.0                 ## Multiplies the strength of all lights.
var screen_area := 1e6              ## Area that the camera shows, in square units.

## Position and reach (w) of the lights in the gas in this frame, the strongest first.
var gas_spots := PackedVector4Array()
var gas_colours := PackedVector3Array() ## Their colors in linear space, times their strength.

var _lamps: Array[OmniLight3D] = []
var _flashes: Array[FcFlash] = []
## The lights of this frame: strength times reach as a negative number, so that the strongest sort
## first (x), strength (y), index in the three lists below (z), and 1 for a light in the gas (w).
var _wanted := PackedVector4Array()
var _spots := PackedVector3Array()
var _reach := PackedFloat32Array()
var _colours := PackedColorArray()
var _big_starts: Array[float] = []


## Sets how many real lights there are.
func set_budget(lamps: int) -> void:
	for lamp in _lamps:
		lamp.queue_free()
	_lamps.clear()
	for i in lamps:
		var lamp := OmniLight3D.new()
		lamp.omni_attenuation = 0.0
		lamp.light_specular = 0.3
		lamp.visible = false
		add_child(lamp)
		_lamps.append(lamp)


## Removes all flashes.
func clear() -> void:
	_flashes.clear()
	_big_starts.clear()


## Adds a flash. Times are in seconds, and [param born] is as in [member FcStage.now]. [param half]
## is the time in which it loses half its strength. With [param in_gas], it also lights the gas
## around it. With [param hard], it can be brighter than other large flashes; use it for very short
## ones.
func flash(born: float, at: Vector3, velocity: Vector3, radius: float, peak: float, colour: Color,
		rise: float, hold: float, half: float, in_gas := false, hard := false) -> void:
	if PI * radius * radius * 0.4 > screen_area * BIG_SHARE:
		if not hard or is_full(born):
			peak = minf(peak, BIG_PEAK)
		if is_full(born):
			# A third large flash within a second is weaker and only lights what is near.
			radius = sqrt(screen_area * BIG_SHARE * 0.4 / PI)
			rise = maxf(rise, 0.12)
		else:
			_big_starts.append(born)
	for other in _flashes:
		# Flashes at the same place become one that lasts longer instead of a brighter one.
		if other.in_gas == in_gas and absf(born - other.born) < TOGETHER and at.distance_to(other.at) < maxf(radius, other.radius) * 0.3:
			other.peak = maxf(other.peak, peak)
			other.radius = maxf(other.radius, radius)
			other.hold = maxf(other.hold, born - other.born + hold)
			return
	var f := FcFlash.new()
	f.at = at
	f.velocity = velocity
	f.radius = radius
	f.peak = peak
	f.colour = colour
	f.born = born
	f.rise = maxf(rise, 0.001)
	f.hold = hold
	f.half = maxf(half, 0.001)
	f.in_gas = in_gas
	_flashes.append(f)


## Returns [code]true[/code] if the last second had as many large flashes as are allowed.
func is_full(born: float) -> bool:
	_big_starts = _big_starts.filter(func(t: float) -> bool: return born - t < 1.0)
	return _big_starts.size() >= BIG_PER_SECOND


## Returns how far one flash can reach at most, in units.
func widest() -> float:
	return sqrt(screen_area) * 0.40


## Adds a light for this frame only. With [param in_gas], it also lights the gas around it. Use that
## only for strong lights, or every shot gets a soft halo.
func glow(at: Vector3, radius: float, peak: float, colour: Color, in_gas := false) -> void:
	if peak > 0.004:
		_wanted.append(Vector4(-peak * radius, peak, _spots.size(), 1.0 if in_gas else 0.0))
		_spots.append(at)
		_reach.append(radius)
		_colours.append(colour)


## Updates the real lights for this frame.
func draw(now: float) -> void:
	for i in range(_flashes.size() - 1, -1, -1):
		var f := _flashes[i]
		var s := f.strength(now)
		if s < 0.004 and now > f.born + f.rise:
			_flashes.remove_at(i)
		elif s > 0.0:
			glow(f.at + f.velocity * (now - f.born), f.radius, s, f.colour, f.in_gas)
	_wanted.sort()
	var lit := 0
	gas_spots.clear()
	gas_colours.clear()
	for each in _wanted:
		var pick := int(each.z)
		if each.w > 0.0 and gas_spots.size() < IN_GAS:
			var glow := _colours[pick] * each.y * strength
			gas_spots.append(Vector4(_spots[pick].x, _spots[pick].y, _spots[pick].z, _reach[pick]))
			gas_colours.append(Vector3(glow.r, glow.g, glow.b))
		if lit < _lamps.size():
			var lamp := _lamps[lit]
			lit += 1
			lamp.visible = true
			lamp.position = _spots[pick] + Vector3.UP * HEIGHT
			lamp.omni_range = _reach[pick]
			lamp.light_color = _colours[pick].linear_to_srgb()   # the engine converts it back
			lamp.light_energy = each.y * strength
	for i in range(lit, _lamps.size()):
		_lamps[i].visible = false
	_wanted.clear()
	_spots.clear()
	_reach.clear()
	_colours.clear()
