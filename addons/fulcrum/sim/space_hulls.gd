class_name FcSpaceHulls
extends RefCounted
## The hulls that shots, beams and other ships touch where ships fly in 3D.
##
## One hull of each kind of ship stands in Godot's physics space, far above all ships. A check
## against a ship is made against the hull of its kind, from the same relative position, so no hull
## ever moves. For ships that fly in 3D, the hull is a simplified version of the model. All others,
## and ships without a model, have the shape that [FcGodotRigid] gives them.

## Number of layers in Godot's physics that the hulls take in turn, so that a test of one does not
## meet its neighbors.
const LAYERS := 31
const ROW := Vector3(0.0, 2.0e4, 0.0)            ## Where the row of hulls begins, in units.
const APART := 400.0                ## Distance between two hulls in the row, in units.
## How far the simplified hull can differ from the model, as a share of the ship's length.
const OFF := 0.02
const MOST_OFF := 4.0               ## Largest such difference in units.
## How far before its start a test along a line begins, in units, to find a hull that is touched
## already.
const BEFORE := 0.5
## Radius in units up to which a shot is tested only along its middle.
const THIN := 3.0
const EVERY := 10                   ## Steps between two checks for hulls that are read.


## The hull of one kind of ship in Godot's physics.
class FcHull:
	## Its bounds in units, relative to the middle of the ship: right, up and back.
	var box := AABB()
	var reach := 0.0                ## Greatest distance of any point of it from the middle.
	var at := Vector3.ZERO          ## Its position in the row.
	var shape: RID                  ## The shape that shots and beams hit.
	var wrap: RID                   ## A convex shape around it, with which it touches larger hulls.
	var body := PhysicsServer3D.body_create()  ## The body in [PhysicsServer3D].
	var lies := Basis.IDENTITY      ## Orientation of the shapes in the body.
	var layer := 0                  ## Its layer in Godot's physics.
	## Keeps the space alive as long as the body, which must be freed first.
	var space: FcGodotSpace

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			PhysicsServer3D.free_rid(body)
			PhysicsServer3D.free_rid(shape)
			if wrap != shape:
				PhysicsServer3D.free_rid(wrap)


## A hull that is being read on another thread.
class FcReading:
	var task := -1                  ## Id of the task in [WorkerThreadPool].
	var gives: Array[PackedVector3Array] = []        ## Holds the triangles once the task is done.


var space := FcGodotSpace.new()

var _campaign: FcCampaignDb
## The hulls by model and length, or by id and width for a ship without a model.
var _hulls: Dictionary[String, FcHull] = {}
var _of: Dictionary[FcActorRecord, FcHull] = {}  ## The hulls by the entry of the ship.
var _readings: Dictionary[String, FcReading] = {}
## Hulls that are read but not yet in Godot's space.
var _parsed: Dictionary[String, PackedVector3Array] = {}
var _upkeep := FcUpkeep.new()
var _end := ROW                     ## End of the row.
var _many := 0                      ## Number of hulls that were ever added.
var _look := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _feel := PhysicsShapeQueryParameters3D.new()
var _ball := SphereShape3D.new()
var _bump := PhysicsShapeQueryParameters3D.new()


func _init(campaign: FcCampaignDb) -> void:
	_campaign = campaign
	_look.hit_back_faces = true
	_look.hit_from_inside = true
	_feel.shape = _ball


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for reading: FcReading in _readings.values():
			WorkerThreadPool.wait_for_task_completion(reading.task)


# Making them ready

## Starts to read the hulls of all ships that can appear in a system on other threads. Called when
## the player is on the way there.
func prepare(system: StringName) -> void:
	var ships: Dictionary[StringName, FcShipRecord] = {}
	(_campaign.find(FcRecord.SYSTEM, system) as FcSystemRecord).who_comes(_campaign, ships)
	for ship: FcShipRecord in ships.values():
		_read(ship)


## Collects hulls that are read. Called every step. It does not add them to Godot's space, so that
## their order does not depend on the threads.
func go_on(step: int) -> void:
	if step % EVERY != 0 or _readings.is_empty():
		return
	for key: String in _readings.keys():
		if WorkerThreadPool.is_task_completed(_readings[key].task):
			_finish(key)


## Called when the player has arrived. Waits for the hulls of the ships that are already here, and
## reads those that may come later in the background.
func arrive(system: StringName, there: Array[FcLiveShip]) -> void:
	for ship in there:
		_read(ship.record)
	prepare(system)
	for ship in there:
		of(ship)
	for key: String in _upkeep.unwanted():
		if _readings.has(key):
			WorkerThreadPool.wait_for_task_completion(_readings[key].task)
			_readings.erase(key)
		_parsed.erase(key)
		_hulls.erase(key)
		_of.clear()


