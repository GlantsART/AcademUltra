extends Control
## The developer panel of the pause menu (menu.gd, only with Game.dev). Switches, difficulty, respawn points,
## clearing the random grannies and the route list with teleport and mission start. Everything works at once.

## The HUD (its ammo counter) stays on top of the pause, so the panel ends above it (stage y ~830).
const PANEL := Rect2(0, 0, 492, 788)
const Palette := preload("res://scripts/menu_palette.gd")
## Switches: the key of Game.dev, the caption.
const SWITCHES := [["god", "Бессмертие"], ["fly", "Полёт"], ["noclip", "Noclip"], ["checkpoints", "Точки респавна"],
	["random_spawns", "Случайные бабки"], ["endless_dash", "Бесконечные рывки"], ["endless_ammo", "Бесконечные патроны"]]
## Captions of the route points by their id (StoryStart.SPOTS keys).
const NAMES := {"tsvetnoy_stop": "Цветной проезд", "tsvetnoy": "Дворы Цветного проезда", "ngu_new": "Новый корпус НГУ",
	"dorm4": "Общага №4", "comein": "Бар Co.Mein", "ilyich": "Улица Ильича (самокат)", "dom_uchenyh": "Дом учёных",
	"yarche": "Рейд у «Ярче!»"}

var _menu: CanvasLayer
var _switch_buttons := {}
var _level_button: Button
var _clear_button: Button
var _list: VBoxContainer


func _init(menu: CanvasLayer) -> void:
	_menu = menu
	position = Vector2(1160, 38)
	size = PANEL.size
	draw.connect(_paint)


var _teleports := {}   # button -> kind of its row


func _ready() -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(20, 20)
	box.size = Vector2(452, 748)
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var title := Label.new()
	title.text = "МЕНЮ РАЗРАБОТЧИКА"
	title.custom_minimum_size.y = 58
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_font_override("font", _menu.headline)
	title.add_theme_color_override("font_color", Palette.ICE)
	box.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	# the grid's columns share the width only between buttons that expand (else they collapse to the label's width)
	for item in SWITCHES:
		var b := _button("", _toggle.bind(item[0]), 18)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_switch_buttons[item[0]] = b
		grid.add_child(b)
	_level_button = _button("", _cycle_level, 18)
	_level_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_level_button)
	_clear_button = _button("Убрать случайных бабок", _clear, 18)
	box.add_child(_clear_button)
	var caption := _caption("ТОЧКИ МАРШРУТА", 24)
	caption.add_theme_color_override("font_color", Palette.ICE)
	box.add_child(caption)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	for row in _rows():
		_add_row(row)
	_refresh()


func _paint() -> void:
	_menu._brush(self, PANEL, Color(Palette.INK, 0.9), 14)
	_menu._brush(self, Rect2(19, 4, 300, 10), Palette.ICE, 7)


## A button in the menu's style: a torn dark plate that turns deep ice under the pointer or the keyboard focus
## (a white frame then). The caption is a child label, so the text can wrap.
func _button(text: String, fn: Callable, font_px := 22) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 54)
	b.flat = true
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	b.draw.connect(func():
		_menu._brush(b, Rect2(Vector2.ZERO, b.size), _plate(b), 4)
		if b.has_focus():
			b.draw_rect(Rect2(Vector2(2, 2), b.size - Vector2(4, 4)), Color.WHITE, false, 2.0))
	var label := _caption(text, font_px)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override("line_spacing", -7)   # two lines fit on the plate
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(label)
	b.pressed.connect(fn)
	return b


func _caption(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _menu.headline)
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _plate(b: Button) -> Color:
	if b.disabled:
		return Palette.INK
	return Palette.DEEP if b.has_focus() or b.is_hovered() or b.is_pressed() else Palette.PLATE


func _set_caption(b: Button, text: String, color := Color.WHITE) -> void:
	var label := b.get_child(0) as Label
	label.text = text
	label.add_theme_color_override("font_color", color)


## The switches and the level show their state in text and colour.
func _refresh() -> void:
	for item in SWITCHES:
		var on := bool(Game.dev.get(item[0]))
		_set_caption(_switch_buttons[item[0]], "%s:   %s" % [item[1], "ВКЛ" if on else "ВЫКЛ"], Palette.FROST if on else Palette.DIM)
	_set_caption(_level_button, "Сложность:   " + Game.Difficulty.LEVELS[Game.difficulty].title)
	for tp: Button in _teleports:   # immortality opens them in an ambush
		tp.disabled = _teleports[tp] == "rage" or not _on_foot()
		_set_caption(tp, "Телепорт", Color.WHITE if not tp.disabled else Color(Palette.DIM, 0.35))
		tp.queue_redraw()


func _toggle(key: String) -> void:
	if key == "checkpoints":
		_set_checkpoints(not Game.dev.checkpoints)
	else:
		Game.dev.set(key, not bool(Game.dev.get(key)))
	_refresh()


## Off: nothing is remembered and a death starts the game again. On: the current place is remembered at once.
func _set_checkpoints(on: bool) -> void:
	Game.dev.checkpoints = on
	if not on:
		Game.respawn = {}
	elif Game.director:
		Game.director._save_route()


