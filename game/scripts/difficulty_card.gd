extends Button
## One button of the difficulty screen. The body is difficulty_card.gdshader, the lettering is drawn here letter by
## letter: calm on the easy levels, trembling on the hard ones.
const Difficulty := preload("res://scripts/difficulty.gd")
const Palette := preload("res://scripts/menu_palette.gd")
const PAD := 70.0
const FACES := [["Comic Sans MS", "Segoe Print", "Arial"], ["Arial Black", "Arial", "DejaVu Sans"],
	["Impact", "Arial Black", "Arial"], ["Impact", "Arial Black", "Arial"]]
const HEIGHTS := [66, 70, 88, 104]
const LEFT := [62.0, 78.0, 60.0, 62.0]
const LIGHT := Color("fdf6f0")

var level := 0
var heat := 0.0
var _text := ""
var _font := FontVariation.new()
var _paint := ShaderMaterial.new()
var _letters := Control.new()
var _beat := 0.0
var _shift: Array[Vector3] = []   # per letter: offset and turn


func setup(index: int, area: Rect2) -> void:
	level = index
	position = area.position
	size = area.size
	_text = String(Difficulty.LEVELS[level].title)
	if level != Difficulty.CASUAL:
		_text = _text.to_upper()
	name = Difficulty.LEVELS[level].id
	accessibility_name = Difficulty.LEVELS[level].title
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var face := SystemFont.new()
	face.font_names = PackedStringArray(FACES[level])
	face.font_weight = 900 if level == Difficulty.NORMAL else 700 if level == Difficulty.CASUAL else 400
	_font.base_font = face
	if level == Difficulty.NORMAL:   # the headline of the main menu
		_font.variation_transform = Transform2D(Vector2(0.82, 0.20), Vector2(0, 1), Vector2.ZERO)
	var body := ColorRect.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.position = -Vector2.ONE * PAD
	body.size = size + Vector2.ONE * PAD * 2.0
	_paint.shader = preload("res://scripts/difficulty_card.gdshader")
	_paint.set_shader_parameter("style", level)
	_paint.set_shader_parameter("size", size)
	_paint.set_shader_parameter("pad", PAD)
	_paint.set_shader_parameter("ice", Palette.ICE)
	_paint.set_shader_parameter("deep", Palette.DEEP)
	_paint.set_shader_parameter("frost", Palette.FROST)
	_paint.set_shader_parameter("snow", Palette.SNOW)
	body.material = _paint
	add_child(body)
	_letters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letters.size = size
	_letters.draw.connect(_write)
	add_child(_letters)
	_shift.resize(_text.length())
	_shake(1.0)
	mouse_entered.connect(grab_focus)
	mouse_exited.connect(release_focus)


func _process(delta: float) -> void:
	heat = move_toward(heat, 1.0 if has_focus() else 0.0, delta * 5.0)
	_paint.set_shader_parameter("heat", smoothstep(0.0, 1.0, heat))
	_beat -= delta
	if level >= Difficulty.NIGHTMARE and _beat <= 0.0:
		_beat = 0.05 if heat > 0.5 else 0.14
		_shake(1.0 + heat * (1.3 if level == Difficulty.NIGHTMARE else 0.7))
	_letters.queue_redraw()


func _shake(power: float) -> void:
	for i in _shift.size():
		match level:
			Difficulty.NIGHTMARE:
				_shift[i] = Vector3(randf_range(-1.6, 1.6), randf_range(-3.5, 3.5), randf_range(-0.045, 0.045)) * power
			Difficulty.ALEKSEI:
				_shift[i] = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * power * power


func _write() -> void:
	match level:
		Difficulty.CASUAL:
			_line(Vector2.ZERO, Color("fffaf0"), 16, Color("24524f"))
		Difficulty.NORMAL:
			_line(Vector2(5, 6), Color(Palette.INK, 0.9))
			_line(Vector2.ZERO, Color.WHITE)
		Difficulty.NIGHTMARE:
			var split := 3.0 + 6.0 * heat
			_line(Vector2(-split, 1), Color(0.2, 0.95, 0.95, 0.5))
			_line(Vector2(split, -1), Color(1.0, 0.1, 0.75, 0.55))
			_line(Vector2.ZERO, Color("f1e8ff"))
		Difficulty.ALEKSEI:
			_line(Vector2(6, 7), Color(0, 0, 0, 0.75))
			_line(Vector2.ZERO, LIGHT, 14, Color("120002"))


## The whole name, moved by `by`. The outline goes first under all letters, not over the neighbours.
func _line(by: Vector2, color: Color, outline := 0, rim := Color.BLACK) -> void:
	var height: int = HEIGHTS[level]
	var base := size.y * 0.5 + (_font.get_ascent(height) - _font.get_descent(height)) * 0.5
	for under in [true, false]:
		if under and outline == 0:
			continue
		var x: float = LEFT[level]
		for i in _text.length():
			var letter := _text[i]
			var wave := sin(Time.get_ticks_msec() * 0.003 + i * 0.7) * 5.0 * heat if level == Difficulty.CASUAL else 0.0
			var at := Vector2(x + _shift[i].x, base + _shift[i].y + wave) + by
			_letters.draw_set_transform(at, _shift[i].z)
			if under:
				_letters.draw_string_outline(_font, Vector2.ZERO, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, height, outline, rim)
			else:
				_letters.draw_string(_font, Vector2.ZERO, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, height, color)
			x += _font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x + (3.0 if level >= Difficulty.NIGHTMARE else 0.0)
	_letters.draw_set_transform(Vector2.ZERO)
