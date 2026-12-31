extends PanelContainer
## A small blue card: keys with what they do, a note under them. For the tutorial and the duel.

const Palette := preload("res://scripts/menu_palette.gd")

var style := StyleBoxFlat.new()
var _rows := VBoxContainer.new()
var _note: Label
var _foot: Label


func _init() -> void:
	custom_minimum_size = Vector2(330, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	style.border_width_left = 5
	style.set_corner_radius_all(4)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 12
	style.content_margin_bottom = 10
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	add_child(box)
	_rows.add_theme_constant_override("separation", 7)
	box.add_child(_rows)
	_note = Game.hud._label("", 18, Palette.FROST, Game.hud._font_text)
	box.add_child(_note)
	_foot = Game.hud._label("", 14, Palette.DIM, Game.hud._font_text)
	box.add_child(_foot)
	calm()


## The usual look.
func calm() -> void:
	style.border_color = Palette.ICE
	style.bg_color = Color(0.05, 0.07, 0.12, 0.72)


## Turned to ice: what it says is done.
func freeze() -> void:
	style.border_color = Palette.FROST
	style.bg_color = Color(Palette.DEEP, 0.85)


## rows: [keys, action]; an action of the InputMap in braces stands for its key and follows a change of it (Hud._put).
func fill(rows: Array, note := "", foot := "") -> void:
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	for item: Array in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.add_child(_key(item[0]))
		row.add_child(Game.hud._label(item[1], 23, Color.WHITE, Game.hud._font_text))
		_rows.add_child(row)
	_rows.visible = not rows.is_empty()
	Game.hud._put(_note, note)
	_note.visible = note != ""
	Game.hud._put(_foot, foot)
	_foot.visible = foot != ""
	calm()
	reset_size()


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
	var label: Label = Game.hud._label("", 21, Palette.INK, Game.hud._font_text)
	Game.hud._put(label, text)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_child(label)
	return cap
