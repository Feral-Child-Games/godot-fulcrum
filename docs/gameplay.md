# Gameplay

How to set up movement, cameras, weapons, factions, AI and possession. Most of it is data: the JSON snippets go in the campaign folder named above each one. See [Data and mods](data.md) for the format.

## Movement

A class sets how its ships move. A ship names its class with `"class": "fighter"`.

`classes/fighter.json`

```json
{
	"name": "Fighter",
	"rank": 1,
	"rules": { "movement": { "type": "space_6dof", "roll": 2.0, "slide": 0.65 } }
}
```

| Type | Feel | Settings |
|---|---|---|
| `arcade` | Turns, thrusts and drifts, up to a top speed. The default. | |
| `drift` | Newtonian, in the plane. The ship keeps its speed until it thrusts the other way. For the same in 3D, use `space_6dof` with `"grip": 0`. | `max_speed` |
| `directional` | Twin-stick. Moves in the direction passed to `intent.go()`. | `grip` |
| `space_6dof` | Full 3D flight with pitch, yaw, roll and strafe. | `roll`, `slide`, `grip`, `level`, `climbs` |
| `godot_rigid` | Moved by Godot's physics as a rigid body. | `bounce`, `friction`, `tumbles`, `max_speed` |
| `body` | For `actors/` only. A body in your level, moved by its own script. See [Characters and vehicles](ground.md). | |

A ship can override its class with its own `rules`. Weapons can set a `movement` for their shots.

For twin-stick controls, move a `directional` ship with the keys and aim it with the mouse:

```gdscript
var way := view.camera.to_world(mouse) - player.position     # mouse: position of the last InputEventMouseMotion
var drift := player.velocity * way.length() / player.banks[0].weapon.speed
player.intent.go(stick)             # a Vector2, with y pointing down
player.intent.turn = FcIntent.Turn.HEADING
player.intent.heading = FcFlight.bearing(way - drift)
```

Shots keep the speed of the ship that fires them. Without `drift`, they miss while the ship moves sideways.

## Camera

Outside of 3D flight, the camera looks down on whatever the player controls.

```gdscript
view.follow = station.id            # follow another actor
view.follow = FcWorldView.NOBODY    # follow the player again
view.zoom = 4.0                     # closer; the default is 3.2
view.take_zoom()                    # back to the player's usual zoom for this ship
```

`"zoom": [2.5, 1.4, 1.0]` in a ship or class sets the closest, default and farthest zoom.

## Flying in 3D

With a `space_6dof` ship, use the ready-made 3D controls and a chase camera:

```gdscript
var helm := FcSpaceHelm.new()
var pointer := Vector2.ZERO


func enter(the_main: Node) -> void:
	# ... as in Getting started, then:
	FcBindings.add(FcSpaceHelm.TABLE)
	view.use_camera(FcChaseCamera.new())


func step() -> void:
	var player := sim.world.player_ship()
	if player:
		helm.fill(player, pointer)
	sim.step()
	view.take_events()


func _unhandled_input(event: InputEvent) -> void:
	helm.hear(event)
	if event is InputEventMouseMotion:
		var size := get_viewport().get_visible_rect().size
		pointer = (event.position - size / 2.0) / (size.y / 2.0)
```

The mouse steers, W and S change the speed, and Q and E roll. The left mouse button and Ctrl fire.

For a cockpit or any other camera, extend `FcSpaceCamera`. `games/battle_3d/` has two examples.

## Weapons

`guidance` decides how a weapon aims and flies:

| Guidance | Behavior |
|---|---|
| `gun`, `rocket` | Fires straight ahead. Rockets speed up. |
| `front_arc`, `rear_arc` | Leads the target within 45 degrees. |
| `turret` | Leads the target in any direction. |
| `homing` | Chases the target. |
| `fixed_beam`, `turret_beam` | A beam, ahead or at the target. |
| `point_defense`, `point_defense_beam` | Automatically shoots down missiles, and ships tagged `point_defense_target`. |
| `bay` | Launches ships. |
| `bomb` | Is dropped without guidance. |

A homing missile with splash damage:

```json
{
	"name": "Missile",
	"guidance": "homing",
	"reload": 2,
	"speed": 260,
	"turn_rate": 120,
	"life": 5,
	"mass_damage": 60,
	"energy_damage": 30,
	"blast_radius": 40,
	"ammo": "rounds"
}
```

To mount it on a ship with eight rounds, add `"mounts": [{ "weapon": "missile", "count": 1, "rounds": 8 }]`. Weapons fire from the ship's `slots`, or from empties in its model named `gun_1`, `turret_1` or `missile_1`.

