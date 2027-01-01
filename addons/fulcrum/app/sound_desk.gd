class_name FcSoundDesk
extends Node
## Plays the sounds of a game: what happens in the simulation, the interface, music and spoken
## lines.
##
## The framework comes without sounds. Set [member folder] and name your files in [member effects],
## [member interface] and [member music]. A name without a file stays silent. With [member media]
## set, the sounds of the campaign are used first.
##
## Call [method hear] after every simulation step and [method fade] every frame.

## Number of sounds in the scene that can play at once. A louder one replaces the quietest.
const PLACES := 20
## Total loudness that plays at full volume, where a loud sound close to the player counts as 1.
## Beyond it sounds are turned down.
const ROOM := 1.6
const YIELDS := 1.4                 ## How strongly sounds are turned down in a crowd. Loud ones are turned down less.
## In a crowd, a sound is dropped if the same sound is already playing this many times as loud.
const ALIKE := 2.0
const GREAT := 80.0                 ## Damage of a shot that makes a sound of full loudness.
const CEILING := -0.5               ## Highest level of all sounds together, in decibels.
const HEARD_FROM := 1800.0          ## Distance from which the player hears a sound, in units.
const HEARD_FROM_SQ := HEARD_FROM * HEARD_FROM ## [constant HEARD_FROM] squared.
const SCREEN := 900.0               ## How far to the side a sound at [constant HEARD_FROM] is placed, in canvas units.
const REPEAT := 0.045               ## Shortest time between two starts of the same sound, in seconds.
const FADE := 1.5                   ## Time it takes to change from one piece of music to the next, in seconds.
const QUIET_DB := -8.0              ## Volume of the music while [method fade] is told to be quiet, in decibels.

## Lowest and highest pitch of the jump sound. It is stretched so that it ends with the jump.
const PITCH: Array[float] = [0.4, 2.5]

## The names of the sounds that the simulation can cause. A campaign brings its own under these
## names, such as [code]sounds/jump.ogg[/code].
const NAMES: Array[StringName] = [&"gun", &"heavy_gun", &"missile", &"shield", &"armor", &"blast", &"great_blast", &"dock", &"launch", &"board",
	&"jump", &"arrive", &"gate", &"cloak", &"uncloak", &"eject", &"scan"]


## One player for sounds in the scene.
class FcVoice:
	var player := AudioStreamPlayer2D.new()
	var worth := 0.0                ## Loudness when it started, by size and distance, 0 to 1.
	var began := 0.0
	var duration := 0.0             ## Length of the sound in seconds.

	## Returns how loud the sound still counts. It falls to 0 toward its end.
	func left(clock: float) -> float:
		if not player.playing:
			return 0.0
		return worth * db_to_linear(player.volume_db) * clampf(1.0 - (clock - began) / duration, 0.0, 1.0) if duration > 0.0 else worth


## The sounds, music and voices of the campaign: [code]FcCampaignMedia.new(campaign)[/code]. If
## [code]null[/code], only the files of the game are played.
var media: FcCampaignMedia:
	set(value):
		media = value
		_next_line = null
		_is_cloaked = false
var speed := 1.0                    ## The game speed, such as [method FcMain.speed]. The jump sound is stretched by it.

# Sounds of the game. All paths start at `folder`.
## Folder that holds [code]effects/[/code], [code]interface/[/code] and [code]music/[/code]. Must
## end with a slash.
var folder := ""
## Files in [code]effects/[/code] for each name in [constant NAMES]. One of them is picked at random
## each time.
##
## [code]shield[/code] and [code]armor[/code] can have versions for a kind of weapon, such as
## [code]shield_beam[/code] or [code]armor_slug[/code]. The kinds are those of
## [enum FcBlowLook.Kind].
var effects: Dictionary[StringName, Array] = {}
## Files in [code]interface/[/code] by the name given to [method tell]. Every button that is pressed
## plays [code]press[/code].
var interface: Dictionary[StringName, String] = {}
## Files in [code]music/[/code] by the mood given to [method set_mood], without [code].ogg[/code].
var music: Dictionary[StringName, String] = {}

