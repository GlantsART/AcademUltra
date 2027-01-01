extends Node
## Sound manager (autoload "Audio"). Missing files are ignored silently so the game runs without them.

const DIR := "res://assets/audio/"
const POOL_2D := 16
const POOL_3D := 40
const GAME_SOUNDS := [
	"granny_cackle_1", "granny_cackle_2", "granny_jump", "granny_blind_1", "granny_blind_2", "granny_blind_3",
	"land", "dash", "hint",
	"car_door", "car_start", "car_hit", "car_crash", "door_bang", "door_open", "cider_gulp", "hiccup",
	"minigun_spin_up", "minigun_spin_down", "pistol_shot", "heartbeat", "hero_whoosh", "bone_crack",
	"rocket_launch", "sword_slash", "zipper_up", "zipper_down",
	"jar_throw", "jar_smash", "basin_clang_1", "basin_clang_2", "basin_drop", "moon_blast", "megaphone_1", "megaphone_2",
]
## His steps: footstep_<kind>_1..STEP_VARIANTS.
const STEP_KINDS := ["snow", "asphalt", "stone", "tile", "lino", "ice"]
const STEP_VARIANTS := 6
const GAME_LOOPS := ["car_engine_loop", "minigun_fire_loop", "rage_breath_loop", "drone_buzz_loop", "fuse_loop"]

var _cache := {}
var _pool2d: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _music: AudioStreamPlayer
var _music_track := ""     # the name play_music() started last
var _music_db := -6.0      # the level play_music() gave it
var _music_fade: Tween
var _music_stopped := true  # stop_music() ended the track: a late music_unmute() must not touch it
var _muted := false         # the track is held silent by music_mute(): the pause must survive a tree unpause
var _loops := {}  # name -> player


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool2d.append(p)
	for i in POOL_3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 8.0
		p3.max_distance = 120.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		_pool3d.append(p3)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.volume_db = -6.0
	add_child(_music)


## Start before building the city. Keep all cache writes and WAV loop
## configuration on the main thread; pair each request with exactly one get.
var _loading: Dictionary[String, String] = {}


func prepare_game() -> void:
	var steps := []
	for kind: String in STEP_KINDS:
		for i in STEP_VARIANTS:
			steps.append("footstep_%s_%d" % [kind, i + 1])
	for sound: String in GAME_SOUNDS + GAME_LOOPS + steps:
		var key := sound + ("#loop" if sound in GAME_LOOPS else "")
		if _cache.has(key) or _loading.has(sound):
			continue
		var path := DIR + sound + ".wav"
		if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
			_loading[sound] = path


func finish_game_load() -> void:
	for sound in _loading.keys():
		get_stream(sound, sound in GAME_LOOPS)
	Dialogue.line("")   # reads the file with the lines
	if _kept.is_empty() and _queue.is_empty():
		for dir in [DIR, DIR + "voice/"]:
			for file in ResourceLoader.list_directory(dir):
				if file.ends_with(".wav"):
					_queue.append(dir + file)


## All the other sounds (voices, music) come from the disk one by one while he plays. Loaded at their first use
## they stopped the frame, some for 0.4 s. get_stream() takes them from _kept without touching the disk at all:
## even ResourceLoader.exists() reads a file, and now and then that took 0.1 s.
var _queue: PackedStringArray = []
var _kept: Dictionary[String, AudioStream] = {}   # path -> sound
var _coming := ""


func _process(_delta: float) -> void:
	if _coming != "":
		var status := ResourceLoader.load_threaded_get_status(_coming)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_kept[_coming] = ResourceLoader.load_threaded_get(_coming)
		_coming = ""
	if _queue.is_empty():
		return
	_coming = _queue[-1]
	_queue.remove_at(_queue.size() - 1)
	if ResourceLoader.load_threaded_request(_coming) != OK:
		_coming = ""


func get_stream(sound: String, loop := false) -> AudioStream:
	var key := sound + ("#loop" if loop else "")
	if _cache.has(key):
		return _cache[key]
	var path := DIR + sound + (".ogg" if sound == "menu_theme" else ".wav")
	var s: AudioStream = null
	if _loading.has(sound):
		s = ResourceLoader.load_threaded_get(path)
		_loading.erase(sound)
	elif _kept.has(path):
		s = _kept[path]
	elif ResourceLoader.exists(path):
		s = load(path)
	if s:
		if s is AudioStreamOggVorbis:
			s = s.duplicate()
			(s as AudioStreamOggVorbis).loop = loop
		if s is AudioStreamWAV:
			var src := s as AudioStreamWAV
			# One-shot already imported without a loop: use the shared resource as is (no duplicate, no mutation).
			if loop or src.loop_mode != AudioStreamWAV.LOOP_DISABLED:
				var wav: AudioStreamWAV = src.duplicate()
				if loop:
					# loop_end is in sample frames; data may be compressed, so derive it from length * rate.
					wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
					wav.loop_begin = 0
					wav.loop_end = roundi(src.get_length() * src.mix_rate)
				else:
					wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
				s = wav
	_cache[key] = s
	return s