`intent.fire_primary` fires all weapons except those tagged `secondary`. To let the player choose one, name it. The rounds left are in `banks`:

```gdscript
player.intent.primary_weapon = &"missile"      # &"" for all of them
for bank in player.banks:
	print(bank.weapon.name, " ", bank.rounds)
```

## Damage

`energy_damage` wears down the shield, `mass_damage` the armor behind it. To replace that model, see [Extending Fulcrum](extending.md#damage).

A ship is destroyed when its armor reaches 0. To disable ships before that, so that they can be boarded, add `"rules": { "disable_below": 0.25 }` to `campaign.json`, a class or a ship. The number is a share of their armor.

## Collisions

By default, ships pass over each other. To make them collide, add a file to `collisions/`:

```json
{
	"name": "Solid hulls",
	"between": ["ships", "ships"],
	"response": { "type": "bounce", "keeps": 0.5, "harm_first": 10, "harm_second": 10 }
}
```

## Factions

`classes` names the groups a faction belongs to. `allies` and `enemies` name the groups it helps and attacks. You choose the names; they are not ship classes:

```json
{ "name": "Navy", "classes": ["navy"], "allies": ["traders"], "enemies": ["pirates"] }
```

These settings change who attacks whom:

| Set | On | Effect |
|---|---|---|
| tag `always_attacks_player` | faction | Attacks the player first |
| tag `never_attacks_player` | faction | Never attacks the player. The player's shots pass through its ships; beams and blasts still hit them |
| tag `xenophobic` | faction | Attacks everyone except its allies. Its pilots do not join each other's fights |
| `max_odds` | faction | The strongest enemy its pilots attack, in percent of their own strength |
| `least_rank`, `most_rank` | weapon | Prefers targets within this range of class ranks, for example so that bombers attack stations |

## Ship AI

A ship's `ai` sets how it behaves:

| `ai` | Behavior |
|---|---|
| `warship` | Attacks the nearest enemy that is not too strong for it, or joins an ally's fight |
| `interceptor` | Patrols, scans ships and chases enemies |
| `brave_trader` | Trades, and fights back |
| `timid_trader` | Trades, and flees when attacked |

A faction's `skill` sets how well its pilots fly.

To give the player wingmen (`escorts` in code and data), add them to the host before you create the simulation:

```gdscript
var host := FcSimpleSimHost.new(&"fighter")
var wing := FcEscortState.new()
wing.ship = &"fighter"
wing.name = "Wing 1"
wing.order = &"defend"
host.escorts.append(wing)
```

## Squad orders

To give wingmen orders during the fight, add `"modules": ["squad_orders"]` to `game.json`, and a key to `KEYS`:

```gdscript
["attack", "Squad attack", "Squad", "flight", "press", "1", "", "x"],
```

```gdscript
func _unhandled_input(event: InputEvent) -> void:
	# ... as before, then:
	if FcBindings.starts(&"attack", event):
		order(&"attack")


func order(what: StringName) -> void:
	var player := sim.world.player_ship()
	var squad := sim.get_module(&"squad_orders") as FcSquadOrdersModule
	if player:
		var foes := sim.world.ships.values().filter(func(ship: FcShipState) -> bool: return ship.faction == &"raiders")
		var nearest := FcBehaviours.nearest(player, foes)
		squad.issue(sim, player.id, what, nearest.id if nearest else -1)
```

| Order | The wingmen |
|---|---|
| `attack` | Attack the target, then whatever the player's ship targets with `intent.target` |
| `defend` | Stay close, and attack enemies that come near |
| `formation` | Stay in formation. Only their turrets fire |
| `hold` | Stop and stay there |

An order lasts until the next one. Any ship can lead a squad: pass its id, and set `leader` of the others to it.

## Waves

A system's `traffic` spawns ships automatically. To spawn one yourself:

```gdscript
var raider := sim.spawn(&"raider", &"raiders", Vector2(0, -1200), 180.0)
```

The first name is the ship and the second is the faction it fights for, followed by position and heading. In 3D, set its position and orientation with `raider.space.stand(raider, Vector3(0, 60, -1200), Basis(Vector3.UP, PI))`.

Entries in `fleets/` arrive at times that the simulation picks. For a wave when you want it, call `spawn()` for each ship. Soldiers and vehicles [join by being added to the level](ground.md#waves).

To repair a ship, for example when it picks something up, set its `armor` and `shield`, up to `max_armor` and `max_shield`.

## Turrets and other actors

Everything that fights but is not a ship goes in `actors/`:

```json
{
	"name": "Turret",
	"movement": { "type": "still" },
	"pilot": { "type": "sentry" },
	"turn_rate": 90,
	"mass": 300,
	"play_size": 48,
	"shield": 200,
	"armor": 200,
	"mounts": [{ "weapon": "pulse_gun", "count": 1 }]
}
```

Place it in a system:

```json
"actors": [{ "actor": "turret", "at": [0, -300], "facing": 180, "faction": "raiders" }]
```

Or spawn it in code:

```gdscript
var turret := sim.spawn_actor(&"turret", &"raiders", Vector2(0, -300), 180.0)
```

A base or station to defend is also an actor. Entries in `stellars/` are places to land on, and ordinary weapons do not damage them.

## Gates and wormholes

A gate takes ships to another system. Each end is an entry in `stellars/` that names the other:

`stellars/arena_gate.json`

```json
{ "name": "Arena gate", "gate": "hypergate", "gate_links": ["belt_gate"], "position": [0, -500], "play_size": 160 }
```

`stellars/belt_gate.json`

```json
{ "name": "Belt gate", "gate": "hypergate", "gate_links": ["arena_gate"], "position": [0, 0], "play_size": 160 }
```

`systems/belt.json`

```json
{
	"name": "Belt",
	"map_position": [60, 0],
	"stellars": ["belt_gate"],
	"traffic": [{ "fleet": "raiders", "weight": 1 }],
	"average_ships": 1
}
```

Also add `"stellars": ["arena_gate"]` to `systems/arena.json`. AI ships now arrive and leave through the gates. For the player, add a key to `KEYS` and send the ship through when it is close:

```gdscript
["gate", "Use gate", "Ship", "flight", "hold", "G", "", "b"],
```

```gdscript
func step() -> void:
	# ... as before, but between sim.step() and view.take_events():
	if player and held.get(&"gate", false):
		for body in sim.stellars:
			if body.record.gate != FcStellarRecord.Gate.NONE and body.nearest_spot(player.position).holds(player.position):
				sim.go_through(body.record.id)
	for event in sim.world.events:
		if event.kind == FcSimEvent.Kind.GATE_PASSED:
			arrive(event.record)
			return


func arrive(from: StringName) -> void:
	var campaign := sim.world.campaign
	var to := (campaign.find(FcRecord.STELLAR, from) as FcStellarRecord).gate_links[0]
	for system: FcSystemRecord in campaign.all(FcRecord.SYSTEM):
		if to in system.stellars:
			sim.enter_system(system.id, FcSimulation.Arrival.GATE, to)
	view.show(sim.world)
```

- With several `gate_links`, let the player choose.
- `"gate": "wormhole"` draws a black hole. AI ships leave it at a random link.
- Wingmen come along if their ship has at least 100 `fuel`, the amount for a jump. Others stay behind for good.
- The factions' tags `prefers_gates`, `prefers_wormholes` and `avoids_gates` choose how their ships travel. The rules that start with `gate_` set the timing.
- To use a model of your own, mark the middle of the opening with an empty named `mouth`, with +Z the way ships come out and the radius in its extras: `{ "radius": 2 }`.

## Possession

```gdscript
sim.drive(turret.id)            # the player now controls the turret
sim.drive(target_id)            # or any ship, wingman or enemy
sim.drive(sim.own_ship().id)    # back to the player's own ship
```

Write the input to `sim.world.player_actor().intent`, the actor the player controls. `player_ship()` is null if that actor is not a ship. Wingmen and the player's own ship follow that actor. An actor the player leaves returns to AI control.

An actor keeps its weapons and faction when the player takes control, so its shots pass through others of its faction. To let them hit, set its `faction` to `&""` while the player controls it. Fuel, outfits and cargo stay with the player's own ship. Only that ship can jump, land, use gates or eject.

When the player's actor is destroyed, `player_actor()` is null and the simulation stops: `sim.is_waiting` is true and `step()` does nothing. Give the player another actor, or continue without one:

```gdscript
sim.drive(sim.spawn(&"fighter", &"", Vector2.ZERO, 0.0).id)     # a new ship

sim.world.player = -1                                           # or no player
sim.is_waiting = false
```

`drive()` returns `false` for anything disabled, breaking up, jumping or inside a gate. The player's own ship can be entered while disabled.

## Timed boosts

Add `"modules": ["timed_modifiers"]` to `game.json`:

```gdscript
var boosts := sim.get_module(&"timed_modifiers") as FcTimedModifiersModule
boosts.apply(sim, ship.id, &"overdrive", &"top_speed", 1.5, 300)    # 1.5 times for 300 steps
```

It changes `top_speed`, `thrust`, `turn_rate`, `max_shield`, `max_armor`, `shield_regen` and `armor_regen`.
