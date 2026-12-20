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
var particles:Array[Vector2] = []
var marker := ColorRect.new()
var shine := ColorRect.new()

func _ready() -> void:
	if not resume_mode and not OS.get_cmdline_user_args().is_empty():
		stage.free()
		marker.free()
		shine.free()
		get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if resume_mode:
		marker.free()
		shine.free()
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
	stage.size = SIZE
	get_viewport().size_changed.connect(_resize)
	_resize()
	var art := TextureRect.new()
	art.texture = ART
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.size = SIZE
	# The approved artwork contains the disabled label. Restore its contrast
	# only inside the second brush stroke when a checkpoint is available.
	var can_continue := not Game.checkpoint().is_empty()
	if can_continue:
		var shader := Shader.new()
		shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 p = UV * vec2(1672.0,941.0);
	vec4 c = texture(TEXTURE, UV);
	if (p.x > 66.0 && p.x < 402.0 && p.y > 475.0 && p.y < 526.0) {
		float coverage = smoothstep(0.22,0.46,c.r);
		c.rgb = mix(c.rgb,vec3(0.98),coverage);
	}
	COLOR = c;
}
"""
		var mat := ShaderMaterial.new()
		mat.shader = shader
		art.material = mat
	stage.add_child(art)
	for i in 110:
		particles.append(Vector2(randf_range(450,1670),randf()*940))
	art.draw.connect(_snow.bind(art))
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(shine)
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.color = RED
	stage.add_child(marker)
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
			b.mouse_entered.connect(b.grab_focus)
		b.focus_entered.connect(_highlight.bind(b))
		b.pressed.connect(actions[i])
		stage.add_child(b)
		if i == 0:
			b.grab_focus()
	Audio.play_music("music_combat_loop",true,-21)

func _resize() -> void:
	var view := get_viewport().get_visible_rect().size
	stage.scale = Vector2.ONE * minf(view.x/SIZE.x,view.y/SIZE.y)
	stage.position = (view-SIZE*stage.scale)/2

func _highlight(b:Button) -> void:
	if b.disabled:
		return
	focus = b
	marker.position = b.position + Vector2(-14,14)
	marker.size = Vector2(7,60)
	shine.position = b.position + Vector2(16,77)
	shine.size = Vector2(b.size.x-45,4)
	shine.color = Color.WHITE if b.name == TITLES[0] else RED
	create_tween().tween_property(shine,"size:x",shine.size.x,0.15).from(0.0)

func _process(delta:float) -> void:
	if particles.is_empty() or page:
		return
	for i in particles.size():
		var p := particles[i] + Vector2(-16,38+i%5*18)*delta
		particles[i] = Vector2(wrapf(p.x,450,1672),wrapf(p.y,140,941))
	stage.get_child(0).queue_redraw()

func _snow(art:TextureRect) -> void:
	for i in particles.size():
		art.draw_circle(particles[i],1+i%3,Color(0.83,0.9,1,0.45))
	var pulse := pow(maxf(0,sin(Time.get_ticks_msec()*0.003)),12)
	for i in 12:
		art.draw_circle(Vector2(873,470),12+i*5,Color(1,0.62,0.16,0.035*pulse))

func _start(load_save:bool) -> void:
	Game.reset_run()
	Game.skip_intro_next = false
	Game.continuing = load_save
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _unhandled_input(event:InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and page:
		get_viewport().set_input_as_handled()
		_back()

func _back() -> void:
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

func _action(parent:Control,title:String,fn:Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size = Vector2(240,56)
	b.add_theme_font_size_override("font_size",24)
	for key in ["normal","hover","pressed","focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = RED if key != "normal" else Color("33141e")
		style.border_color = RED
		style.border_width_left = 6
		style.skew = Vector2(0.1,0)
		b.add_theme_stylebox_override(key,style)
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func _panel(title:String) -> VBoxContainer:
	for child in stage.get_children():
		if child is Button:
			child.focus_mode = Control.FOCUS_NONE
	var shade := ColorRect.new()
	shade.color = Color(0,0,0,0.76)
	shade.size = SIZE
	stage.add_child(shade)
	page = shade
	var card := ColorRect.new()
	card.position = Vector2(326,45)
	card.size = Vector2(1020,851)
	card.color = INK
	shade.add_child(card)
	var bar := ColorRect.new()
	bar.color = RED
	bar.size = Vector2(9,851)
	card.add_child(bar)
	var box := VBoxContainer.new()
	box.position = Vector2(60,28)
	box.size = Vector2(900,790)
	box.add_theme_constant_override("separation",12)
	card.add_child(box)
	_label(box,title,44).modulate = RED
	box.add_child(HSeparator.new())
	return box

func _footer(box:VBoxContainer) -> void:
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",30)
	box.add_child(row)
	_action(row,"НАЗАД   /   ESC",_back).grab_focus()
	if resume_mode:
		_action(row,"В ГЛАВНОЕ МЕНЮ",_home)

func _home() -> void:
	get_tree().paused = false
	Game.reset_run()
	get_tree().change_scene_to_file("res://scenes/menu.tscn")

func _credits() -> void:
	var box := _panel("О РАЗРАБОТЧИКАХ")
	_label(box,"\nAbstergo Team",64)
	_label(box,"РАЗРАБОТЧИКИ",24).modulate = RED
	_label(box,"Keker111222\nLirow_Dango",40)
	_footer(box)

func _row(box:Control,title:String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 45
	box.add_child(row)
	_label(row,title).custom_minimum_size.x = 420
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
	slider.add_theme_stylebox_override("grabber_area",fill)
	row.add_child(slider)
	var value := _label(row,"")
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
	option.add_theme_font_size_override("font_size",24)
	option.get_popup().add_theme_font_size_override("font_size",24)
	for item in items:
		option.add_item(str(item))
	option.select(Prefs.values[key])
	option.item_selected.connect(func(index:int): Prefs.change(key,index))
	row.add_child(option)

func _settings() -> void:
	var box := _panel("НАСТРОЙКИ")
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
	limits[0] = "Без ограничения"
	_choice(box,"cap","Ограничение FPS",limits)
	_choice(box,"fps","Счётчик FPS",["Выключен","Включён"])
	_footer(box)
