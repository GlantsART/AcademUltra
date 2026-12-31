extends CanvasLayer
## The choice of difficulty, between "Начать игру" in the menu and the level. The loading screen comes after this
## screen: see Game.load_level().
const Card := preload("res://scripts/difficulty_card.gd")
const Difficulty := preload("res://scripts/difficulty.gd")
const Palette := preload("res://scripts/menu_palette.gd")
const Decor := preload("res://scripts/menu_decor.gd")
const Batch := preload("res://scripts/menu_batch.gd")
const SIZE := Vector2(1672, 941)
const AREAS := [Rect2(70, 146, 640, 132), Rect2(70, 318, 740, 138), Rect2(70, 496, 850, 146), Rect2(70, 694, 960, 148)]
const ACCENTS := [Color("76d4c4"), Palette.ICE, Color("a64dff"), Color("d9040f")]
const SOUNDS := [["hint", -14.0], ["shotgun_pump", -10.0], ["heartbeat", -2.0], ["granny_scream_2", -9.0]]
const INFO := Vector2(1130, 146)
const FLAKES := 100             # the near snow: small and clear
const FAR_FLAKES := 36          # the far snow: big, faint, behind the near one
const ICE_PAD := 24.0
const WIRE_STEPS := 48

## One snowflake: where it is, how fast it falls, how it sways, and the batch it is drawn in.
class Flake:
	var pos: Vector2
	var half: Vector2
	var speed: float
	var phase: float
	var layer: Batch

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
var _sky := Control.new()       # the dark blue of the whole window, under the snow
var _snow: Batch
var _far: Batch
var _flakes: Array[Flake] = []
var _lights := Control.new()    # the garland, redrawn about 20 times a second
var _lights_t := 0.0
var _wire := PackedVector2Array()
var _ice := ColorRect.new()     # the frost behind the back button
var _ice_paint := ShaderMaterial.new()
var _freeze: Tween


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().msaa_2d = Viewport.MSAA_4X
	var face := SystemFont.new()
	face.font_names = PackedStringArray(["Arial Black", "Arial", "DejaVu Sans"])
	face.font_weight = 900
	_headline.base_font = face
	_headline.variation_transform = Transform2D(Vector2(0.82, 0.20), Vector2(0, 1), Vector2.ZERO)
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sky)
	_sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sky.draw.connect(_paint_sky)
	_sky.resized.connect(_sky.queue_redraw)
	_snowfall()
	stage.size = SIZE
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	get_viewport().size_changed.connect(_resize)
	_resize()
	_build_garland()
	_label(stage, "ВЫБЕРИ СЛОЖНОСТЬ", 52, Vector2(76, 46))   # under the garland, which hangs along the top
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


func _exit_tree() -> void:
	get_viewport().msaa_2d = Viewport.MSAA_DISABLED


func _process(delta: float) -> void:
	var view := get_viewport().get_visible_rect().size
	_snow.count = 0
	_far.count = 0
	for flake in _flakes:
		flake.phase += delta
		flake.pos += Vector2(sin(flake.phase) * 10.0, flake.speed) * delta
		if flake.pos.y > view.y + 8.0:
			flake.pos = Vector2(randf() * view.x, -8.0)
		flake.pos.x = wrapf(flake.pos.x, 0.0, view.x)
		flake.layer.put(flake.pos, flake.half)
	_snow.flush()
	_far.flush()
	_lights_t -= delta
	if _lights_t <= 0.0:
		_lights_t = 0.05
		_lights.queue_redraw()


func _resize() -> void:
	var view := get_viewport().get_visible_rect().size
	stage.scale = Vector2.ONE * minf(view.x / SIZE.x, view.y / SIZE.y)
	stage.position = (view - SIZE * stage.scale) / 2


## A very dark blue with a slight gradient: the night of the poster. It covers the bars beside the 16:9 stage too.
func _paint_sky() -> void:
	var view := _sky.size
	var top := Palette.FIELD
	var bottom := Palette.INK
	_sky.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(view.x, 0), view, Vector2(0, view.y)]),
		PackedColorArray([top, top, bottom, bottom]))