## Next level of the list. The living grannies get its pace; the checkpoints switch follows the level.
func _cycle_level() -> void:
	Game.difficulty = (Game.difficulty + 1) % Game.Difficulty.LEVELS.size()
	if Game.director:
		for g in Game.director.grannies:
			if is_instance_valid(g):
				g.pace = Game.granny_pace()
	_set_checkpoints(Game.Difficulty.LEVELS[Game.difficulty].checkpoints)
	_refresh()


## The result is written on the button itself.
func _clear() -> void:
	var n: int = Game.director.dev_clear_random() if Game.director else -1
	_set_caption(_clear_button, "Сейчас нельзя" if n < 0 else "Убрано: %d" % n)


## Start, every route point in order, then Order 67, the revenge, the button and the escape.
func _rows() -> Array:
	var m := Game.map as MapBuilder
	var rows := [{"caption": "Начало игры", "kind": "start", "wp": -1}]
	for i in m.waypoints.size():
		var wp: Dictionary = m.waypoints[i]
		var id := String(wp["id"])
		if StoryStart.SPOTS.has(id):
			rows.append({"caption": NAMES[id], "kind": "spot", "wp": i, "spot": StoryStart.SPOTS[id],
				"riding": bool(wp.get("ride", false))})
	if m is AkademMap and m.world.sunc:
		rows.append({"caption": "Приказ 67 (СУНЦ)", "kind": "order", "spot": _at_school(m.world.sunc),
			"wp": m.waypoints.find_custom(func(w): return w.get("id") == "comein")})   # he passes the school on the way to the bar
	var dom := m.waypoints.find_custom(func(w): return w.get("id") == "dom_uchenyh")
	var last := m.waypoints.size()
	rows.append({"caption": "Месть", "kind": "rage", "wp": dom, "spot": StoryStart.SPOTS["dom_uchenyh"]})
	rows.append({"caption": "Кнопка", "kind": "button", "wp": last, "spot": StoryStart.SPOTS["yarche"]})
	rows.append({"caption": "Побег", "kind": "escape", "wp": last, "spot": StoryStart.SPOTS["yarche"]})
	return rows


## On the square, a few steps from SUNC's doors and facing them: [x, z, yaw], as in StoryStart.SPOTS.
func _at_school(sunc: Node3D) -> Array:
	var door: Vector3 = sunc.get_node("Entrance").global_position
	var out := sunc.global_basis.x
	return [door.x + out.x * 8.0, door.z + out.z * 8.0, atan2(out.x, out.z)]


func _add_row(row: Dictionary) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	_list.add_child(line)
	var caption := _caption(row.caption, 17)
	caption.custom_minimum_size = Vector2(214, 0)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_child(caption)
	var tp := _button("Телепорт", _teleport.bind(row), 16)
	tp.custom_minimum_size = Vector2(104, 40)
	_teleports[tp] = row.kind   # _refresh switches them
	line.add_child(tp)
	var start := _button("Миссия", _start_at.bind(row), 16)
	start.custom_minimum_size = Vector2(104, 40)
	line.add_child(start)


## Teleport is for a living player on his feet: at the start (the phone call too), not in the car, on the scooter,
## at the gun, in the duel or a rage, and not in an ambush (an arena) unless immortal.
func _on_foot() -> bool:
	var p := Game.player as Player
	var live := Game.state == Game.State.INTRO or Game.is_playing()
	var ambush: bool = Game.director != null and Game.director.arena_active and not Game.cheat(&"god")
	return live and p != null and not p.is_dead and p.controls_enabled and p.vehicle == null and p.mount == null \
		and p.duel == null and not (p.rage and p.rage.busy()) and not ambush


## The player moves at once; the mission, the route and the objective stay as they were.
func _teleport(row: Dictionary) -> void:
	var p := Game.player as Player
	match row.kind:
		"start":
			p.global_position = Game.map.spawn_xf.origin + Vector3(0, StoryStart.SPOT_Y, 0)
			p.velocity = Vector3.ZERO
			p.set_look(Game.map.spawn_xf.basis.get_euler().y, -0.05)
		"spot", "order":
			p.global_position = Vector3(row.spot[0], StoryStart.SPOT_Y, row.spot[1])
			p.velocity = Vector3.ZERO
			p.set_look(row.spot[2], -0.05)
		"button":
			StoryStart.at_button(Game.director)
		"escape":
			StoryStart.at_escape(Game.director)
	_close()


## The same as a respawn: the route is put into Game.respawn and the level is built again through the loading screen.
func _start_at(row: Dictionary) -> void:
	Game.respawn = {} if row.kind == "start" else _checkpoint(row)
	_close()
	Game.restart()


func _checkpoint(row: Dictionary) -> Dictionary:
	var kind: String = row.kind
	var data := {"wp": row.wp, "front": kind == "button" or kind == "escape", "reached": kind != "order",
		"x": row.spot[0], "y": StoryStart.SPOT_Y, "z": row.spot[1], "yaw": row.spot[2],
		"kills": Game.kills, "deaths": Game.deaths, "time": Game.play_time,
		"difficulty": Game.Difficulty.LEVELS[Game.difficulty].id}
	if row.get("riding", false):
		data["riding"] = true
	if kind == "rage":
		data["rage"] = true
	if kind == "escape":
		data["escape"] = true
	return data


func _close() -> void:
	_menu._back()
