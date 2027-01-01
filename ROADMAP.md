# Roadmap

Fulcrum's goal is a gameplay framework for any 3D game in Godot. For what works today, see [Features](README.md#features).

## Next

1. **Standard battle.** Ready-made controls, targeting, HUD and win check. Needs no script, and every piece can be replaced.
2. **Ground combat.** Tracked and wheeled movement. Fuses and collision damage for characters and vehicles.
3. **Abilities.** Attributes, effects, costs, cooldowns and tags, defined in data.
4. **Saves during a fight.** Store and restore a running simulation.
5. **Characters.** Walking, jumping, navigation, cover and ground AI.
6. **Multiplayer.** Built on the fixed-step simulation and `FcIntent`.

## Out of scope

- Rendering, physics and editor features Godot already has.
- Quests, dialogue, inventory and economy. Those belong to a game.
- Art packs. The samples ship only what they need to run.
