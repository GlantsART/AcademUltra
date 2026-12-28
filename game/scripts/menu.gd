extends CanvasLayer

const ART := preload("res://assets/ui/menu.png")
const SIZE := Vector2(1672,941)
const TITLES := ["Начать игру","Продолжить игру","Настройки","О разработчиках","Выйти"]
const RED := Color("ed1622")
const INK := Color("111119")
var stage := Control.new()
var page:Control
var focus:Button
var resume_mode := false
const Poster := preload("res://scripts/menu_action.gd")
const DevMenu := preload("res://scripts/dev_menu.gd")
var action:Poster
var paint := ShaderMaterial.new()
var headline := FontVariation.new()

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
		add_child(stage)
		stage.size = SIZE
		get_viewport().size_changed.connect(_resize)
		_resize()
		return
	var black := ColorRect.new()
	black.color = Color.BLACK
	add_child(black)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	paint.set_shader_parameter("hovered",-1)
	paint.set_shader_parameter("saved",can_continue)
	art.material = paint
	stage.add_child(art)
	action = Poster.new()
	art.add_child(action)
	art.gui_input.connect(_poster_input)
	var actions := [_start.bind(false),_start.bind(true),_settings,_credits,get_tree().quit]
	for i in TITLES.size():
		var b := Button.new()
		b.name = TITLES[i]
		b.accessibility_name = TITLES[i]
		b.flat = true
		b.position = Vector2(30,354+i*102)
		b.size = Vector2([408,401,338,410,300][i],88)
		for state in ["focus","normal","hover","pressed","disabled"]:
			b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		b.disabled = i == 1 and not can_continue
		b.mouse_default_cursor_shape = Control.CURSOR_ARROW if b.disabled else Control.CURSOR_POINTING_HAND
		if not b.disabled:
			b.mouse_entered.connect(_hover.bind(i,b))
			b.mouse_exited.connect(_clear.bind(i))
		b.focus_entered.connect(func(): focus = b)
		b.pressed.connect(actions[i])
		stage.add_child(b)
		if i == 0:
			b.grab_focus()
	# the theme goes on through the difficulty screen and back, it does not restart
	Audio.play_music_continue("menu_theme",true,-12)

func _resize() -> void:
	var view := get_viewport().get_visible_rect().size
	stage.scale = Vector2.ONE * minf(view.x/SIZE.x,view.y/SIZE.y)
	stage.position = (view-SIZE*stage.scale)/2

func _hover(index:int, button:Button) -> void:
	if not page:
		button.grab_focus()
		paint.set_shader_parameter("hovered",index)

func _clear(index:int) -> void:
	if paint.get_shader_parameter("hovered") == index:
		paint.set_shader_parameter("hovered",-1)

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

func _back() -> void:
	if action:
		action.set_overlay(false)
	for child in stage.get_children():
		if child is Button:
			child.focus_mode = Control.FOCUS_ALL
	page.queue_free()
	page = null
	if resume_mode:
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		queue_free()
	elif focus:
		focus.grab_focus()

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

func _action(parent:Control,title:String,fn:Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(318,61)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.accessibility_name = title
	for key in ["normal","hover","pressed","focus"]:
		b.add_theme_stylebox_override(key,StyleBoxEmpty.new())
	b.draw.connect(func():
		var active := b.is_hovered() or b.is_pressed()
		_brush(b,Rect2(Vector2.ZERO,b.size),RED if active else Color("302b32"),6))
	var label := _label(b,title,26)
	label.add_theme_font_override("font",headline)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.mouse_entered.connect(b.grab_focus)
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func _panel(title:String) -> VBoxContainer:
	if not resume_mode:
		action.set_overlay(true)
		paint.set_shader_parameter("hovered",-1)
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
	# the developer panel (pause only) takes the right side: the pause card moves left
	var dev_side := resume_mode and Game.dev != null
	var card := Control.new()
	card.position = Vector2(20,38) if dev_side else Vector2(276,38)
	card.size = Vector2(1120,865)
	if dev_side:
		shade.add_child(DevMenu.new(self))
	shade.add_child(card)
	card.draw.connect(func():
		_brush(card,Rect2(0,0,1120,865),Color(0.01,0.01,0.018,0.89),14)
		_brush(card,Rect2(19,4,566,10),RED,7)
		_brush(card,Rect2(596,851,472,11),RED,7)
		_brush(card,Rect2(53,32,575,77),RED,10)
		for x in [937,978,1019]:
			_brush(card,Rect2(x,43,34,51),RED,2))
	var box := VBoxContainer.new()
	box.position = Vector2(110,30)
	box.size = Vector2(900,801)
	box.add_theme_constant_override("separation",12)
	card.add_child(box)
	var heading := _label(box,title,43)
	heading.custom_minimum_size.y = 81
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_theme_font_override("font",headline)
	box.add_child(Control.new())
	return box

func _footer(box:VBoxContainer) -> void:
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",30)
	box.add_child(row)
	_action(row,"ПРОДОЛЖИТЬ" if resume_mode else "НАЗАД   /   ESC",_back).grab_focus()
	if resume_mode:
		_action(row,"В ГЛАВНОЕ МЕНЮ",_home)

func _home() -> void:
	Game.to_menu()

func _credits() -> void:
	var box := _panel("О РАЗРАБОТЧИКАХ")
	box.add_theme_constant_override("separation",8)
	var team := _label(box,"Abstergo Team",72)
	team.add_theme_font_override("font",headline)
	team.draw.connect(func(): _brush(team,Rect2(0,team.size.y,460,6),RED,4))
	var role := _label(box,"РАЗРАБОТЧИКИ",25)
	role.add_theme_font_override("font",headline)
	role.modulate = RED
	for person in ["KekerDev","Lirow_Dango","Neko"]:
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
	toggle.add_theme_color_override("font_color",Color("97939c"))
	toggle.add_theme_color_override("font_pressed_color",Color("b6afb9"))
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
	_label(box,"Карта: © OpenStreetMap contributors, ODbL — www.openstreetmap.org/copyright\nРельеф: produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and\n© Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS\nby the European Union and ESA; all rights reserved.",18)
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
	fill.bg_color = RED
	fill.content_margin_top = 4
	fill.skew = Vector2(0.3,0)
	fill.content_margin_bottom = 5
	var rail := fill.duplicate() as StyleBoxFlat
	rail.bg_color = Color("47434a")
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
		field.bg_color = Color("251f27") if state == "normal" else Color("94121f")
		field.skew = Vector2(.16,0)
		field.content_margin_left = 21
		field.content_margin_right = 12
		field.border_width_left = 5
		field.border_color = RED
		option.add_theme_stylebox_override(state,field)
	var popup := option.get_popup()
	var dark := StyleBoxFlat.new()
	dark.bg_color = INK
	popup.add_theme_stylebox_override("panel",dark)
	var highlight := StyleBoxFlat.new()
	highlight.bg_color = RED
	popup.add_theme_stylebox_override("hover",highlight)
	option.get_popup().add_theme_font_size_override("font_size",24)
	for item in items:
		option.add_item(str(item))
	option.select(Prefs.values[key])
	option.item_selected.connect(func(index:int): Prefs.change(key,index))
	row.add_child(option)

func _settings() -> void:
	var box := _panel("ПАУЗА" if resume_mode else "НАСТРОЙКИ")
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
	_footer(box)
