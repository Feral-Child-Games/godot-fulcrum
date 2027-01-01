# Concepts

How a game made with Fulcrum fits together: who controls the actors, what runs in each step, and what draws the result.

## The pieces

```mermaid
flowchart LR
    keys["Player's controls"] --> intent
    ai["AI pilots"] --> intent
    script["Your scripts"] --> intent
    intent(["Intent"]) --> sim
    data["Ships, weapons, factions<br/>in JSON"] --> sim
    level["Your Godot level"] <--> sim
    sim["Simulation<br/>moves, shoots, damages"] --> world["World"]
    world --> view["3D view"]
    world --> sound["Sound"]
    world --> mode["Your game mode<br/>HUD, win or lose"]
```

| Piece | What it does |
|---|---|
| `FcGameMode` | Your game. Starts the simulation, reads input, decides who wins. |
| `FcSimulation` | Runs the world at 60 steps a second. |
| `FcWorldState` | Everything in the world right now: ships, actors, shots and events. Available as `sim.world`. |
| `FcActor` | Anything that aims, shoots and can be destroyed. `FcShipState` extends it for ships. |
| `FcIntent` | What an actor wants to do this step: turn, thrust, fire. |
| `FcMovement`, `FcDamage` | How an actor moves and takes damage. Chosen in data. |
| `FcNpcPilots`, `FcActorPilot` | The AI, for ships and for all other actors. |
| `FcPlayerView` | Draws the world. Never changes it. |
| `FcSimHost` | Tells the simulation about the player: ship, wingmen, fuel. `FcSimpleSimHost` covers most games. |

Three more words used in these docs:

- A **campaign** is the folder with your game's data: ships, weapons, factions and so on.
- A **system** is one map of a campaign, where a fight takes place.
- A **module** is an optional script that runs inside the simulation step.

## Intent

Nothing moves an actor directly. The player, the AI and your scripts fill in its `intent`, and its movement type carries that out.

```gdscript
var ship := sim.world.player_ship()
ship.intent.turn = FcIntent.Turn.RIGHT
ship.intent.thrust = 1.0
ship.intent.fire_primary = true
```

## Simulation and view

The simulation does not depend on drawing or input. The only nodes it uses are the [characters and vehicles](ground.md) in your level. Each frame:

1. `FcMain` calls your mode's `step()` as often as needed for 60 steps a second.
2. You fill in the player's intent, then call `sim.step()` and `view.take_events()`.
3. `view.draw(main.blend())` draws the world, interpolated between the last two steps.

To react to something that happened, read `sim.world.events` after a step:

```gdscript
for event in sim.world.events:
	if event.kind == FcSimEvent.Kind.SHIP_DESTROYED:
		score += 1
```

## One step

1. Modules run `begin_step`.
2. The player's intent is read. AI pilots update theirs every second step.
3. Modules run `pre_step`.
4. Weapons fire.
5. Ships, actors and shots move.
6. Collisions, hits and beams are detected.
7. Modules run `post_move`.
8. Damage is applied. Ships are disabled, destroyed and removed.
9. Modules run `post_step`.

## Units

| | In JSON | In code |
|---|---|---|
| Distance | units | units |
| Time | seconds | ticks (30 a second; one step is half a tick) |
| Speed | units per second | units per tick |
| Angle | degrees, clockwise from up | the same |

Many `rules` use ticks; the field reference gives the unit.

The world is a plane, with positions as `Vector2`. Ships that use `space_6dof` also have a height and a 3D orientation, in `ship.space`.

## Where Fulcrum has its own version

Fulcrum builds on Godot's nodes, rendering and physics. In these places it does not use what Godot has:

| Fulcrum | Godot | Why |
|---|---|---|
| Model reader, `FcModelReader` | `GLTFDocument` | Godot's crashes on some damaged files, and mods bring in models that you have not checked. |
| Campaigns in JSON | `Resource` files | A `.tres` file can run a script as soon as it is loaded, so a downloaded mod could do anything. |
| Texture compression, `FcPicturePress` | `Image.compress()` | Godot's returns an error in an exported game. |
| Saved values, `FcSaveText` | `JSON.from_native()` | Godot's changes the last digits of most fractions. |
| Keys, `FcBindings` | `InputMap` | `InputMap` has no contexts, does not report a key that is already taken, and saves nothing. |
| Play scripts, `FcStepPlayer` | `Input.parse_input_event()` | Godot can send an input, but it does not record a session or check the result. |
| Hits in flat fights, `FcContacts` | `PhysicsDirectSpaceState3D` | On the plane, ships and shots need no colliders. Fights in 3D and in Godot levels use Godot's physics. |
| Shape of a shield, `FcHullBoundary` | `create_convex_shape()`, `create_outline()` of `Mesh` | The first fills every gap in the hull, the second keeps every hard edge. |

## Coming from Unreal

| Unreal | Fulcrum |
|---|---|
| `AGameModeBase` | `FcGameMode` |
| `AGameStateBase` | `sim.world` |
| `APawn` | `FcActor` |
| `Possess()` | `sim.drive(actor.id)` |
| `APlayerController` | Your game mode, writing `FcIntent` |
| `AAIController` | `FcNpcPilots`, `FcActorPilot` |
| `UMovementComponent` | `FcMovement` |
| Data Assets, Data Tables | JSON campaigns |
| Game Feature plug-ins | Modules |
| Gameplay Ability System | [Planned](../ROADMAP.md) |
| `USaveGame` | [`FcSaves`](saves.md) |
| Replication | [Planned](../ROADMAP.md) |
