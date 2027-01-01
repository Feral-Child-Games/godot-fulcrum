# Field reference

Every kind of entry in a campaign, and every field it can have.

- Each entry is one JSON file: `ships/scout.json` is the ship with the id `scout`. Ids use a-z, 0-9, `_` and `-`.
- Fields marked **Needed** are required. All others have the default shown, or none.
- Distances are in units, times in seconds and angles in degrees. Angles run clockwise from up, or from a ship's nose.
- Positions are [right, down] on the map, and [right, forward] or [right, forward, up] on a ship.
- Fields whose name starts with `_` are notes and are ignored.
- Pictures go in `art/`, sounds in `sounds/`, music in `music/`, models in `models/`. Long texts can go in `text/`.
- `"like": "scout"` copies another entry of the same kind. List only what differs. The copy also uses the model of the original until it has its own.
- A plug-in's file replaces the entry with the same id. With `"edit": true` it changes only the fields it lists.
- With `like` or `edit`, `add` and `remove` change lists: `"add": { "links": ["my_system"] }`.
- Fields with a `type` also take the fields of that type. With `like` or `edit`, these can change without repeating the type.
- `"abstract": true` marks an entry that exists only to be copied.
- A reference to something that does not exist is reported and dropped.

[Models](#models) and [Sounds](#sounds) list the names that the game looks for in those files.

## ships/

A type of ship.

- The faction in `behaves_as`, else in `fights_for`, supplies looks that the ship does not set: `exhaust`, `finish`, `shield_look`, `weapon_looks` and the look of `final_explosion`.
- Weapons fill the slots of their kind from the nose back, in pairs. Turrets fill the slots with the longest `muzzles` first. When slots run out, weapons share them.
- Ships with an `ether` or `whirl` have no exhaust unless they name one.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name shown to the player. |
| `tags` | [ one word, ... ], below | Properties it has. List the ones that apply. |
| `top_speed` | number, between 0 and 3000 | Top speed (units per second). 90 is ordinary, 150 is fast. Default 0. |
| `thrust` | number, between 0 and 9000 | Acceleration (units per second squared). 54 is ordinary. Default 0. |
| `turn_rate` | number, between 0 and 3600 | Turn rate (degrees per second). 90 is ordinary. Default 0. |
| `turning` | number, between 0.05 and 10 | Multiplies `turn_rate`. Defaults to its class's value. |
| `turn_time` | number, between 0 and 60 | Time to reach the full turn rate, and to stop turning (seconds). Defaults to its class's value, else to one based on its mass. |
| `rules` | { } with the fields below | Movement, damage and blast rules that replace those of its class or the campaign. |
| `collision_layer` | [ a word you choose, ... ] | Collision layers it is on. Defaults to its class's. |
| `mass` | whole number, between 1 and 1000000 | Mass in tons. Also sets the size of its blast. **Needed.** |
| `length` | whole number, between 0 and 1000000 | Length in metres. Sets the size in the game only when there is no `play_size` or picture. Default 0. |
| `play_size` | whole number, between 0 and 2000 | Length in the game, in units. Defaults to the size of its picture, else to its `length`, else to one based on its mass. |
| `fixed_size` | whole number, between 0 and 2000 | Length in the game, in units, for a ship that its class's `play_lengths` should not resize. Default 0. |
| `class` | id of a ship class | Its class. Defaults to the one with the highest rank that its length, mass and roles allow. |
| `roles` | [ one word, ... ], below | What it is for, main role first. Defaults to carrier with a bay, freighter for traders, fighter below 50 tons, else warship. |
| `exhaust` | id of an exhaust | How its drive looks. Defaults to the exhaust of the faction in `behaves_as` or `fights_for`, then to the `exhaust` rule. An engine in the model can name its own. |
| `scope` | one word, below | Quality of its built-in radar. One outfit of `iff`, `density_scanner`, `scanner`, `cloak_scanner` or `static_filter` makes it smooth, two make it fine. Default `swept`. |
| `shield` | number, between 0 and 10000000 | Shield points. Default 0. |
| `shield_regen` | number, between 0 and 1000000 | Shield regeneration (points per second). Default 0. |
| `armor` | number, between 1 and 10000000 | Armor points. The ship is destroyed at 0. **Needed.** |
| `armor_regen` | number, between 0 and 1000000 | Armor regeneration (points per second). Default 0. |
| `fuel` | number, between 0 and 1000000 | Fuel capacity. A jump uses 100 (rule `jump_fuel`). Default 0. |
| `fuel_regen` | number, between 0 and 1000000 | Fuel regeneration (fuel per second). The player only gets it with the `player_fuel_regen` tag. Default 0. |
| `ion_capacity` | number, between 0 and 10000000 | Ion charge at which it is fully ionized. 0 is immune. Default 0. |
| `ion_decay` | number, between 0 and 1000000 | Ion charge lost (points per second). Default 30. |
| `jump_rate` | number, between 0.1 and 10 | How fast it enters a jump. 1 is ordinary. Default 1. |
| `cargo` | whole number, between 0 and 1000000 | Cargo capacity in tons. Default 0. |
| `crew` | whole number, between 0 and 1000000 | Crew size. A ship with 0 cannot be boarded, and its AI does not board others. Default 0. |
| `strength` | whole number, between 0 and 32767 | Combat strength, for judging odds and for the player's rating. Default 0. |
| `skill_variance` | whole number, between 1 and 50 | How much pilots of this ship differ in skill, in percent. Default 1. |
| `mounts` | [ { } with the fields below, ... ] | Weapons it carries. |
| `slots` | [ { } with the fields below, ... ] | Where weapons stand and fire from. Replaces the empties in the model. A ship with neither uses its look's `exits`. |
| `rings` | [ { } with the fields below, ... ] | Parts of the hull that turn toward the target as one and carry slots. |
| `beam_width` | number, between 0.1 and 10 | Multiplies the drawn width of its beams. Defaults to its class's value. |
| `beam_growth` | number, between 0 and 1 | How much wider several beams drawn as one get: their number to this power. Defaults to its class's value. |
| `shot_size` | number, between 0.1 and 10 | Multiplies the drawn size of its shots, missiles, muzzle flashes and hits. Defaults to its class's value. |
| `zoom` | [ number, between 0.1 and 20, ... ] | Camera zoom for its pilot, as [closest, usual, farthest], as in `classes/`. Defaults to its class's. |
| `outline` | [ [number, number], ... ] | Outline of its shield from above: three or more points around its middle, each [right, forward] in units. Defaults to one made from the model. |
| `shield_look` | { } with the fields below | How its shield looks when hit. Missing values come from the faction in `behaves_as` or `fights_for`, else from the one that flies it. |
| `weapon_looks` | [ { } with the fields below, ... ] | How weapons look on this ship. Defaults to the faction in `behaves_as` or `fights_for`, then to the weapon. |
| `outfits` | { id of an outfit: whole number, between 1 and 10000, ... } | Outfits it comes with, and how many of each. |
| `key_fighter` | id of a ship | Fighter that weapons tagged `needs_key_fighter` need aboard. |
| `ai` | one word, below | Its AI when whatever spawns it sets none. Default `none`. |
| `role` | one word, below | How the player's escort orders treat it. Default `medium`. |
| `fights_for` | id of a faction | Faction whose enemies always attack this ship. |
| `behaves_as` | id of a faction | Faction whose voice, jamming and looks it uses. |
| `death_delay` | number, between 0 and 600 | Time spent breaking up before the final explosion (seconds). Default 0. |
| `unfold_time` | number, between 0 and 60 | Time its guns take to deploy before the first shot (seconds). They retract some time after the last. Default 0. |
| `break_up_explosion` | id of an explosion | Small explosions while it breaks up. |
| `final_explosion` | id of an explosion | Its final explosion. If that has no `nature`, the look comes from its class, then the faction in `behaves_as` or `fights_for`, then the `explosion` rule. |
| `pod_count` | whole number, between 0 and 100 | Escape pods launched when it is destroyed. Default 0. |
| `appears_if` | condition | The AI flies it only while this is true. |
| `subtitle` | text | Second line on the target display. |
| `ether` | id of an ether | Draws the ship as glowing gas, described in `ethers/`, instead of a model. |
| `whirl` | id of a whirl | Draws the ship as pods circling a seed, described in `whirls/`. A model can supply both: its hull is the seed, its `part_` meshes are the pods. |
| `look` | id of a look | Sprites to draw it from when it has no model, and where its weapons fire from when it has no slots. |
| `model` | `models/file.glb` | 3D model. `models/ships/<id>.glb` is used instead if it exists. |
| `moves` | { text: { } with the fields below, ... } | How parts of its model move, by part name. "*" covers every part that has no entry here or in the model. |
| `finish` | id of a finish | Surface finish of its hull. Defaults to the finish of the faction in `behaves_as` or `fights_for`. A material in the model can name its own. |

`tags` words:

- `player_fuel_regen`: The player also gets its `fuel_regen`, not only the AI.
- `tough`: Is disabled only when its armor is nearly gone (rule `tough_disable_below`).
- `burner_when_rated`: The AI gets an afterburner once the player's combat rating is high.
- `burner`: The AI always has an afterburner.
- `show_armor`: The target display shows its armor.
- `hide_condition`: The target display hides its shield and armor.
- `planet_class`: Only weapons tagged `planet_class` hit it. The AI cannot fly it, and nothing pushes it.
- `blind_front`: Turrets cannot fire forward.
- `blind_sides`: Turrets cannot fire to the sides.
- `blind_rear`: Turrets cannot fire backward.
- `escape_ship`: The player escapes in it when ejecting, if it is carried aboard.
- `swarms`: Attacks in a loose group.
- `keeps_distance`: Fights from long range.
- `untargetable`: Cannot be targeted without a cloak scanner that allows it. Turrets do not follow it.
- `point_defense_target`: Point defense shoots at it when it attacks.
- `never_speaks`: Its pilots never speak.
- `quick_jump`: Jumps without stopping first.
- `inertialess`: Goes where it points, without drifting.
- `leaves_when_empty`: Leaves the fight when its weapons run out of rounds or fuel.
- `cloaks_reloading`: Cloaks while its burst weapons reload.
- `cloaks_fleeing`: Cloaks while fleeing.
- `cloaks_jumping`: Cloaks while jumping in or out. The player can also stay cloaked during a jump.
- `cloaks_idle`: Cloaks while traveling, waiting, scanning or in formation.
- `cloaks_until_close`: Stays cloaked until close to its target (rule `close_fight`).
- `cloaks_docking`: Cloaks while idle between two tasks.
- `cloaks_when_attacked`: Cloaks when hit by a ship it was not fighting.
- `mines`: Shoots asteroids.
- `scoops`: Collects what asteroids leave behind, with a `mining_scoop` outfit.
- `ignores_gravity`: Is not pulled by gravity.
- `ignores_deadly`: Is not harmed by `deadly` stellars or pulled by gravity.
- `living`: Is organic: its wreck shows no decks and ribs. The role `creature` implies it.
- `quick_fade`: Cloaks and decloaks twice as fast.

`rules` can hold these [Rules](#rules): `min_turn`, `turn_weight`, `class_turning`, `relaxed_speed_bonus`, `each_axis`, `whole_degrees`, `burner_push`, `burner_cap`, `burner_fall`, `burner_keeps`, `brake_keeps`, `call_keeps`, `stand_keeps`, `crippled_drift`, `crippled_glide`, `arrival_slows`, `ion_most`, `ion_slows`, `gravity_near`, `held_speed`, `held_thrust`, `held_tug`, `held_mass`, `pull_from`, `hold_ticks`, `jump_spin_up`, `jump_lasts`, `jump_rate`, `jump_ramp_divisor`, `jump_holds`, `jump_holds_followers`, `jump_fastest`, `jump_aligned`, `jump_stopped`, `jump_brakes`, `jump_settles`, `jump_settles_others`, `jump_lines_up`, `landing_speed`, `cloak_fades`, `cloak_slips`, `cloak_hides`, `cloak_shows`, `cloak_needs_fuel`, `movement`, `physics`, `damage`, `single_pool`, `shield_mass_share`, `armor_energy_share`, `shield_floor`, `disable_below`, `tough_disable_below`, `repair_chance`, `armor_pause`, `npc_shield_regen`, `blast_from`, `blast_reach`, `blast_radius_per_ton`, `blast_harm`, `blast_damage_per_ton`, `blast_push`.

`roles` words:

- `fighter`: Small, fast combat ship.
- `gunship`: Small ship with heavy guns.
- `warship`: Combat ship.
- `carrier`: Carries fighters.
- `scout`: Reconnaissance.
- `freighter`: Carries cargo.
- `courier`: Small, fast transport.
- `liner`: Carries passengers.
- `miner`: Mines asteroids.
- `lifeboat`: Escape craft.
- `creature`: A living creature.

`scope` words:

- `swept`: Updates four times a second.
- `smooth`: Updates continuously.
- `fine`: Updates continuously, and shows each ship's shape, heading and next second of movement, and every missile aimed at the player.

Inside `mounts`:

| Field | Write | Meaning |
|---|---|---|
| `weapon` | id of a weapon | Weapon to mount. **Needed.** |
| `count` | whole number, between -100 and 1000 | How many are mounted. **Needed.** |
| `rounds` | whole number, between -10000 and 100000 | Rounds or fighters aboard for it. |

Inside `slots`:

| Field | Write | Meaning |
|---|---|---|
| `kind` | id of a mount kind | What fits here: `gun` for weapons that fire ahead, `turret` for those that turn, `launcher` for missiles, rockets and bombs, `bay` for fighters, or a mount kind of your own. Guns and launchers can take each other's place. **Needed.** |
| `at` | [number, number, number] | Position from the ship's middle in units, as [right, forward] or [right, forward, up]. **Needed.** |
| `facing` | number, between -360 and 360 | Direction it faces, in degrees clockwise from the nose. |
| `arc` | number, between 0 and 180 | How far it can turn to either side of `facing`, in degrees. Defaults to all the way around. On a ring, 0 fixes it to the ring. |
| `size` | one word, below | Largest weapon model shown here. |
| `muzzles` | [ [number, number, number], ... ] | Mouth of each barrel, measured from `at` and facing forward. Barrels take turns. Defaults to one barrel that suits the `size`. |
| `part` | a word you choose | Part of the ship's model that is its own weapon here, such as `turret_1`. |
| `built_in` | true or false | The barrel or opening is part of the hull, so no weapon model is added or removed. |
| `made_for` | id of a weapon | Weapon that takes this slot before any other. With `built_in` it is the only one that can, and several of it share the slot. |
| `spins` | number, between -1000 and 1000 | Seconds per turn of a rotary gun while it fires. Negative turns the other way. The `part` turns around its origin. Defaults to no spin. |
| `group` | a word you choose | Slots with the same word fire their beams as one. Defaults to grouping the same weapon on one ring, or side by side and facing the same way. |
| `on` | a word you choose | What carries this slot: the `part` of a ring, or a moving part of the model. On a ring, `at` and `facing` are relative to the ring. On a moving part, they apply while the ship fights. |

`size` words: `small`, `medium`, `large`.

Inside `rings`:

| Field | Write | Meaning |
|---|---|---|
| `part` | a word you choose | Name of the part in the ship's model, such as `ring_1`. **Needed.** |
| `at` | [number, number, number] | Point it turns around, from the ship's middle in units, as [right, forward] or [right, forward, up]. **Needed.** |
| `facing` | number, between -360 and 360 | Direction it rests in, in degrees clockwise from the nose. |
| `arc` | number, between 0 and 180 | How far it can turn to either side of `facing`, in degrees. Defaults to all the way around. |
| `circles` | number, between -10000 and 10000 | Seconds per turn while it has no target. Negative turns the other way. Only for a ring without `arc`. Defaults to standing still. |

Inside `shield_look`:

| Field | Write | Meaning |
|---|---|---|
| `type` | one word, below | Type of shield. An outfit's `shield_type` wins over it. |
| `color` | `"#rrggbb"` | Color of the shield. |
| `low_color` | `"#rrggbb"` | Color it turns to as the shield runs out. |

`type` words:

- `none`: Not set here.
- `glass`: Clear, cold light where it is hit, with a small ring.
- `lattice`: Like `glass`, with hexagonal cells in the ring.
- `smooth`: A smooth skin that ripples across the ship.
- `threads`: Fine threads of light along the hull.
- `hexagons`: Hexagonal cells that light up one after another.

Inside `weapon_looks`:

| Field | Write | Meaning |
|---|---|---|
| `weapon` | id of a weapon | Weapon this is for. An entry with a weapon wins over one with a family. |
| `family` | one word, below | Weapon family this is for. Without `weapon` and `family` it is for every weapon except bays. |
| `part` | a word you choose | Shows this part of the ship's own model. |
| `model` | `models/file.glb` | Shows this model. |
| `shown_as` | one word, below | Shows the model of another family. |
| `make` | one word, below | Shows the family's model in this style. |
| `shot` | one word, below | How its shots look. |
| `shot_color` | `"#rrggbb"` | Color of its shots. |

`family` words: `none`, `blaster`, `cannon`, `chain`, `rail`, `fusion`, `beam`, `rocket`, `missile`, `torpedo`, `defence`, `shed`.

`shown_as` words: `none`, `blaster`, `cannon`, `chain`, `rail`, `fusion`, `beam`, `rocket`, `missile`, `torpedo`, `defence`, `shed`.

`make` words:

- `any`: The standard model.
- `forged`: Heavy castings with large bolts.
- `patched`: Scrap, welded together.
- `grown`: Organic.

`shot` words: `bolt`, `slug`, `orb`, `missile`, `torpedo`, `rocket`, `mine`, `canister`.

`ai` words:

- `none`: Not set here.
- `timid_trader`: Trades, and flees when attacked.
- `brave_trader`: Trades, and fights back.
- `warship`: Seeks out and fights enemies.
- `interceptor`: Patrols, scans ships and chases enemies.

`role` words:

- `fighter`: Small and fast.
- `medium`: In between.
- `warship`: Large and armed.
- `freighter`: Carries cargo.

Inside `moves`:

| Field | Write | Meaning |
|---|---|---|
| `move` | one word, below | Kind of movement. |
| `axis` | [ number, between -1 and 1, ... ] | Axis it moves around or along, through its own origin: [port, up, nose]. |
| `by` | number, between -3600 and 3600 | How far: degrees for `turn` and `swing`, shares of the ship's length for `slide`, shares of its own size for `breathe`. A `turn` of 360 never ends. |
| `when` | [ one word, ... ], below | What starts it. `always`, `wander` and `random` run by themselves, the others while the ship does that. |
| `leans` | { one word: number, between -3600 and 3600, ... }, below | Offsets added while the ship does something, in the units of `by`, such as {"speed": -14, "turn": 6, "brake": 20}. Several add up. |
| `settles` | number, between 0.05 and 10000 | Seconds to follow a change of `leans`. Default 0.6. |
| `lingers` | [ number, between 0 and 10000, ... ] | Seconds it keeps an offset after the cause ends, and seconds it takes to return, such as [8, 4]. Speed, turning and braking are always followed at once. Defaults to no delay. |
| `falls` | number, between 0 and 1 | Ships only: when it breaks off while the ship is breaking up, from 0 for the start to 1 for the final explosion. A part nearly as long as the ship breaks up with it. Defaults to 1. |
| `on` | text | Name of another part it rides on. That one can ride on a third, but no further. Child nodes in the model need no entry. |
| `seconds` | number, between 0.05 and 10000 | Seconds for one cycle, or to get there. Defaults to 2. |
| `gathers` | [ number, between 0 and 10000, ... ] | For an endless `turn`: seconds to reach full speed, and seconds to run down when the ship is disabled or `when` ends, such as [4, 9]. Defaults to at once. |
| `phase` | number, between 0 and 1000 | Where in its cycle it starts, or how much later than others it sets off, in cycles. |
| `pause` | [ number, between 0 and 10000, ... ] | Shortest and longest pause between two `random` moves, in seconds. |
| `disabled` | one word, below | What it does when the ship is disabled. |
| `light` | one word, below | What its lamps do. |
| `light_seconds` | number, between 0.05 and 10000 | Seconds from one light to the next. Defaults to `seconds`. |
| `light_stirred` | number, between 0.05 and 10000 | `light_seconds` while its `leans` are at their fullest. Defaults to no change. |
| `light_share` | number, between 0 and 1 | `blink`: share of the time it is lit. `pulse`: how far it fades. `run`: distance between two lights, in ship lengths. `signal`: share of cycles that have a light. |
| `light_shut` | number, between 0 and 20 | `follow`: brightness while the part is at rest. 1 is as painted. |
| `light_open` | number, between 0 and 20 | `follow`: brightness at the far end of its movement. |
| `exhaust` | id of an exhaust | Stations and planets only: an exhaust that streams from the part's stern all the time, as wide as the part. Such a part needs no `move`. |

`move` words:

- `turn`: Rotates.
- `swing`: Swings out and back.
- `slide`: Slides out and back.
- `breathe`: Grows and shrinks.

`when` words:

- `always`: All the time.
- `wander`: Back and forth all the time, never the same way twice.
- `random`: At random moments.
- `landing`: Landing, and just after takeoff.
- `jump`: Preparing to jump, and just after.
- `thrust`: Engines firing.
- `fire`: Weapons firing.
- `open`: A gate opening for a ship.
- `cloak`: Cloaking, until it starts to reappear.

`leans` words:

- `speed`: Speed, as a share of its top speed.
- `brake`: Slowing down.
- `turn`: Turning either way.
- `port`: Turning to port.
- `starboard`: Turning to starboard.
- `dying`: Exploding with the nature `fold`. Defaults to 2.5 times the value for `cloak`.
- `landing`: Landing, and just after takeoff.
- `jump`: Preparing to jump, and just after.
- `thrust`: Engines firing.
- `fire`: Weapons firing.
- `open`: A gate opening for a ship.
- `cloak`: Cloaking, until it starts to reappear.

`disabled` words:

- `stop`: Stops where it is.
- `slow`: Slows down.
- `sag`: Hangs limp.
- `run`: Keeps going.

`light` words:

- `blink`: Turn on and off.
- `pulse`: Fade up and down.
- `run`: Light up one after another, from nose to tail.
- `signal`: Stay dark, except for a light that now and then runs from the part's far end to where it is attached. Works along the nose-to-tail axis.
- `follow`: Get brighter the farther the part has moved.

## actors/

Something that fights but is not a ship, such as a gun platform, a turret on an asteroid, a creature, a tank or a soldier. Systems place them with `actors`, or a level built in Godot does.

- A destroyed actor is back on the next visit. Nothing about actors is saved.
- Hitting or destroying one is no crime and earns no rating.
- Actors stay at height 0, and Godot's physics does not move them.
- When a shot could hit a ship and an actor in the same step, it hits the ship.
- Tractor beams damage actors but do not hold them. `deadly` stellars do not harm them.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name shown to the player. |
| `tags` | [ one word, ... ], below | Properties it has. List the ones that apply. |
| `rules` | { } with the fields below | Damage and blast rules that replace those of its class or the campaign. |
| `movement` | { } with the fields below | How it moves. Defaults to `still`. |
| `pilot` | { } with the fields below | What controls it when the player does not. Without one, only its point defense fires. |
| `top_speed` | number, between 0 and 3000 | Top speed, also when pushed by a hit (units per second). 0 makes it immovable. Default 0. |
| `thrust` | number, between 0 and 9000 | Acceleration (units per second squared). 54 is ordinary. Default 0. |
| `turn_rate` | number, between 0 and 3600 | Turn rate (degrees per second). 90 is ordinary. Default 0. |
| `collision_layer` | [ a word you choose, ... ] | Collision layers it is on. Defaults to its class's, else `ships`. |
| `mass` | whole number, between 1 and 1000000 | Mass in tons. Heavier actors are pushed less and leave a larger blast. **Needed.** |
| `play_size` | whole number, between 0 and 2000 | Length in the game, in units. Defaults to the size of its picture, else to one based on its mass. |
| `class` | id of a ship class | Class whose rank, rules and collision layers it uses. |
| `shield` | number, between 0 and 10000000 | Shield points. Default 0. |
| `shield_regen` | number, between 0 and 1000000 | Shield regeneration (points per second). Default 0. |
| `armor` | number, between 1 and 10000000 | Armor points. It is destroyed at 0. **Needed.** |
| `armor_regen` | number, between 0 and 1000000 | Armor regeneration (points per second). Default 0. |
| `strength` | whole number, between 0 and 32767 | Combat strength, for judging odds. Default 0. |
| `mounts` | [ { } with the fields below, ... ] | Weapons it carries. Bays, tractor beams, and weapons that burn fuel or need a key fighter work only on ships. |
| `slots` | [ { } with the fields below, ... ] | Where its weapons stand and fire from. Replaces the empties in its model. |
| `rings` | [ { } with the fields below, ... ] | Parts that turn toward the target as one and carry slots. |
| `beam_width` | number, between 0.1 and 10 | Multiplies the drawn width of its beams. Defaults to its class's value. |
| `beam_growth` | number, between 0 and 1 | How much wider several beams drawn as one get: their number to this power. Defaults to its class's value. |
| `shot_size` | number, between 0.1 and 10 | Multiplies the drawn size of its shots, missiles, muzzle flashes and hits. Defaults to its class's value. |
| `zoom` | [ number, between 0.1 and 20, ... ] | Camera zoom while the player controls it, as [closest, usual, farthest], as in `classes/`. Defaults to its class's. |
| `outline` | [ [number, number], ... ] | Outline of its shield from above: three or more points around its middle, each [right, forward] in units. Defaults to one made from the model. |
| `shield_look` | { } with the fields below | How its shield looks when hit. Missing values come from its faction. |
| `weapon_looks` | [ { } with the fields below, ... ] | How weapons look on it. Defaults to the weapon's own look. |
| `death_delay` | number, between 0 and 600 | Time spent breaking up before the final explosion (seconds). Default 0. |
| `unfold_time` | number, between 0 and 60 | Time its guns take to deploy before the first shot (seconds). They retract some time after the last. Default 0. |
| `break_up_explosion` | id of an explosion | Small explosions while it breaks up. |
| `final_explosion` | id of an explosion | Its final explosion. If that has no `nature`, the look comes from its class, its faction or the `explosion` rule. |
| `look` | id of a look | Sprites to draw it from when it has no model, and where its weapons fire from when it has no slots. |
| `model` | `models/file.glb` | 3D model. `models/actors/<id>.glb` is used instead if it exists. |
| `moves` | { text: { } with the fields below, ... } | How parts of its model move, by part name. "*" covers every part that has no entry here or in the model. |
| `finish` | id of a finish | Surface finish of its hull: an entry of `finishes/`. A material in the model can name its own. |

`tags` words:

- `tough`: Is disabled only when its armor is nearly gone (rule `tough_disable_below`).
- `show_armor`: The target display shows its armor.
- `hide_condition`: The target display hides its shield and armor.
- `blind_front`: Turrets cannot fire forward.
- `blind_sides`: Turrets cannot fire to the sides.
- `blind_rear`: Turrets cannot fire backward.
- `untargetable`: Cannot be targeted without a cloak scanner that allows it. Turrets do not follow it.
- `living`: Is organic: its wreck shows no decks and ribs. The role `creature` implies it.

`rules` can hold these [Rules](#rules): `damage`, `single_pool`, `shield_mass_share`, `armor_energy_share`, `shield_floor`, `disable_below`, `tough_disable_below`, `blast_from`, `blast_reach`, `blast_radius_per_ton`, `blast_harm`, `blast_damage_per_ton`, `blast_push`.

`movement` types, such as `"movement": { "type": "still" }`:

| Type | What it does | Fields |
|---|---|---|
| `still` | Turns as its pilot wants and stays in place. A push sets it drifting, up to its `top_speed`, until its thrust stops it. The default. | none |
| `body` | Moved by the script of a `CharacterBody3D`, `VehicleBody3D` or `RigidBody3D` in your level, which has an `FcActorBody` node under it. Shots hit its collision shapes. A push reaches it only through that script, up to its `top_speed`. | none |

`pilot` types, such as `"pilot": { "type": "sentry" }`:

| Type | What it does | Fields |
|---|---|---|
| `sentry` | Turns to the nearest enemy in range and fires every weapon that can hit it. Enemies are those of its faction, the player and escorts if its faction is hostile to them, and anyone who shot at it in the last ten seconds. It ignores disabled and cloaked ships. | none |
| `hunter` | For actors with the movement `body`. Goes for the nearest enemy at any distance until it sees it within 0.6 of its guns' reach. Fires as a `sentry` does. Its goal is `intent.station_at` while `intent.station` is not -1; the script of the body goes there. | none |

`mounts` is the same as `mounts` in [ships/](#ships).

`slots` is the same as `slots` in [ships/](#ships).

`rings` is the same as `rings` in [ships/](#ships).

`shield_look` is the same as `shield_look` in [ships/](#ships).

`weapon_looks` is the same as `weapon_looks` in [ships/](#ships).

`moves` is the same as `moves` in [ships/](#ships).

## classes/

Shared size, handling and rules for a group of ships, such as corvettes. Optional.

- A ship that names no class gets one that fits by `least_length`, `most_length`, `least_mass` and `roles`. A class with none of these is only for ships that name it.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name shown to the player. |
| `rank` | whole number, between 1 and 100 | Place in the order of size, 1 for the smallest. Classes can share a rank. **Needed.** |
| `least_length` | whole number, between 0 and 2000 | Shortest ship of this class, in units. Default 0. |
| `most_length` | whole number, between 0 and 2000 | Longest ship of this class, in units. 0 for no limit. The validator reports ships that name the class but fall outside. Default 0. |
| `play_lengths` | [ number, between 0 and 4000, ... ] | Resizes its ships from `least_length` and `most_length` to this [shortest, longest], in units. A longest of 0 scales all of them like the shortest. Defaults to no resizing. |
| `zoom` | [ number, between 0.1 and 20, ... ] | Camera zoom for its pilots, as [closest, usual, farthest]. 1 shows one unit per pixel on a screen 1080 pixels tall, 2 is twice as close. Defaults to the same view for every ship. |
| `least_mass` | whole number, between 0 and 1000000 | Least mass, in tons, at which a ship that names no class can get this one. Default 0. |
| `roles` | [ one word, ... ], below | A ship that names no class gets this one only with one of these roles. Defaults to any role. |
| `explosion` | id of an explosion | Final explosion of its fighters, gunships, warships and carriers, for ships whose own `final_explosion` has no `nature`. Defaults to their faction's. |
| `civil_name` | text | Name for ships of this class that only carry goods, such as "Light freighter". Defaults to `name`. |
| `turning` | number, between 0.05 and 10 | Multiplies its ships' `turn_rate`. Default 1. |
| `turn_time` | number, between 0 and 60 | Time its ships take to reach the full turn rate, and to stop turning (seconds). Defaults to one based on their mass. |
| `shot_size` | number, between 0.1 and 10 | Multiplies the drawn size of shots, missiles, muzzle flashes and hits: in full on large mounts, less on medium and small ones. Default 1. |
| `beam_width` | number, between 0.1 and 10 | Multiplies the drawn width of its beams. Default 1. |
| `beam_growth` | number, between 0 and 1 | How much wider several beams drawn as one get: their number to this power. 0 is no wider, 1 is as many times as there are beams. Default 0.5. |
| `rules` | { } with the fields below | Movement, damage and blast rules for its ships, such as { "disable_below": 0 }. |
| `collision_layer` | [ a word you choose, ... ] | Collision layers its ships are on, words of your own. The `collision_mask` of weapons and the files in `collisions/` name them. Defaults to `ships`, or `planet_class` for a ship with that tag. |

`roles` is the same as `roles` in [ships/](#ships).

`rules` is the same as `rules` in [ships/](#ships).

## ethers/

A ship drawn as glowing gas: a small core, layers of ether and trailing tendrils. Ships name one in `ether`. `{}` is a complete one.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name for your own notes. Players do not see it. |
| `color` | `"#rrggbb"` | Main color of the ether. Default `#2f6bff`. |
| `near_color` | `"#rrggbb"` | Color near the core. Default `#ffe0a8`. |
| `far_color` | `"#rrggbb"` | Color at the edges. Default `#7a3cff`. |
| `bright` | number, between 0 and 10 | Brightness, as a multiplier. Default 1. |
| `dark` | number, between 0 and 1 | How much it dims what is behind it. Default 0.6. |
| `core_length` | number, between 0.02 and 1 | Length of the solid core, as a share of the ship's length. Default 0.32. |
| `core_width` | number, between 0.01 and 1 | Width of the core, as a share of the ship's length. Default 0.1. |
| `core_at` | number, between -0.5 and 0.5 | How far the core sits ahead of the ship's middle, as a share of its length. Default 0.2. |
| `core_color` | `"#rrggbb"` | Color of the core. Default `#1b1c2c`. |
| `core_ridges` | whole number, between 0 and 12 | Ridges that wind along the core. Default 3. |
| `layers` | whole number, between 0 and 5 | Layers of ether around the core. Default 2. |
| `layer_width` | number, between 0 and 2 | Width of the outermost layer, as a share of the ship's length. Default 0.28. |
| `layer_length` | number, between 0 and 2 | How far aft the layers reach, as a share of the ship's length. Default 0.9. |
| `tendrils` | whole number, between 0 and 16 | Number of tendrils trailing behind, in pairs. An odd one trails in the middle. Default 5. |
| `tendril_length` | number, between 0.1 and 4 | Length of the tendrils, as a multiple of the distance from the core to the ship's end. Default 1. |
| `train` | number, between 0.1 and 4 | Length of the middle tendril, as a multiple of the others. Default 1.2. |
| `tendril_width` | number, between 0 and 1 | Width of a tendril, as a share of the ship's length. Default 0.08. |
| `spread` | number, between 0 and 2 | Distance between the outermost tendrils at rest, as a share of the ship's length. Default 0.45. |
| `widest` | number, between 0.1 and 1 | Where along their length the tendrils are farthest apart. 0.9 looks like a swallow's tail, 0.4 like a leaf. Default 0.45. |
| `converge` | number, between 0 and 1 | 0 keeps the ends of the tendrils apart, 1 brings them together in a point. Default 0.8. |
| `threads` | whole number, between 0 and 60 | Number of hair-thin threads among the tendrils. Default 6. |
| `motes` | whole number, between 0 and 12 | Small lights in the ether. A ship with a bay shows one for each fighter aboard. Default 0. |
| `lag` | number, between 0 and 10 | Time before the ends of the tendrils follow a turn (seconds). Default 0.9. |
| `sway` | number, between 0 and 4 | How much the tendrils move by themselves. 1 is ordinary. Default 1. |
| `breath` | number, between 0.2 and 60 | Time for one slow pulse (seconds). Default 5. |
| `end` | one word, below | What it does when destroyed. Default `drift`. |

`end` words:

- `drift`: The tendrils come off and drift apart slowly.
- `snap`: It contracts, then the tendrils snap and scatter as light.

## whirls/

A creature drawn as dark pods that circle a dark seed, each trailing an arm of light. Ships name one in `whirl`. `{}` is a complete one.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name for your own notes. Players do not see it. |
| `arms` | [ { } with the fields below, ... ] | Arms of light, one for each pod, 6 at most. Defaults to three: ember, gold and blue-white. |
| `winds_for` | number, between 0 and 60 | Time its pods take to speed up before it fires (seconds). Default 4. |
| `feeds_within` | number, between 0 and 100000 | Distance from the system's middle, in units, within which it glows. Farther out it is nearly dark. 0 glows everywhere. Default 2500. |

Inside `arms`:

| Field | Write | Meaning |
|---|---|---|
| `near_color` | `"#rrggbb"` | Color of the arm at the pod. |
| `far_color` | `"#rrggbb"` | Color of the arm at its end. |

## weapons/

Anything that fires, and its shots.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name shown to the player. |
| `tags` | [ one word, ... ], below | Properties it has. List the ones that apply. |
| `guidance` | one word, below | How it aims and flies. **Needed.** |
| `reload` | number, between 0 and 3600 | Time between shots of one mount (seconds). **Needed.** |
| `burst_count` | whole number, between 0 and 10000 | Shots before the pause of `burst_reload`. 0 for no bursts. Default 0. |
| `burst_reload` | number, between 0 and 3600 | Pause after a burst (seconds). Default 0. |
| `life` | number, between 0 and 3600 | How long a shot flies or a beam lasts (seconds). Default 0. |
| `speed` | number, between 0 and 30000 | Speed of a shot (units per second). Default 0. |
| `turn_rate` | number, between 0 and 3600 | Turn rate of a homing shot (degrees per second). Default 0. |
| `movement` | { } with the fields below | How its shots move. Defaults to what its `guidance` says. |
| `mass_damage` | number, between 0 and 1000000 | Damage to armor. A beam deals it 30 times a second. Default 0. |
| `energy_damage` | number, between 0 and 1000000 | Damage to shields. A beam deals it 30 times a second. Default 0. |
| `ion_damage` | number, between 0 and 1000000 | Ion charge added to the target, which slows it. Default 0. |
| `damage_decay` | number, between 0 and 3600 | Flight time after which a shot loses one point of each damage, again and again (seconds). 0 for never. Default 0. |
| `impact` | number | Push on the target (tons times units per second). 3000 moves a 100-ton ship at 30 units per second. Negative on a beam pulls. Default 0. |
| `recoil` | number | Push back on the shooter (tons times units per second). Negative pushes forward, on AI ships only. Default 0. |
| `inaccuracy` | number, between 0 and 180 | Largest random deviation of a shot, in whole degrees. Default 0. |
| `side_angle` | number, between 0 and 180 | How far shots are turned outward, to the side of the ship their gun stands on, in degrees. Default 0. |
| `fuse_radius` | number, between 0 and 10000 | Distance from a target at which it explodes, in units. 0 needs contact. Default 0. |
| `arm_delay` | number, between 0 and 3600 | Time before it can hit a ship or explode (seconds). Asteroids can stop it sooner. Default 0. |
| `blast_radius` | number, between 0 and 10000 | Radius of its blast in units. 0 for no blast. The blast also hurts friendly ships, but not asteroids. Default 0. |
| `durability` | number, between 0 and 1000000 | Damage point defense must do to stop it, energy damage counting half. Below 1, any hit does. Default 0. |
| `jam_weakness` | [ whole number, between 0 and 100, ... ] | How well each of the four jamming channels works against it, in percent. |
| `ammo` | one word, below | What firing uses. Default `free`. |
| `ammo_weapon` | id of a weapon | Weapon whose rounds it shares. Defaults to its own. |
| `fuel_per_shot` | number, between 0 and 1000000 | Fuel each shot burns when `ammo` is `fuel`. Default 0. |
| `max_rounds` | whole number, between 0 and 100000 | Most rounds one mount holds. 0 for no limit of its own. Default 0. |
| `carried_ship` | id of a ship | Ship a bay launches. |
| `takes_rank` | whole number, between 0 and 100 | Highest class rank of other ships from its group that a bay also takes aboard, while `max_rounds` has room. 0 for only its own. Default 0. |
| `least_rank` | whole number, between 0 and 100 | Smallest class rank it is meant for. The AI picks weapons and targets by it, and saves homing weapons for such ships. 0 for any. Default 0. |
| `most_rank` | whole number, between 0 and 100 | Largest class rank it is meant for. 0 for any. Default 0. |
| `harm_by_rank` | [ number, between 0 and 100, ... ] | Share of its damage done to ships of class rank 1, 2, 3 and so on, such as [0.2, 0.5, 1]. The last number covers all higher ranks. Defaults to full damage. |
| `follow_by_rank` | [ number, between 0 and 1, ... ] | How well turrets track ships of class rank 1, 2, 3 and so on: 1 leads them, 0 aims where they were a third of a second ago. The last number covers all higher ranks. Defaults to 1. |
| `collision_mask` | [ a collision layer, ... ] | Collision layers its shots, blasts and beams hit. Defaults to `ships` and `rocks`, unless the tags `planet_class` or `passes_rocks` say otherwise. |
| `exit` | one word, below | Which of the look's `exits` it fires from, on a ship without slots. Default `center`. |
| `sub_weapon` | id of a weapon | Weapon it splits into when its fuse goes off or its life ends. |
| `sub_count` | whole number, between 0 and 1000 | How many shots it splits into. Default 0. |
| `sub_spread` | number, between 0 and 360 | How far split shots scatter, in degrees. With `sub_fan`, the angle between them. Default 0. |
| `sub_fan` | true or false | Split shots leave in an even fan instead of at random angles. Default false. |
| `sub_limit` | whole number, between 0 and 8 | How often a weapon that splits into itself can do so. 0 stops after 8 times. Default 0. |
| `mounts_on` | [ id of a mount kind, ... ] | Mount kinds it fits, best first. Defaults by guidance: turret or gun for turrets, launcher or gun for missiles, rockets and bombs, bay for bays, gun or launcher for the rest. |
| `family` | one word, below | Built-in weapon model shown on the ship. Default `none`. |
| `make` | one word, below | Style of its built-in model. Default `any`. |
| `size` | one word, below | Size of its built-in model, never larger than its slot allows. Defaults to one based on its damage. |
| `model` | `models/file.glb` | Model of its own instead of a built-in one, with the barrel toward +Z and an empty `muzzle_1` at its mouth. |
| `look` | id of a look | Sprites of the shot. Only their color and size are used. |
| `frame_time` | number, between 0 and 60 | Time each picture of an animated shot shows (seconds). No effect yet. Default 0. |
| `fade` | number, between 0 and 100 | How fast a shot fades at the end. 0 for not at all, 1 for about a second, higher is faster. No effect yet. Default 0. |
| `sound` | name of a file in sounds/ | Firing sound. |
| `explosion` | id of an explosion | Explosion where it hits. |
| `explosion_sparks` | true or false | Throws sparks where it hits. No effect yet. Default false. |
| `beam_nature` | one word, below | Kind of beam, which sets its look. Default `auto`. |
| `beam_strands` | [ `"#rrggbb"`, ... ] | Colors of light wound around a white core, for a `lance`. Defaults to burning gas. |
| `beam_length` | number, between 0 and 10000 | Range of a beam, in units. Default 0. |
| `beam_width` | number, between 0 and 500 | Half the width of a beam, in units. Default 0. |
| `beam_falloff` | number, between 2 and 16 | How tight its glow is, from 2 for wide to 16 for tight. Default 16. |
| `beam_color` | `"#rrggbb"` | Color of the beam. Default `#ffffff`. |
| `halo_color` | `"#rrggbb"` | Color of the glow around the beam. Default `#ffffff`. |
| `lightning_density` | whole number, between 0 and 100 | Bends per 100 units, for a beam that looks like lightning. 0 is straight. Default 0. |
| `lightning_size` | number, between 0 and 500 | How far each bend strays, in units. Default 0. |
| `trail` | { } with the fields below | Particles left behind the shot. No effect yet. |
| `hit` | { } with the fields below | Particles thrown where it hits. No effect yet. |
| `ion_color` | `"#rrggbb"` | Tint of ships it has ionized. Default `#6699ff`. |

`tags` words:

- `spins`: The shot's picture is animated. No effect yet.
- `secondary`: Fires with the secondary trigger, one selected weapon at a time.
- `starts_first_frame`: The shot's animation starts on its first frame, not a random one. No effect yet.
- `ai_avoids_agile`: The AI does not fire it at very agile ships (rule `agile_turn`).
- `sound_loops`: Its sound loops while it fires.
- `pierces_shield`: Damages armor even while the shield is up.
- `fires_together`: All mounts fire at once instead of in turn.
- `ignored_by_point_defense`: Point defense cannot shoot it down.
- `blast_spares_player`: Its blast never hurts the player who fired it.
- `small_smoke`: Leaves a small smoke trail. No effect yet.
- `big_smoke`: Leaves a large smoke trail. No effect yet.
- `long_smoke`: Its smoke lasts longer. No effect yet.
- `blind_front`: Cannot fire forward.
- `blind_sides`: Cannot fire to the sides.
- `blind_rear`: Cannot fire backward.
- `explodes_at_end`: Explodes when its life runs out.
- `passes_rocks`: Passes over asteroids.
- `decoyed_by_rocks`: Homing shots may chase an asteroid instead.
- `confused_by_static`: Homes worse in systems with `interference`.
- `flees_when_jammed`: Turns away when jammed.
- `blocked_by_ion`: Cannot fire while the ship is fully ionized. The player's is blocked by any ion charge.
- `needs_target_ahead`: Loses a target that is no longer in front.
- `may_turn_on_owner`: May chase the ship that fired it when jammed.
- `still_until_armed`: Its picture holds still until the fuse arms. No effect yet.
- `stops_last_frame`: Its animation plays once and stops. No effect yet.
- `fuse_ignores_rocks`: Asteroids do not set off the fuse.
- `fuse_any_ship`: Any ship sets off the fuse, not only the target.
- `subs_seek_nearest`: What it splits into aims at the nearest enemy.
- `no_subs_at_end`: Does not split when its life runs out.
- `needs_key_fighter`: Fires only while the ship's `key_fighter` is aboard.
- `ai_never`: The AI never fires it.
- `glows`: Lights the `weapon` sheet of the ship's look when it fires.
- `planet_class`: Hits only `planet_class` ships and stellars that can be destroyed.
- `cannot_kill`: Disables ships but never destroys them.
- `under_ships`: The beam is drawn under ships. No effect yet.
- `fires_cloaked`: Can fire while cloaked.
- `breaks_rocks`: Does ten times the damage to asteroids (rule `mining`).
- `ammo_per_burst`: Uses one round per burst instead of per shot.
- `translucent`: The shot is see-through. No effect yet.
- `one_in_flight`: Does not reload while one of its shots is still flying.
- `nearest_exit`: Fires from the exit nearest the target, on a ship without slots.
- `exclusive`: Nothing else can fire while it fires or reloads.
- `decoy`: Draws off homing shots of others that are tagged `decoyed_by_shots`.
- `decoyed_by_shots`: Homing shots may chase a shot tagged `decoy` that is near.

`guidance` words:

- `gun`: Fires straight ahead.
- `fixed_beam`: A beam straight ahead.
- `homing`: Chases its target.
- `turret_beam`: A beam aimed at the target.
- `turret`: Leads the target in any direction.
- `bomb`: Drops free and drifts. AI ships never use it.
- `rocket`: Flies straight and speeds up.
- `front_arc`: Leads targets within 45 degrees of the bow (rule `quarter`).
- `rear_arc`: Leads targets within 45 degrees of the stern (rule `quarter`).
- `point_defense`: Shoots down missiles by itself, and ships tagged `point_defense_target`.
- `point_defense_beam`: Point defense with a beam.
- `bay`: Launches the ship named in `carried_ship`. Its rounds are the ships aboard.

`movement` types, such as `"movement": { "type": "arcade" }`:

| Type | What it does | Fields |
|---|---|---|
| `arcade` | Moves as its `guidance` says. The default. | none |
| `drift` | Newtonian. It keeps the speed it has, so it swings wide and can overshoot. Only for `homing` and `rocket`. | `gathers`: number, between 0.02 and 60, Time to reach the weapon's `speed` (seconds). Default 1.<br>`max_speed`: number, between 0 and 30000, Fastest it can go (units per second). 0 for the weapon's `speed`, or for its speed when fired if that is higher. Default 0. |
| `directional` | Flies straight at its target, without a turning circle. Only for `homing`. | `gathers`: number, between 0.02 and 60, Time to reach the weapon's `speed` (seconds). Default 0.25. |
| `godot_rigid` | Bounces off `godot_rigid` ships and asteroids until it hits something in its `collision_mask` or its life ends. It does not push them. For a grenade, make `arm_delay` as long as `life` and add the tag `explodes_at_end`. | `bounce`: number, between 0 and 1, Share of the impact speed with which it parts from another body. The values of both add up, to 1 at most. Default 0.3.<br>`friction`: number, between 0 and 1, Friction against other bodies. The lower value of the two counts. Default 0.5. |

`ammo` words:

- `free`: Unlimited.
- `rounds`: Uses rounds, which come with the mount or from outfits with the `rounds` effect.
- `fuel`: Burns `fuel_per_shot` of the ship's fuel.
- `sacrifice`: Firing destroys the ship.

`exit` words:

- `center`: Middle of the ship.
- `gun`: Gun points.
- `turret`: Turret points.
- `guided`: Missile points.
- `beam`: Beam points.

`family` words:

- `none`: Chosen by guidance.
- `blaster`: Ringed energy gun.
- `cannon`: Long barrel with a magazine.
- `chain`: Rotary gun.
- `rail`: Two open rails.
- `fusion`: Wide barrel wrapped in coils.
- `beam`: Lens in a hoop.
- `rocket`: Round pod.
- `missile`: Box of tubes.
- `torpedo`: One large tube.
- `defence`: Rapid-fire barrels around a mast.
- `shed`: Bay standing on the deck.

`make` words:

- `any`: The standard model.
- `forged`: Heavy castings with large bolts.
- `patched`: Scrap, welded together.
- `grown`: Organic.

`size` words: `small`, `medium`, `large`.

`beam_nature` words:

- `auto`: Chosen from its damage, duration and lightning.
- `laser`: Steady, straight light.
- `pulse`: Strongest at first, then fading.
- `stream`: A stream of charged particles.
- `graviton`: Bends the picture behind it and hardly glows.
- `weave`: Twisted space with light in its folds. A `beam_width` of 1, 2 or 3 picks the pattern.
- `lance`: A column of burning gas.
- `arc`: Lightning for as long as it fires.
- `hammer`: A trail of vapor, then one large discharge along it.
- `cutter`: A laser that throws sparks where it hits.
- `tether`: Rings that run along it, for beams that pull or push.

Inside `trail`:

| Field | Write | Meaning |
|---|---|---|
| `count` | number, between 0 and 1000 | Number of particles. For a trail, per 1/30 second. |
| `speed` | number, between 0 and 3000 | Speed at which they fly apart (units per second). |
| `life_min` | number, between 0 and 60 | Shortest lifetime (seconds). |
| `life_max` | number, between 0 and 60 | Longest lifetime (seconds). |
| `color` | `"#rrggbb"` | Color of the particles. |

`hit` is the same as `trail`.

## exhausts/

How a drive looks. Ships, factions and the `exhaust` rule name one. `flame`, `torch`, `ion`, `wash`, `aura` and `none` are built in; a file of that name with `"edit": true` changes it everywhere.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name for your own notes. Players do not see it. |
| `nature` | one word, below | Kind of drive. Fields you leave out take the usual values of that kind. **Needed.** |
| `color` | `"#rrggbb"` | Color of the gas or glow. |
| `core_color` | `"#rrggbb"` | Color where it is hottest. |
| `length` | number, between 0 and 10 | Length, as a multiplier. For an `aura`, how much of the ship glows, from the stern on. Default 1. |
| `width` | number, between 0 and 10 | Width, as a multiplier. For an `aura`, how far it stands off the hull. Default 1. |
| `bright` | number, between 0 and 10 | Brightness, as a multiplier. Default 1. |
| `flicker` | number, between 0 and 1 | How unsteady it is. 0 is steady, 1 is wild. |
| `pulse` | number, between 0 and 20 | How often it swells, or a `wash` sends out a wave (per second). 0 for never. |
| `trail` | number, between 0 and 20 | How long its trail stays visible (seconds). 0 for none. |
| `idle` | number, between 0 and 1 | Share of it that shows while the engines rest. |

`nature` words:

- `flame`: A short white jet that thins into gas.
- `torch`: Long, hard fire with shock diamonds. Leaves soot.
- `ion`: Straight, pale jets from a white-hot nozzle.
- `wash`: No fire: waves that distort what is behind them, and a wake.
- `aura`: The outline of the whole ship glows.
- `none`: Nothing.

## finishes/

How a surface reflects light. Ships and factions name one in `finish`, a material in a model names one in its extras: `{"finish": "satin"}`. `plain`, `satin`, `brushed`, `polished`, `wet`, `grown`, `dead`, `rift` and `seam` are built in; a file of that name with `"edit": true` changes it everywhere.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name for your own notes. Players do not see it. |
| `nature` | one word, below | Kind of surface. Fields you leave out take the usual values of that kind. **Needed.** |
| `gloss` | number, between 0 and 1 | How much smoother it is than the model's textures say. 1 is a mirror. |
| `grain` | number, between 0 and 1 | How strongly it is brushed in one direction, which stretches highlights into lines. |
| `grain_size` | number, between 0.1 and 10 | Coarseness of the brushing, as a multiplier. |
| `grain_angle` | number, between 0 and 180 | Direction of the brushing, in degrees from the nose. The model can set it for each part. |
| `bend` | number, between 0 and 45 | How far flat parts seem to curve along the brushing, in degrees, so that highlights move across them. |
| `coat` | number, between 0 and 1 | Strength of the clear lacquer. |
| `coat_rough` | number, between 0.02 and 1 | Roughness of the lacquer. |
| `ripple` | number, between 0 and 1 | Unevenness of the lacquer. |
| `shift` | number, between 0 and 1 | How far the color turns to `shift_color` where the surface is seen edge-on. |
| `shift_color` | `"#rrggbb"` | Color of the surface seen edge-on. |
| `soft` | number, between 0 and 1 | How far light spreads below the surface. |
| `dead` | number, between 0 and 1 | How much light it absorbs. |
| `worlds` | number, between 0 and 1 | How clearly it reflects planets and moons. |
| `color` | `"#rrggbb"` | `rift`, `seam`: color of the haze inside. |
| `edge_color` | `"#rrggbb"` | `rift`, `seam`: color of the glow along its edges. |
| `stars` | number, between 0 and 1 | `rift`, `seam`: how many stars show inside. |
| `depth` | number, between 0 and 10 | `rift`, `seam`: thickness of its walls, as a multiple of its width. |
| `pace` | number, between 0 and 10 | `rift`, `seam`: speed of its animation. |
| `torn` | number, between 0 and 1 | `rift`, `seam`: how jagged it is. 0 is a clean, straight cut. |
| `line` | number, between 0 and 1 | `rift`, `seam`: strength of the line of light at its bottom, where the model does not open it wide. |
| `drive` | number, between 0 and 1 | `rift`, `seam`: share of that light that follows the engines. 0 is steady, 1 is dark while they rest. |

`nature` words:

- `plain`: As painted.
- `satin`: Dark, brushed metal under clear lacquer.
- `brushed`: Bare metal, brushed one way.
- `polished`: Mirror-like lacquer.
- `wet`: Under a film of water or oil.
- `grown`: Shell or skin that lets light in and changes color at the edges.
- `dead`: Absorbs light.
- `rift`: A torn crack into another space, for a ribbon laid along it: u across, v along.
- `seam`: A clean, straight cut with a thin line of light at its bottom, for such a ribbon.

## mount_kinds/

A kind of place on a hull where weapons stand. `gun`, `turret`, `launcher` and `bay` are built in and can be changed. Weapons name kinds in `mounts_on`, slots in `kind`.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name shown to the player. |
| `turns` | true or false | Weapons on it turn, as far as the slot's `arc` allows. Default false. |
| `opening` | true or false | A hatch that things come out of. No weapon model stands on it. Default false. |
| `counted` | true or false | The number of these mounts limits how many weapons a ship can take that fit nothing else. False for the four built-in kinds. Default true. |
| `by_size` | true or false | Takes no weapon larger than the slot's `size`. Otherwise a larger one is only drawn smaller. Default false. |

## outfits/

Equipment that a ship carries.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name shown to the player. |
| `effects` | [ { } with the fields below, ... ] | What it does. Most outfits need one line. |
| `shield_type` | one word, below | Shield look of a ship that carries it. With several, the last one in this list wins. Default `none`. |

See [Outfit effects](#outfit-effects) for the types of `effects`.

`shield_type` words:

- `none`: Not set here.
- `glass`: Clear, cold light where it is hit, with a small ring.
- `lattice`: Like `glass`, with hexagonal cells in the ring.
- `smooth`: A smooth skin that ripples across the ship.
- `threads`: Fine threads of light along the hull.
- `hexagons`: Hexagonal cells that light up one after another.

## systems/

A star system: its place on the map and what is in it.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name shown to the player. |
| `map_position` | [number, number] | Position on the star map, [right, down]. **Needed.** |
| `links` | [ id of a system, ... ] | Systems one jump away. Links work both ways, so one side is enough. |
| `stellars` | [ id of a stellar, ... ] | Planets, stations and gates here. |
| `actors` | [ { } with the fields below, ... ] | Actors placed here. Each visit starts with all of them. |
| `jump_from` | number, between 100 and 20000 | Distance from the middle, in units, beyond which ships can jump. Keep it beyond every port. The player arrives farther out by the rule `jump_arrives`. Default 1000. |
| `faction` | id of a faction | Who owns it. Defaults to nobody. |
| `traffic` | [ { } with the fields below, ... ] | Ships seen here, by ship group or fleet. |
| `fleets` | { id of a fleet: whole number, between 0 and 100, ... } | Fleets that can turn up in addition to the traffic, with the chance of each in percent. Half of all arrivals try these first. |
| `average_ships` | whole number, between 0 and 60 | Usual number of other ships. Default 0. |
| `asteroid_count` | whole number, between 0 and 64 | Number of asteroids. Default 0. |
| `asteroid_types` | [ id of an asteroid, ... ] | Types of asteroid. Defaults to any type in the campaign. |
| `interference` | whole number, between 0 and 100 | Radar static, in percent. Default 0. |
| `murk` | whole number, between 0 and 100 | Fog, in percent. Default 0. |
| `starfield` | true or false | Shows stars. Default true. |
| `background` | `"#rrggbb"` | Color of empty space. Default `#000000`. |
| `sky` | { } with the fields below | Clouds and light in the distance. What you leave out is derived from `background` and the system's id. |
| `help_fleet` | id of a fleet | Fleet that comes when a ship on its side calls for help. |
| `help_delay` | number, between 0 and 3600 | Time before the `help_fleet` arrives (seconds). Default 0. |
| `help_restock_days` | whole number, between 1 and 10000 | Days before the `help_fleet` can be called again. Default 1. |

Inside `actors`:

| Field | Write | Meaning |
|---|---|---|
| `actor` | id of an actor | Which actor. **Needed.** |
| `at` | [number, number] | Position from the middle of the system in units, [right, down]. **Needed.** |
| `facing` | number, between -360 and 360 | Direction it faces, in degrees clockwise from up. |
| `faction` | id of a faction | Who it belongs to, which decides its enemies. Defaults to nobody. |

Inside `traffic`:

| Field | Write | Meaning |
|---|---|---|
| `group` | id of a ship group | A ship group. |
| `fleet` | id of a fleet | A fleet, instead of a group. |
| `weight` | whole number, between 1 and 10000 | How often this line is picked, relative to the others. **Needed.** |

Inside `sky`:

| Field | Write | Meaning |
|---|---|---|
| `hues` | [ number, between 0 and 360, ... ] | Hues of the clouds and of the thin gas between them, in degrees, such as [218, 236]. |
| `clouds` | number, between 0 and 1 | Share of the sky covered by clouds. |
| `star` | `"#rrggbb"` | Color of its star, which lights ships in port. |
| `stars` | number, between 0 and 1 | Brightness of the stars. |
| `dust` | number, between 0 and 1 | Amount of dust that rushes past ships. Defaults to one based on `asteroid_count`: none up to 4, full from 10. |

## stellars/

A planet, moon, station or gate. It appears in the systems that list it.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name shown to the player. |
| `tags` | [ one word, ... ], below | Properties it has. List the ones that apply. |
| `position` | [number, number] | Position from the middle of the system in units, [right, down]. A planet's size is its radius, and a screen is about 690 units wide. |
| `faction` | id of a faction | Who owns it. Defaults to nobody. |
| `landing_places` | [ { } with the fields below, ... ] | Where ships land. Defaults to one place: the middle, or the day side of a planet with a radius of 250 or more. |
| `gate` | one word, below | Kind of gate, if it is one. Default `none`. |
| `gate_links` | [ id of a stellar, ... ] | Gates it leads to. A wormhole without links leads to any other wormhole without links. |
| `gate_angle` | number, between 0 and 360 | Direction ships leave it in, in degrees. Defaults to any direction. |
| `gravity` | number | Pull on ships. Negative pushes. Slow ships cannot escape from more than about 2. Default 0. |
| `weapon` | id of a weapon | Weapon it fires at enemies, from the turrets of its model if it has any. Its range counts from the edge. Beams do not work. |
| `strength` | whole number, 0 or more | Damage from `planet_class` weapons that destroys it. 0 cannot be destroyed. Default 0. |
| `explosion` | id of an explosion | Explosion when it is destroyed. |
| `look` | id of a look | Sprites, used when there is no model. |
| `destroyed_look` | id of a look | Sprites once it is destroyed. |
| `model` | `models/file.glb` | 3D model. `models/stellars/<id>.glb` is used instead if it exists. |
| `play_size` | whole number, between 0 and 2000 | Width in the game, in units, of a station or gate with a model. Ships can land anywhere over it and up to 60 units beside it. Defaults to the width of its picture. |
| `moves` | { text: { } with the fields below, ... } | How parts of its model move, by part name. "*" covers every part that has no entry here or in the model. |
| `planet` | { } with the fields below | How it looks if it is a planet or moon. What you leave out follows from its `kind`. |
| `frame_time` | number, between 0 and 3600 | Time each picture of its animation shows (seconds). Default 0. |
| `type_name` | text | What it is, such as "ice moon". |

`tags` words:

- `landable`: Ships can land or dock here.
- `station`: Is a station, not a planet.
- `uninhabited`: Nobody lives here: no services, no city lights, and few ships visit.
- `landable_when_destroyed`: Can only be landed on after it is destroyed.
- `alternate_first_frame`: Its animation shows the first frame between all others. No effect yet.
- `random_frames`: Its animation shows frames in random order. No effect yet.
- `starts_destroyed`: Is destroyed when the game begins.
- `animates_when_destroyed`: Is animated only once destroyed.
- `deadly`: Destroys any ship that touches it.
- `fires_if_provoked`: Its weapon fires only after it is attacked.
- `passed_by`: AI ships never land here.

Inside `landing_places`:

| Field | Write | Meaning |
|---|---|---|
| `position` | [number, number] | Position from the middle of the planet or station in units, [right, down]. |
| `reach` | number, between 10 and 5000 | How close a ship must come, in units. Defaults to 1.75 times the width of its look, or 224 without one. On a planet that is at most a third of its radius, and at least 80. |
| `name` | text | Name shown to the player when there are several. |
| `deep` | number, between 0 and 5000 | How far below the ships it lies, in units, for a port on a model around a planet. The planet's middle is 950 below. Defaults to the ground. |

`gate` words:

- `none`: Not a gate.
- `hypergate`: The player chooses one of its `gate_links`.
- `wormhole`: Leads to one of its `gate_links` at random.

`moves` is the same as `moves` in [ships/](#ships).

Inside `planet`:

| Field | Write | Meaning |
|---|---|---|
| `kind` | one word, below | Kind of planet. Defaults to one that matches `type_name`. |
| `seed` | whole number, between 0 and 1000000 | Any number. Another number gives another planet of the same kind. |
| `colours` | [ `"#rrggbb"`, ... ] | Five colors, from low ground to high, or from dark bands to light on a gas giant. |
| `clouds` | number, between 0 and 1 | Share of the sky covered by clouds. |
| `cloud_colour` | `"#rrggbb"` | Color of the clouds. |
| `air` | `"#rrggbb"` | Color of the air around its edge. |
| `air_amount` | number, between 0 and 3 | Thickness of the air. 0 is none, 1 is a living planet's. |
| `sky` | [ `"#rrggbb"`, ... ] | Daytime sky seen from its ports: colors overhead and at the horizon. Defaults to colors based on its air. |
| `lamps` | `"#rrggbb"` | Color of city lights at night. Uninhabited planets show none unless this is set. |
| `ring` | [ number, between 0 and 5, ... ] | Inner and outer edge of its rings, as multiples of its radius, such as [1.4, 2.2]. |
| `ring_colour` | `"#rrggbb"` | Color of the rings. |
| `ring_amount` | number, between 0 and 1 | How solid the rings look. |
| `tilt` | number, between -90 and 90 | Tilt of its poles, in degrees. |
| `size` | number, between 20 and 900 | Radius in units. Living planets are 330 to 430, giants up to 800, moons 105 to 145. Defaults to its kind's. |
| `day` | number, between 60 and 100000 | Seconds for one rotation, seen from space. |
| `sun_high` | [ number, between 5 and 80, ... ] | Range for the height of the sun over its ports, in degrees. Each planet gets a fixed value in it. |
| `nights` | number, between 0 and 1 | Share of such planets where ships land at night. 1 is always, 0 is never. |
| `land` | true or false | There is land to stand on. Without it, ports stand in open sea. |
| `shore` | true or false | There is water around its ports, or floating plates on a molten world. Without `land` there always is. Default false. |
| `woods` | true or false | Trees grow around the ports of a living planet. Default true. |
| `ground` | { } with the fields below | Ground around its ports, when it differs from how the planet looks from space. What you leave out stays the planet's, or follows from this `kind`. |
| `winds` | number, between 60 and 100000 | Seconds in which its clouds circle it once. Defaults to a little faster than the ground. |
| `phenomena` | [ { } with the fields below, ... ] | What happens on it, seen from space. Defaults to a few that suit its kind. |
| `around` | `models/file.glb` | 3D model around it, such as an inhabited ring: centered on the planet, lying flat, up toward its north pole. It turns with the ground, and can have turrets and moving parts like a station. |
| `around_size` | number, between 1 and 6 | Outer radius of that model, as a multiple of the planet's radius. |
| `rock` | [ `"#rrggbb"`, ... ] | Ground around its ports: two colors of rock and one of soil. Defaults to colors based on `colours`. |
| `daylight` | `"#rrggbb"` | Color of sunlight at its ports. Defaults to one based on its air: thicker air makes it warmer. |
| `glow` | `"#rrggbb"` | Color of molten ground and volcanoes. |
| `water` | `"#rrggbb"` | Color of the water around its ports. Defaults to one based on its lowest ground. |
| `water_glows` | number, between 0 and 1 | How brightly that water glows by itself. 0 for not at all. |
| `volcanoes` | whole number, between 0 and 4 | Volcanoes on the horizon around its ports. |
| `overhead` | id of a stellar | Another planet of the same system that hangs large in the sky over its ports. Suits thin air, because no cloud passes in front of it. |

`kind` words:

- `gas`: A giant with bands and storms.
- `living`: Seas, green land and clouds.
- `desert`: Dry plateaus and canyons.
- `ice`: Cracked ice.
- `barren`: Craters and no air.
- `molten`: Dark crust over glowing cracks.

Inside `ground`:

| Field | Write | Meaning |
|---|---|---|
| `kind` | one word, below | Kind of ground. |
| `colours` | [ `"#rrggbb"`, ... ] | Five colors, from low ground to high. |
| `clouds` | number, between 0 and 1 | Share of the sky covered by clouds. |
| `cloud_colour` | `"#rrggbb"` | Color of the clouds. |
| `air` | `"#rrggbb"` | Color of the air. |
| `air_amount` | number, between 0 and 3 | Thickness of the air. 0 is none, 1 is a living planet's. |
| `sky` | [ `"#rrggbb"`, ... ] | Daytime sky seen from its ports: colors overhead and at the horizon. Defaults to colors based on its air. |
| `land` | true or false | There is land to stand on. |
| `shore` | true or false | There is water around its ports, or floating plates on a molten world. Without `land` there always is. Default false. |
| `woods` | true or false | Trees grow there. |
| `rock` | [ `"#rrggbb"`, ... ] | Ground around its ports: two colors of rock and one of soil. Defaults to colors based on `colours`. |
| `daylight` | `"#rrggbb"` | Color of sunlight at its ports. Defaults to one based on its air: thicker air makes it warmer. |
| `glow` | `"#rrggbb"` | Color of molten ground and volcanoes. |
| `water` | `"#rrggbb"` | Color of the water around its ports. Defaults to one based on its lowest ground. |
| `water_glows` | number, between 0 and 1 | How brightly that water glows by itself. 0 for not at all. |
| `volcanoes` | whole number, between 0 and 4 | Volcanoes on the horizon around its ports. |
| `overhead` | id of a stellar | Another planet of the same system that hangs large in the sky over its ports. Suits thin air, because no cloud passes in front of it. |

`kind` words: `living`, `desert`, `ice`, `barren`, `molten`.

Inside `phenomena`:

| Field | Write | Meaning |
|---|---|---|
| `kind` | one word, below | Kind of phenomenon. **Needed.** |
| `at` | [number, number] | Position in degrees: [east of the side that faces arriving ships, north of the equator]. |
| `size` | number, between 0.5 and 40 | Radius in degrees. |
| `colour` | `"#rrggbb"` | Color of the phenomenon. |
| `seconds` | number, between 0.5 and 10000 | Seconds for one turn, or between two flashes. |

`kind` words:

- `storm`: A round storm between the bands of a gas giant.
- `lightning`: Flashes in the clouds of the night side.

## factions/

A faction, and how it treats others.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name shown to the player. |
| `tags` | [ one word, ... ], below | Properties it has. List the ones that apply. |
| `classes` | [ a word you choose, ... ] | Classes it belongs to, words of your own. |
| `weapon_looks` | [ { } with the fields below, ... ] | How weapons look on ships it builds, which are those that name it in `behaves_as` or `fights_for`. |
| `allies` | [ a class some faction has, ... ] | Classes it helps, not factions. |
| `enemies` | [ a class some faction has, ... ] | Classes it attacks, not factions. |
| `shoot_penalty` | whole number, between 0 and 32000 | Standing lost for shooting at one of its ships. With 0, its ships ignore most stray hits. Default 0. |
| `max_odds` | whole number, between 1 and 32767 | Odds it accepts in a fight, in percent of its own strength. 100 is even, 200 is two to one. Default 100. |
| `skill` | number, between 0.1 and 10 | How well its pilots fly. 1 is ordinary. Default 1. |
| `jamming` | [ whole number, between 0 and 100, ... ] | Jamming of its ships on each of the four channels, in percent. |
| `medium_name` | text | Name used inside a sentence. Defaults to `name`. |
| `map_color` | `"#rrggbb"` | Color on the map. Default `#ffffff`. |
| `hull_tint` | `"#rrggbb"` | Tint of its ships. Default `#ffffff`. |
| `exhaust` | id of an exhaust | Exhaust of ships it builds. A ship's own `exhaust` wins. |
| `finish` | id of a finish | Surface finish of ships it builds. The `finish` of the model or the ship wins. |
| `explosion` | id of an explosion | Final explosion of ships it builds, unless the ship or its class sets one. |
| `scope` | one word, below | Quality of the radar in ships it builds. One outfit of `iff`, `density_scanner`, `scanner`, `cloak_scanner` or `static_filter` makes it smooth, two make it fine. Default `swept`. |
| `shield_look` | { } with the fields below | How the shields of ships it builds or flies look when hit. |
| `voice` | whole number, between -1 and 100 | Voice set of the player's escorts in ships whose `behaves_as` is this faction, from 0. -1 for none. Ships without one use set 0. Default -1. |
| `voice_variant` | whole number, between 0 and 2 | Which of the set's two speakers to use, 1 or 2. 0 gives each pilot one of them. Default 0. |

`tags` words:

- `xenophobic`: Attacks everyone except its allies.
- `nosy`: Its warships defend neutral ships against the player. If the game keeps a legal record, they attack a wanted player outside their own space too.
- `always_attacks_player`: Attacks the player on sight.
- `player_shots_pass`: The player's shots pass through its ships.
- `retreats`: Its warships flee when their shields are low and they are outmatched.
- `unmourned`: Others do not come to the aid of its ships.
- `never_attacks_player`: Never attacks the player, and the player's shots pass through its ships. Beams and blasts still hit them.
- `weak_jamming`: Its ships have half of their usual jamming.
- `persons_return`: Its interceptors flee when outmatched. If the game has named pilots, they come back after being killed.
- `silent`: Its ships cannot be hailed and send no distress calls.
- `derelict`: Its ships are found drifting and disabled, and are nobody's ally or enemy.
- `plunders`: Its warships rob traders before destroying them.
- `no_distress_calls`: Its ships do not call for help or greet the player.
- `avoids_gates`: Its ships never use hypergates.
- `prefers_gates`: Its ships use hypergates when they can.
- `prefers_wormholes`: Its ships use wormholes when they can.

`weapon_looks` is the same as `weapon_looks` in [ships/](#ships).

`scope` is the same as `scope` in [ships/](#ships).

`shield_look` is the same as `shield_look` in [ships/](#ships).

## looks/

Sprites for something without a 3D model, and where its weapons fire from.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name for your own notes. Players do not see it. |
| `tags` | [ one word, ... ], below | Properties it has. List the ones that apply. |
| `sheets` | { one word: `art/file.png`, ... }, below | Sprite sheets with every heading in rows, starting at up and turning clockwise. |
| `sets` | { one word: whole number, between 1 and 100, ... }, below | How many full turns each sheet holds. |
| `frame_size` | [number, number] | Width and height of one picture in pixels. Also the size in the game, in units, of whatever has no `play_size`. |
| `frames_per_turn` | whole number, between 1 and 360 | Pictures in one full turn. Default 36. |
| `frame_time` | number, between 0 and 60 | Time each step of an animation shows (seconds). Default 0. |
| `opacity` | number, between 0 and 1 | 1 is solid, 0 is invisible. Default 1. |
| `weapon_glow_fade` | number, between 0 and 1000 | How fast the weapon glow fades. 50 is ordinary. Default 0. |
| `blink` | { } with the fields below | How the running lights blink. |
| `exits` | { one word: [ [number, number, number], ... ], ... }, below | Points weapons fire from, by kind: [right, forward] in picture pixels with the ship pointing up. A third number moves the point up the screen. |
| `squash_up` | [number, number] | Scale of `exits`, [across, along], while heading up the screen. |
| `squash_down` | [number, number] | Scale of `exits`, [across, along], while heading down the screen. |

`tags` words:

- `banks`: The second and third sets show the ship leaning left and right.
- `folds`: The extra sets show parts folding for landing and jumps.
- `shows_key_fighter`: The second set shows while the key fighter is aboard.
- `animates`: The sets play one after another.
- `glow_when_turning`: The engine glow also shows while turning.
- `still_when_disabled`: The animation stops when the ship is disabled.
- `hide_overlay_disabled`: The overlay is hidden when the ship is disabled. No effect yet.
- `hide_lights_disabled`: The lights go out when the ship is disabled.
- `unfolds_to_fire`: The sets show parts that unfold to fire and fold away after.

`sheets` words:

- `hull`: The object itself.
- `overlay`: Animated, drawn over the hull.
- `glow`: Engine glow.
- `lights`: Running lights.
- `weapon`: Shown when a weapon tagged `glows` fires.
- `shield`: Shown when the shield is hit. No effect yet.

`sets` words: `hull`, `overlay`, `glow`, `lights`, `weapon`, `shield`.

Inside `blink`:

| Field | Write | Meaning |
|---|---|---|
| `mode` | one word, below | Blink pattern. **Needed.** |
| `on` | number, between 0 and 60 | `flash`: seconds lit. `pulse`: seconds to brighten. |
| `off` | number, between 0 and 60 | `flash`: seconds between flashes. `pulse`: seconds to dim. `random`: seconds between changes. |
| `count` | whole number, between 1 and 100 | `flash`: flashes in a group. |
| `pause` | number, between 0 and 60 | `flash`: seconds between groups. |
| `low` | number, between 0 and 1 | `pulse` and `random`: lowest brightness. |
| `high` | number, between 0 and 1 | `pulse` and `random`: highest brightness. |

`mode` words:

- `flash`: On and off in groups.
- `pulse`: Slowly up and down.
- `random`: Jumps between brightness levels.

`exits` words: `gun`, `turret`, `guided`, `beam`.

## explosions/

An explosion or flash.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name for your own notes. Players do not see it. |
| `look` | id of a look | Sprites, played once. No effect yet. |
| `frame_rate` | number, between 0.1 and 240 | Speed of those sprites (frames per second). No effect yet. Default 30. |
| `sound` | name of a file in sounds/ | Sound of the explosion. |
| `nature` | one word, below | How the explosion looks. A ship's final explosion without one takes the look from its class, its faction or the `explosion` rule. |
| `color` | `"#rrggbb"` | Color of the light, ring, rays or threads, for a `nature` that has them. |
| `wave` | one word, below | What the final explosion of a ship of 100 tons or more does to ships, asteroids and cargo nearby. The damage is the same either way. Defaults to `in` for `breach` and `fold`, else to `out`. |

`nature` words:

- `fire`: A flash, a short fireball, sparks and flying debris. Large ships burn in several places first.
- `breach`: A reactor failure: cold light in the seams, a hard blast, and a blue ring that pulls the debris back in.
- `magazine`: Ammunition cooks off: jets of fire from the hatches, then the hull breaks in two and shells burst all around.
- `husk`: An organic ship bursts without fire into clear fluid, ice and shell.
- `pulse`: No fire: threads of light run out, and lamps nearby go dark. For ion warheads.
- `collapse`: A small, quick implosion in violet with a blue ring. For field warheads.
- `cloud`: A slow reactor failure: a white cloud that cools through blue in a skin of light.
- `bubble`: A dark ball that shrinks to a point of light, then one thin wave.
- `burnout`: Ammunition burns out slowly: long white jets, brown smoke, and two halves that drift apart.
- `spill`: An organic ship comes apart gently: clear fluid pulls out into ropes and freezes.
- `smoulder`: A slow fire with black smoke, and a ring of burning gas from large ships.
- `glare`: An organic ship goes dark, then bursts into rays of light and leaves nothing.
- `plasma`: An organic ship with a metal frame: light strains out of its cracks, then bursts out in long tongues. The hull plates and the bare frame are left.
- `fold`: The ship folds in on itself: its arms close, its light runs to the center (`part_heart` in its model, or the middle), and nothing is left.

`wave` words:

- `out`: Pushes them away.
- `in`: Pulls them in.
- `none`: Does not move them.

## text/

A longer text. Plain text needs only a `.txt` file here, or can be written where it is used.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name for your own notes. Players do not see it. |
| `body` | text | The text. A game can define tags for it, such as `<PN>`. **Needed.** |

## ship_groups/

A weighted mix of ships to pick from.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name for your own notes. Players do not see it. |
| `tags` | [ one word, ... ], below | Properties it has. List the ones that apply. |
| `ai` | one word, below | AI of these ships. `none` uses each ship's own. Default `none`. |
| `faction` | id of a faction | Who they fly for. Defaults to nobody. |
| `ships` | { id of a ship: whole number, between 1 and 10000, ... } | Ships in the mix, and how often each is picked relative to the others. **Needed.** |
| `members` | [ { } with the fields below, ... ] | More members: ships with a condition, and whole fleets. Missions and garrisons skip the fleets. |
| `loot` | [ id of a good, ... ] | Cargo they can carry. |

`tags` words:

- `no_friendly_fire`: The player and these ships cannot hit each other.
- `repels_boarders`: These ships cannot be boarded.

`ai` is the same as `ai` in [ships/](#ships).

Inside `members`:

| Field | Write | Meaning |
|---|---|---|
| `ship` | id of a ship | A ship. |
| `fleet` | id of a fleet | A fleet, instead of a ship, in systems its `where` allows. Its own `appears_if` does not count here. |
| `weight` | whole number, between 1 and 10000 | How often it is picked, relative to the other lines and to `ships`. **Needed.** |
| `appears_if` | condition | In the mix only while this is true. |

## fleets/

A leader and escorts that travel together.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name for your own notes. Players do not see it. |
| `tags` | [ one word, ... ], below | Properties it has. List the ones that apply. |
| `leader` | id of a ship | Ship that leads. **Needed.** |
| `escorts` | [ { } with the fields below, ... ] | Ships that follow it. |
| `faction` | id of a faction | Who they fly for. Defaults to nobody. |
| `where` | id of a system, or a rule | Systems it can appear in by itself. Defaults to any. |
| `appears_if` | condition | Appears only while this is true. |
| `quotes` | [ text, ... ] | Messages shown when it arrives, one picked at random. Each # becomes a random digit. |

`tags` words:

- `traders_carry_cargo`: Its traders carry cargo.

Inside `escorts`:

| Field | Write | Meaning |
|---|---|---|
| `ship` | id of a ship | Which ship. **Needed.** |
| `min` | whole number, between 0 and 60 | Smallest number of them. **Needed.** |
| `max` | whole number, between 1 and 60 | Largest number of them. **Needed.** |

`where` rules: `exact`, `never`, `independent`, `owned_by`, `ally_of`, `not_owned_by`, `enemy_of`, `class_of`, `not_class_of`. See [Places](#places).

## asteroids/

A type of asteroid.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name for your own notes. Players do not see it. |
| `strength` | number, between 0 and 10000000 | Energy damage it takes before breaking. Mass damage does nothing; collisions count too. **Needed.** |
| `made_of` | one word, below | Material, which sets its model (see the `rock_models` rule) and its debris. Default `dust`. |
| `play_size` | whole number, between 0 and 2000 | Width in the game, in units. Below 30 it is drawn as a fragment of a larger one. Defaults to 0.8 of its picture's width, or 32 without one. |
| `mass` | number, between 1 and 10000000 | Mass in tons, for how far hits push it. Default 1. |
| `spin` | number, between -3600 and 3600 | Rotation speed (degrees per second). Default 0. |
| `movement` | { } with the fields below | How it moves. Defaults to drifting and turning. |
| `yield_good` | id of a good | Good it leaves behind. |
| `yield_count` | whole number, between 0 and 1000 | Tons it leaves behind, up to half more or less at random. Default 0. |
| `fragments` | [ id of an asteroid, ... ] | Asteroids it breaks into, picked at random. |
| `fragment_count` | whole number, between 0 and 100 | Pieces it breaks into, up to half more or less at random. Default 0. |
| `explosion` | id of an explosion | Explosion when it breaks. |
| `explosion_sparks` | true or false | Throws sparks when it breaks. No effect yet. Default false. |
| `particles` | whole number, between 0 and 1000 | Dust particles when it breaks. No effect yet. Default 0. |
| `particle_color` | `"#rrggbb"` | Color of the dust. No effect yet. Default `#ffffff`. |
| `look` | id of a look | Sprites. Only their size is used, when there is no `play_size`. |
| `model` | `models/file.glb` | 3D model. Each mesh `part_<name>` is a body, and `part_<name>_1`, `_2` and so on are the pieces it breaks into. Without such names the whole model is one body. `models/asteroids/<id>.glb` is used instead if it exists. Without either, the rule `rock_models` applies. |

`made_of` words:

- `dust`: Loose rubble and boulders.
- `metal`: Broken iron.
- `ice`: Clear ice under a dirty crust.
- `crystal`: A dull shell with opal inside.

`movement` types, such as `"movement": { "type": "arcade" }`:

| Type | What it does | Fields |
|---|---|---|
| `arcade` | Drifts and turns. The default. | none |
| `godot_rigid` | A round Godot rigid body. It bounces off `godot_rigid` ships and asteroids where `collisions/` names `rocks`. | `bounce`: number, between 0 and 1, Share of the impact speed with which it parts from another body. The values of both add up, to 1 at most. Default 0.3.<br>`friction`: number, between 0 and 1, Friction against other bodies. The lower value of the two counts. Default 0.5.<br>`tumbles`: true or false, It can turn around any axis. Otherwise it only turns on the plane. Default false. |

## collisions/

Makes two collision layers solid to each other. Without one, ships, actors and asteroids pass through each other.

- These never collide: ships with the same leader, and the leader; a carrier and its fighters; a ship and those that come to help, guard, scan or board it (for the player, a disabled target); ships in a gate or a jump.
- A ship that arrives, leaves its leader or finishes a scan passes through everything for four seconds, and until it is clear.
- AI ships do not steer around obstacles.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name for your own notes. Players do not see it. |
| `between` | [ a collision layer, ... ] | The two layers that collide, or the same one twice. `rocks` is the layer of all asteroids. **Needed.** |
| `response` | { } with the fields below | What happens on contact. Defaults to `bounce`. Two `godot_rigid` bodies bounce by their own settings instead. |

`response` types, such as `"response": { "type": "bounce" }`:

| Type | What it does | Fields |
|---|---|---|
| `bounce` | Pushes the two apart, the lighter one more. Damage grows with the square of the impact speed and with the lighter one's mass. | `keeps`: number, between 0 and 1, Share of the impact speed with which they part. Default 0.5.<br>`harm_first`: number, between 0 and 1000000, Damage to the one on the first layer when two of 100 tons meet at 100 units per second. Default 0.<br>`harm_second`: number, between 0 and 1000000, Damage to the one on the second layer when two of 100 tons meet at 100 units per second. If both are on both layers, each takes the higher damage. Default 0. |

## goods/

Something that can be carried as cargo.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name shown to the player. |
| `tags` | [ one word, ... ], below | Properties it has. List the ones that apply. |

`tags` words:

- `common`: Ordinary cargo, such as AI ships carry.

## nebulae/

A cloud on the star map. Systems inside it have thicker clouds in their sky.

| Field | Write | Meaning |
|---|---|---|
| `name` | text | Name shown to the player. |
| `map_area` | [number, number, number, number] | Area on the star map, [left, top, width, height]. **Needed.** |

## Models

Models are glTF (`.glb`) with the nose toward +Z. Names inside a model mark its parts:

| Name | Marks |
|---|---|
| `gun_1`, `turret_1`, `missile_1`, `bay_1`, `mount_1` | A slot. An empty where the hull has the opening, or a separate mesh with an empty `muzzle_1` at each mouth, which is removed when another weapon is mounted. Its extras can hold the fields of a slot. A ship's `slots` replace all of these. |
| `ring_1` | A mesh that turns as one and carries the slots attached to it. |
| `engine_1` | An empty in an engine nozzle. Its extras can hold the nozzle's `radius` and an `exhaust`. |
| `lamp_port`, `lamp_star`, `lamp_stern` | Empties for the running lights. |
| `part_1` | A mesh that moves. Its extras can hold the fields of `moves`; an entry in `moves` wins. |
| `mouth` | An empty in the middle of a gate's opening, with +Z the way ships come out and its `radius` in the extras. |
| `shield` | A mesh that sets the shape of the shield. It is not drawn. |
| `skeleton`, or `skeleton_1`, `skeleton_2` | What is left when a ship is destroyed and its shell comes off. Several are limbs that let go in this order. Without one, the wreck shows a plain metal frame. |

- `models/ships/scout.glb` belongs to the ship `scout` without being named. The same goes for `actors`, `stellars` and `asteroids`. `models/looks/<look>.glb` serves everything with that look.
- `close-up/scout.glb` is an optional detailed version of `scout.glb`, shown in port and in the main menu. It needs the same names inside. A plug-in that replaces `scout.glb` drops the old close-up.
- The turrets of a station or gate fire its `weapon`. The nearest free one takes the shot.
- `scout.json` beside a model can correct it: `yaw` in degrees, `scale`, `offset` as `[x, y, z]` in model units, and `points`, which marks parts by name, such as `{"gun_1": [0, 0, 1]}`. `shield_off` is the distance between hull and shield as a share of the ship's length, or `"none"` for a shield that only lights up the hull.
- A material can name a surface finish in its extras: `{"finish": "satin"}`. `{"stone": true}` marks the rock a station stands on, which is scorched but stays when the station is destroyed.
- A model that cannot be shown is dropped and reported. A broken texture inside a model is only reported when the game first draws it.

### Level of detail and wrecks

Only needed if your own tools export models with this data.

- A surface can hold simpler versions of itself. `lods` in its extras is a list of `[size, accessor]`: the triangles to draw once parts of that size, in model units, are too small to see. All of them use the surface's vertices.
- A station can have a simpler second body for long distances. `gives_way` in the extras of a surface is the size of the parts that this body lacks, negative on its own surfaces and positive on those it replaces. Its first entry in `lods` has that size, and the detailed body ends with an empty entry at 1.35 times that.
- Vertices of a `skeleton` can hold: in `COLOR_0` the color, with exposure to the sky as alpha; in `TEXCOORD_0` how much light is left and how far it springs open, both 0 to 1; in `TEXCOORD_1` half the bone's thickness here and the largest in this limb, in model units; in `TANGENT` the direction away from the bone's middle. A limb without the last two crumbles.

## Sounds

A file in `sounds/` with one of these names replaces the game's own sound:

- Flight: `jump` (stretched to end as the ship leaves), `arrive`, `gate`, `cloak`, `uncloak`, `eject`, `board`, `dock`, `launch`, `scan`.
- Weapons, hits and wrecks that name no sound: `gun`, `heavy_gun`, `missile`, `shield`, `armor`, `blast`, `great_blast`.
- Interface: `alarm`, `press`, `open`, `close`, `refuse`.
- The player's escorts: `voice_0_order_1` to `voice_0_order_9` for orders, `voice_0_target_1` for targets, `voice_0_victory_1` for kills. The first number is the faction's `voice`. Odd and even last numbers are two speakers.

## Outfit effects

Each entry of `effects` has a `type` and the fields of that type, such as `{ "type": "cargo", "amount": 10 }`. Amounts count for each outfit owned.

| Type | What it does | Fields |
|---|---|---|
| `weapon` | Adds a weapon. | `weapon`: id of a weapon, Weapon to add. **Needed.**<br>`mounts`: whole number, between 1 and 100, Mounts per outfit. |
| `rounds` | Adds one round for a weapon, or one fighter for a bay. | `weapon`: id of a weapon, Weapon the round is for. **Needed.** |
| `cargo` | Changes the cargo capacity. | `amount`: number, Tons added. **Needed.** |
| `shield` | Changes the shield points. | `amount`: number, Points added. **Needed.** |
| `armor` | Changes the armor points. | `amount`: number, Points added. **Needed.** |
| `shield_regen` | Changes the shield regeneration. | `amount`: number, Regeneration added (points per second). **Needed.** |
| `armor_regen` | Changes the armor regeneration. | `amount`: number, Regeneration added (points per second). **Needed.** |
| `thrust` | Changes the acceleration. | `amount`: number, Acceleration added (units per second squared). **Needed.** |
| `top_speed` | Changes the top speed. | `amount`: number, Speed added (units per second). **Needed.** |
| `turn_rate` | Changes the turn rate. | `amount`: number, Turn rate added (degrees per second). **Needed.** |
| `escape_pod` | Lets the player escape from a lost ship. | none |
| `fuel` | Changes the fuel capacity. | `amount`: number, Fuel added. A jump uses 100 (rule `jump_fuel`). **Needed.** |
| `density_scanner` | The radar shows heavy ships larger. | none |
| `iff` | The radar colors friends and foes. | none |
| `scanner` | Improves the radar; see `scope` in `ships/`. | none |
| `afterburner` | Adds an afterburner. | `amount`: number, Fuel burned while it is on (fuel per second). **Needed.** |
| `cloak` | Adds a cloak. | `amount`: number, Fuel, or shield points with `uses_shield`, used while cloaked (per second). **Needed.**<br>`options`: [ one word, ... ], below, How it behaves. |
| `fuel_scoop` | Makes fuel. A negative amount drains it. | `amount`: number, Fuel made (fuel per second). **Needed.** |
| `auto_eject` | Uses the escape pod automatically. | none |
| `jump_distance` | Changes how far from the system's middle a jump can begin. Negative is nearer. | `amount`: number, Units added. **Needed.** |
| `static_filter` | Reduces radar interference. | `amount`: number, Interference removed, in percent. **Needed.** |
| `murk` | Changes how thick fog is. Negative clears it. | `amount`: number, Fog added, in percent. **Needed.** |
| `cloak_scanner` | Reveals cloaked ships. | `options`: [ one word, ... ], below, What it reveals. **Needed.** |
| `mining_scoop` | Collects what asteroids leave behind. | none |
| `multi_jump` | One jump covers several systems of the route. | `amount`: number, Systems per jump. **Needed.** |
| `jamming` | Jams homing shots. | `channel`: whole number, between 1 and 4, Jamming channel; see `jam_weakness` in `weapons/`. **Needed.**<br>`amount`: number, Jamming added, in percent. **Needed.** |
| `quick_jump` | Jumps without stopping first. | none |
| `inertialess` | The ship goes where it points, without drifting. | none |
| `ion_decay` | Changes how fast ion charge is lost. | `amount`: number, Charge lost (points per second). **Needed.** |
| `ion_capacity` | Changes how much ion charge the ship can take. | `amount`: number, Points added. **Needed.** |
| `gravity_proof` | Gravity does not pull the ship. | none |
| `deadly_proof` | `deadly` stellars do not destroy the ship. | none |
| `block_reinforcements` | Keeps a class of factions from calling for help. | `class`: a class some faction has, Faction class it works on. Defaults to everyone. |
| `lethal_bomb` | Destroys the ship some seconds after it enters a system (rule `bomb_ticks`). | `text`: text, or `@text/file.txt`, Text shown when it goes off. |
| `bomb` | Damages the ship some seconds after it enters a system (rule `bomb_ticks`), and is then used up. | `explosion`: id of an explosion, Explosion when it goes off. |
| `shield_period` | Changes the time in which the shield regains a hundredth of its strength. Negative is faster. | `amount`: number, Time added (seconds). **Needed.** |
| `repair` | Sometimes repairs the ship when it is disabled (rule `repair_chance`). | none |

`options` words for `cloak`:

- `quick_fade`: Fades in and out twice as fast.
- `on_radar`: The ship still shows on radar.
- `drops_shield`: The shield is down while cloaked.
- `drops_when_hit`: Taking damage ends the cloak.
- `covers_formation`: Also hides ships in formation.
- `uses_shield`: This effect uses shield points instead of fuel. To use both, add two `cloak` effects.

`options` words for `cloak_scanner`:

- `radar`: Cloaked ships show on radar.
- `screen`: Cloaked ships show on screen when near.
- `untargetable`: Ships tagged `untargetable` can be targeted.
- `target`: Cloaked ships can be targeted.

## Places

Fields that take a place accept an id or a rule, such as `{ "rule": "owned_by", "id": "some_faction" }`.

| Rule | Meaning | Needs an `id` |
|---|---|---|
| `exact` | This one entry. The same as writing its id alone. | port or system |
| `independent` | Owned by no faction. | no |
| `owned_by` | Owned by this faction. | faction |
| `ally_of` | Owned by an ally of this faction. | faction |
| `not_owned_by` | Not owned by this faction. | faction |
| `enemy_of` | Owned by an enemy of this faction. | faction |
| `class_of` | Owned by a faction that shares a class with this one. | faction |
| `not_class_of` | Owned by a faction that shares no class with this one. | faction |
| `never` | Nowhere. Only a script can make it appear. | no |

## Conditions and tags

A game defines what conditions can test and which tags texts can contain. Without a game's own, every condition is true.

## campaign.json

| Field | Meaning |
|---|---|
| `format` | Version of this file format. Always 1. |
| `id` | Short name for other files to refer to: a-z, 0-9, _ and -. Do not change it later; saved games contain it. |
| `name` | Name shown to players. |
| `version` | Your own version, such as "1.0.0". |
| `kind` | "campaign" stands alone, "plugin" changes a campaign. |
| `author` | Who made it. |
| `license` | License, such as "CC0-1.0". |
| `about` | Short description, or "@text/about.txt". |
| `rules` | Rules to change, listed under Rules. |
| `for` | Plug-ins only: ids of the campaigns it works with. Defaults to any. |
| `requires` | Ids of plug-ins that must also be on. |
| `conflicts` | Ids of plug-ins that cannot be on at the same time. |
| `after` | Ids of plug-ins that load before this one if they are on. |

### Rules

Set them in `campaign.json`, such as `"rules": { "ship_limit": 40 }`. Unlike in other files, times are in ticks of 1/30 second. A step is half a tick. Shares and chances run from 0 to 1.

| Rule | Meaning | Default |
|---|---|---|
| `damage` | How a ship takes a hit. | shield_and_armor |
| `single_pool` | Shield and armor drain as one total. | false |
| `shield_mass_share` | Share of `mass_damage` that also hurts shields. | 0 |
| `armor_energy_share` | Share of `energy_damage` that also hurts armor. | 0 |
| `shield_floor` | How far a shield can be beaten below zero, as a share of its maximum. It must recover that before it holds again. | 0 |
| `disable_below` | Share of armor left at which a ship is disabled. | 0 |
| `tough_disable_below` | Share of armor left at which a ship tagged `tough` is disabled. | 0 |
| `player_can_be_disabled` | The player's ship can be disabled. Otherwise it can only be destroyed. | true |
| `npc_shield_regen` | Multiplies the shield regeneration of AI ships outside the player's group. | 1 |
| `shield_type` | Shield look of ships when neither they, their faction nor an outfit sets one. | glass |
| `own_outlines` | Shots, beams and blasts hit each ship at its shield's outline. Otherwise ships longer than 32 units are hit as a capsule, 0.9 of their length long and 0.44 wide. | false |
| `blast_radius_per_ton` | Radius added to a ship's final blast per ton of its mass, in units. | 0.05 |
| `blast_damage_per_ton` | Damage added to a ship's final blast per ton of its mass. | 0.05 |
| `blast_push` | Push of a ship's final blast, like the `impact` of a weapon. The explosion's `wave` sets its direction. | 500 |
| `blast_fades` | Blasts get weaker toward their edge, down to nothing. Otherwise they are equally strong everywhere, in a square. | true |
| `blast_from` | Mass, in tons, from which a ship's final blast damages and pushes what is near: ships and actors on the layer `ships`, asteroids and cargo. | 100 |
| `blast_reach` | Base radius of a ship's final blast, in units. | 50 |
| `blast_harm` | Base damage of a ship's final blast. | 25 |
| `murk_dims` | How fast fog hides things: the share lost one unit away per percent of `murk`. It grows with the square of the distance: at 0.0000004, a `murk` of 5 hides things 700 units away. | 0.0000004 |
| `repair_chance` | Chance per tick that a disabled ship with the `repair` effect recovers. | 0.002 |
| `armor_pause` | Ticks after being disabled in which the player's armor does not regenerate and `repair` does not work. | 300 |
| `player_death` | How many times longer the player's ship takes to break up, to leave time to eject. | 3 |
| `bomb_ticks` | Ticks from entering a system until a `bomb` or `lethal_bomb` the player carries goes off, less up to 100 at random. | 300 |
| `loop_ticks` | Ticks in one turn of the game loop. Rules with a chance per turn use it. | 1 |
| `whole_turns` | Weapons reload in whole turns of the loop, only one of each kind fires per turn, and beams deal damage once per turn. Otherwise reloads are exact and beams deal damage every tick. | false |
| `mercy` | Pairs of a combat rating and how many times slower the AI fires at a player below it. Empty for never. |  |
| `whole_aim` | AI shots are aimed in whole degrees, rounded down. Otherwise they are aimed exactly. | false |
| `wastes_rounds` | AI ships lose a round every turn in which they pull the trigger while the target is out of range or arc. Otherwise only shots use rounds. | false |
| `quarter` | Half the angle of the front and rear arcs, in degrees. Weapons tagged `blind_front` cannot fire within it. | 45 |
| `blind_from` | Degrees off the bow from which weapons tagged `blind_rear` cannot fire. | 135 |
| `defense_reach` | Multiplies the range at which point defense fires. | 1 |
| `exclusive_wait` | Extra ticks that other weapons wait after one tagged `exclusive`. | 2 |
| `guns_stay` | Ticks that folding guns stay out after the last shot. | 30 |
| `bomb_carry` | Share of the ship's speed that a bomb dropped by the player keeps. | 0.8 |
| `most_shots` | Most shots in flight at once. Further shots are lost, with their ammunition. | 1024 |
| `most_beams` | Most beams at once. Further beams are lost, with their ammunition. | 256 |
| `fuse_share` | Share of a ship's width added to the fuse radius of shots aimed at it. | 0.5 |
| `lock_cone` | Degrees off its nose at which a shot tagged `needs_target_ahead` loses a target within `lock_box`. | 45 |
| `lock_box` | Distance along each axis, in units, within which a shot tagged `needs_target_ahead` can lose its target. | 250 |
| `decoy_box` | Distance along each axis, in units, within which an asteroid can draw off a shot tagged `decoyed_by_rocks`. | 200 |
| `decoy_cone` | Degrees off its nose within which an asteroid can draw off a shot tagged `decoyed_by_rocks`. | 15 |
| `decoy_chance` | Chance per turn that an asteroid draws off a shot tagged `decoyed_by_rocks`. | 0.1 |
| `treason_jammed` | Chance per turn that a jammed shot tagged `may_turn_on_owner` turns on the ship that fired it. | 0.002 |
| `treason_lost` | Chance per turn that a shot tagged `may_turn_on_owner` turns on the ship that fired it when static confuses it or its target has cloaked. | 0.001 |
| `weave_turns` | Turns a shot confused by static flies to one side before it flies to the other. | 90 |
| `mining` | Multiplies the damage that weapons tagged `breaks_rocks` do to asteroids. | 10 |
| `held_mass` | How heavy a ship a tractor beam can hold, as a multiple of its own ship's mass. Toward a heavier one, it pulls its own ship instead. | 1 |
| `pull_from` | Distance along each axis, in units, below which a tractor beam stops pulling and only holds. | 50 |
| `hold_ticks` | Ticks a ship stays held after the tractor beam lets go. | 15 |
| `rocket_keeps` | Share of its speed a rocket keeps each step while it accelerates. Lower is faster. | 0.96 |
| `npc_shot_life` | Multiplies how long AI shots fly. | 1 |
| `homing_delay` | Ticks a missile flies straight before it turns. | 10 |
| `relaxed_speed_bonus` | Multiplies the top speed of the player and escorts, unless strict play is on. | 1 |
| `each_axis` | The player's top speed applies to each axis separately, so diagonal flight is up to 1.4 times as fast, and AI ships only slow down to theirs when hit. Otherwise one top speed holds in every direction. | false |
| `movement` | How ships move. Gates, jumps, gravity, tractor beams and wrecks work the same for all types. | arcade |
| `physics` | How hits, recoil and tractor beams push ships. How hits push asteroids, how missiles turn and how wide shots are to small ships always follow the campaign's rule. | plain |
| `whole_degrees` | The player's ship turns in whole degrees per tick, rounded down. | false |
| `burner_push` | Afterburner thrust, as a multiple of the ship's thrust. The player's is added every turn, an AI ship's replaces its thrust every tick. | 2.5 |
| `burner_cap` | Top speed with an afterburner, as a multiple of the ship's top speed. | 2 |
| `burner_fall` | How fast a ship loses the extra speed of its afterburner after the burn, as a multiple of its thrust per turn. | 1 |
| `burner_keeps` | Share of its speed the player's ship keeps each step while it is faster than its afterburner allows. | 0.99 |
| `brake_keeps` | Share of its speed a ship keeps each step while it brakes and has almost stopped. Lower stops harder. | 0.95 |
| `call_keeps` | Share of its speed a ship keeps each step while it brakes at a destination, on top of `brake_keeps`. | 0.98 |
| `stand_keeps` | Share of its speed a ship keeps each step while it stands still and shoots. | 0.96 |
| `crippled_drift` | Share of its speed a disabled ship keeps each step. | 0.996 |
| `crippled_glide` | Share of its speed the player's disabled ship keeps each step if it is `inertialess`. | 0.996 |
| `arrival_slows` | Speed an AI ship loses each tick after jumping in, in units per tick, until it is down to its top speed. | 2 |
| `held_speed` | Share of its speed and turn rate left to a ship held by a tractor beam. | 0.3 |
| `held_thrust` | Share of its thrust left to a ship held by a tractor beam. | 0.2 |
| `held_tug` | How hard a tractor beam brings a ship to its holder's motion, as a multiple of the thrust of the player's ship per turn. | 0.5 |
| `ion_most` | Largest share of its thrust and turn rate a ship loses to ion charge. | 0.7 |
| `ion_slows` | Speed an ionized ship loses each tick, in units per tick, while it is faster than its charge allows. | 0.025 |
| `gravity_near` | Square of the distance, in hundreds of units, within which gravity grows no stronger. 25 is 500 units. | 25 |
| `wrap_at` | Distance from the system's middle along each axis, in units, beyond which the player reappears on the other side. | 15000 |
| `wrap_by` | How far the player is moved at `wrap_at`, in units, with everything nearby. 0 for endless space. | 0 |
| `most_rocks` | Most asteroids at once, including fragments. Beyond that, asteroids break without leaving pieces. | 64 |
| `rock_speed` | Top speed of an asteroid along each axis, in units per tick. | 2 |
| `piece_speed` | Top speed along each axis of a fragment that breaks off an asteroid, in units per tick. | 1 |
| `jump_fuel` | Fuel used by one jump. | 100 |
| `jump_spin_up` | Time AI ships take to enter a jump, in 1/60 seconds. | 270 |
| `jump_lasts` | Time the player's ship takes to enter a jump, in 1/60 seconds. | 270 |
| `jump_rate` | How fast every ship enters a jump. Higher is faster. | 1 |
| `jump_ramp_divisor` | How gently a ship accelerates into a jump. Higher is gentler. | 2.5 |
| `jump_holds` | How long the jump drive charges before it moves the ship. Higher is later. | 25 |
| `jump_holds_followers` | How long the jump drive of ships that jump with the player charges before it moves them. Higher is later. | 35 |
| `jump_fastest` | Top speed during a jump, in units per tick. | 50 |
| `jump_aligned` | How far off course the player's ship may point for its drive to move it, in degrees. | 30 |
| `jump_stopped` | Speed along each axis, in units per tick, below which the player's ship counts as stopped, so its drive starts. | 2 |
| `jump_arrives` | How far beyond the system's `jump_from` the player arrives, in units. | 350 |
| `jump_brakes` | Share of its speed the player's ship keeps each step while it stops for a jump. | 0.995 |
| `jump_settles` | Share of its speed the player's ship keeps each step while its jump drive runs. | 0.99 |
| `jump_settles_others` | Share of its speed an AI ship keeps each step while its jump drive runs. | 0.85 |
| `jump_tank` | A ship whose own tank, without outfits, holds less than one jump needs cannot jump. | false |
| `jump_lines_up` | Share of the time to enter a jump in which the player's ship must turn onto its course. If its class makes it need longer, the drive waits. 0 never waits. | 0.6 |
| `cloak_fades` | Share of the fade a cloak completes each tick. `quick_fade` doubles it. | 0.025 |
| `cloak_slips` | Share of the fade that an interrupted cloak loses each tick. | 0.05 |
| `cloak_hides` | How far a cloaking ship must have faded to be hidden, 0 to 1. | 0.5 |
| `cloak_shows` | How far faded a reappearing ship may still be when it is seen again, 0 to 1. | 0.25 |
| `cloak_needs_fuel` | Cloaks need fuel in the tank even if they use none, and never end for lack of shield. Otherwise a cloak ends when what it uses runs out. | false |
| `pod_ticks` | Ticks the player's escape pod flies before it is found. | 240 |
| `pods_every` | Pause between two escape pods, as a share of the ship's breakup time divided among its pods. | 0.4 |
| `pods_least` | Shortest pause between two escape pods, in ticks. | 6 |
| `eject_when_whole` | The player can eject from a ship that is neither disabled nor breaking up. | true |
| `lifeboat_least` | Least shield, armor and fuel of a fighter the player escapes in, in percent. | 50 |
| `lifeboat_most` | Most shield, armor and fuel of a fighter the player escapes in, in percent. | 80 |
| `gate_opens` | Ticks a gate takes to open for an AI ship. For the player it is always open. | 80 |
| `gate_dive` | Ticks a ship takes from an open gate's front to its mouth. | 22 |
| `gate_dive_length` | Extra ticks for `gate_dive` per unit of the ship's length. | 0.1 |
| `gate_pace` | Speed of ships through a gate, in units per tick. 0 for instant gates. | 7 |
| `gate_rests` | Ticks the player sees the gate after entering and before leaving. | 8 |
| `world_edge` | Distance from the system's middle to its edge, in units. Ships beyond it are turned back, at most 256 units past it. The player's `directional` ship is only stopped there. 0 for no edge. | 0 |
| `min_turn` | Lowest turn rate of any ship, in degrees per tick, before its class changes it. | 0 |
| `turn_weight` | Seconds a ship of 1,000 tons takes to reach its full turn rate, and to stop turning. Lighter ships take less, heavier ones more; `turn_time` overrides it. 0 for instant turns. | 0.3 |
| `class_turning` | The `turning` of a class applies to its ships. | true |
| `built_scale` | Multiplies the size of stations and gates. | 1 |
| `hull_to_hull` | Distances for range and AI count from hull to hull, a turret's range from its slot, and small ships fly around large ones. Otherwise distances count from middle to middle and ships fly over each other. | false |
| `stray_weight` | Annoyance a pilot gains from a stray hit by the player, per tick of the weapon's reload. | 2 |
| `stray_fades` | Annoyance a pilot loses each tick. | 0.5 |
| `stray_patience` | Annoyance above which the next stray hit turns a pilot on the player. | 50 |
| `stray_chance` | Chance that a stray hit above `stray_patience` turns a pilot on the player, if its faction's `shoot_penalty` is 0. For others it always does. | 0.25 |
| `keep_angle` | A pilot hit by someone else keeps its target if its ship points this close to where it wants, in degrees. | 45 |
| `keep_distance` | A pilot hit by someone else switches in any case if its target is this many times farther away than the attacker. | 2 |
| `keep_ticks` | Ticks after choosing a target in which a pilot never switches. 0 for none. | 60 |
| `hit_pause` | Most ticks a waiting or coasting pilot takes to react to a hit. | 20 |
| `fighter_cover` | Distance from the player, in units, within which the player's fighters cannot draw an attacker off. | 300 |
| `garrison_reach` | A port's defenders only answer attackers nearer than this share of their way home. | 0.7 |
| `brave_range` | Distance, in units, within which a brave trader fights an attacker. It flees from one farther away. | 1250 |
| `boarding_calm` | How close to its prize a boarder stops, slides over and ignores all shots but the player's: this many units for each degree per tick that its turn rate is below 10. | 30 |
| `boarding_pace` | Speed at which a boarder slides over to its prize, in units per tick. | 1 |
| `mining_calm` | How close to its asteroid a miner drifts along and shoots: this many units for each degree per tick that its turn rate is below 10. | 15 |
| `missile_noticed` | Ticks a homing shot of the player's flies before its target turns on the player. | 20 |
| `crowded_victim` | AI ships look for another target once attackers have this many times its strength. 0 for never. | 2 |
| `losers_below` | Share of shield below which outmatched pilots flee, if their faction `retreats`. | 0.5 |
| `cowards_below` | Share of shield below which moderately brave pilots flee at any odds. | 0.15 |
| `help_counts` | Multiplies the `max_odds` of a pilot while help is on its way. | 2 |
| `calls_from` | Share of the help fleet's `max_odds` at which a fight calls it in. | 0.5 |
| `chased_within` | Distance, in units, within which a fleeing ship turns away from its chaser. Beyond it, the ship heads for where it can jump. | 250 |
| `newcomers_after` | Average ticks between two attempts to bring in a ship, while a system has fewer than its `average_ships`. | 150 |
| `fleets_among` | Percent of attempts to bring in a ship that look for a roaming fleet. The rest pick from the system's `traffic`. | 15 |
| `ship_limit` | Number of ships in a system, with the player's, at which no more arrive, except for missions. | 64 |
| `scan_range` | Distance along each axis, in units, from which an interceptor scans a ship. | 100 |
| `pilots_lead` | AI ships aim fixed guns ahead of moving targets at any distance. Otherwise only when close. | true |
| `stand_off` | Share of its longest weapon range at which a ship tagged `keeps_distance` stops. | 0.85 |
| `missile_reach` | Share of a missile's range that counts for `stand_off`. | 0.85 |
| `rocket_reach` | Share of a rocket's range that counts for `stand_off`. | 0.5 |
| `carrier_reach` | Range that fighters aboard count as for `stand_off`, in units. 0 to ignore them. | 1000 |
| `always_defended` | Point defense of AI ships always fires, like the player's. Otherwise only while they fight. | true |
| `rocket_berth` | The AI fires no rocket at a ship nearer than this many times its fuse radius along each axis. | 2.5 |
| `reach_margin` | Distance beyond a weapon's range at which the AI still fires it, in units. | 0 |
| `overkill` | The AI stops sending missiles at a ship once those on their way would do this many times the damage it can take. | 1.05 |
| `agile_turn` | Turn rate, in degrees per tick, from which a ship is too agile for missiles slower than `tracking_turn`. | 4 |
| `tracking_turn` | Turn rate a missile must exceed to be fired at an agile ship, in degrees per tick. | 2 |
| `close_fight` | Distance along each axis, in units, within which pilots stop approaching and circle or back off. | 150 |
| `dodge_within` | Distance, in units, within which a light warship may dodge a head-on enemy. | 120 |
| `dodge_mass` | Mass, in tons, from which a warship never dodges. | 200 |
| `dodge_angle` | Two ships are head-on when each points at the other within this many degrees. | 30 |
| `dodge_rating` | Combat rating of the player from which AI ships start to dodge. | 0 |
| `dodge_rating_span` | How far above `dodge_rating` the player's rating must be for all AI ships to dodge. | 1 |
| `dodge_turn` | Degrees a pilot turns away to dodge. | 135 |
| `burner_beyond` | Distance along each axis, in units, beyond which a pilot approaches with its afterburner. | 80 |
| `burner_ends` | Chance per tick that an AI ship stops using its afterburner. | 0.02 |
| `slides` | `space_6dof`: share of a fight that a pilot who can dodge spends sliding to a side, up or down. | 0.6 |
| `slide_time` | `space_6dof`: ticks it holds a slide at full speed, from half to one and a half times as long. | 60 |
| `breaks_after` | `space_6dof`: ticks close to an enemy without facing it after which a pilot breaks off and comes in again. | 90 |
| `chase_mass` | Mass, in tons, from which a pilot does not chase targets it cannot catch, but stands and shoots. | 100 |
| `defend_within` | Distance, in units, from the ship it defends within which a follower attacks an enemy. | 550 |
| `defend_until` | Distance, in units, from the ship it defends at which a follower breaks off an attack. | 650 |
| `guard_close` | Distance, in units, within which an enemy shooting at a leader keeps the leader's fighters close. | 400 |
| `hurt_below` | Share of shield below which a leader calls everyone back to defend it. | 0.33 |
| `worn_below` | Share of shield below which a leader calls its fighters and warships back to defend it. | 0.66 |
| `bold_below` | Odds against it, 0 to 1, below which a leader sends its warships to attack too. | 0.5 |
| `escorts_spare_disabled` | The player's escorts stop attacking a ship once it is disabled. Otherwise they destroy it. | true |
| `escorts_fire_holding` | Escorts ordered to hold position fire their turrets. Otherwise they do not shoot. | true |
| `orphans_rejoin` | Fighters whose carrier is lost join its leader, which can be the player. Otherwise the heaviest one leads the rest. | true |
| `foresees_attack` | Ships that would attack the player on sight show as hostile. Otherwise only those already attacking the player or an escort do. | true |
| `board_speed` | Highest speed between two ships at which one can board the other, along each axis, in units per tick. | 0.5 |
| `board_angle` | How far off the other ship's axis a ship can point to board it, in degrees. | 30 |
| `loot_hold` | Least share of its hold that a ship with cargo has filled. | 0.5 |
| `fleets_carry` | The fleet tag `traders_carry_cargo` works. Otherwise it does nothing. | true |
| `cripples_drop_out` | A disabled escort leaves the player's fleet, a freighter with its share of the cargo, until it is repaired or the player boards it. Otherwise it stays, and boarding only plunders it. | false |
| `rating_from_crew` | Combat rating grows by the victim's crew. Otherwise by a fifth of its `strength`. | false |
| `landing_speed` | Highest speed at which a ship can land, along each axis, in units per tick. | 0.75 |
| `escape_pod_ship` | Ship the player flies after ejecting. | none |
| `scoops_stack` | All fuel scoops add up. Otherwise only one of each kind counts. | true |
| `exhaust` | Exhaust of ships when neither they nor their faction set one. Without it, creatures show none, inertialess ships `wash` and all others `flame`. | none |
| `explosion` | Final explosion of ships when neither they, their class nor their faction set one. Without it, `fire`. | none |
| `weapon_models` | Folder with the models of weapons that have none of their own, such as models/weapons. It holds `arms.glb`, with parts named by family and size such as `turret_rail_l`, and `arms_people.glb` for the styles in `make`. Empty for plain blocks. |  |
| `rock_models` | Folder with the models of asteroids that have none of their own, one file per `made_of`, such as `ice.glb`. Empty for plain spheres. |  |
| `choose_guns` | The player can fire one kind of primary weapon alone. Otherwise all of them fire together. | true |

`damage` types, such as `"damage": { "type": "shield_and_armor" }`:

| Type | What it does | Fields |
|---|---|---|
| `shield_and_armor` | `energy_damage` wears down the shield, `mass_damage` the armor behind it. The default. | none |

`movement` types, such as `"movement": { "type": "arcade" }`:

| Type | What it does | Fields |
|---|---|---|
| `arcade` | Turns, thrusts along its nose up to its top speed, and drifts in between. The default. | none |
| `drift` | Newtonian. Speed stays until the ship thrusts the other way. AI ships still keep to their top speed, or to their leader's. | `max_speed`: number, between 0 and 30000, Fastest it can go (units per second). 0 for no limit. Default 0. |
| `directional` | Twin-stick. Moves where the stick points and faces the pointer or right stick, else its target, else the way it goes. The player's ship stops when the stick is released, AI ships glide on. Its engines work against pushes and gravity. | `grip`: number, between 0.1 and 100, How fast it changes its motion, as a multiple of its thrust. Held by a tractor beam, it has only its thrust. Default 4. |
| `space_6dof` | Full 3D flight with pitch, yaw, roll and strafe. | `roll`: number, between 0 and 10, Roll rate, as a multiple of the turn rate. Default 1.6.<br>`slide`: number, between 0 and 2, Share of its thrust and top speed available sideways, up and backward. Default 0.5.<br>`grip`: number, between 0 and 100, How fast it loses sideways motion, as a multiple of its thrust. With 0, or its engines off, it drifts on. Default 1.<br>`level`: number, between 0 and 10, How fast it levels itself when nobody rolls it, as a multiple of the turn rate. 0 for never. Default 0.<br>`climbs`: number, between 0 and 90, Steepest angle its nose can point up or down (degrees). 0 keeps it on the plane. Default 90. |
| `godot_rigid` | A Godot rigid body. Such ships bounce off each other and roll, where `collisions/` makes them solid. | `bounce`: number, between 0 and 1, Share of the impact speed with which it parts from another body. The values of both add up, to 1 at most. Default 0.3.<br>`friction`: number, between 0 and 1, Friction against other bodies. The lower value of the two counts. Default 0.5.<br>`tumbles`: true or false, It can turn around any axis. Otherwise it only turns on the plane. Default false.<br>`max_speed`: number, between 0 and 30000, Fastest it can go (units per second). 0 for no limit. Default 0. |

- `space_6dof`: Shots and beams hit the model itself, simplified by at most 4 units. Ships with another movement stay at height 0 and are hit as their outline.
- `space_6dof`: Gates, landing places, cargo, asteroids and gravity are at height 0. To land, enter a gate or pick up cargo, a ship must be as close in height as it must be from above. It can jump from any height.
- `space_6dof`: Ships level out in gates and jumps, and arrive at height 0. A ship steered only by headings returns to height 0, or to the height of its leader or destination.
- `space_6dof`: Turrets on the deck aim up to 88 degrees up and 10 down, turrets on the belly the reverse, turrets on the sides 85 both ways, and so do those of a `body` in a level. Fixed guns fire along the nose.
- `space_6dof`: Shots with a `movement` of their own stay at the height they were fired from.
- `space_6dof`: AI ships choose targets by distance on the plane. Radar and map show the view from above.
- `godot_rigid`: Two such ships bounce by their own `bounce` and `friction`. The entry in `collisions/` still sets the damage, but not `keeps`.
- `godot_rigid`: With a `turn_rate` of 0 a ship keeps spinning after a hit. Without `top_speed` and `thrust` it keeps moving as it was pushed.
- `godot_rigid`: The shape is the ship's outline, or a capsule without one. Bodies in your own Godot scenes never touch it.
- `godot_rigid`: This is the slowest type: a step takes about a third longer than with `drift`.
- `godot_rigid`: In fast headless runs Godot may print once that the Jolt job system exceeded its maximum number of jobs. It is harmless.

`physics` types, such as `"physics": { "type": "plain" }`:

| Type | What it does | Fields |
|---|---|---|
| `plain` | The engine's own. The default. | none |

## Updating this page

This page is generated. After changing a field, run:

```bash
godot --headless --path . -s addons/fulcrum/campaign/run_check.gd -- --game res://games/<your game> --export-schema
```
