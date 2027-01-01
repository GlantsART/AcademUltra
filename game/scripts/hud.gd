class_name Hud
extends CanvasLayer

var root: Control
var _font_title: SystemFont
var _font_text: SystemFont
var _obj_panel: PanelContainer
var _obj_title: Label
var _obj_text: Label
var _obj_sub: Label
var _obj_left: Label          # how many grannies are left, on the level that tells it
var _special_hint: Label
var _hint_time := 0.0
var laser_tint: ColorRect
var _msg: Label
var _prompt: Label
var _ammo: Label
var _life: ColorRect
var _weapon: Label
var _dash: Array[ColorRect] = []
var _dash_label: Label
var _timer: Label
var _arrow: Control
var _arrow_dist: Label
var _cross: Control
var _hitmark: Label
var _hit_t := 0.0
var _phone: PanelContainer
var _phone_name: Label
var _phone_text: Label
var _phone_skip: Label
var _overlay: ColorRect
var _big: Label
var _small: Label
var _blood: ColorRect
const RageHud := preload("res://scripts/rage_hud.gd")
const Controls := preload("res://scripts/controls.gd")
const CasualHelp := preload("res://scripts/casual_help.gd")
var rage: RageHud
var help: CasualHelp
var _sub_panel: PanelContainer
var _sub_name: Label
var _sub_text: Label
var _end_wait := -1.0
var _end_to_menu := false  # after a victory the press opens the main menu; after a death it restarts
var _msg_t := 0.0
var _msg_lock := 0.0  # seconds an urgent message still shields the line from ordinary flash_message calls


