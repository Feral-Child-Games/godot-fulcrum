class_name FcUpkeep
extends RefCounted
## Decides when large things that are kept by name, such as models, can be freed. A cache has one of
## these and passes its own keys to it. A key that was not wanted for more than [constant KEPT]
## visits is given up. A thing that is still in use stays alive through its own references.

## Number of visits after which a key that was not wanted is still kept.
const KEPT := 2

static var visit := 0               ## Number of the current visit. [FcWorldView] counts it up.

var _wanted := {}                   ## Last visit in which each key was wanted, by key.


## Marks a key as wanted in this visit.
func want(key: Variant) -> void:
	_wanted[key] = visit


## Removes the keys that were not wanted for some time and returns them.
func unwanted() -> Array:
	var old := _wanted.keys().filter(func(key: Variant) -> bool: return _wanted[key] < visit - KEPT)
	for key: Variant in old:
		_wanted.erase(key)
	return old
