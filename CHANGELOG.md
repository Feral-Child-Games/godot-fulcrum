# Changelog

## 0.2.0 (not released yet)

Everything of 0.1.0 is still there.

- Docs for features that no page showed: [gates and wormholes](docs/gameplay.md#gates-and-wormholes), [moving parts](docs/data.md#moving-parts), [models from boxes](docs/data.md#models-from-boxes), and [special looks](docs/looks.md): explosions, surfaces, beams, ships of light, a vortex and sprites
- [Squad orders](docs/gameplay.md#squad-orders) with a complete example
- FOR_AGENTS.md: the commands to copy, check and play a sample, and no questions if the user has said what to make
- The samples can be copied without changing paths in them
- `FcSimulation.go_through()` no longer starts again while the ship is already in the gate
- Shaders are prepared once for all views. Before, a view that closed during the first start stopped the work: the next one waited forever, or the fight froze later
- Shots from a body in a level no longer pass through a thin floor, and no longer stop at low cover that the gun is aimed over. Shots from behind a wall no longer print an error
- Turrets on a body in a level can aim at the ground next to it, wherever they are mounted
- Flashes and tracers start at the height given in `muzzles` if the actor has no model
- `shows_own_explosion` of a camera: turn it off in first person, where your own explosion fills the whole screen
- Docs: waves of soldiers, an AI of your own and a first-person camera in [Characters and vehicles](docs/ground.md), and [choosing a weapon](docs/gameplay.md#weapons)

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