func _ready() -> void:
	layer = 10
	_font_title = SystemFont.new()
	_font_title.font_names = PackedStringArray(["Impact", "Arial Black", "Arial"])
	_font_text = SystemFont.new()
	_font_text.font_names = PackedStringArray(["Segoe UI", "Arial"])
	_font_text.font_weight = 600

	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	laser_tint = ColorRect.new()
	laser_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	laser_tint.color = Color(0.96, 0.01, 0.02, 0.25)
	laser_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	laser_tint.hide()
	root.add_child(laser_tint)

	# --- objective panel (top-left)
	_obj_panel = PanelContainer.new()
	_obj_panel.position = Vector2(24, 24)
	_obj_panel.custom_minimum_size = Vector2(420, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.12, 0.62)
	sb.border_color = Color(1.0, 0.82, 0.1, 0.9)
	sb.border_width_left = 5
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	_obj_panel.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	_obj_panel.add_child(vb)
	_obj_title = _label("ЗАДАЧА", 16, Color(1.0, 0.82, 0.1), _font_title)
	vb.add_child(_obj_title)
	_obj_text = _label("", 24, Color.WHITE, _font_text)
	_obj_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_obj_text.custom_minimum_size = Vector2(400, 0)
	vb.add_child(_obj_text)
	_obj_sub = _label("", 18, Color(0.8, 0.88, 1.0), _font_text)
	vb.add_child(_obj_sub)
	_obj_left = _label("", 20, Color("ff7a70"), _font_text)
	_obj_left.hide()
	vb.add_child(_obj_left)
	_special_hint = _label("", 18, Color("ffe69a"), _font_text)
	_special_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_special_hint.hide()
	vb.add_child(_special_hint)
	_obj_panel.visible = false
	root.add_child(_obj_panel)

	# --- centre message / prompt
	_msg = _label("", 44, Color(1, 0.9, 0.3), _font_title)
	_center(_msg, 0.3)
	_msg.add_theme_constant_override("outline_size", 10)
	_msg.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	root.add_child(_msg)
	_prompt = _label("", 28, Color.WHITE, _font_text)
	_prompt.add_theme_constant_override("outline_size", 8)
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_center(_prompt, 0.62)
	root.add_child(_prompt)

	# --- crosshair
	_cross = Control.new()
	_cross.set_anchors_preset(Control.PRESET_CENTER)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_cross)
	for r in [Rect2(-11, -1, 7, 2), Rect2(4, -1, 7, 2), Rect2(-1, -11, 2, 7), Rect2(-1, 4, 2, 7), Rect2(-1, -1, 2, 2)]:
		var c := ColorRect.new()
		c.color = Color(1, 1, 1, 0.9)
		c.position = r.position
		c.size = r.size
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cross.add_child(c)
	_hitmark = _label("✕", 30, Color(1, 0.2, 0.15), _font_text)
	_hitmark.position = Vector2(-11, -22)
	_hitmark.modulate.a = 0.0
	_cross.add_child(_hitmark)

	# --- ammo (bottom-right)
	_ammo = _label("", 54, Color.WHITE, _font_title)
	_ammo.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_ammo.position = Vector2(-260, -110)
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo.custom_minimum_size = Vector2(230, 0)
	_ammo.add_theme_constant_override("outline_size", 8)
	_ammo.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	root.add_child(_ammo)
	_weapon = _label("", 20, Color(1, 0.85, 0.3), _font_text)
	_weapon.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_weapon.position = Vector2(-260, -48)
	_weapon.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weapon.custom_minimum_size = Vector2(230, 0)
	_weapon.add_theme_constant_override("outline_size", 6)
	_weapon.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	root.add_child(_weapon)
	var bar := ColorRect.new()
	bar.color = Color(0.05, 0.07, 0.12, 0.85)
	bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bar.position = Vector2(-338, -67)
	bar.size = Vector2(310, 30)
	bar.visible = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)
	_life = ColorRect.new()
	_life.position = Vector2(5, 5)
	_life.size = Vector2(300, 20)
	_life.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(_life)
	var name_tag := _label("АНТОН", 19, Color.WHITE, _font_title)
	name_tag.position = Vector2(0, -29)
	bar.add_child(name_tag)

	# --- dash pips (bottom-left)
	for i in 3:
		var pip := ColorRect.new()
		pip.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		pip.position = Vector2(28 + i * 46, -48)
		pip.size = Vector2(38, 12)
		pip.color = Color(0.3, 0.8, 1.0, 0.9)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(pip)
		_dash.append(pip)
	_dash_label = _label("", 14, Color(0.7, 0.9, 1.0), _font_text)
	_put(_dash_label, "РЫВОК [{dash}]")
	_dash_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_dash_label.position = Vector2(28, -74)
	root.add_child(_dash_label)

	# --- timer (top centre)
	_timer = _label("", 64, Color(1, 0.2, 0.15), _font_title)
	_center(_timer, 0.04)
	_timer.add_theme_constant_override("outline_size", 10)
	_timer.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_timer.visible = false
	root.add_child(_timer)

	# --- objective arrow (top centre)
	# Zero-size control: its local (0,0) is the rotation centre (screen centre x, y=140).
	_arrow = Control.new()
	_arrow.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_arrow.offset_left = 0
	_arrow.offset_right = 0
	_arrow.offset_top = 140
	_arrow.offset_bottom = 140
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_arrow)
	# Semi-transparent black outline, yellow body, small solid black triangle sharing the apex.
	_arrow_poly(PackedVector2Array([Vector2(0, -19), Vector2(-18, 13), Vector2(18, 13)]), Color(0, 0, 0, 0.7))
	_arrow_poly(PackedVector2Array([Vector2(0, -16), Vector2(-15, 10), Vector2(15, 10)]), Color(1, 0.82, 0.1))
	_arrow_poly(PackedVector2Array([Vector2(0, -16), Vector2(-4.5, -6), Vector2(4.5, -6)]), Color.BLACK)
	_arrow_dist = _label("", 16, Color.WHITE, _font_text)
	_arrow_dist.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_arrow_dist.position = Vector2(-40, 162)
	_arrow_dist.custom_minimum_size = Vector2(80, 0)
	_arrow_dist.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arrow_dist.add_theme_constant_override("outline_size", 5)
	_arrow_dist.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	root.add_child(_arrow_dist)
	set_arrow(false, 0, 0)

	# --- phone call (top-right)
	_phone = PanelContainer.new()
	_phone.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_phone.position = Vector2(-560, 24)
	_phone.custom_minimum_size = Vector2(536, 0)
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.04, 0.05, 0.08, 0.82)
	psb.border_color = Color(0.3, 0.9, 0.4)
	psb.border_width_top = 4
	psb.set_corner_radius_all(6)
	psb.content_margin_left = 12
	psb.content_margin_right = 14
	psb.content_margin_top = 12
	psb.content_margin_bottom = 12
	_phone.add_theme_stylebox_override("panel", psb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	_phone.add_child(hb)
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(150, 150)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists("res://assets/ui/agent_portrait.png"):
		portrait.texture = load("res://assets/ui/agent_portrait.png")
	hb.add_child(portrait)
	var pv := VBoxContainer.new()
	pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(pv)
	_phone_name = _label("СПЕЦАГЕНТ", 20, Color(0.4, 1.0, 0.5), _font_title)
	pv.add_child(_phone_name)
	_phone_text = _label("", 19, Color.WHITE, _font_text)
	_phone_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_phone_text.custom_minimum_size = Vector2(340, 0)
	pv.add_child(_phone_text)
	_phone_skip = _label("", 13, Color(0.6, 0.65, 0.7), _font_text)
	pv.add_child(_phone_skip)
	_phone.visible = false
	root.add_child(_phone)

	# --- story subtitles (bottom centre): who speaks and what
	_sub_panel = PanelContainer.new()
	_sub_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sub_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sub_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_sub_panel.offset_left = -380
	_sub_panel.offset_right = 380
	_sub_panel.offset_bottom = -150
	_sub_panel.offset_top = -150
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.03, 0.04, 0.07, 0.72)
	ssb.set_corner_radius_all(6)
	ssb.content_margin_left = 18
	ssb.content_margin_right = 18
	ssb.content_margin_top = 10
	ssb.content_margin_bottom = 12
	_sub_panel.add_theme_stylebox_override("panel", ssb)
	var sv := VBoxContainer.new()
	_sub_panel.add_child(sv)
	_sub_name = _label("", 18, Color(1.0, 0.82, 0.1), _font_title)
	sv.add_child(_sub_name)
	_sub_text = _label("", 24, Color.WHITE, _font_text)
	_sub_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_text.custom_minimum_size = Vector2(724, 0)
	sv.add_child(_sub_text)
	_sub_panel.visible = false
	root.add_child(_sub_panel)

	# --- blood splash (car)
	_blood = ColorRect.new()
	_blood.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blood.color = Color(0.6, 0.0, 0.0, 0.0)
	_blood.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_blood)

	# --- end overlay
	_overlay = ColorRect.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.color = Color(0, 0, 0, 0)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_overlay)
	_big = _label("", 72, Color(0.85, 0.05, 0.05), _font_title)
	_center(_big, 0.38)
	_big.add_theme_constant_override("outline_size", 12)
	_big.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_big.modulate.a = 0.0
	root.add_child(_big)
	_small = _label("", 22, Color(1, 1, 1, 0.9), _font_text)
	_center(_small, 0.55)
	_small.modulate.a = 0.0
	root.add_child(_small)
	Prefs.controls_changed.connect(_refresh_keys)
	help = CasualHelp.new(self)
	root.add_child(help)
	root.move_child(help, 0)