## Picks a random variant if "name_1", "name_2"... exist and "name" does not.
func pick(sound: String, count: int) -> String:
	return "%s_%d" % [sound, randi_range(1, count)]


func sound_bus(sound: String) -> String:
	if sound.begins_with("granny_") or sound.begins_with("megaphone_") or sound in ["jar_throw","gore_splat_1","gore_splat_2","gore_splat_3","head_pop","limb_rip"]:
		return "Grannies"
	if sound.begins_with("voice/") or sound == "player_death":
		return "Voices"
	return "Effects"


func play(sound: String, volume_db := 0.0, pitch_var := 0.06) -> void:
	var s := get_stream(sound)
	if s == null:
		return
	var p := _free_2d()
	p.bus = sound_bus(sound)
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()


## Cuts off a one-shot that play() started (a line of the phone call).
func stop_sound(sound: String) -> void:
	var s := get_stream(sound)
	for p in _pool2d:
		if s and p.stream == s:
			p.stop()


func play_at(sound: String, pos: Vector3, volume_db := 0.0, pitch_var := 0.08, pitch := 1.0) -> void:
	var s := get_stream(sound)
	if s == null:
		return
	var p := _free_3d()
	p.bus = sound_bus(sound)
	p.stream = s
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = pitch * (1.0 + randf_range(-pitch_var, pitch_var))
	p.play()


func start_loop(sound: String, volume_db := 0.0) -> AudioStreamPlayer:
	if _loops.has(sound):
		var existing: AudioStreamPlayer = _loops[sound]
		existing.volume_db = volume_db
		if not existing.playing:
			existing.play()
		return existing
	var s := get_stream(sound, true)
	var p := AudioStreamPlayer.new()
	add_child(p)
	p.bus = sound_bus(sound)
	p.stream = s
	p.volume_db = volume_db
	if s:
		p.play()
	_loops[sound] = p
	return p


func stop_loop(sound: String) -> void:
	if _loops.has(sound):
		var p: AudioStreamPlayer = _loops[sound]
		p.queue_free()
		_loops.erase(sound)


func play_music(sound: String, loop := true, volume_db := -6.0) -> void:
	var s := get_stream(sound, loop)
	_music.stop()
	_kill_music_fade()
	_music.stream_paused = false
	_music.pitch_scale = 1.0
	_music_track = sound
	_music_db = volume_db
	_music_stopped = false
	_muted = false
	if s == null:
		return
	_music.stream = s
	_music.volume_db = volume_db
	_music.play()


## Like play_music(), but a track that is already playing goes on without a restart (the menu theme).
func play_music_continue(sound: String, loop := true, volume_db := -6.0) -> void:
	if not _music_stopped and _music_track == sound:
		return
	play_music(sound, loop, volume_db)


## Fades the music out over `time` seconds and pauses it: the track keeps its place for music_unmute().
func music_mute(time := 0.4) -> void:
	_kill_music_fade()
	_muted = true
	_music_fade = create_tween()
	_music_fade.tween_property(_music, "volume_db", -60.0, time)
	_music_fade.tween_callback(func() -> void: _music.stream_paused = true)


## Resumes the paused track and fades it back to the level play_music() gave it.
func music_unmute(time := 0.4) -> void:
	_kill_music_fade()
	_muted = false
	_music.stream_paused = false
	if _music_stopped:
		return  # the track was stopped meanwhile: nothing to bring back, and nothing to start
	_music_fade = create_tween()
	_music_fade.tween_property(_music, "volume_db", _music_db, time)


func _kill_music_fade() -> void:
	if _music_fade:
		_music_fade.kill()
		_music_fade = null


## Pause and unpause of the tree: the engine clears stream_paused on unpause, a muted track must stay
## silent. Deferred, so the music player's own handler runs first.
func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED and _muted:
		_music.set_deferred("stream_paused", true)


func stop_music() -> void:
	_kill_music_fade()
	_muted = false
	_music.stream_paused = false
	_music_stopped = true
	_music.stop()


func stop_all() -> void:
	stop_music()
	for k in _loops.keys():
		stop_loop(k)
	for p in _pool2d:
		p.stop()
	for p3 in _pool3d:
		p3.stop()


func _free_2d() -> AudioStreamPlayer:
	for p in _pool2d:
		if not p.playing:
			return p
	return _pool2d[randi() % _pool2d.size()]


func _free_3d() -> AudioStreamPlayer3D:
	for p in _pool3d:
		if not p.playing:
			return p
	return _pool3d[randi() % _pool3d.size()]
