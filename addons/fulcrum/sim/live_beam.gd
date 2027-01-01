class_name FcLiveBeam
extends FcBeamState
## The part of a beam's state that only the simulation uses.

var jitter := 0.0                   ## Random error of its aim, in degrees. Changes with each hit.
var next_harm := 0.0                ## Ticks until it does damage again.
var bearing := 0.0                  ## Direction in degrees.