var _voices: Array[FcVoice] = []
var _interface := AudioStreamPlayer.new()
var _radio := AudioStreamPlayer.new()       ## Plays the spoken lines, one at a time.
var _next_line: AudioStream                 ## The next line to speak. Only one waits.
var _jump: AudioStreamPlayer2D
var _is_cloaked := false
var _music: Array[AudioStreamPlayer] = [AudioStreamPlayer.new(), AudioStreamPlayer.new()]
var _mood: StringName
var _blows: Dictionary[FcWeaponRecord, String] = {}         ## Kind of hit of each weapon, in lower case.
var _kept: Dictionary[String, AudioStream] = {}
var _last: Dictionary[AudioStream, float] = {}
## Seconds of the frames drawn, so that the sound also fits a film that is rendered slowly.
var _clock := 0.0
var _loops: Dictionary[String, AudioStreamPlayer2D] = {}  ## Player of each looping sound, by "ship weapon".


func _ready() -> void:
	for i in PLACES:
		var voice := FcVoice.new()
		voice.player.bus = &"Effects"
		voice.player.max_distance = 2.0 * SCREEN
		voice.player.attenuation = 1.5
		_voices.append(voice)
		add_child(voice.player)
	if AudioServer.get_bus_effect_count(0) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = CEILING
		AudioServer.add_bus_effect(0, limiter)
	_interface.bus = &"Interface"
	_radio.bus = &"Interface"
	add_child(_interface)
	add_child(_radio)
	for player in _music:
		player.bus = &"Music"
		player.volume_db = -80.0
		add_child(player)
	get_tree().node_added.connect(_on_node_added)
	FcPreferences.all.changed.connect(sample)


## Returns the names of all sounds that can play in the scene of a campaign. Load them ahead with
## [method FcCampaignMedia.look_ahead], because unpacking a sound takes longer than a frame.
static func of_campaign(campaign: FcCampaignDb) -> Array[StringName]:
	var names: Array[StringName] = []
	names.append_array(NAMES)
	for record: FcRecord in campaign.all(FcRecord.WEAPON) + campaign.all(FcRecord.EXPLOSION):
		if record.get(&"sound") and record.get(&"sound") not in names:
			names.append(record.get(&"sound"))
	return names


# In space

## Plays the sounds of this step's events. Call it after [method FcSimulation.step].
func hear(world: FcWorldState) -> void:
	var listener := world.player_actor()
	for event in world.events:
		_answer(event, world, listener)
	var me := world.player_ship() as FcLiveShip
	if not me:
		return
	if me.jump_time < 0.0 and _jump:
		if _jump.playing and _jump.stream == _sound(&"jump"):
			_jump.stop()            # canceled, or finished
		_jump = null
	if me.is_cloaking() != _is_cloaked:
		_is_cloaked = me.is_cloaking()
		_play_at(_sound(&"cloak" if _is_cloaked else &"uncloak"), me.position, world)


static func _too_far(where: Vector2, listener: FcActor) -> bool:
	return listener != null and (where - listener.position).length_squared() > HEARD_FROM_SQ


func _answer(event: FcSimEvent, world: FcWorldState, listener: FcActor) -> void:
	match event.kind:
		FcSimEvent.Kind.SHOT_FIRED, FcSimEvent.Kind.BEAM_FIRED:
			if _too_far(event.position, listener):
				return
			var weapon: FcWeaponRecord = world.campaign.find(FcRecord.WEAPON, event.record)
			if weapon:
				_fire(event, weapon, world)
		FcSimEvent.Kind.SHIELD_HIT, FcSimEvent.Kind.ARMOR_HIT, FcSimEvent.Kind.WALL_HIT, FcSimEvent.Kind.SHOT_BURST:
			if _too_far(event.position, listener):
				return
			var weapon: FcWeaponRecord = world.campaign.find(FcRecord.WEAPON, event.record)
			var fallback := _struck(&"shield" if event.kind == FcSimEvent.Kind.SHIELD_HIT else &"armor", weapon)
			_play_at(_blast(weapon.explosion if weapon else &"", world, fallback), event.position, world, _size(event.amount))
		FcSimEvent.Kind.SHIP_BREAKING_UP, FcSimEvent.Kind.ROCK_BROKEN, FcSimEvent.Kind.ACTOR_BREAKING_UP:
			if not _too_far(event.position, listener):
				_play_at(_blast(event.record, world, &"blast"), event.position, world)
		FcSimEvent.Kind.SHIP_DESTROYED, FcSimEvent.Kind.STELLAR_DESTROYED, FcSimEvent.Kind.ACTOR_DESTROYED:
			if not _too_far(event.position, listener):
				_play_at(_blast(event.record, world, &"great_blast"), event.position, world)
		FcSimEvent.Kind.JUMP_STARTED:
			if event.actor == world.player:
				_jump = _play_at(_sound(&"jump"), event.position, world)
				if _jump and event.amount > 0.0:
					_jump.pitch_scale = clampf(_jump.stream.get_length() / event.amount * speed, PITCH[0], PITCH[1])
		FcSimEvent.Kind.CAME_IN:
			if not _too_far(event.position, listener):
				_play_at(_sound(&"arrive"), event.position, world)
		FcSimEvent.Kind.GATE_OPENS:
			if not _too_far(event.position, listener):
				_play_at(_sound(&"gate"), event.position, world, 0.6)
		FcSimEvent.Kind.EJECTED:
			if not _too_far(event.position, listener):
				_play_at(_sound(&"eject"), event.position, world)
		FcSimEvent.Kind.SHIP_BOARDED:
			if event.actor == world.player:
				_play_at(_sound(&"board"), event.position, world)
		FcSimEvent.Kind.CARGO_THROWN:
			if not _too_far(event.position, listener):
				_play_at(_sound(&"launch"), event.position, world)
		FcSimEvent.Kind.LANDED, FcSimEvent.Kind.LAUNCHED:
			if event.actor == world.player:
				_play_at(_sound(&"dock" if event.kind == FcSimEvent.Kind.LANDED else &"launch"), event.position, world)
		FcSimEvent.Kind.SCANNED:
			if event.subject == world.player:
				_play_at(_sound(&"scan"), event.position, world, 0.6)
		FcSimEvent.Kind.SPOKE:
			_speak(world.ship(event.actor), event.text, world)


