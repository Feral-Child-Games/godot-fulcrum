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
- `"abstract": true` marks an entry that exists only to be copied.
- `addons/fulcrum/presets/` has abstract classes for each movement type. Copy one into `classes/`.

## Models

Models are glTF (`.glb`), with the nose toward +Z. The ship `fighter` uses `models/ships/fighter.glb` automatically. `play_size` sets a ship's length in the game, regardless of the size of its model.

Empties in the model mark where its parts are: `gun_1`, `turret_1`, `missile_1`, `bay_1` and `engine_1`.

To adjust a model without editing it, add a JSON file with the same name next to it. `fighter.json`:

```json
{ "yaw": 180, "scale": 1.2, "offset": [0, -0.3, 0] }
```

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
