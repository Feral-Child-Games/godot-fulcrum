class_name FcSpaceShipView
extends FcShipView
## Draws a ship in a game with ships that fly in 3D. A ship that does is drawn at its height and
## with its true orientation. It does not lean into turns, because hits land where the drawn hull
## is. All ships here can also be hit from above and below.


func _init(ship: FcShipState, campaign: FcCampaignDb, shop: FcHullShop) -> void:
	super(ship, campaign, shop)
	_in_space = ship
	if ship.space:
		_wingman = null


func place(any: FcActor, blend: float) -> void:
	var ship := any as FcShipState
	if not ship.space:
		super(ship, blend)
		return
	transform = FcInSpace.drawn(ship, blend) * TURNED
	ground = position
	body.heading = ship.drawn_heading(blend)
	velocity = FcInSpace.moving(ship) * FcStage.TICKS


func _fly(ship: FcShipState, stage: FcStage) -> void:
	if not ship.space:
		super(ship, stage)
		return
	var best := maxf(ship.thrust * FcStage.TICKS * FcStage.TICKS, 1.0)
	if stage.seconds > 0.0:
		var lost := (_was_velocity.length() - velocity.length()) / stage.seconds
		_flight.z = lerpf(_flight.z, clampf(lost / best, 0.0, 1.0), 1.0 - exp(-8.0 * stage.seconds))
		_push = lerpf(_push, ship.engines, 1.0 - exp(-12.0 * stage.seconds))
	_was_velocity = velocity
	_flight.x = minf(velocity.length() / maxf(ship.top_speed * FcStage.TICKS, 1.0), 1.0)
	_flight.y = clampf(-rad_to_deg(ship.space.turning.y) / maxf(ship.turn_rate, 0.5), -1.0, 1.0)
	body.fly_in_space(ship, stage)


func _come_out(stage: FcStage) -> void:
	if not _in_space.space:
		super(stage)
		return
	var done := (stage.now - _bay_at) / BAY_TIME
	if done >= 1.0 or not is_instance_valid(_bay.body):
		_bay = null
		return
	position = _bay.tip().lerp(position, smoothstep(0.0, 1.0, done))
	drive.power = maxf(drive.power, 1.0 - done * 0.4)
