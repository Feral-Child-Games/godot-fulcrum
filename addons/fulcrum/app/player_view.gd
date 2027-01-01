class_name FcPlayerView
extends FcWorldView
## The 3D view of a game. It is an [FcWorldView] with the graphics quality, zoom and shield look
## from the player's settings in [FcPreferences], and it follows changes to them at once.
##
## Add one to your game mode as a child. The calls that a game makes are described in [FcWorldView]:
## [codeblock]
## view.show(sim.world)            # once for each visit to a system
## view.is_reading()               # true while models are loading; do not step yet
## view.take_events()              # after every sim.step()
## view.draw(main.blend())         # every frame
## view.use_camera(my_camera)      # another camera, or null for the default one
## view.follow = station.id        # what the camera follows
## view.zoom = 4.0                 # closer; the default is 3.2
## view.is_hidden = true           # while a title or menu covers the scene
## view.add_guest(my_layer)        # your own drawing in the scene
## [/codeblock]


func _ready() -> void:
	settings = _settings_now()
	super()
	_take_zooms()
	zoom_changed.connect(_keep_zooms)
	FcPreferences.all.changed.connect(_on_preference)
	_apply_shields()


func _take_zooms() -> void:
	usual_zoom = FcPreferences.number(&"usual_zoom")
	zooms.assign(FcPreferences.value(&"class_zooms"))
	take_zoom()


func _keep_zooms(_zoom: float) -> void:
	FcPreferences.change(&"class_zooms", zooms.duplicate())


func _on_preference(key: StringName) -> void:
	match key:
		&"effects", &"less_flashing": apply_settings(_settings_now())
		&"shield_look", &"shield_colors": _apply_shields()
		&"usual_zoom":
			FcPreferences.change(&"class_zooms", {})
			_take_zooms()


func _apply_shields() -> void:
	FcShieldSkin.chosen = FcShieldLook.Type.get(FcPreferences.text(&"shield_look").to_upper(), FcShieldLook.Type.NONE)
	FcShieldSkin.own_colours = FcPreferences.on(&"shield_colors")


func _settings_now() -> FcViewSettings:
	var now := FcViewSettings.of(FcViewSettings.level_called(FcPreferences.text(&"effects")))
	if FcPreferences.on(&"less_flashing"):
		now.shake = 0.0
		now.flash = 0.3
	return now
