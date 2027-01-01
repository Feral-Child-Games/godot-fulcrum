class_name FcSpaceBeamLayer
extends FcBeamLayer
## Beams in a game with ships that fly in 3D. If the ship that fires or is hit does, the beam is
## drawn at their true heights, from the muzzle to the point that it hits.


func _follow(beam: FcBeamState, shots: FcShotLayer, stage: FcStage) -> void:
	super(beam, shots, stage)
	if not stage.world.in_space:
		return
	var ghost := _beams[beam.id]
	var ship := stage.world.actor(beam.owner)
	var owner: FcActorView = stage.views.get(beam.owner)
	var struck := stage.world.actor(beam.hit)
	var from := FcStage.at(beam.from, beam.heights.x)
	var to := FcStage.at(beam.to, beam.heights.y)
	ghost.from = _along(from, ship, stage.blend)
	ghost.to = _along(to, struck if struck else ship, stage.blend)
	if owner and ship and ghost.mount and is_instance_valid(ghost.mount.body):
		var way := FcSpaceShotLayer.heading_on(owner, to - from)
		ghost.mount = owner.body.nearest_mouth(ghost.mount, FcSpaceShotLayer.level(owner, from - FcInSpace.place_of(ship)), way)
		ghost.mount.hold(way)
		ghost.from = ghost.mount.tip()
	var hit: FcActorView = stage.views.get(beam.hit)
	if hit:
		ghost.to = hit.edge_on_way(ghost.from, ghost.to)
	var holds: FcActorView = stage.views.get(ghost.end_on)
	if holds:
		ghost.end_at = holds.body.global_transform.affine_inverse() * ghost.to


## Returns a position that belongs to the last step, moved with a ship to where that is drawn in
## this frame.
static func _along(where: Vector3, ship: FcActor, blend: float) -> Vector3:
	if not ship:
		return where
	return FcInSpace.drawn(ship, blend) * (Transform3D(FcInSpace.attitude_of(ship), FcInSpace.place_of(ship)).affine_inverse() * where)
