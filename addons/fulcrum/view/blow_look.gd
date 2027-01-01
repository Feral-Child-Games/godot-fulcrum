class_name FcBlowLook
extends RefCounted
## Tells how a hit looks on a shield and on armor. The kind of hit follows from the weapon, and
## [code]blows[/code] in [code]look.json[/code] says how each kind looks.

## Kinds of hits. The shaders use the same numbers. [constant POINT] is point defense,
## [constant HOLE] a hit that goes through the shield, and [constant SURGE] the end of a shield.
enum Kind { BOLT, SLUG, ION, PLASMA, BEAM, TRAIL, MISSILE, TORPEDO, ROCKET, FLAK, POINT, HOLE, TRACTOR, SURGE }

## How one kind of hit looks.
class FcEntry:
	var reach := 1.0                ## How far its light spreads, relative to what its damage gives.
	var lasts := 1.0                ## Seconds it can be seen on a ship of medium size.
	var bright := 1.0               ## Brightness of the shield.
	var knock := 1.0                ## How hard it pushes the ship, as a multiplier.
	var throws: StringName          ## Effect that it plays on a shield, or empty.
	var tears: StringName           ## Effect that it plays on armor, or empty.
	## Width of the mark on the armor, as a multiple of the square root of the damage.
	var wide := 0.5
	var glows := 1.6                ## Seconds for which that mark glows.


static var _entries: Dictionary[FcBlowLook.Kind, FcEntry] = {}
static var _on_shields: Dictionary[int, FcEntry] = {} ## Entries for shields, by look and kind.


## Returns the kind of hit of a weapon. Pass [code]null[/code] for the explosion of a ship.
static func kind_of(weapon: FcWeaponRecord, look: FcShotLook) -> FcBlowLook.Kind:
	if not weapon:                  # the explosion of a ship nearby
		return Kind.FLAK
	if weapon.is_beam():
		return Kind.TRACTOR if weapon.impact < 0.0 and look.damage <= 1.0 else Kind.BEAM
	if weapon.guidance == FcWeaponRecord.Guidance.POINT_DEFENSE:
		return Kind.POINT
	match look.kind:
		FcShotLook.Kind.SLUG: return Kind.SLUG
		FcShotLook.Kind.ORB: return Kind.ION if weapon.ion_damage > look.damage * 0.5 else Kind.PLASMA
		FcShotLook.Kind.MISSILE: return Kind.MISSILE
		FcShotLook.Kind.TORPEDO: return Kind.TORPEDO
		FcShotLook.Kind.ROCKET: return Kind.ROCKET
		FcShotLook.Kind.MINE, FcShotLook.Kind.CANISTER: return Kind.FLAK
	return Kind.BOLT


## Returns how a kind of hit looks.
static func entry(kind: FcBlowLook.Kind) -> FcEntry:
	if _entries.is_empty():
		for name: String in FcViewLook.section("blows"):
			if name.begins_with("_"):
				continue
			var made := FcEntry.new()
			var said: Dictionary = FcViewLook.section("blows")[name]
			for key: String in said:
				made.set(key, said[key])
			_entries[FcBlowLook.Kind[name.to_upper()]] = made
	return _entries[kind]


## Returns how a kind of hit looks on a shield of this type.
static func on_shield(kind: FcBlowLook.Kind, type: FcShieldLook.Type) -> FcEntry:
	var key := type * 100 + kind
	if not _on_shields.has(key):
		var made := entry(kind)
		var own: Dictionary = shield(type).get("blows", {}).get(String(Kind.find_key(kind)).to_lower(), {})
		if own:
			var usual := made
			made = FcEntry.new()
			for name: String in ["reach", "lasts", "bright", "knock", "throws"]:
				made.set(name, own.get(name, usual.get(name)))
		_on_shields[key] = made
	return _on_shields[key]


## Returns what [code]look.json[/code] says about a type of shield.
static func shield(type: FcShieldLook.Type) -> Dictionary:
	var said: Dictionary = FcViewLook.section("shields")[String(FcShieldLook.Type.find_key(type)).to_lower()]
	return FcViewLook.section("shields")[said["like"]] if said.has("like") else said
