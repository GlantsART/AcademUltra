extends Node
## Achievements (autoload "Achievements"): the list, what is done and the counters. They live in a file of their own,
## outside the route save, so a new game keeps them. The game calls the functions below at the events; the card on
## the screen is achievement_toast.gd, the page of the menus achievements_page.gd.

const FILE := "user://achievements.json"
const Toast := preload("res://scripts/achievement_toast.gd")
## id      goes into the file: do not rename
## hidden  the page shows neither the name nor the condition until it is done
## count   the condition is a counter that is kept between runs: this many
const LIST: Array[Dictionary] = [
	{"id": "stop", "title": "Конечная", "text": "Отбить остановку «Цветной проезд»"},
	{"id": "yards", "title": "Собрание закрыто", "text": "Зачистить дворы Цветного проезда"},
	{"id": "ticket", "title": "Автомат по ОРГ", "text": "Спасти билет от бабок"},
	{"id": "dorm", "title": "Комендантский час", "text": "Отбить рейд на общагу №4"},
	{"id": "bar", "title": "За счёт заведения", "text": "Отбить рейд в баре Co.Mein"},
	{"id": "duel", "title": "Учёная степень", "text": "Победить главную бабку у Дома учёных"},
	{"id": "revenge", "title": "За Соню", "text": "Выполнить три задания мести"},
	{"id": "store", "title": "Ярче некуда", "text": "Защитить магазин «Ярче!»"},
	{"id": "escape", "title": "Чемодан, «Нива», трасса", "text": "Уехать из города до взрыва"},
	{"id": "nightmare", "title": "Без сохранений", "text": "Пройти «Ночной Кошмар» или сложнее"},
	{"id": "aleksei", "title": "Alexey survived", "text": "Пройти уровень Alexey must die"},
	{"id": "blast", "title": "Дробь-авиация", "text": "Убить бабку в полёте от своего дробовика"},
	{"id": "superboost", "title": "Мама! Я летаю!", "text": "Супербуст: суперрывок + выстрел под себя"},
	{"id": "blind", "title": "Жёлтая карточка", "text": "Ослепить струёй 10 бабок", "count": 10},
	{"id": "bulk", "title": "Оптом дешевле", "text": "5 бабок за 2 секунды без минигана и машины"},
	{"id": "bus", "title": "Маршрутка", "text": "Сбить 20 бабок за одну поездку на «Ниве»"},
	{"id": "kills", "title": "Демографический кризис", "text": "Убить 1000 бабок за всё время", "count": 1000},
	{"id": "genocide", "title": "Геноцид", "text": "Не упустить ни одной погнавшейся бабки"},
	{"id": "drone", "title": "Привет сверху", "text": "Погибнуть от FPV-дрона", "hidden": true},
	{"id": "arkady", "title": "Первым классом", "text": "Прокатиться с Аркадием Паровозовым", "hidden": true},
	{"id": "forest", "title": "Грибник", "text": "Погибнуть в лесу", "hidden": true},
	{"id": "inspect", "title": "Нашёл время", "text": "Осматривать оружие, когда бабка ближе 5 м", "hidden": true},
	{"id": "fiend", "title": "Изверг", "text": "Обоссать Ильдара и горящую машину Сони", "hidden": true},
	{"id": "chosen", "title": "Ты был Избранником!", "text": "Выполнить приказ 67 в СУНЦ", "hidden": true},
]
const BULK_KILLS := 5
const BULK_TIME := 2.0
const BUS_KILLS := 20
const INSPECT_DIST := 5.0
const SOAK_TIME := 0.5       # s of the stream on Ildar, on the car
const SOAKED := {"ildar": 1, "sonya": 2}   # bits of counts.fiend: both, not at once, maybe in different games
const HIDDEN_PERCENT := 2    # each hidden one on top of the 100% of the others
const SAVE_EVERY := 10.0   # s: a changed counter goes to the file this often, not at every kill

var done := {}         # id -> unix time
var counts := {}       # id -> number, for those with "count"
var testing := false   # tests/achievements.gd: count although it is a test
var toast: Toast
## The developer mode: done and counts start empty and are not saved, the real ones wait in _real.
var trial := false
var _real := {}
var _changed := false
var _save_t := 0.0
var _kill_times: Array[float] = []
var _bus_kills := 0
var _soak := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_file()
	toast = Toast.new()
	add_child(toast)


func _process(delta: float) -> void:
	if trial != Game.trial_run():
		_switch_trial()
	if _changed:
		_save_t += delta
		if _save_t >= SAVE_EVERY:
			save_file()


func _exit_tree() -> void:
	if _changed:
		save_file()


static func find(id: StringName) -> Dictionary:
	for a in LIST:
		if a.id == String(id):
			return a
	return {}


func _switch_trial() -> void:
	if not trial:
		if _changed:
			save_file()
		_real = {"done": done, "counts": counts}
		done = {}
		counts = {}
	else:
		done = _real.done
		counts = _real.counts
		toast.queue.clear()
		toast.current = {}
	trial = not trial
	_changed = false


## The ordinary game counts, the developer mode for a try; no command line parameters, no test scenes. The casual
## level never does.
func counting() -> bool:
	if not Game.gives_achievements():
		return false
	return testing or ((Game.ordinary_run() or trial) and Game.main != null and get_tree().current_scene == Game.main)


func unlock(id: StringName) -> void:
	var key := String(id)
	if done.has(key) or not counting():
		return
	var a := find(id)
	if a.is_empty():
		push_error("Нет такого достижения: " + key)
		return
	done[key] = int(Time.get_unix_time_from_system())
	save_file()
	toast.push(a)


