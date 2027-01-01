# Notes for coding agents

Making a game? Follow [FOR_AGENTS.md](FOR_AGENTS.md). These notes are for changing Fulcrum itself.

Read [Concepts](docs/concepts.md) first, then [CONTRIBUTING.md](CONTRIBUTING.md) for the checks, the guidelines and [what belongs in Fulcrum](CONTRIBUTING.md#what-belongs-in-fulcrum).

## Where things are

| Folder in `addons/fulcrum/` | Holds |
|---|---|
| `core/` | Records, rules, world state, base classes |
| `sim/` | Movement, weapons, damage, collisions |
| `ai/` | Pilots |
| `campaign/` | Reading, merging and validating JSON |
| `view/`, `ui/` | Drawing, and the interface kit |
| `app/` | Start-up, main loop, sound, play scripts |
| `modules/`, `presets/` | Optional modules, abstract classes |

## Before you finish

1. After adding a `class_name`: `godot --headless --path . --import`
2. Validate the campaign ([how](docs/data.md#validate)).
3. Run a play script and look at its pictures ([how](docs/testing.md#play-scripts)).
