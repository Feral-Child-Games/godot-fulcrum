# Special looks

Surfaces, explosions, beams, and ships that are not solid hulls. All of it is data. The larger shaders load only in games that use them.

![A gunship made of boxes, a ship of light, a vortex and a sprite](images/looks.jpg)

The examples go in the campaign from [Getting started](getting-started.md). To see one, name its ship as `leader` in `fleets/raiders.json`, or [spawn it](gameplay.md#waves). Each kind of entry has more fields in the [field reference](../addons/fulcrum/campaign/schema/fields.md).

## Explosions

The `nature` of its final explosion decides how a ship blows up:

`explosions/reactor.json`

```json
{ "nature": "breach" }
```

`ships/gunship.json`

```json
{ "like": "raider", "name": "Gunship", "play_size": 120, "mass": 300, "death_delay": 2, "final_explosion": "reactor" }
```

There are 14 natures, such as `fire`, `magazine`, `cloud`, `glare` and `fold`. A class or a faction can set `explosion` for all its ships. The seconds of `death_delay` are for the effects before the blast.

With `plasma`, the hull comes off in plates and leaves a metal frame. To show a skeleton of your own instead, add meshes named `skeleton_1`, `skeleton_2` and so on to the ship's model.

## Surfaces

```json
"finish": "polished"
```

A ship or faction can have a `finish`: `satin`, `brushed`, `polished`, `wet`, `grown` or `dead`. It needs a [model](data.md#models-from-boxes); generated hulls stay plain. To tune one, add a file to `finishes/` with its `nature` and the fields to change. A material in a model can name its own in its extras: `{ "finish": "satin" }`.

## Beams

`weapons/lance.json`

```json
{
	"name": "Lance",
	"guidance": "fixed_beam",
	"beam_nature": "lance",
	"beam_strands": ["#ff7a30", "#50a0ff"],
	"beam_length": 400,
	"reload": 2,
	"life": 1,
	"energy_damage": 30,
	"mass_damage": 20
}
```

`beam_nature` sets the look: `laser`, `pulse`, `stream`, `lance`, `arc` and others. `beam_strands` winds colored light around a `lance`.

## Ships of light

An ether is a ship of glowing gas with trailing tendrils:

`ethers/wisp.json`

```json
{ "color": "#2f6bff", "near_color": "#ffe0a8", "tendrils": 7 }
```

`ships/wisp.json`

```json
{ "like": "raider", "name": "Wisp", "play_size": 100, "ether": "wisp" }
```

`{}` is a complete ether too. With `"end": "snap"`, its tendrils scatter when it is destroyed.

## Vortex

A whirl is a dark seed with pods that circle it and trail arms of light. The pods speed up before it fires, and it glows only near the middle of the system:

`whirls/maelstrom.json`

```json
{ "winds_for": 2, "feeds_within": 0 }
```

`ships/maelstrom.json`

```json
{ "like": "raider", "name": "Maelstrom", "play_size": 160, "whirl": "maelstrom" }
```

`"feeds_within": 0` lets it glow everywhere. If the ship has a model, its hull is the seed and its `part_` meshes are the pods; otherwise both are generated.

## Sprites

A ship without a model can be drawn from a picture. The nose points up, and `frame_size` is the size of one frame in pixels:

`looks/drone.json`

```json
{ "sheets": { "hull": "art/drone.png" }, "frame_size": [64, 64], "frames_per_turn": 1 }
```

`ships/drone.json`

```json
{
	"name": "Drone", "look": "drone", "ai": "warship",
	"play_size": 40, "mass": 30, "top_speed": 200, "thrust": 160, "turn_rate": 180,
	"shield": 20, "armor": 30,
	"mounts": [ { "weapon": "pulse_gun", "count": 1 } ]
}
```

Put the picture in `art/` in the campaign. A sheet with a frame for each heading starts with the nose up and turns clockwise, row by row; `frames_per_turn` is their number.