## Returns the key of a ship's hull, or an empty string if the ship has no model or does not fly in
## 3D.
func _key(ship: FcActorRecord) -> String:
	if not ship.model or ship.ether or ship.whirl or FcShipClasses.rules_of(_campaign, ship).movement is not FcSpaceFlight:
		return ""
	return "%s %.2f" % [ship.model, _campaign.length_of(ship)]


## Starts to read the hull of a ship, unless that has been done, and returns its key.
func _read(ship: FcActorRecord) -> String:
	var key := _key(ship)
	if key:
		_upkeep.want(key)
	if key and not _hulls.has(key) and not _parsed.has(key) and not _readings.has(key):
		var reading := FcReading.new()
		var gives := reading.gives
		var length := _campaign.length_of(ship)
		reading.task = WorkerThreadPool.add_task(func() -> void:
			gives.append(FcHullMarks.solid(ship.model, length, minf(length * OFF, MOST_OFF))))
		_readings[key] = reading
	return key


## Returns the triangles of a hull and waits for its thread if necessary. Returns an empty array if
## there are none.
func _finish(key: String) -> PackedVector3Array:
	if _parsed.has(key):
		return _parsed[key]
	if not _readings.has(key):
		return PackedVector3Array()
	var reading := _readings[key]
	_readings.erase(key)
	WorkerThreadPool.wait_for_task_completion(reading.task)
	var points := reading.gives[0]
	_parsed[key] = points
	return points


## Returns a hull and adds it to Godot's space first if necessary. Returns [code]null[/code] if its
## file could not be read.
func _take_in(key: String) -> FcHull:
	if _hulls.has(key):
		return _hulls[key]
	var points := _finish(key)
	_parsed.erase(key)
	if points.is_empty():
		_hulls[key] = null
		return null
	var shape := PhysicsServer3D.concave_polygon_shape_create()
	var turned := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * points      # a model's nose is +Z
	var scaled := Transform3D(Basis.from_scale(Vector3.ONE * FcGodotSpace.METERS), Vector3.ZERO) * turned
	PhysicsServer3D.shape_set_data(shape, {"faces": scaled, "backface_collision": false})
	var hull := _stand(shape, turned)
	hull.wrap = PhysicsServer3D.convex_polygon_shape_create()
	PhysicsServer3D.shape_set_data(hull.wrap, scaled)
	_hulls[key] = hull
	return hull


## Adds a hull at the end of the row. [param points] are its outermost points.
func _stand(shape: RID, points: PackedVector3Array) -> FcHull:
	var hull := FcHull.new()
	hull.shape = shape
	hull.wrap = shape
	hull.space = space
	_many += 1
	hull.layer = 2 << _many % LAYERS
	hull.box = AABB(points[0], Vector3.ZERO)
	for at in points:
		hull.box = hull.box.expand(at)
		hull.reach = maxf(hull.reach, at.length())
	_end.x += hull.reach + APART
	hull.at = _end
	_end.x += hull.reach
	var server := PhysicsServer3D
	server.body_set_mode(hull.body, PhysicsServer3D.BODY_MODE_STATIC)
	if server.shape_get_type(shape) == PhysicsServer3D.SHAPE_CAPSULE:
		hull.lies = Basis(Vector3.RIGHT, PI * 0.5)
	server.body_add_shape(hull.body, shape, Transform3D(hull.lies))
	server.body_set_collision_layer(hull.body, hull.layer)
	server.body_set_collision_mask(hull.body, 0)
	server.body_set_state(hull.body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, hull.at * FcGodotSpace.METERS))
	server.body_set_space(hull.body, space.rid)
	return hull


## Returns the hull of a ship. If it has not been read in advance, this waits for it.
func of(ship: FcActor) -> FcHull:
	var hull: FcHull = _of.get(ship.record)
	if hull:
		return hull
	var key := _read(ship.record)
	hull = _take_in(key) if key else null
	if not hull:
		key = "%s %s" % [ship.record.id, ship.width]
		_upkeep.want(key)
		if not _hulls.has(key):
			_hulls[key] = _plain(ship)
		hull = _hulls[key]
	_of[ship.record] = hull
	return hull


## Returns a simple hull for a ship without a model: its outline, half as high as it is wide, or a
## capsule.
func _plain(ship: FcActor) -> FcHull:
	var points := PackedVector3Array()
	var half := minf(ship.edge_box.size.x, ship.edge_box.size.y) * 0.5
	for at in ship.edge:
		points.append_array([Vector3(at.x, half, at.y), Vector3(at.x, -half, at.y)])
	var shape: RID
	if points:
		shape = PhysicsServer3D.convex_polygon_shape_create()
		PhysicsServer3D.shape_set_data(shape, Transform3D(Basis.from_scale(Vector3.ONE * FcGodotSpace.METERS), Vector3.ZERO) * points)
	else:
		var out := Vector3(ship.girth, ship.girth, ship.reach)
		points = [out, -out]
		shape = PhysicsServer3D.capsule_shape_create()
		PhysicsServer3D.shape_set_data(shape, {"radius": ship.girth * FcGodotSpace.METERS, "height": (ship.spine + ship.girth) * 2.0 * FcGodotSpace.METERS})
	var hull := _stand(shape, points)
	hull.reach = maxf(ship.reach, hull.reach if ship.edge else 0.0)
	return hull


