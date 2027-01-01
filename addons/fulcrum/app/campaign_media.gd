class_name FcCampaignMedia
extends RefCounted
## Loads the pictures and sounds of a campaign by the names that its entries use, and keeps them. If
## a file does not exist or cannot be read, the result is [code]null[/code] or empty.
##
## For the sounds of a campaign, one object is all that [FcSoundDesk] needs:
## [codeblock]
## sound.media = FcCampaignMedia.new(campaign)
## [/codeblock]
## Pictures are named by their path in the campaign, and sounds by their file name without an
## extension:
## [codeblock]
## var portrait := media.picture("art/captain.png")
## var zap := media.sound(&"zap")          # sounds/zap.ogg, .mp3 or .wav
## [/codeblock]

## Added to the name of a picture, asks for a version that is at most [constant SMALL_HIGH] pixels
## high.
const SMALL := "#small"
const SMALL_HIGH := 150             ## Height of a small picture, in pixels.

var _campaign: FcCampaignDb
var _game: FcGameReader.FcOpened    ## The game that an [FcGameReader] opened, or [code]null[/code].
var _owned: FcGameReader.FcOwnMedia ## Loads the media of that game, or [code]null[/code].
var _pictures: Dictionary[String, Texture2D] = {}
var _sounds: Dictionary[StringName, AudioStream] = {}
## Pictures loaded by other threads and not taken over yet.
var _opened: Dictionary[String, Texture2D] = {}
## Sounds loaded by other threads and not taken over yet.
var _heard: Dictionary[StringName, AudioStream] = {}
var _lock := Mutex.new()            ## Protects [member _opened] and [member _heard].
var _tasks: Array[int] = []
var _asked: Dictionary[String, bool] = {} ## Small pictures that were requested already.


func _init(campaign: FcCampaignDb, opened: FcGameReader.FcOpened = null) -> void:
	_campaign = campaign
	_game = opened
	if opened and opened.media:
		_owned = opened.media.call()


## Returns [code]true[/code] if this loads the media of [param opened], a game that an
## [FcGameReader] has opened.
func is_of(opened: FcGameReader.FcOpened) -> bool:
	return _game == opened


## Adds the files that could not be read to the problems of the opened game. Does nothing for a
## campaign in Fulcrum's own format.
func report() -> void:
	if _owned:
		for line in _owned.problems:
			if line not in _game.problems:
				_game.problems.append(line)


## Returns a picture as an [Image], without keeping it. For some games opened by an [FcGameReader],
## [param mask] names a second picture that holds the outline of the first.
func image(name: String, mask := "") -> Image:
	return _open(name, mask, _owned, _campaign)


static func _open(name: String, mask: String, owned: FcGameReader.FcOwnMedia, campaign: FcCampaignDb) -> Image:
	if name.ends_with(SMALL):
		var whole := _open(name.trim_suffix(SMALL), mask, owned, campaign)
		if whole and whole.get_height() > SMALL_HIGH:
			whole.resize(roundi(whole.get_width() * SMALL_HIGH / float(whole.get_height())), SMALL_HIGH, Image.INTERPOLATE_LANCZOS)
		return whole
	if owned is FcGameReader.FcOwnMedia and name.begins_with(owned.prefix):
		return owned.fetch(name, mask) as Image
	var path := campaign.file(name)
	return FcMedia.picture(path) if path else null


## Loads pictures and sounds in the background, so that [method picture] and [method sound] later
## return them without a wait.
func look_ahead(pictures: Array[String], sounds: Array[StringName] = []) -> void:
	_take_opened()
	_let_go(false)
	var seen := pictures.filter(func(name: String) -> bool: return name and not _pictures.has(name))
	var heard := sounds.filter(func(id: StringName) -> bool: return id and not _sounds.has(id))
	if not seen and not heard:
		return
	# The task must not hold a reference to this object, or it would never be freed.
	var opened := _opened
	var opened_sounds := _heard
	var lock := _lock
	var owned := _owned
	var campaign := _campaign
	_tasks.append(WorkerThreadPool.add_group_task(func(i: int) -> void:
		if i < seen.size():
			var found := _open(seen[i], "", owned, campaign)
			var made := ImageTexture.create_from_image(found) if found is Image else null
			lock.lock()
			opened[seen[i]] = made
			lock.unlock()
		else:
			var id: StringName = heard[i - seen.size()]
			var sound_made := _open_sound(id, owned, campaign)
			lock.lock()
			opened_sounds[id] = sound_made
			lock.unlock(), seen.size() + heard.size()))


