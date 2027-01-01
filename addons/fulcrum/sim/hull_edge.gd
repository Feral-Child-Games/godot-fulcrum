class_name FcHullEdge
extends Object
## Tests against the outline of a ship, [member FcActor.edge], and distances between ships.
## Positions on a ship are relative to its middle with the nose up: x to the right, y toward the
## stern.
##
## A test against the outline is slow. Check first whether the point is within
## [member FcActor.reach].

const CLOSE := 3.5                  ## Distance between two tests along the way of a shot, in units.
## Half width of a ship that does not shorten distances, in units. See [method beyond].
const PLAIN := 32.0


## Returns two points relative to the middle of a ship, turned into its own coordinates.
static func turned(ship: FcActor, from: Vector2, to: Vector2) -> PackedVector2Array:
	var turn := -deg_to_rad(ship.heading)
	return PackedVector2Array([from.rotated(turn), to.rotated(turn)])


## Returns when a shot that moves between two points enters the outline, as a share of the way from
## 0 to 1, or INF if it does not. Both points are relative to the middle of the ship in world
## directions. The start itself is not tested.
static func enters(ship: FcActor, from: Vector2, to: Vector2) -> float:
	var box := ship.edge_box
	var edge := ship.edge
	var turn := -deg_to_rad(ship.heading)
	from = from.rotated(turn)
	to = to.rotated(turn)
	var steps := maxi(ceili(from.distance_to(to) / CLOSE), 1)
	for i in range(1, steps + 1):
		var after := float(i) / steps
		if _holds(box, edge, from.lerp(to, after)):
			var before := float(i - 1) / steps
			for k in 3:
				var middle := (before + after) * 0.5
				if _holds(box, edge, from.lerp(to, middle)):
					after = middle
				else:
					before = middle
			return after
	return INF


static func _holds(box: Rect2, edge: PackedVector2Array, at: Vector2) -> bool:
	return box.has_point(at) and Geometry2D.is_point_in_polygon(at, edge)


## Returns the distance along a line at which it first cuts an outline, or INF. [param way] holds
## both ends, from [method turned].
static func cuts(edge: PackedVector2Array, way: PackedVector2Array) -> float:
	var nearest := INF
	for piece in Geometry2D.intersect_polyline_with_polygon(way, edge):
		for point in piece:
			nearest = minf(nearest, way[0].distance_to(point))
	return nearest


## Returns the vector from a position in the world to the nearest point of the outline, or zero if
## the position is inside.
static func gap(ship: FcActor, place: Vector2) -> Vector2:
	var edge := ship.edge
	var turn := deg_to_rad(ship.heading)
	var at := (place - ship.position).rotated(-turn)
	if _holds(ship.edge_box, edge, at):
		return Vector2.ZERO
	var best := Vector2(INF, INF)
	var nearest := INF
	for i in edge.size():
		var off := Geometry2D.get_closest_point_to_segment(at, edge[i - 1], edge[i]) - at
		if off.length_squared() < nearest:
			nearest = off.length_squared()
			best = off
	return best.rotated(turn)


## Returns [code]true[/code] if a position in the world is over the ship, with or without an
## outline.
static func covers(ship: FcActor, place: Vector2) -> bool:
	if ship.edge:
		return _holds(ship.edge_box, ship.edge, (place - ship.position).rotated(-deg_to_rad(ship.heading)))
	var axis := FcBody.direction(ship.heading) * ship.spine
	return Geometry2D.get_closest_point_to_segment(place, ship.position - axis, ship.position + axis).distance_to(place) <= ship.girth


## Returns the vector from one ship to another, with the length that counts for weapon range and for
## the AI. Without the rule [member FcCampaignRules.hull_to_hull], this is the distance between
## their middles. With it, the length is reduced by [method beyond] for the other ship.
static func apart(rules: FcCampaignRules, ship: FcActor, other: FcActor) -> Vector2:
	var way := other.position - ship.position
	if rules._apart_is_plain:
		return way
	if rules._apart_in_space:
		return _apart_in_space(rules, ship, other, way)
	var less := beyond(other, way)
	return way if less == 0.0 else way.normalized() * maxf(way.length() - less, 1.0)


## Like [method apart], with the distance in 3D. The returned vector still points along the plane.
static func _apart_in_space(rules: FcCampaignRules, ship: FcActor, other: FcActor, way: Vector2) -> Vector2:
	var to := FcInSpace.place_of(other) - FcInSpace.place_of(ship)
	var less := maxf(other.spine * absf(FcInSpace.attitude_of(other).z.dot(to.normalized())) + other.girth - PLAIN, 0.0) if rules.hull_to_hull else 0.0
	return (way if way else FcBody.direction(ship.heading)).normalized() * maxf(to.length() - less, 1.0)


## Returns how far the hull of a ship reaches in the direction [param way] beyond [constant PLAIN],
## in units. 0 for small ships.
static func beyond(ship: FcActor, way: Vector2) -> float:
	return maxf(ship.spine * absf(FcBody.direction(ship.heading).dot(way.normalized())) + ship.girth - PLAIN, 0.0)


## Returns the vector from a position to the side of a ship, or zero if the position is over the
## ship. Uses only its length and width, which is fast.
static func toward(place: Vector2, ship: FcActor) -> Vector2:
	var axis := FcBody.direction(ship.heading) * ship.spine
	var off := Geometry2D.get_closest_point_to_segment(place, ship.position - axis, ship.position + axis) - place
	return off.normalized() * maxf(off.length() - ship.girth, 0.0)
