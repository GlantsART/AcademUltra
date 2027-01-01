extends Node
## The tutorial: small cards with the keys under the objective, on the way to the first two points of the route.
## Nothing stops for them. A card goes when he does what it says or after TIME; what he already did by himself is
## never shown. The key of "hide_hints" (H) switches them off, the settings bring them back (Prefs "hints": 1 while there is something to
## show; a started tutorial switches itself off past the yards or after the last card).

const HintCard := preload("res://scripts/hint_card.gd")
const LAST_WAYPOINT := 1        # the yards
const TIME := 14.0              # a card nobody obeys
const PAUSE := 0.9              # between two cards
const DONE_TIME := 0.8          # the card turns to ice before it goes
const DANGER_DIST := 32.0
const X := 24.0
const TOP := 72.0               # without the objective above it
const UNDER := 14.0             # below the objective
## In the order they are offered; an action in braces stands for its key (Controls.fill). fight: only with grannies about; such a card also takes the place of a calm one.
const STEPS: Array[Dictionary] = [
	{"id": "reload", "fight": true, "rows": [["{reload}", "перезарядка"]], "note": "Патроны бесконечные"},
	{"id": "switch", "fight": true, "rows": [["{weapon_1}", "дробовик"], ["{weapon_2}", "АК-74"]], "note": "Можно и колесом мыши"},
	{"id": "move", "rows": [["{move_forward} {move_left} {move_back} {move_right}", "ходьба"], ["Мышь", "обзор"]]},
	{"id": "jump", "rows": [["{jump}", "прыжок"]], "note": "В воздухе у стены — отскок от неё"},
	{"id": "dash", "rows": [["{dash}", "рывок"]], "note": "Пока летишь, бабка не схватит"},
	{"id": "blast", "rows": [["{fire}", "буст дробовиком"]], "note": "Выстрел под себя: отдача подбросит вверх,\nа наискосок ещё и разгонит"},
	{"id": "slide", "rows": [["{slide}", "на бегу: скольжение"]], "note": "В воздухе — резко вниз"},
	{"id": "super", "rows": [["{jump} + {dash}", "суперрывок"]], "note": "Нажми вместе. Тратит два заряда"},
]

var seen: Array = []
var current := {}
var _t := 0.0
var _gap := 1.0
var _won := -1.0              # seconds since the shown step was done
var _walked := 0.0
var _look_t := 0.0
var _near := false            # a granny within DANGER_DIST
var _card: HintCard


## Not in tests and debug launches, they have their own things on the screen (--tutorial brings it back).
static func wanted() -> bool:
	return Game.ordinary_run() or Game.trial_run() or "--tutorial" in OS.get_cmdline_user_args()


func _ready() -> void:
	seen = Prefs.hints_seen()
	_build()
	Prefs.hints_restarted.connect(func() -> void:
		seen = []
		_walked = 0.0
		_hide())
	Prefs.controls_changed.connect(func() -> void:
		if not current.is_empty() and current.id != "off":
			_show(current))


func _build() -> void:
	_card = HintCard.new()
	_card.position = Vector2(X, TOP)
	_card.hide()
	Game.hud.root.add_child(_card)


func _show(step: Dictionary) -> void:
	current = step
	_t = 0.0
	_won = -1.0
	_card.fill(step.rows, step.get("note", ""), "" if step.rows.is_empty() else "{hide_hints} — выключить подсказки")


func _hide() -> void:
	current = {}
	_gap = PAUSE
	_card.hide()


## Only on foot, in the first part of the route, while he is in control.
func _on_duty() -> bool:
	var p := Game.player as Player
	var d := Game.director as Director
	if p == null or d == null or p.is_dead or not p.controls_enabled or p.vehicle or p.mount or p.duel or p.sword_only:
		return false
	return Game.state == Game.State.INTRO or (Game.state == Game.State.PLAY and d.phase == Director.Phase.ROUTE
		and d.wp_index <= LAST_WAYPOINT)


func _physics_process(delta: float) -> void:
	if Prefs.values.hints == 0:
		if not current.is_empty() and current.id != "off":
			_hide()
		if not current.is_empty():
			_t += delta
			if _t > 4.0:
				_hide()
		return
	var d := Game.director as Director
	if d and d.wp_index > LAST_WAYPOINT and not seen.is_empty() and Game.dev == null:   # (a developer jumps along the route)
		_finish()
		return
	if not _on_duty():
		_card.hide()
		return
	_watch(delta)
	if not current.is_empty():
		_t += delta
		if _won >= 0.0:
			_won += delta
			if _won > DONE_TIME:
				_hide()
		elif seen.has(current.id):
			_won = 0.0
			_card.freeze()
		elif _t > TIME:
			_learn(current.id)
			_hide()
		elif not current.get("fight", false) and _near:
			var urgent := _next()
			if urgent.get("fight", false):
				_show(urgent)
	else:
		_gap -= delta
		if _gap <= 0.0:
			var step := _next()
			if not step.is_empty():
				_show(step)
	if current.is_empty() and STEPS.all(func(step: Dictionary) -> bool: return seen.has(step.id)):   # (the file may know old cards)
		_finish()
	_place(delta)


## Under the objective; without one (the phone call) at the top.
func _place(delta: float) -> void:
	if current.is_empty():
		return
	var panel: Control = Game.hud._obj_panel
	var y := panel.position.y + panel.size.y + UNDER if panel.visible else TOP
	_card.position.y = y if not _card.visible else lerpf(_card.position.y, y, minf(1.0, delta * 12.0))
	_card.modulate.a = minf(1.0, _t / 0.25) * (1.0 - smoothstep(DONE_TIME - 0.25, DONE_TIME, _won))
	_card.show()


func _next() -> Dictionary:
	for step in STEPS:
		if not seen.has(step.id) and _ready_for(step.id):
			return step
	return {}


func _ready_for(id: String) -> bool:
	var w: Weapons = Game.player.weapons
	match id:
		"reload":
			return _near and w.current < 2 and w.mags[w.current] * 2 <= int(w.def()["mag"])
		"switch":
			return _near and Game.kills >= 2
		"super":
			return seen.has("dash") and seen.has("slide")
		"blast":
			return w.current == 0 and w.mags[0] > 0
	return true


## What he has done, shown to him or not.
func _watch(delta: float) -> void:
	var p := Game.player as Player
	var w := p.weapons
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.25
		_near = Game.state == Game.State.PLAY and not Game.director.nearby_grannies(p.global_position, DANGER_DIST).is_empty()
	_walked += Vector2(p.velocity.x, p.velocity.z).length() * delta
	for step in STEPS:
		if not seen.has(step.id) and _did(step.id, p, w):
			_learn(step.id)


func _did(id: String, p: Player, w: Weapons) -> bool:
	match id:
		"move":
			return _walked > 4.0
		"jump":
			return Input.is_action_just_pressed("jump")
		"dash":
			return p._dash_t > 0.0
		"super":
			return p._dash_super
		"slide":
			return p._sliding
		"reload":
			return w._reload_t >= 0.0
		"switch":
			return w.current != 0
		"blast":
			return p.blast_air
	return false


func _learn(id: String) -> void:
	if not seen.has(id):
		seen.append(id)
		Prefs.save_hints_seen(seen)


func _finish() -> void:
	_hide()
	Prefs.change("hints", 0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("hide_hints") and _card.visible and Prefs.values.hints == 1:
		get_viewport().set_input_as_handled()
		Prefs.change("hints", 0)
		_show({"id": "off", "rows": [], "note": "Подсказки выключены.\nВернуть их можно в настройках (Esc)"})
		_card.modulate.a = 1.0