## Lets the pilot of a ship speak. The voice depends on the faction that built the hull. If a voice
## has two speakers, one has the odd lines and the other the even ones, and a pilot keeps the same
## speaker. A waiting line is replaced by the next one, but not by a called-out target.
func _speak(ship: FcShipState, occasion: String, world: FcWorldState) -> void:
	if not ship or not media or _next_line and occasion == "target":
		return
	var people: FcFactionRecord = world.campaign.find(FcRecord.FACTION, ship.record.behaves_as)
	if people and people.voice < 0:
		return
	var lines := media.spoken(people.voice if people else 0, occasion)
	if lines.is_empty():
		return
	var pick := randi() % lines.size()
	if lines.size() % 2 == 0:
		var speaker := people.voice_variant - 1 if people and people.voice_variant else hash(ship.name if ship.name else str(ship.id)) % 2
		pick = pick / 2 * 2 + speaker
	_next_line = media.sound(lines[pick])


func _fire(event: FcSimEvent, weapon: FcWeaponRecord, world: FcWorldState) -> void:
	var sound := media.sound(weapon.sound) if media else null
	if not sound:
		var harm := weapon.mass_damage + weapon.energy_damage
		sound = _sound(&"missile" if weapon.guidance in [FcWeaponRecord.Guidance.HOMING, FcWeaponRecord.Guidance.ROCKET]
				else &"heavy_gun" if harm > 25.0 else &"gun")
	# The player's own shots are never drowned out.
	var size := maxf(_size(weapon.mass_damage + weapon.energy_damage), 0.6 if event.actor == world.player else 0.0)
	if not weapon.has(&"sound_loops") and not weapon.is_beam():
		_play_at(sound, event.position, world, size)
		return
	var key := "%d %s" % [event.actor, weapon.id]
	var playing: AudioStreamPlayer2D = _loops.get(key)
	if not playing or not playing.playing or playing.stream != sound:
		_loops[key] = _play_at(sound, event.position, world, size)


## Returns the loudness of a sound for this much damage, up to 1.
static func _size(harm: float) -> float:
	return clampf(sqrt(harm / GREAT), 0.2, 1.0)


func _blast(explosion: StringName, world: FcWorldState, fallback: StringName) -> AudioStream:
	var record: FcWorldRecords.FcExplosion = world.campaign.find(FcRecord.EXPLOSION, explosion)
	var own := media.sound(record.sound) if media and record else null
	return own if own else _sound(fallback)


## Returns the name of the sound for a hit on [param what], a shield or armor: the one for the kind
## of weapon if the game has it, else [param what].
func _struck(what: StringName, weapon: FcWeaponRecord) -> StringName:
	if not weapon:
		return what
	if not _blows.has(weapon):
		_blows[weapon] = String(FcBlowLook.Kind.find_key(FcBlowLook.kind_of(weapon, FcShotLook.of(weapon, null)))).to_lower()
	var name := StringName("%s_%s" % [what, _blows[weapon]])
	return name if effects.has(name) else what


