# Saves

Save and load your game's progress.

`FcSaves` stores saved games on disk, in a folder for each slot. Each save is a new file, written completely or not at all.

`FcSaveText` turns the variables of an object into JSON and back, with their types: numbers, text, names, vectors, colors, arrays and dictionaries. It does not save variables that hold other objects.

## Save and load

Put everything you want to save in one class:

```gdscript
class_name Progress
extends RefCounted

var level := 1
var ship := &"fighter"
var position := Vector2.ZERO
var weapons: Dictionary[StringName, int] = {}
```

```gdscript
var saves := FcSaves.new("user://saves")


func save_game(progress: Progress) -> void:
	var problem := saves.write("slot_1", FcSaveText.of(progress))
	if problem:
		push_error(problem)


func load_game() -> Progress:
	var progress := Progress.new()
	FcSaveText.fill(progress, saves.newest("slot_1"))
	return progress
```

`newest()` skips a file that cannot be read, so a damaged save falls back to the one before it.

## Changing the class later

- A variable that is not in an old save keeps its default.
- A saved value whose variable is gone, or has another type, is ignored.

For anything else, add a `format` number to the class and change the data before `fill()`.

## Listing saves

```gdscript
for slot in saves.slots():
	for path in saves.files(slot):    # newest first
		var data := FcSaves.read(path)
```

`FcSaves` keeps the newest eight saves of a slot, and its first. For another number, use `FcSaves.new("user://saves", 20)`. `saves.delete("slot_1")` removes a slot.

## What is not saved

A running simulation. Save between fights, for example after a wave.
