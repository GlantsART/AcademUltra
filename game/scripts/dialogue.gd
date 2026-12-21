class_name Dialogue
extends Node
## Story lines one after another: the voice and a subtitle with the speaker's name. The lines come from
## res://data/mission_lines.json (tools/audio/gen_mission_audio.py). Enter skips the current line. If the
## player dies meanwhile, the dialogue stops without `finished`.

signal finished

const PATH := "res://data/mission_lines.json"
const SPEAKERS := {
	"anton": ["АНТОН", Color(0.45, 0.85, 1.0)],
	"ildar": ["ИЛЬДАР", Color(1.0, 0.62, 0.3)],
	"sonya": ["СОНЯ", Color(1.0, 0.48, 0.64)],
}
const GAP := 0.35   # pause after each line

static var _lines := {}

var _queue: Array = []
var _t := 0.0
var _voice: AudioStreamPlayer
var current := ""   # id of the line being said


static func line(id: String) -> Dictionary:
	if _lines.is_empty() and FileAccess.file_exists(PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if d is Dictionary:
			_lines = d
	return _lines.get(id, {"speaker": "anton", "text": id, "file": "", "duration": 2.0})


## Total length of the lines in seconds (with the pauses).
static func length(ids: Array) -> float:
	var s := 0.0
	for id in ids:
		s += float(line(id).get("duration", 2.0)) + GAP
	return s


static func play(parent: Node, ids: Array, on_done := Callable()) -> Dialogue:
	var d := Dialogue.new()
	d.name = "Dialogue"
	d._queue = ids.duplicate()
	if on_done.is_valid():
		d.finished.connect(on_done)
	parent.add_child(d)
	return d


func _ready() -> void:
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Voices"
	_voice.volume_db = 2.0
	add_child(_voice)
	_next()


func _process(delta: float) -> void:
	if Game.player == null or Game.player.is_dead:
		if Game.hud:
			Game.hud.hide_subtitle()
		queue_free()
		return
	_t -= delta
	if Input.is_action_just_pressed("skip") and _t > GAP:
		_t = GAP
		_voice.stop()
	if _t <= 0.0:
		_next()


func _next() -> void:
	if _queue.is_empty():
		current = ""
		if Game.hud:
			Game.hud.hide_subtitle()
		finished.emit()
		queue_free()
		return
	current = String(_queue.pop_front())
	var l := line(current)
	var who: Array = SPEAKERS.get(String(l.get("speaker", "anton")), SPEAKERS["anton"])
	if Game.hud:
		Game.hud.show_subtitle(who[0], String(l.get("text", "")), who[1])
	var f := String(l.get("file", ""))
	_voice.stop()
	if f != "":
		_voice.stream = Audio.get_stream(f.trim_prefix(Audio.DIR).trim_suffix(".wav"))
		if _voice.stream:
			_voice.play()
	_t = float(l.get("duration", 2.0)) + GAP
