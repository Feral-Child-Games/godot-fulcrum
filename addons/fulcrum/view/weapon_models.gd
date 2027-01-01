class_name FcWeaponModels
extends Object
## Creates what stands on the mount of a ship: a weapon, or a cover if the mount is empty.
##
## A weapon can have its own model. Otherwise it comes from one of two files in the folder that the
## campaign rule [code]weapon_models[/code] names: [constant PEOPLES] for a weapon with a make, else
## [constant FILE]. A campaign without these files gets a plain block.
##
## The meshes in the files are named by mount, make, family and size, such as
## [code]turret_rail_l[/code] or [code]gun_forged_beam_m[/code]. A mesh is scaled to its mount: 1
## unit is the distance from the mount to the muzzle of a normal gun there.

const FILE := "arms.glb"            ## File with the weapons of no particular make.
const PEOPLES := "arms_people.glb"  ## File with the weapons of the different makes.
const SMALLER := 0.8                ## Scale for each size by which a weapon is smaller than its mount.
## Angle in degrees by which a fixed gun with a front arc turns to either side.
const SWIVEL := 46.0
const F := FcWeaponRecord.Family
const G := FcWeaponRecord.Guidance
const SIZES := "sml"
## Families without a model as a fixed gun, and the family whose model is used.
const FIXED := {F.DEFENCE: F.CHAIN}
## Families without a model as a turret, and the family whose model is used.
const TURNING := {F.MISSILE: F.ROCKET, F.TORPEDO: F.ROCKET, F.CHAIN: F.DEFENCE}
## Models that are used for each family if a make has none for it.
const SHAPES := {F.BLASTER: "beam", F.FUSION: "beam", F.BEAM: "beam", F.CANNON: "shot", F.CHAIN: "shot",
	F.RAIL: "shot", F.DEFENCE: "shot", F.ROCKET: "launcher", F.MISSILE: "launcher", F.TORPEDO: "launcher"}

static var _block: ArrayMesh


## Returns the make of a weapon, or the one that the ship asks for.
static func make_of(weapon: FcWeaponRecord, look: FcWeaponLook) -> FcWeaponRecord.Make:
	return look.make if look and look.make != FcWeaponRecord.Make.ANY else weapon.make


## Returns the weapon or cover for a mount, or [code]null[/code] if nothing is to be seen there.
##
## [param look] is what the ship says about the weapon, or [code]null[/code]. [param arms] is the
## file with weapons, or [code]null[/code]. [param own] is the weapon's own model, or
## [code]null[/code].
static func for_mount(mount: FcShipMount, look: FcWeaponLook, arms: FcHullModel, own: FcHullModel) -> FcTurret:
	var slot := mount.slot
	# As long as the ship's own gun here. Some of those are very long or very small, so the
	# result stays close to the normal size for this mount.
	var usual := FcShipRecord.BARREL[slot.size]
	var reach := clampf(slot.muzzle(0).y, usual * 0.7, usual * 2.5) if slot.muzzles else usual
	if not mount.weapon:
		var cover := &"turret_cover" if slot.type.turns else &"gun_cover"
		return null if slot.part or slot.type.is_opening or not arms else FcTurret.new(slot, arms.parts[cover], [], 0.0, reach)
	var weapon := mount.weapon
	var turns := weapon.guidance in FcShipMount.TURNING
	if own:
		return _of_its_own(slot, own, reach, arc_of(slot, weapon))
	if not arms:
		return FcTurret.new(slot, _plain(), [Vector3(0.0, 0.2, 1.0)], arc_of(slot, weapon), reach)
	var size := weapon.shown_size()
	var name := _name_of(look.shown_as if look and look.shown_as != F.NONE else weapon.shown_family(),
			make_of(weapon, look), turns, SIZES[size], arms)
	var grown := reach * pow(SMALLER, maxi(slot.size - size, 0))
	var made := FcTurret.new(slot, arms.parts[name], arms.mouths[name], arc_of(slot, weapon), grown)
	if slot.muzzles and not turns:      # at the same height as the gun that it replaces
		made.raised = slot.muzzle(0).z - arms.mouths[name][0].y * grown
	return made


static func _plain() -> ArrayMesh:
	if not _block:
		_block = FcHullBuilder.weapon()
		_block.surface_set_material(0, FcHullShop.plain_material())
	return _block


static func _name_of(family: F, make: FcWeaponRecord.Make, turns: bool, size: String, arms: FcHullModel) -> StringName:
	if family == F.SHED:
		return &"gun_shed"
	family = (TURNING if turns else FIXED).get(family, family)
	var kind := "turret" if turns else "gun"
	if make == FcWeaponRecord.Make.ANY:
		return StringName("%s_%s_%s" % [kind, F.keys()[family].to_lower(), size])
	kind += "_" + FcWeaponRecord.Make.keys()[make].to_lower()
	var own := StringName("%s_%s_%s" % [kind, F.keys()[family].to_lower(), size])
	return own if arms.parts.has(own) else StringName("%s_%s_%s" % [kind, SHAPES[family], size])


## Returns how far a weapon turns to either side on this slot, in degrees.
static func arc_of(slot: FcShipRecord.FcSlot, weapon: FcWeaponRecord) -> float:
	if slot.type.turns or slot.ring:
		return slot.arc
	return 180.0 if weapon.guidance in FcShipMount.TURNING else SWIVEL if weapon.guidance == G.FRONT_ARC else 0.0


## Creates a weapon from its own model: the mesh that is named as a gun or turret, else the whole
## model. It is scaled so that its muzzle is where the slot has it.
static func _of_its_own(slot: FcShipRecord.FcSlot, own: FcHullModel, reach: float, arc: float) -> FcTurret:
	var mesh: Mesh = own.parts.values()[0] if own.parts else own.mesh
	var box := mesh.get_aabb()
	var mouths: PackedVector3Array = own.mouths.values()[0] if own.parts else PackedVector3Array([Vector3(0.0, box.get_center().y, box.end.z)])
	return FcTurret.new(slot, mesh, mouths, arc, reach / maxf(mouths[0].z, 0.01))
