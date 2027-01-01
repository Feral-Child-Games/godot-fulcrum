@abstract
class_name FcActorPilot
extends RefCounted
## Base class for pilots that control actors.
##
## A pilot fills in the [FcIntent] of its actor, as the player does when controlling one. The intent
## stays in force until it is changed. Jumping, landing, boarding, cloaking, ejecting and the
## afterburner only work on ships.
##
## Register a pilot with [method FcRuleTypes.add]. Its fields in the data files set the variables of
## the script. All actors with the same pilot type and settings can share one object, so keep per-actor
## state in [code]one.brain[/code].


## Called 30 times a second while the actor can act. Fill in [code]one.intent[/code] here.
@abstract func think(one: FcActor, s: FcSituation) -> void


## Called when the actor was hit by someone outside its faction. [param _aimed] is [code]true[/code]
## if the shot was aimed at it.
func struck(_one: FcActor, _by: FcActor, _aimed: bool, _s: FcSituation) -> void:
	pass
