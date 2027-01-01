class_name FcRockState
extends FcBody
## An asteroid. See [member FcWorldState.rocks].

var record: FcWorldRecords.FcAsteroid  ## Its kind.
var strength := 0.0                 ## Damage it can still take. It breaks below 0.
var spin := 0.0                     ## Turn rate in degrees per tick.
## Lowest number that no other asteroid had when it appeared. AI miners go to number 0.
var place := 0
