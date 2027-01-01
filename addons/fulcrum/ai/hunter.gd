class_name FcHunter
extends FcSentry
## An [FcSentry] that also pursues the nearest enemy, at any distance, until it sees that enemy well
## within its range.
##
## While it wants to move, [member FcIntent.station] is the id of the enemy and
## [member FcIntent.station_at] its position. The script of the actor must find the way there. To
## stay in place, [member FcIntent.station] is [code]-1[/code].

const HOLDS := 0.6                  ## Share of its longest weapon range within which it comes no nearer.


## Does what an [FcSentry] does, and sets where to go.
func think(one: FcActor, s: FcSituation) -> void:
	super(one, s)
	var intent := one.intent
	var foe := s.foe(intent.target)
	intent.station = -1
	if not foe:
		return
	intent.station_at = foe.position
	var reach := 0.0
	for bank in one.banks:
		reach = maxf(reach, bank.weapon.reach)
	if _off(one, foe, s) > reach * HOLDS or s.unseen(foe, one):
		intent.station = foe.id


func _choose(one: FcActor, s: FcSituation) -> int:
	var best := -1
	var nearest := INF
	for other in _enemies(one, s):
		var off := _off(one, other, s)
		if off < nearest and s.foe(other.id) and not other.disabled and not s.is_cloaked(other, one):
			nearest = off
			best = other.id
	return best