## A text that may name keys: "[{interact}] Сесть в машину" (Controls.fill). It follows a change of the keys.
func _put(label: Label, raw: String) -> void:
	label.set_meta("raw", raw)
	label.text = Controls.fill(raw)


func _refresh_keys() -> void:
	for label: Label in root.find_children("*", "Label", true, false):
		if label.has_meta("raw"):
			label.text = Controls.fill(label.get_meta("raw"))


func _arrow_poly(points: PackedVector2Array, color: Color) -> void:
	var p := Polygon2D.new()
	p.polygon = points
	p.color = color
	p.antialiased = true
	_arrow.add_child(p)


func _label(text: String, size: int, color: Color, font: Font) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _center(l: Label, y_ratio: float) -> void:
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.anchor_top = y_ratio
	l.anchor_bottom = y_ratio
	l.offset_top = 0
	l.offset_bottom = 0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _process(delta: float) -> void:
	if _hint_time > 0:
		_hint_time -= delta
		if _hint_time <= 0:
			_special_hint.hide()
	_hit_t = maxf(_hit_t - delta, 0.0)
	_hitmark.modulate.a = _hit_t / 0.18
	_blood.color.a = maxf(_blood.color.a - delta * 0.8, 0.0)
	_msg_lock = maxf(_msg_lock - delta, 0.0)
	if _msg_t > 0.0:
		_msg_t -= delta
		if _msg_t <= 0.0:
			_msg.text = ""
	var p: Player = Game.player as Player
	if p:
		var mired := p.is_mired()
		var dash_text := "РАССОЛ: СЛАБЫЙ РЫВОК [{dash}]" if mired else "РЫВОК [{dash}]"
		if _dash_label.get_meta("raw") != dash_text:
			_put(_dash_label, dash_text)
			_dash_label.add_theme_color_override("font_color", Color(0.82, 0.9, 0.35) if mired else Color(0.7, 0.9, 1.0))
		var full := Color(0.72, 0.84, 0.22, 0.95) if mired else Color(0.3, 0.8, 1.0, 0.95)
		var partial := Color(0.47, 0.53, 0.15) if mired else Color(0.3, 0.5, 0.7)
		for i in _dash.size():
			var fill := clampf(p.dash_charges - i, 0.0, 1.0)
			_dash[i].color = full if fill >= 1.0 else Color(partial, 0.25 + 0.4 * fill)
		var on_foot := not p.is_dead and (not p.duel or p.controls_enabled) and (Game.state == Game.State.PLAY or Game.state == Game.State.INTRO)
		if rage:
			rage.visible = not p.is_dead
			on_foot = on_foot and p.controls_enabled
		var dash_on := on_foot   # on the scooter Shift jinks aside with the same charges
		for pip in _dash:
			pip.visible = dash_on
		_dash_label.visible = dash_on
		_cross.visible = on_foot
		_ammo.visible = on_foot and not p.duel and not p.sword_only
		_weapon.visible = _ammo.visible
	if _end_wait >= 0.0:
		_end_wait += delta
		if _end_wait > 2.5:
			_small.modulate.a = minf(_small.modulate.a + delta * 2.0, 1.0)
			if Input.is_action_just_pressed("fire") or Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("skip") or _end_wait > 12.0:
				_end_wait = -1.0
				if _end_to_menu:
					Game.to_menu()
				else:
					Game.restart()


