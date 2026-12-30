extends CanvasLayer

const ART := preload("res://assets/ui/menu.png")
const SIZE := Vector2(1672,941)
const TITLES := ["Начать игру","Продолжить игру","Достижения","Настройки","О разработчиках","Выйти"]
const Palette := preload("res://scripts/menu_palette.gd")
const Decor := preload("res://scripts/menu_decor.gd")
const INK := Palette.INK
var stage := Control.new()
var page:Control
var focus:Button
var resume_mode := false
var _up := Callable()   # opens the page this one was opened from; empty: back to the menu or to the game
const Poster := preload("res://scripts/menu_action.gd")
const DevMenu := preload("res://scripts/dev_menu.gd")
const Controls := preload("res://scripts/controls.gd")
const AchievementsPage := preload("res://scripts/achievements_page.gd")
var action:Poster
var paint := ShaderMaterial.new()
var headline := FontVariation.new()
## Freeze of the title buttons (0 thawed .. 1 frozen), read by menu.gdshader.
var frost := PackedFloat32Array([0,0,0,0,0,0])
var _buttons: Array[Button] = []
var _decor: Array = []
var _black: ColorRect

## The command line level starts on the first menu visit of this launch only: after a victory the menu must show.
static var _launch_level_done := false
## Secret developer mode: three clicks on each developer's name in «О разработчиках», then a click on the title.
static var dev_open := false
static var _clicks := {"KekerDev": 0, "Lirow_Dango": 0}
## The title's letters on the poster (stage coordinates 1672x941).
const TITLE_RECT := Rect2(340, 8, 1055, 122)

func _ready() -> void:
	if not resume_mode and not _launch_level_done and not OS.get_cmdline_user_args().is_empty():
		_launch_level_done = true
		stage.free()
		Game.load_level.call_deferred(false)
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var face := SystemFont.new()
	face.font_names = PackedStringArray(["Arial Black","Arial","DejaVu Sans"])
	face.font_weight = 900
	headline.base_font = face
	headline.variation_transform = Transform2D(Vector2(0.82,0.20),Vector2(0,1),Vector2.ZERO)
	if resume_mode:
		_show_hud(false)   # its sight and objective would lie on the pages
		add_child(stage)
		stage.size = SIZE
		get_viewport().size_changed.connect(_resize)
		_resize()
		return
	get_viewport().msaa_2d = Viewport.MSAA_4X   # smooth edges of the drawn decorations, in the menu only
	# the bars beside the 16:9 stage: the colour of the poster's own edge
	_black = ColorRect.new()
	_black.color = Color("0d0d12")
	add_child(_black)
	add_child(stage)
	stage.clip_contents = true
	stage.size = SIZE
	get_viewport().size_changed.connect(_resize)
	_resize()
	var art := TextureRect.new()
	art.texture = ART
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.size = SIZE
	var can_continue := not Game.checkpoint().is_empty()
	paint.shader = preload("res://scripts/menu.gdshader")
	paint.set_shader_parameter("yard",preload("res://assets/ui/menu_yard.png"))
	paint.set_shader_parameter("art",ART)
	paint.set_shader_parameter("word",preload("res://assets/ui/menu_achievements.png"))
	paint.set_shader_parameter("frost",frost)
	paint.set_shader_parameter("saved",can_continue)
	art.material = paint
	stage.add_child(art)
	# decorations behind the grannies, then the action, then the decorations in front of them
	var back := Decor.new()
	art.add_child(back)
	action = Poster.new()
	art.add_child(action)
	var front := Decor.new(true)
	art.add_child(front)
	_decor = [back,front]
	art.gui_input.connect(_poster_input)
	var actions := [_start.bind(false),_start.bind(true),_achievements,_settings,_credits,get_tree().quit]
	for i in TITLES.size():
		var b := Button.new()
		b.name = TITLES[i]
		b.accessibility_name = TITLES[i]
		b.flat = true
		b.position = Vector2(30,252+i*102)
		b.size = Vector2([408,401,408,338,410,300][i],88)
		for state in ["focus","normal","hover","pressed","disabled"]:
			b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		b.disabled = i == 1 and not can_continue
		if b.disabled:   # the keyboard passes it by
			b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_ARROW if b.disabled else Control.CURSOR_POINTING_HAND
		if not b.disabled:
			b.mouse_entered.connect(_hover.bind(b))
		b.focus_entered.connect(func(): focus = b)
		b.pressed.connect(actions[i])
		stage.add_child(b)
		_buttons.append(b)
		if i == 0:
			b.grab_focus(true)   # for the arrow keys; it does not look chosen yet
	# the theme goes on through the difficulty screen and back, it does not restart
	Audio.play_music_continue("menu_theme",true,-12)

