class_name FcShipMount
extends RefCounted
## A slot of a ship or actor and the weapon that stands there. [method fit] decides which weapon
## stands in which slot. The simulation and the view both use its result, in
## [member FcActor.mounts].

enum State { WORKING, DAMAGED, LOST }       ## Condition of a mount. Not used yet.

const Kind := FcWorldRecords.FcMountKind
const Guidance := FcWeaponRecord.Guidance
## Weapons that turn all the way around, whatever they stand on.
const TURNING: Array[FcShipMount.Guidance] = [FcShipMount.Guidance.TURRET, FcShipMount.Guidance.TURRET_BEAM, FcShipMount.Guidance.POINT_DEFENSE,
		FcShipMount.Guidance.POINT_DEFENSE_BEAM, FcShipMount.Guidance.REAR_ARC]
## Highest difference between the facings of two mounts in a battery, in degrees.
const TOGETHER := 6.0
## Greatest distance between two neighbors in a battery, as a share of the ship's length.
const NEAR := 0.5
## How far two slots may be from mirroring each other and still count as a pair, as a share of the
## ship's length.
const MIRRORED := 0.04
## Least length of a turret, as a share of a longer one's, to count as equally long.
const ALIKE := 0.85

var slot: FcShipRecord.FcSlot       ## The slot, from the ship's entry or its model.
var weapon: FcWeaponRecord                    ## The weapon that stands here, or [code]null[/code].
var state := State.WORKING          ## Condition of the mount. Not used yet.
## Mounts with the same number form a battery: if they have the same target, their beams are drawn
## as one.
var battery := 0


## Returns [code]true[/code] if the slot is built in for one weapon and takes no other.
func is_kept() -> bool:
	return slot.built_in and not slot.made_for.is_empty()


## Returns [code]true[/code] if the kind and size of the slot allow this weapon. Returns
## [code]false[/code] if [method is_kept] is [code]true[/code].
func can_take(one: FcWeaponRecord) -> bool:
	return not is_kept() and slot.kind in one.places() and (not slot.type.by_size or one.shown_size() <= slot.size)


## Returns one mount for each slot, from the nose back, with the weapons in place. [param weapons]
## holds the number of each weapon by id. Weapons are placed in this order, except that large ones
## go first where the size of a slot matters.
##
## Two of a kind stand as a pair on both sides of the hull, a single one on the middle line. The
## longest turrets are taken first. If there are too few slots, each weapon gets fewer places, so
## that as many kinds as possible are visible.
static func fit(ship: FcActorRecord, weapons: Dictionary[StringName, int], campaign: FcCampaignDb) -> Array[FcShipMount]:
	var near := campaign.length_of(ship) * MIRRORED
	var rows := _rows(ship.slots, near)
	var mounts: Array[FcShipMount] = []
	for row in rows:
		mounts.append_array(row)
	rows = _greatest_first(rows)
	var wanted: Dictionary[FcWeaponRecord, int] = {}
	var at_home: Array[FcShipMount] = []
	for id in _largest_first(weapons, mounts, campaign):
		var weapon := campaign.find(FcRecord.WEAPON, id) as FcWeaponRecord
		var made_for_it := mounts.filter(func(mount: FcShipMount) -> bool: return mount.slot.made_for == id)
		for mount: FcShipMount in made_for_it.slice(0, weapons[id]):
			mount.weapon = weapon
			at_home.append(mount)
		var left := weapons[id] - made_for_it.size()
		if left > 0 and not made_for_it.any(func(mount: FcShipMount) -> bool: return mount.slot.built_in) and _kinds_here(mounts, weapon):
			wanted[weapon] = left
	for at_once: int in [1000, 2, 1]:
		for mount in mounts:
			if mount not in at_home:
				mount.weapon = null
		var left := wanted.duplicate()
		for weapon: FcWeaponRecord in left:       # an odd turret, before a pair can take the middle line
			var best := _kinds_here(mounts, weapon).slice(0, 1)
			if left[weapon] % 2 and at_once > 1 and best and best[0].turns:
				left[weapon] -= _stand(rows, near, best, weapon, 1, 1)
		var placed := 1
		while placed > 0:
			placed = 0
			for weapon: FcWeaponRecord in left:
				var now := _stand(rows, near, _kinds_here(mounts, weapon), weapon, mini(left[weapon], at_once))
				left[weapon] -= now
				placed += now
		if wanted.keys().all(func(weapon: FcWeaponRecord) -> bool:
				return mounts.any(func(mount: FcShipMount) -> bool: return mount.weapon == weapon)):
			break
	_find_batteries(mounts, campaign.length_of(ship) * NEAR)
	return mounts


