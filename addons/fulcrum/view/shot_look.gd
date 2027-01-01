class_name FcShotLook
extends RefCounted
## How the shots of a weapon look: their kind, color and size. They follow from the figures of the
## weapon, so that a campaign does not have to give them.

enum Kind {
	BOLT,                           ## A streak of energy.
	SLUG,                           ## A thin, fast, glowing shell.
	ORB,                            ## A slow ball of ions or plasma.
	MISSILE, TORPEDO, ROCKET, MINE,
	CANISTER,                       ## A shell that explodes next to its target.
}

const HEAVY := 110.0                ## Damage from which a missile is drawn as a torpedo.
const WIDE_BLAST := 40.0            ## Blast radius from which a shell is drawn as a canister, in units.
## How much of the [code]shot_size[/code] of the ship applies on a small, medium and large mount.
const BY_MOUNT: Array[float] = [0.4, 0.75, 1.0]

var kind := Kind.BOLT
var colour := Color.WHITE           ## Color in linear space.
var core := 1.0                     ## Half its thickness, in units.
var bright := 2.5                   ## Brightness.
var long := 0.06                    ## Length of the streak, as the seconds of flight that it covers.
var wake := 0.0                     ## Seconds for which its embers stay behind it.
var stream := 1                     ## Number of tracers that are drawn for each shot.
var size := 11.0                    ## Length of a solid shot, in units.
var damage := 1.0                   ## Damage of a shot.
var is_heavy := false               ## If [code]true[/code], the camera shakes when the player fires it.
var smoke := Color.GRAY             ## Color of its trail in linear space. Alpha is the density.
var smoke_wide := 0.5               ## Final width of the trail, as a multiple of its own length.
var smoke_life := 1.3               ## Seconds for which the trail stays.
var flame := Color.WHITE            ## Color of its engine, in linear space.


## Returns the factor by which shots of this ship are drawn larger than their weapon says. It
## follows from the [code]shot_size[/code] of the ship or its class. [param size] is the size of the
## mount, a value of [enum FcShipRecord.SlotSize].
static func grown_by(ship: FcActor, size: int) -> float:
	if not ship:
		return FcStage.grain
	var shown := ship.record.shot_size
	return (lerpf(1.0, shown, BY_MOUNT[size]) if shown > 0.0 else 1.0) * FcStage.grain


## Returns the look for a weapon. [param there] is what the ship that carries it says about it, or
## [code]null[/code].
static func of(weapon: FcWeaponRecord, shop: FcHullShop, there: FcWeaponLook = null) -> FcShotLook:
	const G := FcWeaponRecord.Guidance
	var made := FcShotLook.new()
	made.damage = maxf(weapon.mass_damage + weapon.energy_damage, 1.0)
	made.colour = _colour_of(weapon, shop)
	made.core = clampf(sqrt(made.damage) * 0.105, 0.24, 1.15)
	made.is_heavy = made.damage >= 45.0
	match weapon.guidance:
		G.HOMING:
			made.kind = Kind.TORPEDO if made.damage >= HEAVY else Kind.MISSILE
			made.size = clampf(8.0 + sqrt(made.damage) * 0.45, 9.0, 19.0)
			made._burns("vapour" if made.kind == Kind.MISSILE else "torpedo")
		G.ROCKET:
			made.kind = Kind.ROCKET
			made.size = clampf(7.0 + sqrt(made.damage) * 0.4, 8.0, 15.0)
			made._burns("soot")
		G.BOMB:
			made.kind = Kind.MINE
			made.size = clampf(7.0 + sqrt(made.damage) * 0.35, 8.0, 16.0)
		_:
			# Many normal guns have a fuse. A canister has a large blast or releases other shots.
			if weapon.sub_count > 0 or weapon.guidance != G.POINT_DEFENSE and weapon.blast_radius >= WIDE_BLAST * FcStage.grain:
				made.kind = Kind.CANISTER
				made.size = 7.0
			elif weapon.ion_damage > made.damage * 0.5 or weapon.speed < 7.0 and weapon.energy_damage > weapon.mass_damage:
				made.kind = Kind.ORB
				made.core = clampf(made.core * 3.2, 1.0, 3.0)
			elif weapon.mass_damage > weapon.energy_damage:
				made.kind = Kind.SLUG
				made.long = 0.040
				made.wake = 0.42
				made.bright = 3.0
			else:
				made.core = minf(made.core * 1.7, 0.95)
				made.long = 0.085
	if weapon.guidance == G.POINT_DEFENSE:
		made.kind = Kind.SLUG
		made.core = 0.34
		made.long = 0.008
		made.wake = 0.0
		made.stream = 6
	if there and there.shot:
		made.kind = Kind[String(there.shot).to_upper()]
	if there and there.shot_color != Color.WHITE:
		made.colour = FcStage.linear(there.shot_color)
	return made


func _burns(name: String) -> void:
	var how: Dictionary = FcViewLook.section("motors")[name]
	flame = FcStage.linear(Color(how["flame"]))
	smoke = Color(FcStage.linear(Color(how["smoke"])), how["dense"])
	smoke_wide = how["wide"]
	smoke_life = how["life"]


## Returns [code]true[/code] if it is drawn as a model and not as light.
func is_solid() -> bool:
	return kind in [FcShotLook.Kind.MISSILE, FcShotLook.Kind.TORPEDO, FcShotLook.Kind.ROCKET, FcShotLook.Kind.MINE, FcShotLook.Kind.CANISTER]


## Returns [code]true[/code] if it has an engine and leaves a trail of smoke.
func has_motor() -> bool:
	return kind in [FcShotLook.Kind.MISSILE, FcShotLook.Kind.TORPEDO, FcShotLook.Kind.ROCKET]


## Returns the color in linear space: the one that the weapon sets, else that of its sprite, else
## one for its kind of damage.
static func _colour_of(weapon: FcWeaponRecord, shop: FcHullShop) -> Color:
	for own: Color in [weapon.halo_color, weapon.beam_color]:
		if own != Color.WHITE:
			return FcStage.linear(own)
	if weapon.ion_damage > weapon.mass_damage + weapon.energy_damage:
		return FcStage.linear(weapon.ion_color)
	var pictures := shop.sprites(weapon.look) if shop else null
	if pictures and pictures.glow.s > 0.25:
		return FcStage.linear(Color.from_hsv(pictures.glow.h, clampf(pictures.glow.s, 0.45, 0.85), 1.0))
	if weapon.energy_damage > weapon.mass_damage * 1.5:
		return FcStage.linear(FcViewLook.colour("shot_energy"))
	return FcStage.linear(FcViewLook.colour("shot_mass" if weapon.mass_damage > weapon.energy_damage * 1.5 else "shot_mixed"))
