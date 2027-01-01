# Changelog

## 0.2.0 (not released yet)

Everything of 0.1.0 is still there, and games made with it run unchanged.

- The first start takes less than half the processor time: shaders for special looks are only prepared if the campaign uses them
- Docs for features that no page showed: [gates and wormholes](docs/gameplay.md#gates-and-wormholes), [moving parts](docs/data.md#moving-parts), [models from boxes](docs/data.md#models-from-boxes), and [special looks](docs/looks.md): explosions, surfaces, beams, ships of light, a vortex and sprites
- [Squad orders](docs/gameplay.md#squad-orders) with a complete example
- FOR_AGENTS.md: the commands to copy, check and play a sample, and no questions if the user has said what to make
- The samples can be copied without changing paths in them
- `FcSimulation.go_through()` no longer starts again while the ship is already in the gate
- If a view is closed before its shaders are ready, the next view prepares them. Before, the game could wait forever

## 0.1.0

First public version.

- Game modes, actors and possession
- Five movement types: `arcade`, `drift`, `directional`, `space_6dof`, `godot_rigid`
- Guns, turrets, beams, missiles, point defense and fighter bays
- Ship AI, factions, wingmen and squad orders
- JSON campaigns with inheritance, plug-ins and a validator
- Saved games
- Play scripts, recordings and replays
- An export script for Linux, Windows and macOS. Only the Linux build has been started so far
- An editor plugin that adds Fulcrum to any project
- Characters and vehicles in Godot levels: `FcActorBody`, the movement type `body`, the pilot type `hunter`, and walls that block shots and sight
- Samples: `empty`, `battle_3d` and `outpost`