# ------------------------------------------------------------------ API

func start_rage(tasks: bool) -> void:
	if not rage:
		rage = RageHud.new()
		root.add_child(rage)
		root.move_child(rage, 0)
		rage.setup(_font_title, _font_text)
	rage.panel.visible = tasks
	rage.breathing.volume_db = -14 if tasks else -19
	if tasks:
		_obj_panel.hide()


func end_rage() -> void:
	if rage:
		rage.queue_free()
		rage = null


func duel_health(hp: int) -> void:
	_life.get_parent().visible = hp > 0
	_life.size.x = hp * 3.0
	_life.color = Color("ef4444") if hp <= 30 else Color("61d5aa")


func set_objective(text: String, animate := true) -> void:
	_obj_panel.visible = true
	_put(_obj_text, text)
	if not animate:
		return
	_obj_panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_obj_panel, "modulate:a", 1.0, 0.4)


func set_left(text: String) -> void:
	if _obj_left.text == text:
		return
	_obj_left.text = text
	_obj_left.visible = text != ""
	_obj_panel.reset_size()   # the panel does not shrink by itself


func set_objective_sub(text: String) -> void:
	_put(_obj_sub, text)
	_obj_sub.visible = text != ""


## urgent: the message keeps the line for its whole time; ordinary calls in the meantime are dropped
## (e.g. the drone warning must not be overwritten by "Двор зачищен!"). Another urgent one replaces it.
func flash_message(text: String, time := 2.5, urgent := false) -> void:
	if _msg_lock > 0.0 and not urgent:
		return
	_msg_lock = time if urgent else 0.0
	_msg.text = text
	_msg_t = time
	_msg.scale = Vector2.ONE


func set_prompt(text: String) -> void:
	_put(_prompt, text)


func set_ammo(weapon_name: String, mag: int, mag_size: int, reloading: bool) -> void:
	_ammo.text = "∞" if Game.cheat(&"endless_ammo") else "%d / ∞" % mag
	_ammo.add_theme_color_override("font_color", Color(1, 0.35, 0.3) if mag <= mag_size / 5 else Color.WHITE)
	_put(_weapon, ("ПЕРЕЗАРЯДКА…  " if reloading else ("[{reload}] ПЕРЕЗАРЯДИТЬ  " if mag == 0 else "")) + weapon_name.to_upper())


func special_hint(title: String, instruction: String) -> void:
	_put(_special_hint, "[{weapon_3}] %s · %s\nБереги заряд, не трать попусту!" % [title, instruction])
	_special_hint.show()
	_hint_time = 6.0


