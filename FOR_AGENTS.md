# Fulcrum, for coding agents

You are helping someone make a game with Fulcrum, a gameplay framework for Godot 4.8. The first goal is a gray box: a game that can be played from start to end, with generated ships or plain boxes. Follow these steps in order. People read the [README](README.md) instead.

## 1. Settle the game

You need to know:

- What does the player do, and how do they win or lose?
- Flat or 3D? Ships, or bodies in a level built in Godot?
- A new game, or an existing Godot project?

If the user has said what to make, do not ask. Choose what is open yourself, and say in your report what you chose. Otherwise ask all of it in one message.

Say so before you start if the game does not fit. Fulcrum is for real-time games about things that move, aim and fight. Walking characters, abilities and multiplayer are on the [roadmap](ROADMAP.md): you would write those yourself. For a card or puzzle game, plain Godot is the better choice.

## 2. Set up

Godot 4.8 must be on the `PATH` as `godot`.

```bash
git clone https://github.com/Feral-Child-Games/godot-fulcrum my-game
cd my-game
godot --headless --path . --import
tools/play.sh games/empty/play.json --game res://games/empty
```

The last line must start with `PASS`. `tools/play.sh` is a shell script, so on Windows it needs Git Bash. Nobody has tried that yet.

For an existing project, follow [Add Fulcrum to your project](docs/existing-project.md) instead.

## 3. Build

Copy the closest sample, and change the copy. Leave `addons/fulcrum/` as it is.

```bash
cp -r games/empty games/<name>
find games/<name> \( -name "*.uid" -o -name "*.import" \) -delete      # the import makes new ones
godot --headless --path . --import
```

| Sample | Copy it for |
|---|---|
| `games/empty/` | Ships from above or in 3D, with a title and a result: arena, waves, base defense, twin-stick |
| `games/battle_3d/` | 3D dogfights: cockpit, squad orders, turrets, sound, a HUD |
| `games/outpost/` | Soldiers and vehicles in a Godot level. To build a level of your own without the editor, see [Characters and vehicles](docs/ground.md#1-the-level) |

Then make the project the user's: set `name` in the copy's `game.json`, and in `project.godot` `config/name` and, under `[fulcrum]`, `game`. Run `git remote rename origin fulcrum`, so that nothing is pushed to Fulcrum and its updates can still be fetched.

Run these after each change, from the project's folder:

```bash
# Check the data. Expect "0 errors, 0 warnings"
godot --headless --path . -s addons/fulcrum/campaign/run_check.gd -- --game res://games/<name> --validate games/<name>/campaign
# Play the game without a picture. Expect PASS
tools/play.sh games/<name>/play.json --game res://games/<name>
# The same with pictures, on Linux
tools/play.sh --show games/<name>/play.json --game res://games/<name> --out /tmp/shots
```

1. **Data first.** Ships, weapons, factions and systems are JSON in `campaign/`. Look every field up in `addons/fulcrum/campaign/schema/fields.md`, which has a heading for each folder, such as `## ships/`; do not guess names. The file is long: search it for the heading.
2. **Then the game mode:** controls, camera, HUD, winning and losing.
3. **Your own rules last**, and only for what the data cannot express: [Extending Fulcrum](docs/extending.md).

| To | Read |
|---|---|
| Understand the pieces | [Concepts](docs/concepts.md) |
| Choose movement, camera, weapons, AI, squad orders, waves, turrets, gates, possession | [Gameplay](docs/gameplay.md) |
| Make models from boxes, and let their parts move | [Models](docs/data.md#models) |
| Change how ships, beams and explosions look | [Special looks](docs/looks.md) |
| Give characters and vehicles weapons and AI, send waves of them, or play in first person | [Characters and vehicles](docs/ground.md) |
| Add a HUD, sound and key bindings | [HUD, sound and settings](docs/interface.md) |
| Find a class | [Classes](docs/classes.md) |

## Rules that are easy to miss

- Move things through `intent`. Never set `position` or `velocity` of an actor. Setting `armor` and `shield`, to repair it, is fine.
- Make a new `FcSimulation` for each attempt. To react to something, read `sim.world.events` after `sim.step()`.
- The faction given to `spawn()` decides who fights whom. A faction's looks, such as `weapon_looks`, apply only to ships that name it in `behaves_as` or `fights_for`.
- When the player's ship is destroyed, the simulation stops until your game [gives the player another one or continues without](docs/gameplay.md#possession).
- Use `sim.world.random` for random numbers in the fight, never `randf()`. Otherwise the same seed gives a different fight. `random.below(360)` returns 0 to 359.
- In `sim.world.events`, `actor` is who did it, and `subject` is who it happened to.
- Names of methods and members are in the scripts, each with a comment: `addons/fulcrum/sim/simulation.gd`, `core/state/` for ships, actors and the world, `core/intent.gd`, `core/sim_event.gd`. Look there before you call something that no page shows.
- After adding a `class_name`, run the import again.
- The title, the name in `game.json`, the look and the menus are the user's game. Do not mention Fulcrum or mods in them unless asked.

## 4. Prove it

Do not call anything done that you have not run.

1. The validator reports `0 errors, 0 warnings`.
2. Write a [play script](docs/testing.md#play-scripts) that plays the game to its end. Let it `expect` that the player's own `shots` are above 0: allies can win a fight without the player.
3. Run it headless, then with `--show`, and look at the pictures. Check that ships, shots and text can be seen.

## 5. Report

Answer the user in this form, in plain words:

```
<Name of the game> runs. Start it with:
godot --path . -- --game res://games/<name>

Controls: <one line>
Works: <what the play script went through>
Pictures: <paths>
Not in it yet: <what they asked for and did not get, or "nothing">
Next: <one suggestion>
```

If Fulcrum itself was wrong or something was missing in its docs, say so, and offer to open an issue. Do not open it without a yes.
