class_name FcPartMove
extends RefCounted
## How one part of a model moves by itself. It combines what the campaign says about the part, what
## the extras of the model say, and what the campaign says about [code]"*"[/code], in this order.
## The settings are listed in [method FcThingTables.moves]. The view moves the part with it, and
## [FcHullMarks] uses it to place weapons that stand on the part.

enum { TURN = 1, SLIDE = 2, GROW = 3 }
## Default axis of each kind of motion.
const AXES: Dictionary[StringName, Vector3] = {&"turn": Vector3.UP, &"swing": Vector3.RIGHT, &"slide": Vector3.BACK, &"breathe": Vector3.ZERO}

var words := {}                     ## The combined settings.
## What it does: [constant TURN], [constant SLIDE], [constant GROW], or 0 if it does not move.
var what := 0
var axis := Vector3.UP              ## Axis of the motion, in the coordinates of the part.
## Distance of the full motion: radians, units, or a share of its size.
var full := 0.0
var on := ""                        ## Name of the part that carries it, or empty.
## How far it moves in addition while the ship does something, by what the ship does, in the unit of
## [member full].
var leans: Dictionary[StringName, float] = {}


## Creates the motion of a part. [param extras] are those of its node, [param above] is the moving
## part that holds it, [param said] the settings in the campaign by part name, and [param length]
## the length of the ship in units.
static func of(part: String, extras: Dictionary, above: String, said: Dictionary, length: float) -> FcPartMove:
	var made := FcPartMove.new()
	made.words = said.get(StringName(part), {}).duplicate()
	made.on = made.words.get("on", extras.get("on", above))
	made.words.merge(extras)
	made.words.merge(said.get(&"*", {}))
	var word := StringName(made.words.get("move", ""))
	if AXES.has(word):
		made.what = TURN if word == &"turn" or word == &"swing" else SLIDE if word == &"slide" else GROW
		var said_axis: Array = made.words.get("axis", [])
		made.axis = Vector3(said_axis[0], said_axis[1], said_axis[2]).normalized() if said_axis.size() == 3 else AXES[word]
		var by := float(made.words.get("by", 360.0 if word == &"turn" else 0.0))
		made.full = made._measure(by, length)
		var said_leans: Dictionary = made.words.get("leans", {})
		for doing: String in said_leans:
			made.leans[StringName(doing)] = made._measure(said_leans[doing], length)
	return made


func _measure(by: float, length: float) -> float:
	return deg_to_rad(by) if what == TURN else by * length if what == SLIDE else by


## Returns the words for what starts the motion, such as [code]always[/code] or [code]fire[/code].
func when() -> Array:
	var said: Variant = words.get("when", "always")
	return said if said is Array else [said]


## Returns [code]true[/code] if the part turns all the way around.
func goes_round() -> bool:
	return what == TURN and is_equal_approx(absf(full), TAU)


## Returns [code]true[/code] if the part moves when the ship fires.
func comes_out() -> bool:
	return what > 0 and ("fire" in when() or leans.has(&"fire"))


## Returns how far the part counts as moved while the ship fights, in the unit of [member full]. The
## simulation places weapons on the part there, because it does not know the animation in the view.
## This is the full motion if firing starts it, half of it if the part moves back and forth all the
## time, or else 0, plus what [member leans] has for [code]fire[/code].
func in_a_fight() -> float:
	var sways: bool = "wander" in when() or "always" in when() and not goes_round()
	return (full if "fire" in when() else full * 0.5 if sways else 0.0) + leans.get(&"fire", 0.0)


## Returns the transform that moves a point on the hull along with the part. [param rest] is the
## transform of the part at rest, and [param by] how far it has moved.
func carry(rest: Transform3D, by: float) -> Transform3D:
	var along := (rest.basis * axis).normalized()
	match what:
		TURN:
			return rest * Transform3D(Basis(axis, by), Vector3.ZERO) * rest.affine_inverse()
		SLIDE:
			return Transform3D(Basis.IDENTITY, along * by)
		GROW:
			var grown := Basis.from_scale(Vector3.ONE + axis.abs() * by if axis else Vector3.ONE * (1.0 + by))
			return rest * Transform3D(grown, Vector3.ZERO) * rest.affine_inverse()
	return Transform3D.IDENTITY
