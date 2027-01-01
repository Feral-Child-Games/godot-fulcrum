class_name FcBoxState
extends FcBody
## A box of cargo adrift, with one ton of a good from a broken asteroid, or empty after a ship has
## thrown out cargo.

var good: StringName                ## Id of the good, or empty.
var rock: StringName                ## Id of the kind of asteroid it comes from, or empty.
var life := 0.0                     ## Ticks until it disappears.
