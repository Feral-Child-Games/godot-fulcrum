# HUD, sound and settings

Add text on screen, sound, key bindings and settings to the game from [Getting started](getting-started.md).

## Text on screen

Build a HUD from ordinary Godot controls and add them to your mode as children. `FcKit` styles them and follows the player's text size:

```gdscript
var armor := FcKit.label("", &"Reading")


func enter(the_main: Node) -> void:
	# ... as before, then:
	armor.theme = FcKit.theme()
	armor.position = Vector2(24, 24)
	add_child(armor)


func step() -> void:
	# ... as before, then:
	var player := sim.world.player_ship()
	armor.text = "Armor %d" % player.armor if player else ""
```

`FcKit.fill(control)` makes a control as large as its parent, for a title or a crosshair in the middle of the screen. To place text next to an object in the scene, convert its position: `view.camera.to_screen(ship.position)`.

## Sound

`FcSoundDesk` plays positional sounds for events in the fight. Put your files in `games/skirmish/audio/effects/` and assign them:

```gdscript
var sound := FcSoundDesk.new()


func enter(the_main: Node) -> void:
	# ... as before, then:
	sound.folder = "res://games/skirmish/audio/"
	sound.effects = {
		&"gun": ["laser_1.ogg", "laser_2.ogg"],     # picks one at random
		&"shield": ["shield.ogg"],
		&"armor": ["metal.ogg"],
		&"blast": ["explosion.ogg"],
		&"great_blast": ["big_explosion.ogg"],
	}
	add_child(sound)


func step() -> void:
	# ... after sim.step():
	sound.hear(sim.world)


func _process(delta: float) -> void:
	view.draw(main.blend())
	sound.fade(delta, false)
```

`FcSoundDesk.NAMES` lists all sound names. Names you leave out are silent. For music, assign a file in `audio/music/` to each mood, and switch with `set_mood()`:

```gdscript
sound.music = { &"fight": "battle_theme" }      # audio/music/battle_theme.ogg
sound.set_mood(&"fight")
```

A campaign can include its own sounds. Set `sound.media = FcCampaignMedia.new(campaign)`, and a weapon with `"sound": "zap"` plays `sounds/zap.ogg`.

## Keys

`FcBindings.add()` takes the table from Getting started. Its last three columns are the default keys, the keys in the WASD preset and the gamepad button. For a one-time action, use the type `press` and check `starts()`:

```gdscript
const KEYS: Array[Array] = [
	# ... as before, then:
	["camera", "Change camera", "Ship", "flight", "press", "C", "", "y"],
]


func _unhandled_input(event: InputEvent) -> void:
	if FcBindings.starts(&"camera", event):
		change_camera()
```

The left mouse button cannot be bound. Read it from `InputEventMouseButton`. `FcSpaceHelm` always uses it to fire.

`FcBindings.hint(&"camera")` returns the current key, to show to the player. To rebind an action, pass the event of the new key: `FcBindings.bind(FcBindings.actions[&"camera"], 0, FcBindings.describe(event))`. Then [save the settings](#settings).

## Settings

`FcPreferences` stores and applies the player's settings: volume, window, frame limit, graphics quality, text size and colors.

```gdscript
FcPreferences.change(&"volume_music", 0.5)
var quality := FcPreferences.text(&"effects")          # auto, low, medium or high
```

`FcPreferences.usual` lists them all with their defaults. Add your own before you read them:

```gdscript
FcPreferences.add({ &"show_tips": true })
if FcPreferences.on(&"show_tips"):
	show_tip()
```

Fulcrum has no settings menu. Build one from controls that call `change()`, and call `FcPreferences.save()` when it closes. In a game that runs in `FcMain`, a change takes effect at once. Changing the key layout, `preset`, also restores the default keys, buttons and wheels. Changes that are not saved last until the game quits.
