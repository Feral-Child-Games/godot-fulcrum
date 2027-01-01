class_name FcSimRng
extends RefCounted
## The random numbers of the simulation. Get it from [member FcWorldState.random].
##
## Everything that affects the game must take its chance from here, so that the same seed and the
## same input give the same game. Never use it for drawing or sound, which depend on the frame rate.

var _source := RandomNumberGenerator.new()


## Starts with this seed.
func _init(seed_value: int = 1) -> void:
	_source.seed = seed_value


## Returns a random integer from 0 to [param n] - 1, or 0 if [param n] is not positive.
func below(n: int) -> int:
	return _source.randi_range(0, n - 1) if n > 0 else 0


## Returns a random integer from -[param n] to [param n].
func spread(n: int) -> int:
	return _source.randi_range(-n, n)


## Returns [code]true[/code] with this chance in percent.
func percent(chance: float) -> bool:
	return _source.randf() * 100.0 < chance


## Returns [code]true[/code] if something that has this chance in every tick, from 0 to 1, happens
## within a number of ticks.
func over_time(chance_per_tick: float, ticks: float) -> bool:
	return _source.randf() < 1.0 - pow(1.0 - chance_per_tick, ticks)


## Returns the seed and the state as text, for a save file.
func save_state() -> Dictionary:
	return {"seed": str(_source.seed), "state": str(_source.state)}


## Restores what [method save_state] returned.
func load_state(saved: Dictionary) -> void:
	_source.seed = int(str(saved["seed"]))
	_source.state = int(str(saved["state"]))
