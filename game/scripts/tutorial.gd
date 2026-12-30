extends Node
## The tutorial: small cards with the keys under the objective, on the way to the first two points of the route.
## Nothing stops for them. A card goes when he does what it says or after TIME; what he already did by himself is
## never shown. The key of "hide_hints" (H) switches them off, the settings bring them back (Prefs "hints": 1 while there is something to
## show; a started tutorial switches itself off past the yards or after the last card).

const Palette := preload("res://scripts/menu_palette.gd")
const Controls := preload("res://scripts/controls.gd")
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
	{"id": "fire", "fight": true, "rows": [["{fire}", "огонь"]], "note": "Одно касание бабки — и конец. Стреляй раньше"},
	{"id": "reload", "fight": true, "rows": [["{reload}", "перезарядка"]], "note": "Патроны бесконечные"},
	{"id": "switch", "fight": true, "rows": [["{weapon_1}", "дробовик"], ["{weapon_2}", "АК-74"]], "note": "Можно и колесом мыши"},
	{"id": "piss", "fight": true, "rows": [["{piss}", "держать: струя"]], "note": "Попади бабке в лицо, и она ослепнет"},
	{"id": "move", "rows": [["{move_forward} {move_left} {move_back} {move_right}", "ходьба"], ["Мышь", "обзор"]]},
	{"id": "jump", "rows": [["{jump}", "прыжок"]], "note": "В воздухе у стены — отскок от неё"},
	{"id": "dash", "rows": [["{dash}", "рывок"]], "note": "Пока летишь, бабка не схватит"},
	{"id": "slide", "rows": [["{slide}", "на бегу: скольжение"]], "note": "В воздухе — резко вниз"},
	{"id": "super", "rows": [["{jump} + {dash}", "суперрывок"]], "note": "Нажми вместе. Тратит два заряда"},
	{"id": "blast", "rows": [["{fire}", "дробовиком под ноги"]], "note": "Отдача подбросит вверх"},
]

var seen: Array = []
var current := {}
var _t := 0.0
var _gap := 1.0
var _won := -1.0              # seconds since the shown step was done
var _walked := 0.0
var _streamed := 0.0
var _look_t := 0.0
var _near := false            # a granny within DANGER_DIST
var _card: PanelContainer
var _style: StyleBoxFlat
var _rows: VBoxContainer
var _note: Label
var _foot: Label


## Not in tests and debug launches, they have their own things on the screen (--tutorial brings it back).
static func wanted() -> bool:
	return Game.ordinary_run() or Game.trial_run() or "--tutorial" in OS.get_cmdline_user_args()


func _ready() -> void:
	seen = Prefs.hints_seen()
	_build()
	Prefs.controls_changed.connect(func() -> void:
		if not current.is_empty() and current.id != "off":
			_show(current))


func _build() -> void:
	_card = PanelContainer.new()
	_card.position = Vector2(X, TOP)
	_card.custom_minimum_size = Vector2(330, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.05, 0.07, 0.12, 0.72)
	_style.border_color = Palette.ICE
	_style.border_width_left = 5
	_style.set_corner_radius_all(4)
	_style.content_margin_left = 16
	_style.content_margin_right = 16
	_style.content_margin_top = 12
	_style.content_margin_bottom = 10
	_card.add_theme_stylebox_override("panel", _style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	_card.add_child(box)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 7)
	box.add_child(_rows)
	_note = Game.hud._label("", 18, Palette.FROST, Game.hud._font_text)
	box.add_child(_note)
	_foot = Game.hud._label("", 14, Palette.DIM, Game.hud._font_text)
	box.add_child(_foot)
	_card.hide()
	Game.hud.root.add_child(_card)


func _key(text: String) -> PanelContainer:
	var cap := PanelContainer.new()
	var look := StyleBoxFlat.new()
	look.bg_color = Palette.FROST
	look.border_color = Palette.ICE.darkened(0.25)
	look.border_width_bottom = 4
	look.set_corner_radius_all(5)
	look.content_margin_left = 11
	look.content_margin_right = 11
	look.content_margin_top = 1
	look.content_margin_bottom = 4
	cap.add_theme_stylebox_override("panel", look)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.custom_minimum_size.x = 38
	var label: Label = Game.hud._label(text, 21, Palette.INK, Game.hud._font_text)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_child(label)
	return cap


func _show(step: Dictionary) -> void:
	current = step
	_t = 0.0
	_won = -1.0
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	for item: Array in step.rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.add_child(_key(Controls.fill(item[0])))
		row.add_child(Game.hud._label(item[1], 23, Color.WHITE, Game.hud._font_text))
		_rows.add_child(row)
	_note.text = step.get("note", "")
	_note.visible = _note.text != ""
	_rows.visible = not step.rows.is_empty()
	_foot.visible = _rows.visible
	_foot.text = Controls.fill("{hide_hints} — выключить подсказки")
	_style.border_color = Palette.ICE
	_style.bg_color = Color(0.05, 0.07, 0.12, 0.72)
	_card.reset_size()


func _hide() -> void:
	current = {}
	_gap = PAUSE
	_card.hide()


## Only on foot, in the first part of the route, while he is in control.
func _on_duty() -> bool:
	var p := Game.player as Player
	var d := Game.director as Director
	if p == null or d == null or p.is_dead or not p.controls_enabled or p.vehicle or p.mount or p.duel:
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
			_style.border_color = Palette.FROST
			_style.bg_color = Color(Palette.DEEP, 0.85)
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
	if seen.size() >= STEPS.size() and current.is_empty():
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
		"fire":
			return _near
		"reload":
			return _near and w.current < 2 and w.mags[w.current] * 2 <= int(w.def()["mag"])
		"switch":
			return _near and Game.kills >= 2
		"piss":
			return _near and Game.kills >= 4
		"super":
			return seen.has("dash") and seen.has("slide")
		"blast":
			return not _near and Game.kills >= 6 and w.current == 0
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
	if Input.is_action_pressed("piss"):
		_streamed += delta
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
		"fire":
			return w._flash_t > 0.0
		"reload":
			return w._reload_t >= 0.0
		"switch":
			return w.current != 0
		"piss":
			return _streamed > 0.4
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