func set_special(title: String, amount: String, fraction: float) -> void:
	_ammo.text = "∞" if Game.cheat(&"endless_ammo") else amount
	_ammo.add_theme_color_override("font_color", Color("ff6854") if fraction <= 0.2 else Color.WHITE)
	_put(_weapon, "[{weapon_3}] " + title.to_upper())


func hit_marker() -> void:
	_hit_t = 0.18


func blood_splash(amount := 0.35) -> void:
	_blood.color.a = minf(_blood.color.a + amount, 0.55)


func show_timer(on: bool) -> void:
	_timer.visible = on


func set_timer(t: float) -> void:
	t = maxf(t, 0.0)
	_timer.text = "%d:%02d.%d" % [int(t) / 60, int(t) % 60, int(fmod(t, 1.0) * 10.0)]
	var pulse := 1.0 + 0.08 * absf(sin(t * PI * (3.0 if t < 15.0 else 1.0)))
	_timer.scale = Vector2.ONE * pulse


func set_arrow(on: bool, angle: float, dist: float) -> void:
	_arrow.visible = on
	_arrow_dist.visible = on
	if on:
		_arrow.rotation = angle
		_arrow_dist.text = "%d м" % int(dist)


func show_phone_ringing() -> void:
	_phone_name.text = "СПЕЦАГЕНТ"
	_phone.visible = true
	_put(_phone_text, "Входящий звонок…\n[{interact}] — ответить")
	_phone_skip.visible = false


func show_phone_line(text: String, speaker: String, skip_call := true) -> void:
	_put(_phone_skip, "{skip} — пропустить звонок" if skip_call else "{skip} — пропустить реплику")
	_phone_name.text = speaker
	_phone.visible = true
	_put(_phone_text, text)
	_phone_skip.visible = true


func hide_phone() -> void:
	_phone.visible = false


## A story line said aloud: the speaker's name in his colour above the words.
func show_subtitle(speaker: String, text: String, color := Color(1.0, 0.82, 0.1)) -> void:
	_sub_name.text = speaker
	_sub_name.add_theme_color_override("font_color", color)
	_sub_text.text = text
	_sub_panel.visible = true


func hide_subtitle() -> void:
	_sub_panel.visible = false


func subtitle_text() -> String:
	return _sub_text.text if _sub_panel.visible else ""


func hide_gameplay() -> void:
	laser_tint.hide()
	_obj_panel.visible = false
	_sub_panel.visible = false
	set_arrow(false, 0, 0)
	_put(_prompt, "")
	_msg.text = ""
	_timer.visible = false
	_cross.visible = false


## Death screen with the given caption.
func show_death(text: String, delay := 2.6) -> void:
	hide_gameplay()
	hide_phone()
	_end_to_menu = false
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(_overlay, "color", Color(0, 0, 0, 0.55), 1.2)
	tw.parallel().tween_callback(func():
		_big.text = text
		_big.add_theme_color_override("font_color", Color(0.85, 0.05, 0.05))
		_put(_small, "Нажмите {fire}, чтобы " + ("начать сначала" if Game.respawn.is_empty() else "повторить миссию")))
	tw.parallel().tween_property(_big, "modulate:a", 1.0, 1.2)
	tw.tween_callback(func(): _end_wait = 0.0)


func show_victory(text: String, stats: String) -> void:
	hide_gameplay()
	_end_to_menu = true
	_overlay.color = Color(0, 0, 0, 0)
	var tw := create_tween()
	tw.tween_property(_overlay, "color", Color.BLACK, 1.15)
	tw.tween_callback(func():
		_big.text = text
		_big.add_theme_color_override("font_color", Color(1.0, 0.78, 0.05))
		_put(_small, stats + "\n\nНажмите {fire}, чтобы выйти в главное меню")
		_small.add_theme_color_override("font_color", Color(0.88, 0.9, 0.94)))
	tw.tween_property(_big, "modulate:a", 1.0, 0.8)
	tw.parallel().tween_property(_small, "modulate:a", 1.0, 1.0)
	tw.tween_callback(func(): _end_wait = 0.0)


func white_flash(time := 1.5) -> void:
	_overlay.color = Color(1, 1, 1, 1)
	var tw := create_tween()
	tw.tween_property(_overlay, "color", Color(1, 1, 1, 0), time)
