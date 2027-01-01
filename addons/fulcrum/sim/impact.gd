class_name FcImpact
extends RefCounted
## One hit on a ship or actor. A damage model receives it in [method FcDamage.take].
##
## The simulation collects the hits of a step and applies them together at its end. To cause one
## yourself, call [method FcSimApi.damage].

var ship: FcActor                   ## The ship or actor that is hit.
## The weapon that hit, or [code]null[/code] for a collision, the explosion of a ship, or
## [method FcSimApi.damage].
var weapon: FcWeaponRecord
var by := -1                        ## Id of the attacker, or -1.
var aimed := false                  ## If [code]true[/code], the shot was aimed at this target.
## If [code]true[/code], only the blast of the shot reached the target.
var by_blast := false
## Damage meant for armor, from [member FcWeaponRecord.mass_damage]. It can be lower at the edge of
## a blast or after a long flight.
var mass := 0.0
## Damage meant for the shield, from [member FcWeaponRecord.energy_damage]. It can be lower at the
## edge of a blast or after a long flight.
var energy := 0.0
var ion := 0.0                      ## Ionization that it adds to a ship.
var pierces := false                ## If [code]true[/code], it ignores the shield.
## If [code]true[/code], it can disable the target but not destroy it.
var spares := false
## If [code]true[/code], it can neither disable nor destroy the target.
var gentle := false
## If [code]true[/code], it destroys the target, whatever the damage model does.
var kills := false
## Push on the target, in tons times units per tick. A negative value pulls.
var push := 0.0
var where := Vector2.ZERO           ## Position of the hit on the plane.
## Point away from which the target is pushed. If it is [constant Vector2.INF], that is
## [member where].
var from := Vector2.INF
## Direction in which it traveled, with length 1. It is only passed on to [member FcSimEvent.way].
var way := Vector2.ZERO
## In 3D: the height of the hit (x), and the vertical part of [member way] (y).
var rise := Vector2.ZERO


## Sets this up as the hit of a ship's final explosion, which cannot disable or destroy, and returns
## it. [param harm] is its damage to shield and armor alike, and [param thrown] its push.
func of_wave(whom: FcActor, from_where: Vector2, harm: float, thrown: float) -> FcImpact:
	ship = whom
	mass = harm
	energy = harm
	gentle = true
	where = from_where
	way = (whom.position - from_where).normalized()
	push = thrown
	return self