# ------------------------------------------------------------------ events of the game

func _count(id: StringName) -> void:
	var key := String(id)
	if done.has(key):
		return
	var goal := int(find(id).count)
	counts[key] = mini(int(counts.get(key, 0)) + 1, goal)
	_changed = true
	if counts[key] >= goal:
		unlock(id)


## A new game or a retry after a death: the clock goes back, the kills of the last seconds must not meet the new ones.
func run_started() -> void:
	_soak.clear()
	_kill_times.clear()
	_bus_kills = 0


## Every credited kill, whatever did it.
func granny_killed() -> void:
	if not counting():
		return
	_count(&"kills")
	var p := Game.player   # untyped here: Player itself calls this script
	if p == null or Game.state != Game.State.PLAY or p.is_dead or not p.controls_enabled or p.mount != null:
		return
	if p.blast_air and p.vehicle == null:
		unlock(&"blast")
	_kill_times.append(Game.play_time)
	while Game.play_time - _kill_times[0] > BULK_TIME:
		_kill_times.pop_front()
	if _kill_times.size() >= BULK_KILLS:
		unlock(&"bulk")


func granny_blinded() -> void:
	if counting():
		_count(&"blind")


func drive_started() -> void:
	_bus_kills = 0


func granny_run_over() -> void:
	if Game.state != Game.State.DRIVE:
		return
	_bus_kills += 1
	if _bus_kills >= BUS_KILLS:
		unlock(&"bus")


## Every tick of the stream on Ildar ("ildar") or on the burning car ("sonya").
func soaked(who: String, dt: float) -> void:
	if done.has("fiend") or not counting():
		return
	_soak[who] = float(_soak.get(who, 0.0)) + dt
	var have := int(counts.get("fiend", 0))
	if _soak[who] < SOAK_TIME or have & SOAKED[who]:
		return
	counts["fiend"] = have | SOAKED[who]
	_changed = true
	if counts["fiend"] == 3:
		unlock(&"fiend")


## Every tick of an inspection of a gun.
func inspecting() -> void:
	if done.has("inspect") or Game.director == null or not counting():
		return
	if not Game.director.nearby_grannies(Game.player.global_position, INSPECT_DIST).is_empty():
		unlock(&"inspect")


## She leaves the game alive (too far behind him, or left when he presses the red button). A death takes the count back
## to the checkpoint, as it does with the kills. The scooter ride and the escape are not counted.
func let_go(g: Node) -> void:
	if g.hunted and g.is_alive() and Game.spared >= 0:
		g.hunted = false
		Game.spared += 1


## For the page: how this run stands, "" when there is nothing to tell.
func hunt_status() -> String:
	var d := Game.director
	if d == null or not is_instance_valid(d) or not Game.gives_achievements() or Game.spared < 0 or d.phase > d.Phase.BUTTON:
		return ""
	var alive: int = d._living.filter(func(g): return g.hunted).size() + d._hunters.size()
	return "ушло: %d, ещё живы: %d" % [Game.spared, alive]


## What the page tells: the open ones are the 100 percent, the hidden ones come on top once all of those are done.
func summary() -> Dictionary:
	var s := {"open": 0, "open_total": 0, "hidden": 0, "hidden_total": 0, "percent": 0}
	for a in LIST:
		var kind := "hidden" if a.get("hidden", false) else "open"
		s[kind + "_total"] += 1
		s[kind] += int(done.has(a.id))
	s.percent = 100 * int(s.open) / int(s.open_total)
	if s.open == s.open_total:
		s.percent += HIDDEN_PERCENT * int(s.hidden)
	return s


func died(cause: String) -> void:
	if cause == "drone" or cause == "forest":
		unlock(StringName(cause))


## Out of the town in time. A level without checkpoints is always passed in one go.
func escaped() -> void:
	unlock(&"escape")
	if Game.spared == 0:
		unlock(&"genocide")
	if not Game.Difficulty.LEVELS[Game.difficulty].checkpoints:
		unlock(&"nightmare")
	if Game.difficulty == Game.Difficulty.ALEKSEI:
		unlock(&"aleksei")


# ------------------------------------------------------------------ the file

## The button of the page: everything from the beginning.
func reset() -> void:
	done = {}
	counts = {}
	run_started()
	toast.queue.clear()
	toast.current = {}
	save_file()


func load_file() -> void:
	done = {}
	counts = {}
	if not FileAccess.file_exists(FILE):
		return
	var json := JSON.new()
	var data = json.data if json.parse(FileAccess.get_file_as_string(FILE)) == OK else null
	if not data is Dictionary:
		push_warning("Файл достижений повреждён: " + FILE)
		DirAccess.copy_absolute(FILE, FILE + ".bad")
		return
	for key in ["done", "counts"]:
		if data.get(key) is Dictionary:
			for id in data[key]:
				if data[key][id] is float:   # JSON has no whole numbers
					(done if key == "done" else counts)[id] = int(data[key][id])


func save_file() -> void:
	_changed = false
	_save_t = 0.0
	if trial:
		return
	var file := FileAccess.open(FILE + ".tmp", FileAccess.WRITE)
	if file == null:
		push_warning("Не удалось сохранить достижения")
		return
	file.store_string(JSON.stringify({"version": 1, "done": done, "counts": counts}))
	file.close()
	if DirAccess.rename_absolute(FILE + ".tmp", FILE) != OK:
		push_warning("Не удалось обновить файл достижений")
