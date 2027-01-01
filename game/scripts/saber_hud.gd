class_name SaberHud
extends VBoxContainer
## Bottom right instead of the ammunition while he has the light sword: its three moves, their keys and how ready
## they are. Owned by LightSaber.

const MOVES := [["{fire}", "РУБИТЬ"], ["{saber_throw}", "БРОСОК"], ["{interact}", "УДУШЕНИЕ"]]
const BLUE := Color(0.36, 0.68, 1.0)
const W := 232.0

var saber: LightSaber
var _bars: Array[ColorRect] = []
var _names: Array[Label] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -28
	offset_bottom = -30
	offset_top = -30   # (the preset keeps the old top edge otherwise) grows upwards from here
	offset_left = -28 - W
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 8)
	var hud := Game.hud as Hud
	var title := hud._label("СВЕТОВОЙ МЕЧ", 24, BLUE, hud._font_title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_outline(title)
	add_child(title)
	for m: Array in MOVES:
		var row := Control.new()
		row.custom_minimum_size = Vector2(W, 32)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row)
		_rect(row, Vector2.ZERO, Vector2(W, 32), Color(0.05, 0.07, 0.12, 0.72))
		_bars.append(_rect(row, Vector2.ZERO, Vector2(W, 32), Color(BLUE, 0.34)))
		var key := hud._label("", 17, Color(1.0, 0.85, 0.3), hud._font_text)
		hud._put(key, m[0])
		key.position = Vector2(10, 3)
		row.add_child(key)
		var title2 := hud._label(m[1], 18, Color.WHITE, hud._font_title)
		title2.position = Vector2(66, 4)
		row.add_child(title2)
		_names.append(title2)


func _outline(l: Label) -> void:
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))


func _rect(parent: Control, at: Vector2, size_px: Vector2, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = at
	r.size = size_px
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _process(_delta: float) -> void:
	if not is_instance_valid(saber):
		return
	visible = not saber.player.is_dead and Game.is_playing()
	var ready_now := [1.0 if saber.in_hand() else 0.0, saber.throw_ready(), saber.choke_ready()]
	for i in _bars.size():
		_bars[i].size.x = W * ready_now[i]
		_names[i].modulate.a = 1.0 if ready_now[i] >= 1.0 else 0.5
