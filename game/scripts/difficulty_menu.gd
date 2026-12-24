extends CanvasLayer
## The choice of difficulty, between "Начать игру" in the menu and the level. The loading screen, once there is one,
## comes after this screen: see Game.load_level().
const Card := preload("res://scripts/difficulty_card.gd")
const Difficulty := preload("res://scripts/difficulty.gd")
const SIZE := Vector2(1672, 941)
const RED := Color("ed1622")
const AREAS := [Rect2(70, 146, 640, 132), Rect2(70, 318, 740, 138), Rect2(70, 496, 850, 146), Rect2(70, 694, 960, 148)]
const ACCENTS := [Color("76d4c4"), Color("ed1622"), Color("a64dff"), Color("d9040f")]
const SOUNDS := [["hint", -14.0], ["shotgun_pump", -10.0], ["heartbeat", -2.0], ["granny_scream_2", -9.0]]
const INFO := Vector2(1130, 146)

var stage := Control.new()
var cards: Array[Card] = []
var back: Button
var shown := -1                 # the level whose information is on the screen
var info := Control.new()
var _rows: Array[Label] = []
var _values: Array[Label] = []
var _chosen := false
var _headline := FontVariation.new()
var _slide: Tween


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var face := SystemFont.new()
	face.font_names = PackedStringArray(["Arial Black", "Arial", "DejaVu Sans"])
	face.font_weight = 900
	_headline.base_font = face
	_headline.variation_transform = Transform2D(Vector2(0.82, 0.20), Vector2(0, 1), Vector2.ZERO)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.size = SIZE
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	get_viewport().size_changed.connect(_resize)
	_resize()
	_label(stage, "ВЫБЕРИ СЛОЖНОСТЬ", 52, Vector2(76, 26))
	for i in Difficulty.LEVELS.size():
		var card := Card.new()
		card.setup(i, AREAS[i])
		card.pressed.connect(_choose.bind(i))
		card.focus_entered.connect(_show_info.bind(i))
		card.focus_exited.connect(_hide_info.bind(i))
		stage.add_child(card)
		cards.append(card)
	_build_info()
	_build_back()


func _resize() -> void:
	var view := get_viewport().get_visible_rect().size
	stage.scale = Vector2.ONE * minf(view.x / SIZE.x, view.y / SIZE.y)
	stage.position = (view - SIZE * stage.scale) / 2


func _label(parent: Control, text: String, height: int, at: Vector2, color := Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_override("font", _headline)
	label.add_theme_font_size_override("font_size", height)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _build_info() -> void:
	info.position = INFO
	info.size = Vector2(500, 560)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.hide()
	stage.add_child(info)
	# a ragged blade along the left edge, in the colour of the level
	info.draw.connect(func() -> void:
		if shown < 0:
			return
		var points := PackedVector2Array([Vector2(0, -8)])
		for i in 15:
			points.append(Vector2(14.0 if i % 2 else 7.0, i * 38.0))
		points.append(Vector2(-4, 566))
		info.draw_colored_polygon(points, ACCENTS[shown]))
	for i in 4:
		_rows.append(_label(info, "", 25, Vector2(42, i * 140), Color("a29ca6")))
		_values.append(_label(info, "", 50, Vector2(42, 28 + i * 140)))


func _build_back() -> void:
	back = Button.new()
	back.text = "НАЗАД   /   ESC"
	back.accessibility_name = "Назад"
	back.position = Vector2(1166, 776)
	back.size = Vector2(330, 62)
	back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back.add_theme_font_override("font", _headline)
	back.add_theme_font_size_override("font_size", 27)
	for state in ["normal", "hover", "pressed", "focus"]:
		back.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	back.add_theme_color_override("font_color", Color("a29ca6"))
	for state in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		back.add_theme_color_override(state, RED)
	back.mouse_entered.connect(back.grab_focus)
	back.mouse_exited.connect(back.release_focus)
	back.pressed.connect(_leave)
	stage.add_child(back)


func _show_info(level: int) -> void:
	if _chosen:
		return
	shown = level
	var rows: Array = Difficulty.LEVELS[level].info
	for i in rows.size():
		_rows[i].text = String(rows[i][0]).to_upper()
		_values[i].text = String(rows[i][1]).to_upper()
		_values[i].add_theme_color_override("font_color", Color.WHITE if rows[i][2] else Color("ff3b45"))
	info.show()
	info.queue_redraw()
	if _slide:
		_slide.kill()
	info.position = INFO + Vector2(46, 0)
	info.modulate.a = 0.0
	_slide = create_tween().set_parallel().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_slide.tween_property(info, "position", INFO, 0.22)
	_slide.tween_property(info, "modulate:a", 1.0, 0.12)
	Audio.play(SOUNDS[level][0], SOUNDS[level][1], 0.05)


func _hide_info(level: int) -> void:
	if shown == level and not _chosen:
		shown = -1
		info.hide()


## Only the chosen button stays on the screen while the level loads.
func _choose(level: int) -> void:
	if _chosen:
		return
	_chosen = true
	for card in cards:
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.visible = card.level == level
	back.hide()
	await get_tree().process_frame
	await get_tree().process_frame
	Game.new_game(level)


func _leave() -> void:
	if not _chosen:
		_chosen = true
		get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _input(event: InputEvent) -> void:
	if _chosen:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()
	elif get_viewport().gui_get_focus_owner() == null and (event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up")
			or event.is_action_pressed("ui_focus_next")):
		get_viewport().set_input_as_handled()
		cards[Difficulty.NORMAL].grab_focus()   # the keyboard starts from the usual level
