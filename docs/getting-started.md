# Getting started

You will make a small top-down fight: your ship against two raiders.

![The finished game](images/skirmish.png)

## 1. Get Fulcrum

Requires [Godot 4.8](https://godotengine.org/download), on your `PATH` as `godot`.

```bash
git clone https://github.com/Feral-Child-Games/godot-fulcrum
cd godot-fulcrum
godot --headless --path . --import
```

The repository is a Godot project. The framework is in `addons/fulcrum/`; each folder in `games/` is one game.

## 2. Describe the game

Create `games/skirmish/game.json`:

```json
{
	"name": "Skirmish",
	"first_screen": "res://addons/fulcrum/app/main.tscn",
	"mode": "skirmish.gd"
}
```

## 3. Add the data

Everything in the fight is a JSON file in `games/skirmish/campaign/`. A file's name is its id.

`campaign.json`

```json
{ "format": 1, "id": "skirmish", "name": "Skirmish", "version": "1.0.0", "kind": "campaign" }
```

`weapons/pulse_gun.json`

```json
{
	"name": "Pulse gun",
	"guidance": "front_arc",
	"reload": 0.4,
	"speed": 600,
	"life": 1,
	"energy_damage": 9,
	"mass_damage": 6
}
```

`ships/fighter.json`

```json
{
	"name": "Fighter",
	"ai": "warship",
	"play_size": 60,
	"mass": 80,
	"top_speed": 160,
	"thrust": 140,
	"turn_rate": 140,
	"shield": 200,
	"armor": 120,
	"mounts": [{ "weapon": "pulse_gun", "count": 2 }]
}
```

`ships/raider.json`

```json
{ "like": "fighter", "name": "Raider", "shield": 60, "armor": 50 }
```

`factions/raiders.json`

```json
{ "name": "Raiders", "tags": ["always_attacks_player"], "map_color": "#d8402c" }
```

`fleets/raiders.json`

```json
{
	"leader": "raider",
	"escorts": [{ "ship": "raider", "min": 1, "max": 1 }],
	"faction": "raiders"
}
```

`systems/arena.json`

```json
{
	"name": "Arena",
	"map_position": [0, 0],
	"traffic": [{ "fleet": "raiders", "weight": 1 }],
	"average_ships": 1
}
```

A system brings in fleets from `traffic` until it has `average_ships`. A fleet always arrives whole, so this one brings two raiders.

Check it:

```bash
godot --headless --path . -s addons/fulcrum/campaign/run_check.gd -- \
	--game res://games/skirmish --validate games/skirmish/campaign
```

The last line should read `0 errors, 0 warnings`.

## 4. Write the game mode

Fulcrum calls `enter()` once and `step()` 60 times a second. It pauses while `is_running()` returns `false`, and waits for models to load while `is_reading()` returns `true`. `start()` makes a new simulation for each attempt.

Create `games/skirmish/skirmish.gd`:

```gdscript
extends FcGameMode

const KEYS: Array[Array] = [
	# id, label, group, context, type, keys, keys in the WASD preset, gamepad
	["turn_left", "Turn left", "Ship", "flight", "hold", "Left,A", "", "left"],
	["turn_right", "Turn right", "Ship", "flight", "hold", "Right,D", "", "right"],
	["thrust", "Accelerate", "Ship", "flight", "hold", "Up,W", "", "a"],
	["fire", "Fire", "Ship", "flight", "hold", "Space", "", "rt"],
]

var main: FcMain
var sim: FcSimulation
var view := FcPlayerView.new()
var words := Label.new()
var held: Dictionary[StringName, bool] = {}


func enter(the_main: Node) -> void:
	main = the_main
	FcBindings.add(KEYS)
	add_child(view)
	add_child(words)
	start()


func start() -> void:
	words.text = ""
	var campaign := FcCampaigns.load(FcCampaigns.info(FcModeRegistry.path("campaign")))
	var host := FcSimpleSimHost.new(&"fighter")    # the player's ship
	sim = FcSimulation.new(campaign, host, FcNpcPilots.new(), 1)    # 1 is the random seed
	sim.enter_system(&"arena")
	view.show(sim.world)


func is_running() -> bool:
	return words.text.is_empty()


func is_reading() -> bool:
	return view.is_reading()


func step() -> void:
	var player := sim.world.player_ship()
	if player:
		var turn := int(held.get(&"turn_right", false)) - int(held.get(&"turn_left", false))
		player.intent.turn = [FcIntent.Turn.LEFT, FcIntent.Turn.NONE, FcIntent.Turn.RIGHT][turn + 1]
		player.intent.thrust = float(held.get(&"thrust", false))
		player.intent.fire_primary = held.get(&"fire", false)
	sim.step()
	view.take_events()

	var ships := sim.world.ships.values()
	if not sim.world.player_ship():
		words.text = "You lost. Press Enter to try again."
	elif not ships.any(func(ship: FcShipState) -> bool: return ship.faction == &"raiders"):
		words.text = "You won. Press Enter to play again."


func _process(_delta: float) -> void:
	view.draw(main.blend())


func _unhandled_input(event: InputEvent) -> void:
	if words.text and event is InputEventKey and event.keycode == KEY_ENTER:
		start()
		return
	var key := FcBindings.describe(event)
	for action in FcBindings.in_context(&"flight"):
		if key and (key in action.keys or key == action.pad):
			held[action.id] = event.is_pressed()
```

## 5. Play

```bash
godot --path . -- --game res://games/skirmish
```

Fly with the arrow keys or W, A and D. Hold Space to fire. Destroy both raiders to win. To start your game with F5 in the editor, set `game` in `project.godot` to `res://games/skirmish`.

Ships without a model get a generated hull. To use your own, save it as `campaign/models/ships/fighter.glb` with its nose toward +Z.

## Next

- [Concepts](concepts.md): how the pieces fit together.
- [Data and mods](data.md): inheritance, models and plug-ins.
- [Gameplay](gameplay.md): change how ships move, shoot and think; waves, turrets, squad orders, gates.
- [Special looks](looks.md): explosions, surfaces, beams and ships of light.
- [HUD, sound and settings](interface.md): text on screen, effects, music and key bindings.
- [Characters and vehicles](ground.md): tanks and soldiers in a level of your own.
- `games/battle_3d/`: a full 3D battle with a cockpit, wingmen and turrets.