## Two batches for the whole window: a slow snowfall, the far one behind the near one and behind everything else.
func _snowfall() -> void:
	_far = Batch.new(Color(Palette.FROST, 0.14), FAR_FLAKES)
	_snow = Batch.new(Color(Palette.SNOW, 0.7), FLAKES)
	_sky.add_child(_far)
	_sky.add_child(_snow)
	var view := get_viewport().get_visible_rect().size
	for i in FLAKES + FAR_FLAKES:
		var far := i >= FLAKES
		var flake := Flake.new()
		flake.layer = _far if far else _snow
		flake.pos = Vector2(randf() * view.x, randf() * view.y)
		var radius: float = ([5.0, 6.5, 8.0] if far else [1.8, 2.6, 3.6])[i % 3]
		flake.half = Vector2.ONE * radius
		flake.speed = 6.0 + 2.0 * radius if far else 14.0 + 12.0 * radius   # the big ones fall a little faster
		flake.phase = randf() * TAU
		_flakes.append(flake)


## The garland hangs along the top edge, under the headline's line: a gentle sag between the two sides.
func _build_garland() -> void:
	for i in WIRE_STEPS + 1:
		var x := SIZE.x * float(i) / WIRE_STEPS
		var t := (x - SIZE.x * 0.5) / (SIZE.x * 0.5)
		_wire.append(Vector2(x, 9.0 + 16.0 * (1.0 - t * t)))
	_lights.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lights.size = SIZE
	_lights.draw.connect(_draw_garland)
	stage.add_child(_lights)


func _draw_garland() -> void:
	Decor.garland(_lights, _wire, Time.get_ticks_msec() / 1000.0)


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
	for i in Difficulty.LEVELS[0].info.size():
		_rows.append(_label(info, "", 25, Vector2(42, i * 114), Palette.DIM))
		_values.append(_label(info, "", 50, Vector2(42, 28 + i * 114)))


func _build_back() -> void:
	back = Button.new()
	back.text = "НАЗАД   /   ESC"
	back.accessibility_name = "Назад"
	back.position = Vector2(1166, 776)
	back.size = Vector2(330, 62)
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back.add_theme_font_override("font", _headline)
	back.add_theme_font_size_override("font_size", 27)
	for state in ["normal", "hover", "pressed", "focus"]:
		back.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	back.add_theme_color_override("font_color", Palette.DIM)
	for state in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		back.add_theme_color_override(state, Color.WHITE)
	# the white lettering keeps a dark edge on the bright ice
	back.add_theme_color_override("font_outline_color", Palette.INK)
	back.add_theme_constant_override("outline_size", 6)
	# the frost behind it: a plate a pad larger than the button, frozen while it has the focus
	_ice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ice.position = back.position - Vector2.ONE * ICE_PAD
	_ice.size = back.size + Vector2.ONE * ICE_PAD * 2.0
	_ice_paint.shader = preload("res://scripts/menu_ice.gdshader")
	_ice_paint.set_shader_parameter("size", back.size)
	_ice_paint.set_shader_parameter("pad", ICE_PAD)
	_ice_paint.set_shader_parameter("frost", 0.0)
	_ice_paint.set_shader_parameter("plate", Color(Palette.PLATE, 0.9))
	_ice.material = _ice_paint
	stage.add_child(_ice)
	back.mouse_entered.connect(back.grab_focus)
	back.mouse_exited.connect(back.release_focus)
	back.focus_entered.connect(_freeze_to.bind(1.0))
	back.focus_exited.connect(_freeze_to.bind(0.0))
	back.pressed.connect(_leave)
	stage.add_child(back)


## The button freezes over while it has the focus and thaws when it loses it.
func _freeze_to(amount: float) -> void:
	if _freeze:
		_freeze.kill()
	_freeze = create_tween()
	_freeze.tween_property(_ice_paint, "shader_parameter/frost", amount, 0.5)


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
	_ice.hide()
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
