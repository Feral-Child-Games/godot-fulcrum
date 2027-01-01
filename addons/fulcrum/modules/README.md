# Modules

Optional code that runs inside the simulation step. Enable one by listing it in `game.json`:

```json
"modules": ["timed_modifiers", "squad_orders"]
```

| Module | Does |
|---|---|
| `timed_modifiers` | Changes an actor's speed, turning, shield or armor for a set time |
| `squad_orders` | Gives a leader's wingmen a standing order: attack, defend, formation or hold |

To use them, see [Gameplay](https://github.com/Feral-Child-Games/godot-fulcrum/blob/main/docs/gameplay.md). To write one, see [Extending Fulcrum](https://github.com/Feral-Child-Games/godot-fulcrum/blob/main/docs/extending.md#modules).