func _take_opened() -> void:
	_lock.lock()
	_pictures.merge(_opened)
	_opened.clear()
	_sounds.merge(_heard)
	_heard.clear()
	_lock.unlock()


## Waits until everything that loads in the background is done. Call it before you drop an object
## that has used [method look_ahead] or [method small].
func finish() -> void:
	_let_go(true)


## Forgets the background tasks that are done. With [param of_all], waits for the others too.
func _let_go(of_all: bool) -> void:
	_tasks = _tasks.filter(func(task: int) -> bool:
		if not of_all and not WorkerThreadPool.is_group_task_completed(task):
			return true
		WorkerThreadPool.wait_for_group_task_completion(task)
		return false)


## Returns a picture as a texture. If it is not loaded yet, this waits until it is.
func picture(name: String) -> Texture2D:
	if not _pictures.has(name):
		_take_opened()
	if not _pictures.has(name):
		var found := image(name) if name else null
		_pictures[name] = ImageTexture.create_from_image(found) if found else null
	return _pictures[name]


## Returns a small version of a picture, for example for a list. The first call starts to load it in
## the background, and the result is [code]null[/code] until that is done, so ask again.
func small(name: String) -> Texture2D:
	var key := name + SMALL
	if not _asked.has(key):
		_asked[key] = true
		look_ahead([key] as Array[String])
	if not _pictures.has(key):
		_take_opened()
	return _pictures.get(key)


## Returns a sound by the name that an entry uses, or by a name from [constant FcSoundDesk.NAMES],
## such as [code]jump[/code]. If it is not loaded yet, this waits until it is.
func sound(id: StringName) -> AudioStream:
	if not _sounds.has(id):
		_take_opened()
	if not _sounds.has(id):
		_sounds[id] = _open_sound(id, _owned, _campaign)
	return _sounds[id]


static func _open_sound(id: StringName, owned: FcGameReader.FcOwnMedia, campaign: FcCampaignDb) -> AudioStream:
	if owned is FcGameReader.FcOwnMedia and String(id).begins_with(owned.prefix):
		return owned.fetch(id) as AudioStream
	var ours := _first_sound("sounds/%s" % id, campaign) if id else null
	return ours if ours is AudioStream or owned is not FcGameReader.FcOwnMedia else owned.named(id)     # runs on worker threads, so named() must allow that


## Returns the names of the lines that a voice has for an occasion: [code]order[/code],
## [code]target[/code] or [code]victory[/code]. Pass one to [method sound]. The files are called
## [code]voice_0_order_1.ogg[/code] and so on, by voice, occasion and number, up to 9.
func spoken(voice: int, occasion: String) -> Array[StringName]:
	var found: Array[StringName] = []
	while found.size() < 9:
		var id := StringName("voice_%d_%s_%d" % [voice, occasion, found.size() + 1])
		if not sound(id):
			break
		found.append(id)
	return found if found or not _owned else _owned.spoken(voice, occasion)


## Returns the music for a mood, such as [code]music/fight.ogg[/code] for [code]fight[/code], or
## [code]null[/code] if the campaign has none.
func music(mood: StringName) -> AudioStream:
	var ours := _first_sound("music/%s" % mood, _campaign)
	return ours if ours or not _game or mood != &"menu" else _game.music


static func _first_sound(name: String, campaign: FcCampaignDb) -> AudioStream:
	for extension: String in FcMedia.SOUND_TYPES:
		var path := campaign.file("%s.%s" % [name, extension])
		if path:
			return FcMedia.sound(path)
	return null
