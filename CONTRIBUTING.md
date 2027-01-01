# Contributing

## Reporting a bug

Open an issue with your Godot version, your system, what you did and what happened. The fastest way to a fix is a [recording](docs/testing.md#record-a-game) that shows the bug.

## Making a change

For anything larger than a fix, open an issue first so we can agree on the approach.

1. Fork the repository and create a branch.
2. Make the change. Keep a pull request to one topic.
3. Run the checks:

```bash
godot --headless --path . -s tools/check_scripts.gd
tools/play.sh games/empty/play.json --game res://games/empty
tools/play.sh games/empty/play_3d.json --game res://games/empty
tools/play.sh games/battle_3d/play.json --game res://games/battle_3d
tools/play.sh games/outpost/play.json --game res://games/outpost
python3 tools/qualify.py .
```

4. Open the pull request. Say what it changes and why; add a screenshot if it is visible.

## What belongs in Fulcrum

Someone should be able to point a coding agent at Fulcrum and have a gray box of their game within minutes. A feature belongs here if it

- **gets them there faster** than writing it from scratch,
- **suits many kinds of games.** What only one game needs stays in that game,
- **is optional.** A game that does not use it never sees it and pays nothing for it: no frame time, no required data, no UI.

Effects and features are not removed to gain speed. Make them faster, or put them behind a setting or a graphics level. If nobody finds a feature, add an example.

## Guidelines

- Use typed GDScript and the [Godot style guide](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html).
- Framework classes start with `Fc`, including classes inside other classes. Write types with their class in front: `FcField.Type`, not `Type`. Otherwise they clash with a game's own class names. `python3 tools/qualify.py .` corrects both.
- `core/`, `sim/` and `ai/` never use the scene tree, input or drawing. `view/` and `ui/` never change the world.
- Nothing in `addons/fulcrum/` refers to a particular game.
- Use `world.random` for random numbers in the simulation.
- Update the docs in the same pull request.
- Only add assets you made or that are freely licensed, and list them in [CREDITS.md](CREDITS.md).
