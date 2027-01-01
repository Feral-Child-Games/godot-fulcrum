# Extending Fulcrum

Add your own damage, movement, AI, data and drawing without changing Fulcrum. New behavior is a script in your game's folder, registered under a name that data files can use.

## Register a type

Name a data script in `game.json`:

```json
{
	"name": "Skirmish",
	"first_screen": "res://addons/fulcrum/app/main.tscn",
	"mode": "skirmish.gd",
	"data": "data.gd"
}
```

Fulcrum calls `say()` in `data.gd` before it loads a campaign. Register your types there:

```gdscript
extends Object


static func say() -> void:
	FcRuleTypes.add(&"damage", &"hull_only", HullOnly, "One health pool, no shield.", [
		FcField.number("scale", "Multiplies all damage taken.", 0.1, 10.0),
	])
	FcRuleTypes.add(&"movement", &"dragged", Dragged, "Arcade flight that slows down by itself.", [
		FcField.number("drag", "Share of speed lost each step.", 0.0, 1.0),
	])
	FcRuleTypes.add(&"pilot", &"spinner", Spinner, "Turns on the spot and fires.")
```

Each field sets the variable of the same name in your script. The validator checks it like any built-in field.

After adding a script with a `class_name`, import the project once, or open it in the editor:

```bash
godot --headless --path . --import
```

## Damage

```gdscript
class_name HullOnly
extends FcDamage

var scale := 1.0


## Applies one hit. Returns true if it reached the armor.
func take(target: FcActor, hit: FcImpact) -> bool:
	target.armor -= (hit.mass + hit.energy) * scale
	return true


## What one hit would do. Pilots use it to choose weapons.
func harm(weapon: FcWeaponRecord, _target: FcActor) -> float:
	return (weapon.mass_damage + weapon.energy_damage) * scale
```

Use it on a ship or a class: `"rules": { "damage": { "type": "hull_only", "scale": 1.5 } }`.

## Movement

Extend `FcFlight` to change how ships steer, thrust or slow down:

```gdscript
class_name Dragged
extends FcFlight

var drag := 0.02


func cap_speed(rules: FcCampaignRules, ship: FcLiveShip) -> void:
	super(rules, ship)
	ship.velocity *= 1.0 - drag
```

Use it with `"rules": { "movement": { "type": "dragged", "drag": 0.05 } }`. For movement that does not resemble flight, extend `FcMovement`.

## Pilots

An actor's pilot fills in its intent 30 times a second:

```gdscript
class_name Spinner
extends FcActorPilot


func think(one: FcActor, _situation: FcSituation) -> void:
	one.intent.turn = FcIntent.Turn.RIGHT
	one.intent.fire_primary = true
```

Use it with `"pilot": { "type": "spinner" }`. All actors of a type share one pilot object, so store per-actor state in `one.brain`.

## Your own data

To add a field to an existing kind of entry, use your `data` script:

```gdscript
static func say() -> void:
	FcKindTables.of(FcRecord.SHIP).add_fields(ship_fields)


static func ship_fields() -> Array[FcField]:
	return [FcField.whole("bounty", "Score for destroying this ship.", 0, 100000)]
```

Ship files can now hold `"bounty": 50`. Read it with `ship.record.extra.get(&"bounty", 0)`.

You can also add a new kind with its own folder:

```gdscript
class_name Wave
extends FcRecord

var fleet: StringName
var delay := 5.0


static func fields() -> Array[FcField]:
	return [
		FcField.ref("fleet", "Fleet that arrives.", FcRecord.FLEET).need(),
		FcField.number("delay", "Time before it arrives.", 0, 600),
	]
```

Register it in `say()`:

```gdscript
FcKindTables.register(FcRecordKind.new(&"wave", "waves", "wave", Wave, Wave.fields,
		FcRecordKind.Named.UNSEEN, "A wave of enemies."))
```

`campaign.all(&"wave")` lists the entries in `waves/`. Your mode spawns each one when it is due, see [Waves](gameplay.md#waves). `like`, plug-ins and the validator work with them as with any other kind.

## Drawing in the scene

A guest layer is a `Node3D` that the view updates every frame:

```gdscript
class_name RangeRing
extends FcGuestLayer

var ring := MeshInstance3D.new()


func _init() -> void:
	ring.mesh = TorusMesh.new()
	ring.mesh.inner_radius = 148.0
	ring.mesh.outer_radius = 150.0
	add_child(ring)


func sync(world: FcWorldState, _blend: float) -> void:
	var player := world.player_ship()
	ring.visible = player != null
	if player:
		ring.position = FcStage.at(player.position)
```

Add it with `view.add_guest(RangeRing.new())`. Strong colors look paler in the scene than in the HUD, because the scene is tone-mapped. To draw some actors yourself, for example a swarm in one `MultiMesh`, return `true` for them from `draws_actor()`. To replace their explosions as well, return `true` from `ends_actor()`.

## Modules

A module runs code inside the simulation step. Modules you do not enable cost nothing.

`games/skirmish/modules/kill_count/module.gd`

```gdscript
class_name KillCount
extends FcSimModule

var kills := 0


static func create_sim_module() -> FcSimModule:
	return KillCount.new()


func module_name() -> StringName:
	return &"kill_count"


func post_step(sim: FcSimApi) -> void:
	for event in sim.world.events:
		if event.kind == FcSimEvent.Kind.SHIP_DESTROYED:
			kills += 1
```

Enable it with `"modules": ["kill_count"]` in `game.json`. Fulcrum looks in your game's `modules/` first, then in `addons/fulcrum/modules/`. To read it from your mode:

```gdscript
var counter := sim.get_module(&"kill_count") as KillCount
```

| Hook | Runs |
|---|---|
| `on_attach` | When the simulation starts |
| `on_enter_system` | When a visit to a system begins |
| `on_spawn_actor`, `on_remove_actor`, `on_refit_actor` | When an actor appears, leaves or changes equipment |
| `on_cross_over` | When the player crosses the edge of the map and reappears on the other side |
| `begin_step`, `pre_step`, `post_move`, `post_step` | In every [step](concepts.md#one-step) |
| `on_clear` | When the player leaves a system, or the simulation is freed |

A module can also register types and data: put the calls in a static `register_data()` in `module.gd`.

Use `sim.world.random` for random numbers, never `randf()`. Otherwise the same seed gives a different fight.

Do not store the `sim` a hook receives. It would never be freed.
