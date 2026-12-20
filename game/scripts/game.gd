extends Node
## Global game state (autoload "Game").

enum State { INTRO, PLAY, DRIVE, ENDING, DEAD, WON }

const TEXT_DEATH := "Дни Академа сочтены"
const TEXT_FOREST := "Ваш страх обрёк Академ на гибель"
const TEXT_TIMEOUT := "Не успел. Умер героем..."
const TEXT_DRONE := "Не смотри на других свысока, иначе жизнь посмотрит на тебя сверху вниз."
const TEXT_WIN := "Родной Академ спасён"

const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_ENEMY := 4
const LAYER_HITBOX := 8
const LAYER_DEBRIS := 16
const LAYER_VEHICLE := 32
## Extra bit on the static colliders that grannies' navigation is baked from (the real map leaves tree
## trunks out: tens of thousands of tiny holes made the navigation map take ~50 s to build).
const LAYER_NAV := 512

signal state_changed(new_state: int)
signal kills_changed(kills: int)

var state: int = State.INTRO
var kills := 0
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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if state == State.PLAY or state == State.DRIVE:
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


func restart() -> void:
	Engine.time_scale = 1.0
	kills = 0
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
	get_tree().call_deferred("reload_current_scene")
