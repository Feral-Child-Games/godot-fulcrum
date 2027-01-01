# Testing and export

Test your game with scripted input, record and replay sessions, and export it.

## Play scripts

A play script is a list of inputs that is run against the real game. Save this as `games/skirmish/play.json`:

```json
[
	{ "do": "wait", "seconds": 0.5 },
	{ "do": "hold", "action": "thrust", "seconds": 0.5 },
	{ "do": "keep", "key": "Space" },
	{ "do": "wait", "seconds": 6 },
	{ "do": "expect", "what": "shots", "above": 0 },
	{ "do": "picture", "file": "fight.png" }
]
```

```bash
# Headless, as fast as the machine allows
tools/play.sh games/skirmish/play.json --game res://games/skirmish

# Drawn off screen, with pictures
tools/play.sh --show games/skirmish/play.json --game res://games/skirmish --out /tmp/shots
```

Without `--out`, pictures go to the folder `fulcrum` in the system's temporary folder, such as `/tmp/fulcrum`. The run ends with `PASS`, or stops with an error at the first failed step or script error. You can ignore the messages `resources still in use at exit` and `ObjectDB instances were leaked at exit` after a `PASS`.

`tools/play.sh` is a shell script, so on Windows it needs Git Bash, which comes with Git. `--show` needs `xvfb-run` and works on Linux only. Elsewhere, run the game directly to get pictures. It opens a window:

```bash
godot --path . --fixed-fps 60 -- --script games/skirmish/play.json --game res://games/skirmish
```

| Step | Does |
|---|---|
| `press`, `hold` | Presses the key of an `action`, or a plain key: `"action": "Enter"`. `hold` keeps it down for `seconds` |
| `keep` | Holds a `key` until a later `keep` with `"up": true` |
| `click` | Clicks a `button` by its text, or a point: `"at": [0.5, 0.5]` |
| `point`, `drag` | Moves the mouse to `at`, or drags it `from` one point `to` another. `relative` in the event is always the same, so a game that looks around with the mouse needs a step of its own |
| `wait` | Waits for `seconds`, or `until` something: `"says Victory"` waits for that text on screen. Fails after 60 seconds, or after `limit` |
| `expect` | Compares the value of `what` with a number: `is`, `above` or `below`. `shots` is the number of shots the player has fired |
| `note` | Stores the value of `what` under the name `as`, for a later `expect`: `"above": "that name"` |
| `picture` | Saves the screen to `file`, now or the next time an event happens: `"when": "SHIP_DESTROYED"`. Fails if the event never happens |

To add steps and values of your own, extend `FcStepPlayer` with functions named `_do_<step>`. Override `_value()` for what `expect` can read, `_is()` for what `wait` can wait for, and `_where()` for what is printed after each step. Return `super(...)` for every name that is not yours. In a step, `await _until(...)` waits for something. `games/outpost/outpost_steps.gd` has examples. Start it from your mode:

```gdscript
func enter(the_main: Node) -> void:
	# ... as before, then:
	if "--script" in OS.get_cmdline_user_args():
		main.add_child(preload("my_steps.gd").new(main, self))
```


## Record a game

```bash
godot --path . -- --game res://games/skirmish --record bug.json
```

Play, then quit. `bug.json` is a play script with your settings and input. Run it like any other:

```bash
tools/play.sh bug.json --game res://games/skirmish
```

The replay fails if the game plays out differently, for example after you change it. The file is written as you play, so it survives a crash.

- Read the mouse position from `InputEventMouseMotion`. `get_mouse_position()` returns something else in a headless replay.
- If the game loads a saved file, the replay needs the same file.

## Repeatable fights

A simulation takes its seed as the last argument:

```gdscript
sim = FcSimulation.new(campaign, host, FcNpcPilots.new(), 42)
```

The same seed and inputs give the same fight, on the same build and machine. Play scripts count time in steps, so they repeat exactly. Aiming with the mouse can differ slightly between a window and a headless run.

## Check the scripts

```bash
godot --headless --path . -s tools/check_scripts.gd
```

This loads every script and shader in the project and lists the broken ones.

## Export

```bash
tools/packing/pack.sh skirmish linux /tmp/work /tmp/builds    # game, system, work folder, output folder
```

Commit your game first, because the script exports the last commit. It runs `play.json` in the exported game and copies the build to `/tmp/builds` if it passes. For other systems, use `windows` or `mac`. The test then runs in a Linux build of the same commit.

The script runs on Linux and needs Godot's export templates. The Windows and macOS builds have not been started on their own systems yet.