## Plays a sound at a place in the scene. [param size] is its loudness, 0 to 1. In a crowd, quiet
## and distant sounds are turned down or dropped, so that loud ones still stand out.
func _play_at(sound: AudioStream, where: Vector2, world: FcWorldState, size := 1.0) -> AudioStreamPlayer2D:
	if not sound or _clock - _last.get(sound, -1.0) < REPEAT:
		return null
	var me := world.player_actor()
	var away := where - me.position if me else Vector2.ZERO
	var away_sq := away.length_squared()
	if away_sq > HEARD_FROM_SQ:
		return null
	var worth := size * pow(1.0 - sqrt(away_sq) / HEARD_FROM * 0.5, 1.5)       # as AudioStreamPlayer2D attenuates it
	var all := 0.0
	var alike := 0.0
	var least: FcVoice
	var least_left := INF
	for voice in _voices:
		var left := voice.left(_clock)
		all += left
		if voice.player.stream == sound:
			alike += left
		if left < least_left:
			least = voice
			least_left = left
	var crowd := (all + worth) / ROOM
	if crowd > 1.0 and alike > worth * ALIKE or least_left > worth:
		return null
	_last[sound] = _clock
	least.worth = worth
	least.began = _clock
	least.duration = sound.get_length()
	least.player.stream = sound
	least.player.pitch_scale = 1.0
	least.player.volume_linear = pow(crowd, worth - YIELDS) if crowd > 1.0 else 1.0
	least.player.position = get_viewport().get_visible_rect().size / 2.0 + away * (SCREEN / HEARD_FROM)
	least.player.play()
	return least.player


## Returns the sound of this name from the campaign, else from the game, else [code]null[/code].
func _sound(kind: StringName) -> AudioStream:
	var own := media.sound(kind) if media else null
	if own:
		return own
	if interface.has(kind):
		return _of_game("interface/" + interface[kind])
	var names: Array = effects.get(kind, [])
	return _of_game("effects/" + names[randi() % names.size()]) if names else null


func _of_game(file: String) -> AudioStream:
	if not _kept.has(file):
		_kept[file] = load(folder + file)
	return _kept[file]


# Screens, scripts and music

## Plays an interface sound by its name in [member interface] or [member effects].
func tell(kind: StringName) -> void:
	_interface.stream = _sound(kind)
	if _interface.stream:
		_interface.play()


## Plays a sound of the campaign by its name. Does nothing if the campaign does not have it.
func play_named(id: StringName) -> void:
	var sound := media.sound(id) if media else null
	if sound:
		_interface.stream = sound
		_interface.play()


## Plays a short sound at the new volume. Called by itself when a volume setting changes.
func sample(setting: StringName) -> void:
	match setting:
		&"volume_effects":
			var voice := _voices[0]
			var sound := _sound(&"gun")
			voice.duration = sound.get_length() if sound else 0.0
			voice.player.stream = sound
			voice.player.volume_linear = 1.0
			voice.player.position = get_viewport().get_visible_rect().size / 2.0
			if sound:
				voice.player.play()
		&"volume_master", &"volume_interface": tell(&"press")


## Fades to the music for this mood: that of the campaign, else the one in [member music].
func set_mood(mood: StringName) -> void:
	if mood == _mood:
		return
	_mood = mood
	_music.reverse()                # the first one plays, the second fades away
	var own := media.music(mood) if media else null
	_music[0].stream = own if own else load(folder + "music/%s.ogg" % music[mood]) if music.has(mood) else null
	if _music[0].stream:
		_music[0].play()


## Fades the music and starts waiting lines. Call it every frame. With [param is_quiet], the music
## is turned down, for example while a menu covers the game.
func fade(delta: float, is_quiet: bool) -> void:
	_clock += delta
	if _next_line and not _radio.playing:
		_radio.stream = _next_line
		_radio.play()
		_next_line = null
	if not _music[0].playing and _music[0].stream:
		_music[0].play()            # music files need not be set to loop
	var full := QUIET_DB if is_quiet else 0.0
	_music[0].volume_linear = move_toward(_music[0].volume_linear, db_to_linear(full), delta / FADE)
	_music[1].volume_linear = move_toward(_music[1].volume_linear, 0.0, delta / FADE)
	if _music[1].volume_linear <= 0.0:
		_music[1].stop()


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		node.pressed.connect(tell.bind(&"press"))
