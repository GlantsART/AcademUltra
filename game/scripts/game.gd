extends Node
## Global game state (autoload "Game").

const Difficulty := preload("res://scripts/difficulty.gd")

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

signal state_changed(new_state: int)
signal kills_changed(kills: int)

var state: int = State.INTRO
var kills := 0
var deaths := 0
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
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--difficulty="):
			var level := Difficulty.find(arg.trim_prefix("--difficulty="))
			if level < 0:
				push_warning("Нет такого уровня сложности: " + arg)
			else:
				difficulty = level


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


func is_playing() -> bool:
	return state == State.PLAY


## The chosen level (scripts/difficulty.gd). Kept through restarts, saved with the route.
var difficulty := Difficulty.NORMAL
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
	return Difficulty.LEVELS[difficulty].checkpoints


func fair_spawns() -> bool:
	return Difficulty.LEVELS[difficulty].fair


## From the difficulty screen. A save of an earlier run stays until this one reaches its own checkpoint.
func new_game(level: int) -> void:
	difficulty = level
	load_level(false)


func continue_game() -> void:
	# Saves made before there were levels are of the normal one.
	var level := Difficulty.find(str(checkpoint().get("difficulty", "")))
	difficulty = level if level >= 0 else Difficulty.NORMAL
	load_level(true)


func reset_run() -> void:
	Engine.time_scale = 1.0
	kills = 0
	deaths = 0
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