# Asking them

## Returns how far something moves before it touches the hull of a ship, in units, or INF if it does
## not. [param from] and [param to] are relative to the middle of the ship. [param thick] is its
## radius.
func meets(ship: FcActor, from: Vector3, to: Vector3, thick := 0.0) -> float:
	var hull := of(ship)
	var lies := FcInSpace.attitude_of(ship)
	from = from * lies
	to = to * lies
	var way := (to - from).normalized()
	from -= way * BEFORE
	_look.collision_mask = hull.layer
	var first := _first_at(hull, from, to)
	if thick > THIN:
		var right := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized() * thick
		var up := right.cross(way)
		for aside: Vector3 in [right, -right, up, -up]:
			first = minf(first, _first_at(hull, from + aside, to + aside))
	return maxf(first - BEFORE, 0.0)


func _first_at(hull: FcHull, from: Vector3, to: Vector3) -> float:
	_look.from = (hull.at + from) * FcGodotSpace.METERS
	_look.to = (hull.at + to) * FcGodotSpace.METERS
	var hit := PhysicsServer3D.space_get_direct_state(space.rid).intersect_ray(_look)
	return (hit["position"] as Vector3).distance_to(_look.from) / FcGodotSpace.METERS if hit else INF


## Returns [code]true[/code] if a position in the world is at most [param within] units from the
## hull of a ship.
func is_near(ship: FcActor, place: Vector3, within: float) -> bool:
	if gap(ship, place) > within:
		return false
	_ball.radius = within * FcGodotSpace.METERS
	_feel.collision_mask = of(ship).layer
	_feel.transform.origin = (of(ship).at + (place - FcInSpace.place_of(ship)) * FcInSpace.attitude_of(ship)) * FcGodotSpace.METERS
	return not PhysicsServer3D.space_get_direct_state(space.rid).intersect_shape(_feel, 1).is_empty()


## Returns the distance from a position in the world to the box around the hull of a ship, in units.
## 0 inside the box.
func gap(ship: FcActor, place: Vector3) -> float:
	var box := of(ship).box
	var own := (place - FcInSpace.place_of(ship)) * FcInSpace.attitude_of(ship)
	return own.clamp(box.position, box.end).distance_to(own)


## Tests whether the smaller of two bodies touches the hull of the larger one while it moves from
## [param from] to [param to], both relative to the middle of the larger one. Returns an empty array
## if it does not. Otherwise returns:
## [codeblock lang=text]
## 0  float    share of the way after which they touch
## 1  Vector3  normal of the hull there
## 2  float    how far they overlap, in units, if they did at the start
## 3  Vector3  the point of contact, relative to the middle of the larger one
## [/codeblock]
func touch(small: FcBody, great: FcActor, from: Vector3, to: Vector3) -> Array:
	var lies := FcInSpace.attitude_of(great)
	var turned := Basis.IDENTITY
	if small is FcActor:
		var its := of(small as FcActor)
		_bump.shape_rid = its.wrap
		turned = lies.inverse() * FcInSpace.attitude_of(small as FcActor) * its.lies
	else:
		_ball.radius = (small as FcLiveRock).radius * FcGodotSpace.METERS
		_bump.shape = _ball
	_bump.collision_mask = of(great).layer
	_bump.motion = (to - from) * lies * FcGodotSpace.METERS
	_bump.transform = Transform3D(turned, (of(great).at + from * lies) * FcGodotSpace.METERS)
	var state := PhysicsServer3D.space_get_direct_state(space.rid)
	var was_in := not state.get_rest_info(_bump).is_empty()
	var goes: PackedFloat32Array = [1.0, 1.0] if was_in else state.cast_motion(_bump)
	_bump.transform.origin += _bump.motion * goes[1]
	var rests: Dictionary = state.get_rest_info(_bump) if was_in or goes[1] < 1.0 else {}
	if rests.is_empty():
		return []
	var deep := 0.0
	var points: Array[Vector3] = state.collide_shape(_bump, 16) if was_in else ([] as Array[Vector3])
	for i in range(0, points.size(), 2):        # one on its skin, one on the hull
		deep = maxf(deep, points[i].distance_to(points[i + 1]) / FcGodotSpace.METERS)
	return [goes[0], lies * (rests["normal"] as Vector3), deep, lies * ((rests["point"] as Vector3) / FcGodotSpace.METERS - of(great).at)]