## Returns the ids of the weapons in the order given, but with large ones first where the size of a
## slot matters.
static func _largest_first(weapons: Dictionary[StringName, int], mounts: Array[FcShipMount], campaign: FcCampaignDb) -> Array[StringName]:
	var by_size: Array[Array] = [[], [], []]
	for id in weapons:
		var weapon := campaign.find(FcRecord.WEAPON, id) as FcWeaponRecord
		if weapon and weapons[id] > 0:
			var is_judged := mounts.any(func(mount: FcShipMount) -> bool: return mount.slot.type.by_size and mount.can_take(weapon))
			by_size[FcShipRecord.SlotSize.LARGE - weapon.shown_size() if is_judged else 2].append(id)
	var order: Array[StringName] = []
	order.assign(by_size[0] + by_size[1] + by_size[2])
	return order


## Numbers the batteries. Mounts belong to the same one if they hold the same weapon and are on one
## ring, are in one group of the ship's entry, or are close together and face the same way.
static func _find_batteries(mounts: Array[FcShipMount], near: float) -> void:
	for i in mounts.size():
		mounts[i].battery = i
	for i in mounts.size():
		for j in i:
			if mounts[i].weapon == mounts[j].weapon and mounts[i].battery != mounts[j].battery and _act_as_one(mounts[i].slot, mounts[j].slot, near):
				var old := mounts[i].battery
				for mount in mounts:
					if mount.battery == old:
						mount.battery = mounts[j].battery


## Returns [code]true[/code] if two slots with the same weapon belong to one battery. [param near]
## is the greatest distance in units.
static func _act_as_one(a: FcShipRecord.FcSlot, b: FcShipRecord.FcSlot, near: float) -> bool:
	if a.group or b.group:
		return a.group == b.group
	if a.ring or b.ring:
		return a.ring == b.ring
	return a.type == b.type and absf(wrapf(a.facing - b.facing, -180.0, 180.0)) <= TOGETHER \
			and Vector2(a.at.x, a.at.y).distance_to(Vector2(b.at.x, b.at.y)) <= near


## Returns [code]true[/code] if both lists have the same weapons in the same slots.
static func are_same(a: Array[FcShipMount], b: Array[FcShipMount]) -> bool:
	return a.size() == b.size() and range(a.size()).all(func(i: int) -> bool:
			return a[i].slot == b[i].slot and a[i].weapon == b[i].weapon)


## Returns the indices of the mounts where a weapon stands. If it has none, returns those of
## [method shared_by].
static func places_of(mounts: Array[FcShipMount], weapon: FcWeaponRecord) -> PackedInt32Array:
	var own := PackedInt32Array(range(mounts.size()).filter(func(i: int) -> bool: return mounts[i].weapon == weapon))
	return own if own else shared_by(mounts, weapon)


## Returns the indices of all mounts of the kind that suits a weapon best, even if other weapons
## stand there. A weapon fires from these if it has no mount of its own, or if none of its own can
## turn to the target. Returns an empty array if the hull has no such mount.
static func shared_by(mounts: Array[FcShipMount], weapon: FcWeaponRecord) -> PackedInt32Array:
	var kinds := _kinds_here(mounts, weapon)
	return PackedInt32Array(range(mounts.size()).filter(func(i: int) -> bool:
		return kinds and mounts[i].slot.type == kinds[0] and mounts[i].can_take(weapon)))


## Returns [code]true[/code] if a ship can only take as many of a weapon as it has free mounts,
## because every kind of mount it fits is counted. See
## [member FcWorldRecords.FcMountKind.is_counted].
static func is_counted(weapon: FcWeaponRecord, campaign: FcCampaignDb) -> bool:
	return weapon.places().all(func(id: StringName) -> bool: return (campaign.find(FcRecord.MOUNT_KIND, id) as FcShipMount.Kind).is_counted)


## Returns how many of each weapon have no mount on a ship, by weapon id. Only counts weapons for
## which [method is_counted] is [code]true[/code]. A slot built in for a weapon serves any number of
## it.
static func without_place(mounts: Array[FcShipMount], weapons: Dictionary[StringName, int], campaign: FcCampaignDb) -> Dictionary[StringName, int]:
	var left: Dictionary[StringName, int] = {}
	for id in weapons:
		var weapon := campaign.find(FcRecord.WEAPON, id) as FcWeaponRecord
		if weapon and is_counted(weapon, campaign):
			var its := mounts.filter(func(mount: FcShipMount) -> bool: return mount.weapon == weapon)
			if its.size() < weapons[id] and not its.any(func(mount: FcShipMount) -> bool: return mount.is_kept()):
				left[id] = weapons[id] - its.size()
	return left


