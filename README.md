<img src="icon.svg" width="96" alt="">

# Fulcrum

**Unreal Gameplay Framework for Godot.**

![The 3D fleet battle sample](docs/images/battle.webp)

Fulcrum adds game modes, actors, possession, movement, weapons, damage, AI and moddable data to Godot 4. It is plain GDScript, with nothing to compile.

This is the framework, not a finished game. Copy a sample, or point your coding agent at it, and you have a playable gray box within minutes.

> **Status:** in active development. Space combat works, from flat arcade to full 3D. Tanks and soldiers fight in your own Godot levels, moved by your scripts. Next: a ready-made battle mode, ground movement, abilities, walking characters and multiplayer. See the [roadmap](ROADMAP.md).

## Example

A ship is a JSON file:

```json
{ "like": "fighter", "name": "Raider", "shield": 60, "armor": 50 }
```

Spawn it, then let the player take it over:

```gdscript
var raider := sim.spawn(&"raider", &"raiders", Vector2(0, -400), 180.0)    # the AI flies it
sim.drive(raider.id)                                                       # now the player does
sim.world.player_actor().intent.fire_primary = true
```

## Features

- **Game modes and actors.** Player, AI and scripts drive an actor through the same `FcIntent`. The player can take over any ship, tank or turret with one call.
- **Movement types.** Arcade, drift, twin-stick, six degrees of freedom and Godot rigid bodies, mixed freely in one scene.
- **Your own characters and vehicles.** Add one node to a `CharacterBody3D`, `VehicleBody3D` or `RigidBody3D` to give it weapons, armor and AI. Walls block shots and line of sight.
- **Weapons and damage.** Guns, turrets, beams, homing missiles, point defense and fighter bays.
- **Combat AI.** Pilots pick targets, lead their shots, fly in formation, escort and retreat. Wingmen follow your orders.
- **Gates and wormholes.** The player, wingmen and AI ships fly through them from one map to the next.
- **Ready-made looks.** Generated hulls, moving parts, 14 kinds of explosion, metal finishes, beams, and ships of light, all set in data.
- **Games as data.** Ships, weapons, factions and maps are JSON files, with inheritance, plug-ins and a validator.
- **Saved games.** Save an object's variables to JSON and load them back. Each slot keeps its last eight saves.
- **Deterministic simulation.** 60 fixed steps a second, separate from rendering. The same seed gives the same fight.
- **Playtests and replays.** Record a session or script the inputs, then run it again headless or with screenshots.

## Why not plain Godot?

Godot gives you scenes, physics and rendering. Player control, weapons, damage, combat AI and mod support are yours to write, and to make work together. Fulcrum is that layer, ready to use.

## Quick start

Requires [Godot 4.8](https://godotengine.org/download), on your `PATH` as `godot`. So far Fulcrum has only been run on Linux. If something fails on Windows or macOS, please [open an issue](https://github.com/Feral-Child-Games/godot-fulcrum/issues).

```bash
git clone https://github.com/Feral-Child-Games/godot-fulcrum
cd godot-fulcrum
godot --headless --path . --import
godot --path .
```

This opens the title of the fleet battle above. Press Enter to begin; the first start takes longer. The mouse steers, W and S change the speed, and the left button fires. Two more samples:

```bash
godot --path . -- --game res://games/outpost    # soldiers and tanks
godot --path . -- --game res://games/empty      # the smallest game
```

In the outpost, W, A, S and D move, the mouse aims, Space fires, and E gets in and out of the tank.

![The outpost sample](docs/images/outpost.jpg)

### With a coding agent

Paste this into Claude Code, Codex, Cursor or any other coding agent:

```
Read https://raw.githubusercontent.com/Feral-Child-Games/godot-fulcrum/main/FOR_AGENTS.md
and make this game with me: <your idea>
```

### By hand

[Make your first game](docs/getting-started.md) with one short script and a few JSON files, or [add Fulcrum to a project you already have](docs/existing-project.md).

## Documentation

- [Getting started](docs/getting-started.md)
- [Add Fulcrum to your project](docs/existing-project.md)
- [Concepts](docs/concepts.md)
- [Gameplay](docs/gameplay.md): movement, weapons, damage, AI, squad orders, waves, gates, possession
- [Characters and vehicles](docs/ground.md): weapons and AI for your own Godot bodies
- [HUD, sound and settings](docs/interface.md)
- [Data and mods](docs/data.md): JSON, models, moving parts, plug-ins
- [Special looks](docs/looks.md): explosions, surfaces, beams, ships of light
- [Saves](docs/saves.md)
- [Extending Fulcrum](docs/extending.md)
- [Testing and export](docs/testing.md)
- [Classes](docs/classes.md)

## Made with Fulcrum

**Delta-V**: EV Nova, remade in 3D. In development.

| ![A freighter at the dock](docs/images/delta-v-port.jpg) | ![In flight over a station](docs/images/delta-v-flight.jpg) |
|---|---|

**Fracture Run**: a space combat roguelite, in development.

## Contributing

Bug reports and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first.

## License

[MIT](LICENSE). Bundled fonts, models and sounds are listed in [CREDITS.md](CREDITS.md).
