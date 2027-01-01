# Add Fulcrum to your project

Fulcrum works inside a Godot project you already have. Your scenes and code stay as they are.

## 1. Install

1. Copy `addons/fulcrum/` into your project.
2. Open the project in Godot. Under **Project > Project Settings > Plugins**, enable **Fulcrum**.

The plugin adds the shader settings Fulcrum needs, and includes your campaigns when you export. Disabling it removes the settings.

## 2. Add data

Put a campaign, the folder with your game's data, anywhere in the project. For example, put the files from [step 3 of Getting started](getting-started.md#3-add-the-data) in `res://data/`, then check them:

```bash
godot --headless --path . -s addons/fulcrum/campaign/run_check.gd -- --validate data
```

## 3. Run it in a scene

Add a `Node3D` to your scene with this script:

```gdscript
extends Node3D

var sim: FcSimulation
var view := FcPlayerView.new()


func _ready() -> void:
	add_child(view)
	var campaign := FcCampaigns.load(FcCampaigns.info("res://data"))
	var host := FcSimpleSimHost.new(&"fighter")    # the player's ship
	sim = FcSimulation.new(campaign, host, FcNpcPilots.new(), 1)    # 1 is the random seed
	sim.enter_system(&"arena")
	view.show(sim.world)


func _physics_process(_delta: float) -> void:
	if view.is_reading():
		return
	var ship := sim.world.player_ship()
	if ship:
		var turn := roundi(Input.get_axis("ui_left", "ui_right"))
		ship.intent.turn = [FcIntent.Turn.LEFT, FcIntent.Turn.NONE, FcIntent.Turn.RIGHT][turn + 1]
		ship.intent.thrust = Input.get_action_strength("ui_up")
		ship.intent.fire_primary = Input.is_action_pressed("ui_accept")
	sim.step()
	view.take_events()


func _process(_delta: float) -> void:
	view.draw(Engine.get_physics_interpolation_fraction())
```

Steer with the arrow keys and fire with Space.

Each `sim.step()` advances the simulation by one sixtieth of a second. If your project runs physics at another rate, call it 60 times a second yourself.

## Your own level

To give the characters and vehicles in your scene weapons and AI, add an `FcActorBody` node to each. See [Characters and vehicles](ground.md).

## Add pause, key bindings and playtests

These come with Fulcrum's own main loop. To use it, write your game as a [game mode](getting-started.md#4-write-the-game-mode), name its folder in `project.godot`, and run `res://addons/fulcrum/app/start.tscn`:

```ini
[fulcrum]

game="res://games/skirmish"
```

To run a [play script](testing.md#play-scripts) in your project:

```bash
godot --headless --path . --fixed-fps 60 res://addons/fulcrum/app/start.tscn -- --script games/skirmish/play.json
```