## Returns the kinds of mount on this hull that can take a weapon, the best first. If the best one
## turns, only kinds that turn are returned, and the other way around.
static func _kinds_here(mounts: Array[FcShipMount], weapon: FcWeaponRecord) -> Array[FcShipMount.Kind]:
	var kinds: Array[FcShipMount.Kind] = []
	for id in weapon.places():
		for mount in mounts:
			if mount.slot.kind == id and mount.can_take(weapon):
				kinds.append(mount.slot.type)
				break
	return kinds.filter(func(kind: FcShipMount.Kind) -> bool: return kind.turns == kinds[0].turns)


## Places up to [param many] of a weapon in free slots and returns how many found one. Slots made
## for other weapons are used last. With one of [param rounds], a single weapon does not take a slot
## of a pair.
static func _stand(rows: Array[Array], near: float, kinds: Array[FcShipMount.Kind], weapon: FcWeaponRecord, many: int, rounds := 2) -> int:
	var placed := 0
	for kind in kinds:
		for is_meant in [false, true]:
			var open := rows.map(func(row: Array) -> Array: return row.filter(func(mount: FcShipMount) -> bool:
					return not mount.weapon and mount.slot.type == kind and mount.slot.made_for.is_empty() != is_meant \
							and mount.can_take(weapon) and (kind == kinds[0] or not mount.slot.built_in)))
			for row: Array in open:
				if row.size() == 2 and many - placed >= 2:
					for mount: FcShipMount in row:
						mount.weapon = weapon
					placed += 2
			# What is left stands on the middle line, else beside something else, else on one side.
			for i in open.size() * rounds:
				if placed == many:
					return placed
				var row: Array = open[i % open.size()].filter(func(mount: FcShipMount) -> bool: return mount.weapon == null)
				if row and (not _is_mirrored(row, near) or i >= open.size()):
					row[0].weapon = weapon
					placed += 1
	return placed


## Returns the mounts in rows from the nose back. Two slots of a kind that mirror each other form
## one row, left before right. Every other slot is a row of its own.
static func _rows(slots: Array[FcShipRecord.FcSlot], near: float) -> Array[Array]:
	var rows: Array[Array] = []
	var left := slots.duplicate()
	left.sort_custom(func(a: FcShipRecord.FcSlot, b: FcShipRecord.FcSlot) -> bool:
		return a.place().y > b.place().y if a.place().y != b.place().y else a.place().x < b.place().x)
	while left:
		var slot: FcShipRecord.FcSlot = left.pop_front()
		var row := [slot]
		var here := slot.place()
		for other: FcShipRecord.FcSlot in left:
			var there := other.place()
			if other.type == slot.type and absf(here.x) > near * 0.5 and absf(here.x + there.x) < near and absf(here.y - there.y) < near:
				left.erase(other)
				row.insert(1 if here.x < 0.0 else 0, other)
				break
		rows.append(row.map(func(one: FcShipRecord.FcSlot) -> FcShipMount:
			var mount := FcShipMount.new()
			mount.slot = one
			return mount))
	return rows


## Returns the rows in the order in which they are filled: longest turrets first, equally long ones
## from the nose back. Two equally long turrets without a mirrored partner form a row together.
## Fixed guns keep their order.
static func _greatest_first(rows: Array[Array]) -> Array[Array]:
	var order: Array[Array] = []
	for row: Array in rows:
		var partners := order.filter(func(other: Array) -> bool: return row.size() == 1 and other.size() == 1 \
				and _length(row) > 0.0 and other[0].slot.type == row[0].slot.type and _are_alike(other, row))
		if partners:
			partners[0].append(row[0])
			continue
		var place := 0
		while place < order.size() and (_length(order[place]) > _length(row) or _are_alike(order[place], row)):
			place += 1
		order.insert(place, row.duplicate())
	return order


## Returns the length of a turret from its axis to its muzzle, or 0 for a fixed gun.
static func _length(row: Array) -> float:
	var slot: FcShipRecord.FcSlot = row[0].slot
	return slot.muzzles[0].y if slot.type.turns and slot.muzzles else 0.0


static func _are_alike(a: Array, b: Array) -> bool:
	return minf(_length(a), _length(b)) >= ALIKE * maxf(_length(a), _length(b))


static func _is_mirrored(row: Array, near: float) -> bool:
	var x: float = row[0].slot.place().x
	return row.size() == 2 and absf(x) > near * 0.5 and absf(x + row[1].slot.place().x) < near
