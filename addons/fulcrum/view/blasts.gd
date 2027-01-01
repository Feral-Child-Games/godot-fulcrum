class_name FcBlasts
extends MultiMeshInstance3D
## Draws all explosions of one kind, such as balls or jets of fire, in one draw call. Each moves on
## with the velocity of what blew up.

const ROOM := 96                    ## Most explosions at once. A further one replaces the one that ends first.


## One explosion.
class FcBlast:
	var at := Vector3.ZERO
	var velocity := Vector3.ZERO
	var size := 10.0                ## How far it reaches in the end, in units.
	var turn := Basis.IDENTITY      ## Its orientation.
	var born := 0.0                 ## When it starts, in seconds as in [member FcStage.now].
	var ends := 0.0                 ## When it ends.
	var info := Color()             ## Values for its shader: start, duration, random number and arms.
	## Share of its life after which it is drawn back into its middle, or 0 for never.
	var back := 0.0
	var on: Node3D                  ## The node that it moves with, or [code]null[/code].
	var place := Transform3D.IDENTITY ## Its position and orientation relative to that node.


## Positions at which an explosion pulls in the picture behind it in this frame, with the strength
## from 0 to 1 as w. See [FcPull].
var pulling: Array[Vector4] = []
var reaches: Array[float] = []      ## How far each of those reaches, in units.

var _blasts: Array[FcBlast] = []    ## The explosions by slot. [code]null[/code] for a free slot.
var _many := 0                      ## Number of slots in use.
## Shares of its life at which an explosion starts to pull in the picture (x) and pulls hardest (y).
var _pulls := Vector2.ZERO
static var _cloud: ImageTexture3D


## [param wide] is the width of the box that is drawn, relative to its length. [param order] is the
## render priority. For [param pulls], see [member _pulls].
func _init(shader: Shader = preload("shaders/blast.gdshader"), wide := 1.0, order := 2, pulls := Vector2.ZERO) -> void:
	_pulls = pulls
	var box := BoxMesh.new()
	box.size = Vector3(wide, wide, 1.0) * 2.0
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = box
	multimesh.instance_count = ROOM
	multimesh.custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6)
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	var material := FcViewMaterials.make(shader)
	material.set_shader_parameter(&"cloud", cloud())
	material.set_shader_parameter(&"noise", FcViewMaterials.noise())
	material.render_priority = order
	material_override = material
	_blasts.resize(ROOM)
	clear()


## Returns a 3D texture of soft noise that tiles.
static func cloud() -> ImageTexture3D:
	if not _cloud:
		const SIDE := 48
		var source := FastNoiseLite.new()
		source.seed = 11
		source.frequency = 5.0 / SIDE
		source.fractal_octaves = 3
		source.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		var slices := source.get_seamless_image_3d(SIDE, SIDE, SIDE)
		_cloud = ImageTexture3D.new()
		_cloud.create(slices[0].get_format(), SIDE, SIDE, SIDE, false, slices)
	return _cloud


## Sets how many steps the shader takes through an explosion. More look smoother.
func set_steps(many: int) -> void:
	(material_override as ShaderMaterial).set_shader_parameter(&"steps", many)


## Removes all explosions.
func clear() -> void:
	for i in ROOM:
		_blasts[i] = null
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	_many = 0
	visible = false


## Adds an explosion and returns it. [param size] is how far it reaches in the end, in units, and
## [param life] how long it lasts, in seconds. [param arms] is the number of its burning arms, from
## 0 to 6, and [param smoke] the amount of black smoke, from 0 to 1.
func add(at: Vector3, velocity: Vector3, size: float, born: float, life: float, arms: int, tint: Color, smoke: float, back := 0.0) -> FcBlast:
	var slot := 0
	for i in ROOM:
		if not _blasts[i]:
			slot = i
			break
		if _blasts[i].ends < _blasts[slot].ends:
			slot = i
	var made := FcBlast.new()
	made.at = at
	made.velocity = velocity
	made.size = size
	made.turn = Basis(Vector3.UP, randf() * TAU)
	made.born = born
	made.ends = born + life
	made.back = back
	_many += int(_blasts[slot] == null)
	_blasts[slot] = made
	multimesh.set_instance_color(slot, Color(tint, smoke))
	made.info = Color(born, life if back <= 0.0 else life * 2.0, randf(), arms)        # it is drawn in while it still burns
	multimesh.set_instance_custom_data(slot, made.info)
	return made


## Draws the explosions. [param now] is [member FcStage.now].
func draw(now: float) -> void:
	visible = false
	pulling.clear()
	reaches.clear()
	if _many == 0:
		return
	for i in ROOM:
		var blast := _blasts[i]
		if not blast:
			continue
		if now >= blast.ends:
			_blasts[i] = null
			_many -= 1
			multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		elif now >= blast.born:
			visible = true
			var held := Transform3D(blast.turn, blast.at + blast.velocity * (now - blast.born))
			if is_instance_valid(blast.on):
				held = blast.on.global_transform.orthonormalized() * blast.place
				blast.turn = held.basis     # it stays there if that node is freed
				blast.at = held.origin - blast.velocity * (now - blast.born)
			var fallen := maxf(((now - blast.born) / (blast.ends - blast.born) - blast.back) / (1.0 - blast.back), 0.0) if blast.back > 0.0 else 0.0
			held.basis = held.basis.rotated(Vector3.UP, -1.7 * pow(fallen, 3.0))
			multimesh.set_instance_transform(i, held.scaled_local(Vector3.ONE * blast.size * maxf(1.0 - pow(fallen, 3.0), 0.001)))
			if _pulls.y > 0.0:
				var age := (now - blast.born) / (blast.ends - blast.born)
				var hard := clampf((age - _pulls.x) / (_pulls.y - _pulls.x), 0.0, 1.0)
				hard *= hard * (1.0 - smoothstep(_pulls.y, 1.0, age))
				if hard > 0.0 or blast.info.a > 0.0:
					blast.info.a = hard
					multimesh.set_instance_custom_data(i, blast.info)
				if hard > 0.0:
					pulling.append(Vector4(held.origin.x, held.origin.y, held.origin.z, hard))
					reaches.append(blast.size)
