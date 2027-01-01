extends Node
## Global game state (autoload "Game").

const Difficulty := preload("res://scripts/difficulty.gd")
const DevMode := preload("res://scripts/dev_mode.gd")

enum State { INTRO, PLAY, DRIVE, ENDING, DEAD, WON }

const TEXT_DEATH := "Дни Академа сочтены"
const TEXT_FOREST := "Ваш страх обрёк Академ на гибель"
const TEXT_TIMEOUT := "Не успел. Умер героем..."
const TEXT_DRONE := "Не смотри на других свысока, иначе жизнь посмотрит на тебя сверху вниз."
const TEXT_WIN := "Академ уничтожен"

const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_ENEMY := 4
const LAYER_HITBOX := 8
const LAYER_DEBRIS := 16
const LAYER_VEHICLE := 32
## Extra bit on the static colliders that grannies' navigation is baked from (the real map leaves tree
## trunks out: tens of thousands of tiny holes made the navigation map take ~50 s to build).
const LAYER_NAV := 512
## Chairs, stools, the parked scooter: the player bumps into them, grannies run through, no navigation.
const LAYER_PROP := 1024
## Street furniture the getaway car knocks down (Breakables): the car finds it by this bit alone.
const LAYER_BREAKABLE := 2048
## Felt by the piss stream alone: what other rays and bodies meet by another layer (Sonya's burning car).
const LAYER_WET := 4096
## What the player's body collides with on foot, in a car, on the scooter (Player._ready, the end of flight).
const BODY_MASK := LAYER_WORLD | LAYER_VEHICLE | LAYER_PROP

signal state_changed(new_state: int)
signal kills_changed(kills: int)

var state: int = State.INTRO
var kills := 0
var deaths := 0
var spared := 0   # grannies that chased him and got away alive (Achievements.let_go); -1: an old save, unknown
var play_time := 0.0
var mouse_sensitivity := 0.0022
var skip_intro_next := false  # after a restart the phone call is shorter to skip
## "" | "drone" | "rescue": a scripted intervention is under way (FPV drone punishment / Arkady's rescue); only one at a time
var intervention := ""

# Scene references, filled by main.gd
var main: Node3D
var player: Node3D
var hud: CanvasLayer
var director: Node
var map: Node3D
var car: Node3D
const LoadingScreen := preload("res://scripts/loading_screen.gd")
var loading: LoadingScreen


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _test_launch:
		OS.add_logger(load("res://tests/error_watch.gd").new())
		AudioServer.set_bus_mute(0, true)   # a test with a window makes no noise; the sounds play on, only unheard
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--difficulty="):
			var level := Difficulty.find(arg.trim_prefix("--difficulty="))
			if level < 0:
				push_warning("Нет такого уровня сложности: " + arg)
			else:
				difficulty = level
	if "--dev" in args:
		dev = DevMode.new()
		dev.checkpoints = Difficulty.LEVELS[difficulty].checkpoints


func _process(delta: float) -> void:
	if not get_tree().paused and state in [State.PLAY,State.DRIVE]:
		play_time += delta


func set_state(s: int) -> void:
	if state == s:
		return
	state = s
	state_changed.emit(s)


func add_kill() -> void:
	kills += 1
	kills_changed.emit(kills)


## An ordinary game: not the developer mode, not a launch with parameters, not a test scene. Only this one saves the
## achievements.
func ordinary_run() -> bool:
	return dev == null and not _launched_for_work


## The developer plays: the achievements and the tutorial work for a try, the achievements are not saved.
func trial_run() -> bool:
	return dev != null and not _test_launch


static func _is_test() -> bool:
	for arg in OS.get_cmdline_args():
		if arg.contains("res://tests/"):
			return true
	return false


var _test_launch := _is_test()
var _launched_for_work := _test_launch or not OS.get_cmdline_user_args().is_empty()


func is_playing() -> bool:
	return state == State.PLAY


## The chosen level (scripts/difficulty.gd). Kept through restarts, saved with the route.
var difficulty := Difficulty.NORMAL
## The developer mode (dev_mode.gd): null in the ordinary game. Kept through deaths and level reloads.
var dev: DevMode = null
var continuing := false
## Last route checkpoint: the place where the player finished an objective or reached a mission.
var respawn := {}
const SAVE := "user://route.json"


