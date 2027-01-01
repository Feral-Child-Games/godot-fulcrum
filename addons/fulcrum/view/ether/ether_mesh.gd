class_name FcEtherMesh
extends Object
## Creates the meshes of a ship of gas. The gas consists of flat strips whose vertices hold only
## numbers. [code]ether_flow.gdshader[/code] works out their positions in every frame.

enum Sort { CLOUD, TENDRIL, THREAD, MOTE }

const GOLDEN := 2.39996             ## The golden angle, in radians.


## Returns all the gas as one mesh, from back to front: the tendrils below the core, the cloud, the
## tendrils above it, the threads, and the lights that it carries.
##
## [param bow] and [param end] are where the cloud begins and ends on the line behind the core, and
## [param core] is half the length of the core, all as shares of that line.
static func gas(of: FcEtherRecord, bow: float, end: float, core: float, dice: RandomNumberGenerator) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for channel in 2:
		tool.set_custom_format(channel, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var base := [0]
	var under: Array[Callable] = []
	var over: Array[Callable] = []
	var pairs := of.tendrils / 2
	for i in of.tendrils:
		# In pairs, nearly the same on both sides. With an odd number, the last one trails in the middle.
		var pair := i / 2
		var side := 1.0 if i % 2 == 0 else -1.0
		var share := pair / maxf(pairs, 1.0)
		var tilt := (0.12 + pair * 0.42) * (1.0 if pair % 2 == 0 else -1.0)
		var angle := (0.0 if side > 0.0 else PI) + (tilt + dice.randf_range(-0.06, 0.06)) * side
		var own := Color(angle, lerpf(1.0, 0.30, share), lerpf(1.0, 0.70, share), 0.05 * share)
		# They start one behind the other, from the nose of the core to its stern.
		var root := core * lerpf(-1.15, 0.75, share) + dice.randf_range(-0.12, 0.12) * core
		var long := of.tendril_length * lerpf(1.0, 0.72, share) * dice.randf_range(0.97, 1.03)
		if i == of.tendrils - 1 and of.tendrils % 2 == 1:
			own = Color(PI * 0.5, 0.06, 0.8, 0.0)
			root = core * 0.80
			long = of.tendril_length * of.train
			tilt = -1.0
		var run := Color(root, long, 0.35 * side, dice.randf())
		# Alpha: how early it fades as the ship gets weaker. The outer ones go first.
		var paint := Color(0.0, i / 64.0, dice.randf(), 0.0 if long > of.tendril_length * 1.01 else 0.42 * (1.0 - share) * dice.randf_range(0.6, 1.0))
		(over if tilt > 0.0 else under).append(func() -> void: _strip(tool, base, 56, FcEtherMesh.Sort.TENDRIL, own, run, paint))
	for draw in under:
		draw.call()
	_strip(tool, base, 40, FcEtherMesh.Sort.CLOUD, Color(), Color(bow, end, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0))
	for draw in over:
		draw.call()
	for i in of.threads:
		_strip(tool, base, 40, FcEtherMesh.Sort.THREAD, Color(i * GOLDEN + dice.randf_range(-0.3, 0.3), dice.randf_range(0.15, 0.95), 1.0, 0.0),
				Color(core * dice.randf_range(-1.0, 1.0), of.tendril_length * dice.randf_range(0.6, 1.2), dice.randf_range(-1.2, 1.2), dice.randf()),
				Color(0.0, i / 64.0, dice.randf(), dice.randf_range(0.0, 0.6)))
	for i in of.motes:
		_strip(tool, base, 12, FcEtherMesh.Sort.MOTE, Color(0.0, dice.randf_range(0.30, 0.42), 1.0, 0.0),
				Color(core * 1.7 + i * 0.09, 1.0, 0.0, (i + dice.randf_range(-0.15, 0.15)) / of.motes), Color(0.0, i / 64.0, dice.randf(), 0.0))
	return tool.commit()


static func _strip(tool: SurfaceTool, base: Array, along: int, sort: FcEtherMesh.Sort, own: Color, run: Color, paint: Color) -> void:
	paint.r = sort / 4.0
	for i in along + 1:
		for side: float in [-1.0, 1.0]:
			tool.set_uv(Vector2(float(i) / along, side))
			tool.set_color(paint)
			tool.set_custom(0, own)
			tool.set_custom(1, run)
			tool.add_vertex(Vector3.ZERO)
	var first: int = base[0]
	for i in along:
		var a := first + i * 2
		for corner: int in [a, a + 1, a + 2, a + 1, a + 3, a + 2]:
			tool.add_index(corner)
	base[0] = first + (along + 1) * 2


## Returns the core: pointed at both ends, thicker toward the nose, with [param ridges] ridges that
## wind along it.
static func core(size: Vector3, ridges: int) -> ArrayMesh:
	const LONG := 48
	const ROUND := 48
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in LONG + 1:
		for j in ROUND + 1:
			var t := float(i) / LONG
			var a := TAU * j / ROUND
			var here := _core_at(t, a, size, ridges)
			var on := _core_at(minf(t + 0.004, 1.0), a, size, ridges) - _core_at(maxf(t - 0.004, 0.0), a, size, ridges)
			var aside := _core_at(t, a + 0.02, size, ridges) - _core_at(t, a - 0.02, size, ridges)
			var normal := on.cross(aside).normalized()
			if normal == Vector3.ZERO:
				normal = Vector3(0.0, 0.0, 1.0 if t < 0.5 else -1.0)
			tool.set_normal(normal if normal.dot(Vector3(here.x, here.y, 0.0)) >= 0.0 else -normal)
			tool.add_vertex(here)
	for i in LONG:
		for j in ROUND:
			var a := i * (ROUND + 1) + j
			for corner: int in [a, a + 1, a + ROUND + 1, a + 1, a + ROUND + 2, a + ROUND + 1]:
				tool.add_index(corner)
	return tool.commit()


## Returns 0 on a ridge and 1 between two ridges.
static func _valley(t: float, a: float, ridges: int) -> float:
	if ridges <= 0:
		return 0.0
	var wave := 0.5 + 0.5 * cos(ridges * (a + t * 2.4))
	return pow(wave, 3.0) * smoothstep(0.03, 0.30, t) * smoothstep(1.0, 0.65, t)


## Returns a point on the core. [param t] is from 0 at the nose to 1 at the stern, and [param a] the
## angle around it in radians.
static func _core_at(t: float, a: float, size: Vector3, ridges: int) -> Vector3:
	var r := pow(sin(PI * pow(t, 0.78)), 0.82) * (1.0 - 0.20 * _valley(t, a, ridges))
	return Vector3(cos(a) * r * size.x * 0.5, sin(a) * r * size.y * 0.5, (0.5 - t) * size.z)