func _exit_tree() -> void:
	if resume_mode:
		_show_hud(true)
	else:
		get_viewport().msaa_2d = Viewport.MSAA_DISABLED

func _resize() -> void:
	var view := get_viewport().get_visible_rect().size
	if _black:
		_black.size = view
	stage.scale = Vector2.ONE * minf(view.x/SIZE.x,view.y/SIZE.y)
	stage.position = (view-SIZE*stage.scale)/2

func _process(dt: float) -> void:
	if _buttons.is_empty():
		return
	# the button under the mouse, or the one reached with the keys (its focus is not a hidden one), freezes
	var chosen := -1
	if not page:
		chosen = _buttons.find_custom(func(b: Button) -> bool: return b.has_focus(true))
		if chosen < 0:
			chosen = _buttons.find_custom(func(b: Button) -> bool: return b.is_hovered() and not b.disabled)
	for i in frost.size():
		var goal := 1.0 if i == chosen else 0.0
		frost[i] = move_toward(frost[i], goal, dt / (0.35 if goal > frost[i] else 0.25))
	paint.set_shader_parameter("frost",frost)

func _hover(button:Button) -> void:
	if not page:
		button.grab_focus(true)

func _poster_input(event:InputEvent) -> void:
	if not page and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if dev_open and TITLE_RECT.has_point(event.position):
			Game.new_dev_game()
			return
		action.click(event.position)

func _start(load_save:bool) -> void:
	if load_save:
		Game.continue_game()
	else:
		get_tree().change_scene_to_file("res://scenes/difficulty.tscn")

