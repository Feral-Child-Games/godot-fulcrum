class_name FcBodyView
extends FcActorView
## Draws an actor that is a body in a level of the game, with the position and orientation of that
## body. See [FcActorBody].


func _init(one: FcActor, campaign: FcCampaignDb, shop: FcHullShop) -> void:
	super(one, campaign, shop)
	_in_space = one


func place(one: FcActor, blend: float) -> void:
	transform = FcInSpace.drawn(one, blend) * TURNED
	ground = position
	body.heading = one.drawn_heading(blend)
	velocity = FcInSpace.moving(one) * FcStage.TICKS


func _move_body(one: FcActor, stage: FcStage) -> void:
	body.fly_in_space(one, stage)
