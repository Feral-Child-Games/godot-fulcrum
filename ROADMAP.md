# Roadmap

Fulcrum's goal is a gameplay framework for any 3D game in Godot. For what works today, see [Features](README.md#features).

## Next

1. **Standard battle.** Ready-made controls, targeting, HUD and win check. Needs no script, and every piece can be replaced.
2. **Ground combat.** Tracked and wheeled movement. Fuses and collision damage for characters and vehicles.
3. **Abilities.** Attributes, effects, costs, cooldowns and tags, defined in data.
4. **Saves during a fight.** Store and restore a running simulation.
5. **Screens and settings.** Menus, pages and dialogs for keyboard, mouse and gamepad, with ready-made pages for settings and key bindings.
6. **Factions that remember.** Reputation that changes with what the player does.
7. **Quests and equipment.** Goals, rewards and consequences defined in data. Outfits that work on any ship, vehicle or character. A sample village with a shop.
8. **Mods for players.** A list to add, switch and order mods.
9. **Characters.** Walking, jumping, navigation, cover and ground AI.
10. **Multiplayer.** Built on the fixed-step simulation and `FcIntent`.

## Out of scope

- Rendering, physics and editor features Godot already has.
- Rules and content that only one game needs.
- Art packs. The samples ship only what they need to run.