func _unhandled_input(event:InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and page:
		get_viewport().set_input_as_handled()
		_back()
	elif is_instance_valid(_scroll) and (event.is_action_pressed("ui_down",true) or event.is_action_pressed("ui_up",true)):
		_scroll.scroll_vertical += roundi(AchievementsPage.ROW) * (1 if event.is_action_pressed("ui_down",true) else -1)

func _back() -> void:
	if _up.is_valid():
		var up := _up
		_up = Callable()
		_close_page()
		up.call()
		return
	if action:
		action.set_overlay(false)
	for d in _decor:
		d.set_overlay(false)
		d.visible = true
	for child in stage.get_children():
		if child is Button:
			child.focus_mode = Control.FOCUS_NONE if child.disabled else Control.FOCUS_ALL
	_close_page()
	if resume_mode:
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		queue_free()
	elif focus:
		focus.grab_focus(true)

func _show_hud(on: bool) -> void:
	if is_instance_valid(Game.hud):
		Game.hud.visible = on

## Opens a page from another one. up: how to come back to that one, with its own way back.
func _goto(open: Callable, up := Callable()) -> void:
	if page:
		_close_page()
	_up = up
	open.call()

func _close_page() -> void:
	_captured = ""
	page.hide()
	page.queue_free()
	page = null

func _label(parent:Control, title:String, font_size:int = 27) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size",font_size)
	parent.add_child(label)
	return label

# A fixed seed keeps the torn silhouette stable while controls redraw.
func _brush(canvas:Control, rect:Rect2, color:Color, rough:float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 217
	var points := PackedVector2Array()
	var skew := minf(rect.size.y*0.27,44)
	var corners := [rect.position+Vector2(skew,0), Vector2(rect.end.x,rect.position.y),
		rect.end-Vector2(skew,0), Vector2(rect.position.x,rect.end.y)]
	for side in 4:
		var a:Vector2 = corners[side]
		var b:Vector2 = corners[(side+1)%4]
		var count := maxi(4,int(a.distance_to(b)/9))
		for i in count:
			var pos := a.lerp(b,float(i)/count)
			var jitter := rng.randf_range(-rough,rough) if i>0 and i<count-1 else 0.0
			if side%2:
				pos.x += jitter * 2.4
			else:
				pos.y += jitter * 0.42
			points.append(pos)
	canvas.draw_colored_polygon(points,color)

## Gives a button a frozen body under its label (menu_ice.gdshader). It freezes while the mouse is on the button or the keys have brought the focus to it.
static func freeze_body(b: Button, pad := 24.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/menu_ice.gdshader")
	mat.set_shader_parameter("pad",pad)
	mat.set_shader_parameter("plate",Palette.PLATE)
	mat.set_shader_parameter("frost",0.0)
	var body := ColorRect.new()
	body.material = mat
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# keeps freezing on the pause screen
	body.process_mode = Node.PROCESS_MODE_ALWAYS
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.offset_left = -pad
	body.offset_top = -pad
	body.offset_right = pad
	body.offset_bottom = pad
	b.add_child(body)
	b.move_child(body,0)
	var resize := func() -> void:
		mat.set_shader_parameter("size",b.size)
	b.resized.connect(resize)
	resize.call()
	var melt := func() -> void:
		var goal := 1.0 if b.has_focus(true) or b.is_hovered() else 0.0
		if goal == body.get_meta("frost_goal", 0.0):
			return
		body.set_meta("frost_goal",goal)
		var now: float = mat.get_shader_parameter("frost")
		if body.has_meta("melt"):
			(body.get_meta("melt") as Tween).kill()
		if goal == now:
			return
		var tw := body.create_tween()
		body.set_meta("melt",tw)
		tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("frost",v),now,goal,0.35 if goal > now else 0.25)
	b.focus_entered.connect(melt)
	b.focus_exited.connect(melt)
	b.mouse_entered.connect(melt)
	b.mouse_exited.connect(melt)
	b.draw.connect(melt)
	return mat

func _action(parent:Control,title:String,fn:Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(318,61)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.accessibility_name = title
	for key in ["normal","hover","pressed","focus"]:
		b.add_theme_stylebox_override(key,StyleBoxEmpty.new())
	freeze_body(b)
	var label := _label(b,title,26)
	label.add_theme_font_override("font",headline)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.mouse_entered.connect(b.grab_focus.bind(true))
	if fn.is_valid():
		b.pressed.connect(fn)
	parent.add_child(b)
	return b

func _panel(title:String, area := Vector2(1120,865), dev_side := false) -> VBoxContainer:
	if not resume_mode:
		action.set_overlay(true)
		for d in _decor:
			d.set_overlay(true)
		# the front decorations leave the screen under a panel
		if _decor.size() > 1:
			_decor[1].visible = false
	for child in stage.get_children():
		if child is Button:
			child.focus_mode = Control.FOCUS_NONE
	var shade := Control.new()
	shade.size = SIZE
	# three stages wide and high: the pause darkens the strips beside the 16:9 stage too (16:10, 4:3, 21:9 screens)
	var dim := ColorRect.new()
	dim.color = Color(0,0,0,0.67)
	dim.position = -SIZE
	dim.size = SIZE*3
	shade.add_child(dim)
	stage.add_child(shade)
	page = shade
	var card := Control.new()
	card.name = "Card"
	card.size = area
	card.position = Vector2((SIZE.x-area.x)/2,(SIZE.y-area.y)/2)
	# the developer panel stands at the right side of the pause
	if dev_side:
		shade.add_child(DevMenu.new(self))
	shade.add_child(card)
	card.draw.connect(func():
		_brush(card,Rect2(Vector2.ZERO,area),Color(INK,0.94),14)
		_brush(card,Rect2(area.x-524,area.y-14,472,11),Palette.ICE,7)
		_brush(card,Rect2(53,32,minf(575,area.x-265),77),Palette.DEEP,10)
		for i in 3:
			_brush(card,Rect2(area.x-183+41*i,43,34,51),Palette.ICE,2))
	var box := VBoxContainer.new()
	box.position = Vector2(110,30)
	box.size = area-Vector2(220,64)
	box.add_theme_constant_override("separation",12)
	card.add_child(box)
	var heading := _label(box,title,43)
	heading.custom_minimum_size.y = 81
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_theme_font_override("font",headline)
	box.add_child(Control.new())
	_top(card)
	return box

## A snow cap on the top edge of the card and a garland under it, redrawn about 20 times a second.
func _top(card: Control) -> void:
	var top := Control.new()
	top.size = Vector2(card.size.x,60)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.draw.connect(_draw_top.bind(top))
	var clock := Timer.new()
	clock.wait_time = 0.05
	clock.process_mode = Node.PROCESS_MODE_ALWAYS
	clock.timeout.connect(top.queue_redraw)
	top.add_child(clock)
	card.add_child(top)
	clock.start()

## The snow on the card's top edge: a lumpy lower edge, drips, icicles, thinning out at both ends.
func _draw_top(top: Control) -> void:
	# fixed seed: the snow keeps its shape between redraws
	var rng := RandomNumberGenerator.new()
	rng.seed = 73
	var width := top.size.x
	var n := int((width + 20.0) / 6.0) + 1
	var raw := PackedFloat32Array()
	for i in n:
		raw.append(rng.randf())
	var xs := PackedFloat32Array()
	var ups := PackedVector2Array()
	var lows := PackedFloat32Array()
	for i in n:
		var x := -10.0 + 6.0 * i
		var s := (raw[i] * 2.0 + raw[maxi(i - 1, 0)] + raw[mini(i + 1, n - 1)]) / 4.0
		var lump := 0.5 + 0.5 * sin(i * 0.31 + 1.7)
		var taper := (1.0 - smoothstep(width - 80.0, width, x)) * smoothstep(-10.0, 70.0, x)
		xs.append(x)
		# the bumpy top of the drift, above the card's edge; it thins out at both ends
		# a thin base keeps the outline from collapsing at the ends
		ups.append(Vector2(x, -(1.5 + (16.0 * s + 10.0 * lump) * taper)))
		lows.append(0.5 + (1.5 + 4.0 * s) * taper)
	# a few drips hang lower
	for k in 5:
		var c := rng.randi_range(8, n - 9)
		for j in range(-3, 4):
			lows[c + j] += 9.0 * (1.0 - absf(j) / 4.0)
	var low := PackedVector2Array()
	var shadow := PackedVector2Array()
	var mid := PackedVector2Array()
	for i in n:
		low.append(Vector2(xs[i], lows[i]))
		shadow.append(Vector2(xs[i], lows[i] + 2.0))
		mid.append(Vector2(xs[i], lerpf(ups[i].y, lows[i], 0.45)))
	# three tones: ICE shadow under, FROST body, SNOW lit top
	top.draw_colored_polygon(_mound(ups, shadow), Palette.ICE)
	top.draw_colored_polygon(_mound(ups, low), Palette.FROST)
	top.draw_colored_polygon(_mound(ups, mid), Palette.SNOW)
	# icicles under the lower edge
	for k in 9:
		var i := rng.randi_range(3, n - 4)
		var len := rng.randf_range(4.0, 11.0)
		if lows[i] < 4.0:
			continue
		var x := xs[i] + 3.0
		var y := lows[i] - 1.0
		top.draw_colored_polygon(PackedVector2Array([Vector2(x - 2.4, y), Vector2(x + 2.4, y), Vector2(x + 0.2, y + len)]), Palette.FROST)
		top.draw_colored_polygon(PackedVector2Array([Vector2(x - 1.0, y + len * 0.55), Vector2(x + 1.0, y + len * 0.55), Vector2(x + 0.2, y + len)]), Palette.ICE)
	var wire := PackedVector2Array()
	for i in 25:
		var t := float(i) / 24.0
		wire.append(Vector2(30 + (width - 60.0) * t, 12.0 + 10.0 * sin(PI * t)))
	Decor.garland(top, wire, Time.get_ticks_msec() / 1000.0)

## One closed outline: the top edge from left to right, then the lower edge back.
func _mound(upper: PackedVector2Array, lower: PackedVector2Array) -> PackedVector2Array:
	var poly := upper.duplicate()
	for i in range(lower.size() - 1, -1, -1):
		poly.append(lower[i])
	return poly

func _footer(box:VBoxContainer) -> HBoxContainer:
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",30)
	box.add_child(row)
	_action(row,"НАЗАД   /   ESC",_back).grab_focus(true)
	return row

## Pushes the next button of a footer to the right edge.
func _gap(row:HBoxContainer) -> void:
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)

## The pause: four buttons one under another, the developer panel beside them (dev_menu.gd).
func _pause() -> void:
	var box := _panel("ПАУЗА",Vector2(560,560),Game.dev != null)
	box.add_theme_constant_override("separation",20)
	var first: Button = null
	for item in [["ПРОДОЛЖИТЬ",_back],["НАСТРОЙКИ",_goto.bind(_settings,_pause)],
			["ДОСТИЖЕНИЯ",_goto.bind(_achievements,_pause)],["ГЛАВНОЕ МЕНЮ",_home]]:
		var b := _action(box,item[0],item[1])
		b.custom_minimum_size.y = 68
		b.name = item[0]
		if first == null:
			first = b
	first.grab_focus(true)

func _home() -> void:
	Game.to_menu()

var _scroll: ScrollContainer   # the list of achievements: the arrow keys move it

func _achievements() -> void:
	var box := _panel("  ДОСТИЖЕНИЯ")
	var percent := _label(box.get_parent(),"",38)
	percent.name = "Percent"
	percent.add_theme_font_override("font",headline)
	percent.add_theme_color_override("font_color",Palette.ICE)
	percent.position = Vector2(690,41)
	percent.size = Vector2(220,54)
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	percent.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# wider than the column of the settings: two columns of rows
	box.position.x = 80
	box.size.x = 960
	var summary := AchievementsPage.Summary.new(AchievementsPage.make_text_font())
	box.add_child(summary)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_scroll)
	_scroll_look(_scroll.get_v_scroll_bar())
	var list := AchievementsPage.new(headline)
	_scroll.add_child(list)
	var row := _footer(box)
	(box.get_child(row.get_index()-1) as Control).size_flags_vertical = Control.SIZE_FILL   # the list takes all the room
	var show_state := func() -> void:
		percent.text = "%d%%" % Achievements.summary().percent
		summary.queue_redraw()
		list.queue_redraw()
	show_state.call()
	_reset_button(row,"ResetAchievements","СБРОСИТЬ ДОСТИЖЕНИЯ","ДОСТИЖЕНИЯ СБРОШЕНЫ",func() -> void:
		Achievements.reset()
		show_state.call())

func _scroll_look(bar:VScrollBar) -> void:
	bar.custom_minimum_size.x = 12
	for state in ["scroll","scroll_focus","grabber","grabber_highlight","grabber_pressed"]:
		var look := StyleBoxFlat.new()
		look.bg_color = Palette.PLATE if state.begins_with("scroll") else Palette.ICE if state == "grabber" else Palette.FROST
		look.set_corner_radius_all(4)
		look.content_margin_left = 6
		look.content_margin_right = 6
		bar.add_theme_stylebox_override(state,look)

## The first press only asks; the second one within RESET_TIME erases.
const RESET_TIME := 4.0
func _reset_button(row:HBoxContainer,id:String,text:String,done:String,erase:Callable) -> void:
	_gap(row)
	var b := _action(row,text,Callable())
	b.name = id
	b.custom_minimum_size.x = 420
	var label := b.get_child(1) as Label
	label.add_theme_font_size_override("font_size",22)
	var asked := [0]   # msec of the first press, 0: not asked
	b.pressed.connect(func() -> void:
		if asked[0] > 0:
			asked[0] = 0
			erase.call()
			label.text = done
			label.remove_theme_color_override("font_color")
			return
		var now := Time.get_ticks_msec()
		asked[0] = now
		label.text = "ТОЧНО? НАЖМИ ЕЩЁ РАЗ"
		label.add_theme_color_override("font_color",WARN)
		get_tree().create_timer(RESET_TIME).timeout.connect(func() -> void:
			if is_instance_valid(label) and asked[0] == now:
				asked[0] = 0
				label.text = text
				label.remove_theme_color_override("font_color")))

const WARN := Color("ff8a7a")
const KEYS_NOTE := "Нажми на клавишу, чтобы сменить её. Колесо мыши всегда меняет оружие, Esc — пауза."
var _captured := ""   # the action that waits for its new key
var _key_buttons := {}
var _key_note: Label

## The keys: two columns of actions, a press on a key waits for the new one (_input).
func _controls() -> void:
	var box := _panel("  УПРАВЛЕНИЕ")
	box.add_theme_constant_override("separation",7)
	box.position.x = 80
	box.size.x = 960
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",26)
	grid.add_theme_constant_override("v_separation",6)
	box.add_child(grid)
	_key_buttons = {}
	var half := ceili(Controls.ACTIONS.size()/2.0)
	for i in Controls.ACTIONS.size():
		var item: Array = Controls.ACTIONS[floori(i/2.0) + (half if i%2 else 0)]
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(467,47)
		grid.add_child(row)
		var caption := _label(row,item[1],21)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.add_theme_font_override("font",AchievementsPage.make_text_font())
		var b := Button.new()
		b.name = item[0]
		b.custom_minimum_size = Vector2(196,44)
		b.clip_text = true
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_override("font",headline)
		b.add_theme_font_size_override("font_size",20)
		for state in ["normal","hover","pressed","focus"]:
			var field := StyleBoxFlat.new()
			field.bg_color = Palette.FIELD if state == "normal" else Palette.DEEP
			field.skew = Vector2(.16,0)
			field.border_width_left = 5
			field.border_color = Palette.ICE
			b.add_theme_stylebox_override(state,field)
		b.pressed.connect(_capture.bind(item[0]))
		row.add_child(b)
		_key_buttons[item[0]] = b
	_key_note = _label(box,"",18)
	_key_note.custom_minimum_size.y = 34
	_key_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_key_note.add_theme_font_override("font",AchievementsPage.make_text_font())
	_show_keys(KEYS_NOTE)
	_reset_button(_footer(box),"ResetControls","ВЕРНУТЬ ОБЫЧНЫЕ","ВСЁ КАК БЫЛО",func() -> void:
		Controls.reset()
		Prefs.save_controls()
		_show_keys(KEYS_NOTE))

func _show_keys(note:String, color := Palette.DIM) -> void:
	for id in _key_buttons:
		_key_buttons[id].text = Controls.key(id)
		_key_buttons[id].remove_theme_color_override("font_color")
	_key_note.text = note
	_key_note.add_theme_color_override("font_color",color)

func _capture(id:String) -> void:
	_show_keys("%s: нажми новую клавишу или кнопку мыши. Esc — отмена." % Controls.title(id),Palette.ICE)
	_captured = id
	_key_buttons[id].text = "НАЖМИ…"
	_key_buttons[id].add_theme_color_override("font_color",WARN)

## While a key is awaited nothing else gets the keyboard and the mouse buttons.
func _input(event:InputEvent) -> void:
	if _captured == "" or not (event is InputEventKey or event is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey and event.physical_keycode == KEY_ESCAPE:
		_captured = ""
		_show_keys(KEYS_NOTE)
		return
	if not Controls.allowed(event):
		_key_note.text = "Эту клавишу занять нельзя, выбери другую. Esc — отмена."
		_key_note.add_theme_color_override("font_color",WARN)
		return
	var id := _captured
	var holder := Controls.refused(id,event)
	if holder != "":
		_key_note.text = "На ней «%s», ручнику она не подойдёт. Выбери другую, Esc — отмена." % Controls.title(holder)
		_key_note.add_theme_color_override("font_color",WARN)
		return
	_captured = ""
	var moved := Controls.assign(id,event).map(func(other:String) -> String:
		return "«%s» теперь на %s" % [Controls.title(other),Controls.key(other)])
	Prefs.save_controls()
	if moved.is_empty():
		_show_keys(KEYS_NOTE)
	else:
		_show_keys("Клавиша была занята: %s." % ", ".join(PackedStringArray(moved)),Palette.ICE)

func _credits() -> void:
	var box := _panel("О РАЗРАБОТЧИКАХ")
	box.add_theme_constant_override("separation",8)
	var team := _label(box,"Abstergo Team",72)
	team.add_theme_font_override("font",headline)
	team.draw.connect(func(): _brush(team,Rect2(0,team.size.y,460,6),Palette.ICE,4))
	for person in ["KekerDev","Lirow_Dango","Neko"]:
		var heading: String = {"KekerDev": "РАЗРАБОТЧИКИ", "Neko": "ТЕСТИРОВЩИК"}.get(person,"")
		if heading != "":
			var role := _label(box,heading,25)
			role.add_theme_font_override("font",headline)
			role.modulate = Palette.ICE
		var label := _label(box,person,40)
		label.add_theme_font_override("font",headline)
		if not _clicks.has(person):
			continue   # not a part of the secret
		# no hover or pointer: only the clicks on the text count (the label is as wide as its text)
		label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		label.gui_input.connect(_name_click.bind(person))

	var toggle := Button.new()
	toggle.text = "Секретные разработчики ►"
	toggle.toggle_mode = true
	toggle.flat = true
	toggle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	toggle.add_theme_font_size_override("font_size",24)
	toggle.add_theme_color_override("font_color",Palette.DIM)
	toggle.add_theme_color_override("font_pressed_color",Palette.FROST)
	toggle.add_theme_color_override("font_hover_color",Color.WHITE)
	for state in ["normal","pressed","hover","hover_pressed"]:
		toggle.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	box.add_child(toggle)
	var list := VBoxContainer.new()
	list.hide()
	list.add_theme_constant_override("separation",6)
	box.add_child(list)
	var claude := preload("res://assets/ui/claude.svg")
	var chatgpt := preload("res://assets/ui/openai.svg")
	var deepseek := preload("res://assets/ui/deepseek.svg")
	for entry in [[claude,"Claude Sonnet 5.5"],[claude,"Claude Opus 5.5"],
			[chatgpt,"ChatGPT Sol 6.2"],[chatgpt,"ChatGPT Astra 6.3"],
			[deepseek,"DeepSeek v4.1 Flash 1214"]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",16)
		list.add_child(row)
		var logo := TextureRect.new()
		logo.texture = entry[0]
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.custom_minimum_size = Vector2(36,36)
		row.add_child(logo)
		_label(row,entry[1],25)
	toggle.toggled.connect(func(open:bool):
		list.visible = open
		toggle.text = "Секретные разработчики " + ("▼" if open else "►"))
	_footer(box)

func _name_click(event:InputEvent, person:String) -> void:
	if dev_open or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	_clicks[person] += 1
	if _clicks["KekerDev"] >= 3 and _clicks["Lirow_Dango"] >= 3:
		dev_open = true
		Audio.play("hint", -12.0, 0.0)

func _row(box:Control,title:String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 45
	box.add_child(row)
	var caption := _label(row,title.to_upper(),23)
	caption.add_theme_font_override("font",headline)
	caption.custom_minimum_size.x = 420
	return row

func _slider(box:Control,key:String,title:String,low:int,high:int) -> void:
	var row := _row(box,title)
	var slider := HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = low
	slider.max_value = high
	slider.value = Prefs.values[key]
	var fill := StyleBoxFlat.new()
	fill.bg_color = Palette.ICE
	fill.content_margin_top = 4
	fill.skew = Vector2(0.3,0)
	fill.content_margin_bottom = 5
	var rail := fill.duplicate() as StyleBoxFlat
	rail.bg_color = Palette.PLATE
	slider.add_theme_stylebox_override("slider",rail)
	for state in ["grabber_area","grabber_area_highlight"]:
		slider.add_theme_stylebox_override(state,fill)
	var handle := GradientTexture2D.new()
	handle.width = 9
	handle.height = 23
	handle.gradient = Gradient.new()
	handle.gradient.colors = PackedColorArray([Color.WHITE,Color.WHITE])
	for state in ["grabber","grabber_highlight"]:
		slider.add_theme_icon_override(state,handle)
	row.add_child(slider)
	var value := _label(row,"")
	value.add_theme_font_override("font",headline)
	value.custom_minimum_size.x = 95
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var suffix := "°" if key == "fov" else "%"
	value.text = str(int(slider.value))+suffix
	slider.value_changed.connect(func(v:float):
		value.text = str(int(v))+suffix
		Prefs.change(key,int(v)))

func _choice(box:Control,key:String,title:String,items:Array) -> void:
	var row := _row(box,title)
	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.add_theme_font_size_override("font_size",23)
	option.add_theme_font_override("font",headline)
	for state in ["normal","hover","pressed","focus"]:
		var field := StyleBoxFlat.new()
		field.bg_color = Palette.FIELD if state == "normal" else Palette.DEEP
		field.skew = Vector2(.16,0)
		field.content_margin_left = 21
		field.content_margin_right = 12
		field.border_width_left = 5
		field.border_color = Palette.ICE
		option.add_theme_stylebox_override(state,field)
	var popup := option.get_popup()
	var dark := StyleBoxFlat.new()
	dark.bg_color = Palette.INK
	popup.add_theme_stylebox_override("panel",dark)
	var highlight := StyleBoxFlat.new()
	highlight.bg_color = Palette.DEEP
	popup.add_theme_stylebox_override("hover",highlight)
	option.get_popup().add_theme_font_size_override("font_size",24)
	for item in items:
		option.add_item(str(item))
	option.select(Prefs.values[key])
	option.item_selected.connect(func(index:int): Prefs.change(key,index))
	row.add_child(option)

func _settings() -> void:
	var box := _panel("НАСТРОЙКИ")
	box.add_theme_constant_override("separation",7)
	_slider(box,"Music","Музыка",0,100)
	_slider(box,"Grannies","Бабки",0,100)
	_slider(box,"Effects","Эффекты и интерфейс",0,100)
	_slider(box,"Voices","Голоса персонажей",0,100)
	_slider(box,"mouse","Чувствительность мыши",10,300)
	_slider(box,"fov","Поле зрения",55,115)
	var sizes := []
	for s in Prefs.SIZES:
		sizes.append("%d × %d" % [s.x,s.y])
	_choice(box,"size","Разрешение",sizes)
	_choice(box,"full","Режим экрана",["Оконный","Во весь экран"])
	var limits := Prefs.CAPS.duplicate()
	limits[0] = "Авто"
	limits[-1] = "Без ограничения"
	_choice(box,"vsync","Верт. синхронизация",["Выключена","Включена"])
	_choice(box,"cap","Ограничение FPS",limits)
	_choice(box,"fps","Счётчик FPS",["Выключен","Включён"])
	_choice(box,"hints","Подсказки",["Выключены","Включены"])
	var row := _footer(box)
	_gap(row)
	_action(row,"УПРАВЛЕНИЕ",_goto.bind(_controls,_goto.bind(_settings,_up)))
