# Classes

The classes you are most likely to use. To see a class's members, press F1 in the Godot editor and search for its name.

## Every game

| Class | Does |
|---|---|
| `FcGameMode` | Your game: starts the simulation, reads input, decides who wins. Extend it |
| `FcMain` | The main loop: window, settings and clock. `main` in your mode |
| `FcCampaigns` | Loads a campaign and its plug-ins |
| `FcSimulation` | Runs the world, 60 steps a second |
| `FcWorldState` | Everything in the world right now: `sim.world` |
| `FcSimEvent` | Something that happened in a step: a shot, a hit, a ship destroyed |
| `FcActor` | Anything that aims, shoots and can be destroyed |
| `FcShipState` | An actor that is a ship |
| `FcIntent` | What an actor wants to do this step: turn, thrust, fire |
| `FcSimpleSimHost` | Tells the simulation about the player's ship and wingmen. Extend `FcSimHost` for more |
| `FcNpcPilots` | The AI for ships |

## View, sound and controls

| Class | Does |
|---|---|
| `FcPlayerView` | The 3D view |
| `FcChaseCamera` | Follows the player's ship. Extend `FcSpaceCamera` for your own |
| `FcSoundDesk` | Plays sound effects and music |
| `FcBindings` | Keys and buttons that the player can rebind |
| `FcSpaceHelm` | Ready-made controls for `space_6dof` ships |
| `FcPreferences` | The player's settings |
| `FcKit` | Fonts, colors and small builders for a HUD |
| `FcGuestLayer` | Your own drawing in the scene. Extend it |

## Extending

| Class | Does |
|---|---|
| `FcMovement` | A movement type. Extend it, or `FcFlight` |
| `FcDamage` | A damage model. Extend it |
| `FcActorPilot` | An AI for actors that are not ships. Extend it |
| `FcSimModule` | Code that runs inside the simulation step. Extend it |
| `FcRuleTypes` | Registers movement types, damage models and AIs |
| `FcRecordKind`, `FcField` | Your own kinds of data and fields |
| `FcActorBody` | Gives a character or vehicle in your level weapons and AI |
| `FcSquadOrdersModule` | Gives wingmen [orders](gameplay.md#squad-orders) |
| `FcTimedModifiersModule` | [Changes](gameplay.md#timed-boosts) speed, shield or armor for a while |

## Saves

| Class | Does |
|---|---|
| `FcSaves` | Writes and reads save slots |
| `FcSaveText` | Turns the variables of an object into JSON and back |
