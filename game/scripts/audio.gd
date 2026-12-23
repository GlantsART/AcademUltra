extends Node
## Sound manager (autoload "Audio"). Missing files are ignored silently so the game runs without them.

const DIR := "res://assets/audio/"
const POOL_2D := 16
const POOL_3D := 40
const GAME_SOUNDS := [
	"granny_cackle_1", "granny_cackle_2", "granny_jump", "granny_blind_1", "granny_blind_2", "granny_blind_3",
	"footstep_snow_1", "footstep_snow_2", "footstep_snow_3", "footstep_snow_4", "land", "dash", "hint",
	"car_door", "car_start", "car_hit", "car_crash", "door_bang", "door_open", "cider_gulp", "hiccup",
	"minigun_spin_up", "minigun_spin_down", "pistol_shot", "heartbeat", "hero_whoosh", "bone_crack",
	"rocket_launch", "sword_slash", "zipper_up", "zipper_down",
]
const GAME_LOOPS := ["car_engine_loop", "minigun_fire_loop", "rage_breath_loop", "drone_buzz_loop"]

var _cache := {}
var _pool2d: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _music: AudioStreamPlayer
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
	for sound: String in GAME_SOUNDS + GAME_LOOPS:
		var key := sound + ("#loop" if sound in GAME_LOOPS else "")
		if _cache.has(key) or _loading.has(sound):
			continue
		var path := DIR + sound + ".wav"
		if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
			_loading[sound] = path


func finish_game_load() -> void:
	for sound in _loading.keys():
		get_stream(sound, sound in GAME_LOOPS)


func get_stream(sound: String, loop := false) -> AudioStream:
	var key := sound + ("#loop" if loop else "")
	if _cache.has(key):
		return _cache[key]
	var path := DIR + sound + (".ogg" if sound == "menu_theme" else ".wav")
	var s: AudioStream = null
	if _loading.has(sound):
		s = ResourceLoader.load_threaded_get(path)
		_loading.erase(sound)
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
	if sound.begins_with("granny_") or sound in ["gore_splat_1","gore_splat_2","gore_splat_3","head_pop","limb_rip"]:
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


func play_at(sound: String, pos: Vector3, volume_db := 0.0, pitch_var := 0.08) -> void:
	var s := get_stream(sound)
	if s == null:
		return
	var p := _free_3d()
	p.bus = sound_bus(sound)
	p.stream = s
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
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
	_music.pitch_scale = 1.0
	if s == null:
		return
	_music.stream = s
	_music.volume_db = volume_db
	_music.play()


func stop_music() -> void:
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
