# Characters and vehicles

Add an `FcActorBody` node to a `CharacterBody3D`, `VehicleBody3D` or `RigidBody3D` to give it weapons, armor, a faction and AI, and to let the player take control of it. Your own script moves the body, and Godot handles its collisions.

This page builds a level with two tanks that fight around a wall. For a larger example, with a soldier who gets in and out of a tank, see `games/outpost/`.

## 1. The level

Build `games/tanks/level.tscn` in the editor. One unit is one metre.

```
Level          Node3D
  Sun, Sky     DirectionalLight3D, WorldEnvironment
  Ground       NavigationRegion3D, agent radius 2.5; bake it when the floor and the wall are in
    Floor      StaticBody3D, 80 x 1 x 80
    Wall       StaticBody3D, 20 x 4 x 2, in the middle
  Tank         CharacterBody3D at (0, 0, 25), with tank.gd
    Shape      CollisionShape3D, a box of 3 x 2 x 6 standing on the floor
    Mesh       MeshInstance3D, the same
    Way        NavigationAgent3D
    Actor      FcActorBody in the middle of the box, front to -Z: Entry "tank", Faction "guards"
  Raider       the same at (0, 0, -25): Entry "raider", Faction "raiders"
```

## 2. The data

Create these files in `games/tanks/`, as in [Getting started](getting-started.md):

| File | Content |
|---|---|
| `game.json` | `{ "name": "Tanks", "first_screen": "res://addons/fulcrum/app/main.tscn", "mode": "tanks.gd" }` |
| `campaign/campaign.json` | `{ "format": 1, "id": "tanks", "name": "Tanks", "version": "1.0.0", "kind": "campaign" }` |
| `campaign/systems/field.json` | `{ "name": "Field", "map_position": [0, 0] }` |
| `campaign/factions/guards.json` | `{ "name": "Guards" }` |
| `campaign/factions/raiders.json` | `{ "name": "Raiders", "tags": ["always_attacks_player"] }` |
| `campaign/weapons/cannon.json` | `{ "name": "Cannon", "guidance": "turret", "reload": 1.5, "speed": 80, "life": 0.5, "mass_damage": 40 }` |
| `campaign/actors/raider.json` | `{ "like": "tank", "name": "Raider", "pilot": { "type": "hunter" }, "armor": 100 }` |

`campaign/actors/tank.json`

```json
{
	"name": "Tank",
	"movement": { "type": "body" },
	"play_size": 6,
	"mass": 40,
	"armor": 200,
	"mounts": [{ "weapon": "cannon", "count": 1 }],
	"slots": [{ "kind": "turret", "at": [0, 0, 1], "muzzles": [[0, 3, 0]] }]
}
```

## 3. The body

`tank.gd` moves the body according to the actor's `intent`, whether it comes from the player or the AI. The player sets a direction, `intent.way`. The `hunter` AI sets a destination, `intent.station_at`; `intent.station` is -1 when there is none.

```gdscript
extends CharacterBody3D

@onready var actor: FcActorBody = $Actor
@onready var way: NavigationAgent3D = $Way


func _ready() -> void:
	actor.destroyed.connect(func(_event: FcSimEvent) -> void: queue_free())


func _physics_process(delta: float) -> void:
	var to := Vector3(actor.intent.way.x, 0, actor.intent.way.y)
	if actor.intent.station >= 0:
		way.target_position = Vector3(actor.intent.station_at.x, 0, actor.intent.station_at.y)
		to = global_position.direction_to(way.get_next_path_position())
	if to:
		rotation.y = rotate_toward(rotation.y, atan2(-to.x, -to.z), 2.0 * delta)
	velocity = Vector3(to.x * 8.0, velocity.y, to.z * 8.0) + get_gravity() * delta
	move_and_slide()
```

## 4. The mode

`tanks.gd` adds the level to the simulation and sends the player's input to the tank:

```gdscript
extends FcGameMode

var main: FcMain
var sim: FcSimulation
var view := FcPlayerView.new()
var mouse := Vector2.ZERO
var level: Node3D = preload("level.tscn").instantiate()


class Above extends FcSpaceCamera:
	func stand(_seconds: float, _is_new: bool) -> void:
		look_at_from_position(ship.origin + Vector3(0, 32, 24), ship.origin)


func enter(the_main: Node) -> void:
	main = the_main
	add_child(level)
	main.level = level          # pauses it with the game, and waits for its navigation
	add_child(view)
	view.use_camera(Above.new())
	var campaign := FcCampaigns.load(FcCampaigns.info(FcModeRegistry.path("campaign")))
	sim = FcSimulation.new(campaign, FcSimpleSimHost.new(&""), FcNpcPilots.new(), 1)
	sim.enter_system(&"field")
	sim.enter_level(level)      # adds every FcActorBody in the scene
	sim.drive(level.get_node("Tank/Actor").actor.id)
	view.show(sim.world)


func is_running() -> bool:
	return true


func is_reading() -> bool:
	return view.is_reading()


func step() -> void:
	var me := sim.world.player_actor()
	if me:
		me.intent.go(Input.get_vector(&"ui_left", &"ui_right", &"ui_up", &"ui_down"))
		var from := view.camera.project_ray_origin(mouse)
		var ray := PhysicsRayQueryParameters3D.create(from, from + view.camera.project_ray_normal(mouse) * 200.0)
		me.intent.aim = level.get_world_3d().direct_space_state.intersect_ray(ray).get("position", Vector3.INF)
		me.intent.fire_primary = Input.is_action_pressed(&"ui_accept")
	sim.step()
	view.take_events()


func _process(_delta: float) -> void:
	view.draw(main.blend())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse = event.position
```

Play it with `godot --path . -- --game res://games/tanks`. The arrow keys drive, the mouse aims and Space fires.

## The node

| `FcActorBody` | |
|---|---|
| `actor`, `intent` | Its `FcActor`, set once the level is entered, and that actor's current intent |
| `hit(event)`, `destroyed(event)` | Emitted when the body is hit, and when it is destroyed |
| `pushed(change)` | Emitted when an impact pushes the body. Add `change` to its velocity. The entry needs a `top_speed` |
| `possessed(by_player)` | Emitted when the player takes control of the body, and when they leave it |

- All other bodies in the level block shots, beams, blasts and line of sight. `fuse_radius` and the rules in `collisions/` do not work with bodies yet.
- `top_speed` and `turn_rate` do not move the body. Read them in its script if you want to tune it from data. The speed in units per second is `actor.actor.top_speed * FcCampaignRules.TICKS_PER_SECOND`.
- Remove a body from the scene tree to take it out of the fight. It keeps its armor when you add it back. This lets a soldier get in and out of a tank:

  ```gdscript
  func get_in() -> void:
  	sim.drive(level.get_node("Tank/Actor").actor.id)
  	level.remove_child(soldier)


  func get_out() -> void:
  	soldier.position = level.get_node("Tank").position + Vector3(4, 0, 0)
  	level.add_child(soldier)
  	sim.drive(soldier.get_node("Actor").actor.id)
  ```

  Free such a body yourself when the game ends.
- To let Fulcrum draw the body and turn its `turret_1` toward the target, give the entry a `model` with its nose toward +Z and remove your own mesh.