func checkpoint() -> Dictionary:
	if FileAccess.file_exists(SAVE):
		var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if data is Dictionary and data.get("version") == 1 and data.has_all(["wp","x","y","z","yaw","front","kills","time"]):
			for key in ["wp","x","y","z","yaw","kills","time"]:
				if typeof(data[key]) not in [TYPE_FLOAT,TYPE_INT]:
					return {}
			if data.wp >= 0 and data.front is bool:
				return data
	return {}


## How fast grannies run on this level, 1 is normal.
func granny_pace() -> float:
	return Difficulty.LEVELS[difficulty].pace


func crowd_scale() -> float:
	return Difficulty.LEVELS[difficulty].crowd


## n grannies of the normal level on this one.
func crowd(n: int) -> int:
	return roundi(n * crowd_scale())


func has_checkpoints() -> bool:
	if dev:
		return dev.checkpoints
	return Difficulty.LEVELS[difficulty].checkpoints


func fair_spawns() -> bool:
	return Difficulty.LEVELS[difficulty].fair


## How often the new kinds of grannies come, 1 is normal.
func kind_rate() -> int:
	return Difficulty.LEVELS[difficulty].kinds


func has_help() -> bool:
	return Difficulty.LEVELS[difficulty].help


func gives_achievements() -> bool:
	return Difficulty.LEVELS[difficulty].achievements


## A developer cheat from dev_mode.gd is on. Always false in the ordinary game.
func cheat(key: StringName) -> bool:
	return dev != null and bool(dev.get(key))


## Flight (fly or noclip): the player flies and nothing counts him as stuck, in the forest or on a roof.
func flying() -> bool:
	return cheat(&"fly") or cheat(&"noclip")


## Random grannies (ambient, avenue, scooter) come unless the developer switched them off.
func random_spawns() -> bool:
	return dev == null or dev.random_spawns


## From the difficulty screen. A save of an earlier run stays until this one reaches its own checkpoint.
func new_game(level: int) -> void:
	dev = null
	difficulty = level
	load_level(false)


func continue_game() -> void:
	dev = null
	# Saves made before there were levels are of the normal one.
	var level := Difficulty.find(str(checkpoint().get("difficulty", "")))
	difficulty = level if level >= 0 else Difficulty.NORMAL
	load_level(true)


## The secret developer mode (menu.gd): the normal level with the developer panel. Its route is not saved to file.
func new_dev_game() -> void:
	dev = DevMode.new()
	difficulty = Difficulty.NORMAL
	dev.checkpoints = Difficulty.LEVELS[difficulty].checkpoints
	load_level(false)


func reset_run() -> void:
	Engine.time_scale = 1.0
	kills = 0
	deaths = 0
	spared = 0
	Achievements.run_started()
	intervention = ""
	play_time = 0.0
	skip_intro_next = true
	state = State.INTRO
	main = null
	player = null
	hud = null
	director = null
	map = null
	car = null
	Audio.stop_all()


func restart() -> void:
	# Keep the current map valid until the old scene finishes its last frame.
	_reload_run.call_deferred()


func _reload_run() -> void:
	load_level(not respawn.is_empty(), true)


## Main menu from the pause and after a victory. The menu's theme starts there, the run is reset.
func to_menu() -> void:
	get_tree().paused = false
	reset_run()
	respawn = {}
	dev = null
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


## The only way into the level from the menus and after a death: it shows the loading screen.
## Начать игру -> difficulty.tscn -> new_game(); Продолжить игру -> continue_game(). Neither resets the difficulty.
func load_level(load_save: bool, retry := false) -> void:
	if loading:
		return
	loading = LoadingScreen.new()
	add_child(loading)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	await load_progress(0)
	reset_run()
	if not retry:
		respawn = {}
		skip_intro_next = false
	continuing = load_save
	var error := get_tree().change_scene_to_file("res://scenes/main.tscn")
	if error != OK:
		finish_loading()
		push_error("Cannot load level: " + error_string(error))
		get_tree().change_scene_to_file("res://scenes/menu.tscn")


## Yield only during transitions. Direct scene loads in tests stay synchronous.
func load_progress(value: int) -> void:
	if not loading:
		return
	loading.percent.text = "%d%%" % value
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	await get_tree().process_frame


func finish_loading() -> void:
	if loading:
		loading.hide()
		loading.queue_free()
		loading = null
		get_tree().paused = false
