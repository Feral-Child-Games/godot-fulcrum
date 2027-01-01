# Data and mods

A campaign is a folder of JSON files that holds your game's data. Each kind of entry has its own folder, and each entry its own file. The file name is the entry's id.

```text
campaign/
	campaign.json
	ships/fighter.json
	weapons/pulse_gun.json
	systems/arena.json
	models/ships/fighter.glb
```

## Common kinds

| Folder | Holds |
|---|---|
| `ships/`, `actors/` | Ships, and everything else that fights |
| `classes/` | Shared movement, damage and collision settings |
| `weapons/`, `outfits/` | Weapons, and equipment that changes a ship |
| `factions/`, `fleets/` | Factions, and groups that arrive together |
| `systems/`, `stellars/` | Maps, and the planets and stations on them |
| `asteroids/`, `collisions/` | Asteroids, and collision rules |
| `exhausts/`, `explosions/`, `finishes/` | Visual effects and surfaces |
| `ethers/`, `whirls/`, `looks/` | [Special looks](looks.md) |

All kinds and fields are in the [field reference](../addons/fulcrum/campaign/schema/fields.md). For completion in your editor, point a file at its schema:

```json
{ "$schema": "../../../../addons/fulcrum/campaign/schema/ships.schema.json" }
```

## Inheritance

`like` copies another entry of the same kind. List only what differs:

```json
{ "like": "fighter", "name": "Heavy fighter", "armor": 240, "add": { "tags": ["tough"] } }
```

- `add` and `remove` change lists.
- A copy also takes the model of its original, unless it has one of its own.
- `"abstract": true` marks an entry that exists only to be copied.
- `addons/fulcrum/presets/` has abstract classes for each movement type. Copy one into `classes/`.

## Models

Models are glTF (`.glb`), with the nose toward +Z. The ship `fighter` uses `models/ships/fighter.glb` automatically. `play_size` sets a ship's length in the game, regardless of the size of its model.

Empties in the model mark where its parts are: `gun_1`, `turret_1`, `missile_1`, `bay_1` and `engine_1`.

To adjust a model without editing it, add a JSON file with the same name next to it. `fighter.json`:

```json
{ "yaw": 180, "scale": 1.2, "offset": [0, -0.3, 0] }
```

All names and their extras are listed [in the field reference](../addons/fulcrum/campaign/schema/fields.md#models).

### Models from boxes

Ships without a model get a generated hull. For a shape of your own before there is any art, build it from boxes with a script:

`games/skirmish/make_models.gd`

```gdscript
extends SceneTree

const MODELS := "res://games/skirmish/campaign/models/"


func _init() -> void:
	var fighter := Node3D.new()
	box(fighter, "hull", Vector3(0.6, 0.35, 2.0), Vector3.ZERO, Color("#8a94a0"))
	box(fighter, "part_wing", Vector3(2.0, 0.1, 0.6), Vector3(0, 0, -0.4), Color("#b0452c"))
	box(fighter, "part_dish", Vector3(0.9, 0.08, 0.15), Vector3(0, 0.35, 0.2), Color("#e0d8c0"))
	mark(fighter, "gun_1", Vector3(0.5, 0, 0.6))
	mark(fighter, "gun_2", Vector3(-0.5, 0, 0.6))
	mark(fighter, "engine_1", Vector3(0, 0, -1))
	save(fighter, "ships/fighter.glb")
	quit()


func box(model: Node3D, part: String, size: Vector3, at: Vector3, color: Color) -> void:
	var shape := BoxMesh.new()
	shape.size = size
	shape.material = StandardMaterial3D.new()
	shape.material.albedo_color = color
	var node := MeshInstance3D.new()
	node.name = part
	node.mesh = shape
	node.position = at
	model.add_child(node)


func mark(model: Node3D, part: String, at: Vector3) -> void:
	var node := Node3D.new()
	node.name = part
	node.position = at
	model.add_child(node)


func save(model: Node3D, file: String) -> void:
	var state := GLTFState.new()
	var document := GLTFDocument.new()
	document.append_from_scene(model, state)
	DirAccess.make_dir_recursive_absolute(MODELS + file.get_base_dir())
	document.write_to_filesystem(state, MODELS + file)
	model.free()
```

```bash
godot --headless --path . -s games/skirmish/make_models.gd
```

### Moving parts

Parts of a model whose name starts with `part_` can move: turning dishes, folding wings, blinking lamps. Say how in `moves` of the ship, station or gate. This turns the dish of the model above once in four seconds, and tilts the wing while the guns fire:

`ships/fighter.json`

```json
"moves": {
	"part_dish": { "move": "turn", "seconds": 4 },
	"part_wing": { "move": "swing", "axis": [0, 0, 1], "by": 30, "when": ["fire"], "seconds": 0.5 }
}
```

- `move` is `turn`, `swing`, `slide` or `breathe`, which grows and shrinks. `when` starts it: `always`, `random`, `thrust`, `fire`, `landing`, `jump` and others.
- `leans` moves a part while the ship speeds up, turns or brakes, for fins and limbs. `light` lets its lamps blink or pulse.
- A model can hold the same settings in the extras of the part.
- Godot animations inside a model are not played.

## Plug-ins

A plug-in is a mod: a campaign folder that changes another campaign. Its `campaign.json`:

```json
{
	"format": 1,
	"id": "tougher_raiders",
	"name": "Tougher raiders",
	"version": "1.0.0",
	"kind": "plugin",
	"for": ["skirmish"]
}
```

A file with the same name as an existing entry replaces it. With `"edit": true` it changes only the fields it lists:

`ships/raider.json`

```json
{ "edit": true, "armor": 150 }
```

Entries that copy it with `like` change too.

Load plug-ins together with the campaign. If two change the same thing, the later one wins:

```gdscript
var plugins: Array[FcCampaignInfo] = [FcCampaigns.info("user://mods/tougher_raiders")]
var campaign := FcCampaigns.load(FcCampaigns.info(FcModeRegistry.path("campaign")), plugins)
```

`FcCampaigns.info()` sets `usable` to `false` if a plug-in cannot be loaded, for example because the folder does not exist. `findings` says why.

In `campaign.json`, `requires`, `conflicts` and `after` list the ids of other plug-ins.

## Validate

```bash
godot --headless --path . -s addons/fulcrum/campaign/run_check.gd -- \
	--game res://games/skirmish --validate games/skirmish/campaign
```

To validate a plug-in, add the campaign it is for: `--on games/skirmish/campaign`.

The validator reports unknown fields, values out of range, missing references and broken models, with the file and field of each. A campaign needs at least one system and one ship or actor.
