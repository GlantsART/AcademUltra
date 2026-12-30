extends CanvasLayer
## The card "Достижение получено": slides in at the right, under the phone and the revenge tasks, over everything
## that happens there. Several wait in a queue; the queue stands still during calls, cutscenes and the pause.

const Page := preload("res://scripts/achievements_page.gd")
const Palette := preload("res://scripts/menu_palette.gd")
const SIZE := Vector2(545, 118)
const TOP := 240.0
const PAD := 24.0
const SLIDE := 0.35
const TIME := 5.0      # on the screen, the slides included
const RIM := 0.3       # how far the ice comes in from the edges: the middle stays dark under the text

var queue: Array[Dictionary] = []
var current := {}
var _t := 0.0
var _card := Control.new()
var _ice := ShaderMaterial.new()
var _title := Label.new()
var _text := Label.new()


func _ready() -> void:
	layer = 20   # over the HUD (10)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_card.size = SIZE
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.hide()
	add_child(_card)
	_ice.shader = preload("res://scripts/menu_ice.gdshader")
	_ice.set_shader_parameter("pad", PAD)
	_ice.set_shader_parameter("size", SIZE)
	_ice.set_shader_parameter("plate", Color(Palette.INK, 0.92))
	var body := ColorRect.new()
	body.material = _ice
	body.position = -Vector2.ONE * PAD
	body.size = SIZE + Vector2.ONE * PAD * 2.0
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(body)
	var badge := Control.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.position = Vector2(72, SIZE.y * 0.5 + 2.0)
	badge.draw.connect(func(): Page.badge(badge, Vector2.ZERO, 27.0, true))
	_card.add_child(badge)
	var title_font := SystemFont.new()
	title_font.font_names = PackedStringArray(["Impact", "Arial Black", "Arial"])
	var text_font := SystemFont.new()
	text_font.font_names = PackedStringArray(["Segoe UI", "Arial"])
	text_font.font_weight = 600
	var caption := Label.new()
	caption.text = "ДОСТИЖЕНИЕ ПОЛУЧЕНО"
	_line(caption, title_font, 15, Palette.ICE, 20)
	_line(_title, title_font, 26, Color.WHITE, 38)
	_line(_text, text_font, 17, Palette.FROST, 72)


func _line(label: Label, font: Font, px: int, color: Color, y: float) -> void:
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(Palette.INK, 0.9))
	label.add_theme_constant_override("outline_size", 5)
	label.position = Vector2(114, y)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(label)


func push(achievement: Dictionary) -> void:
	queue.append(achievement)


## The place is taken or nobody looks there: a call, the ending, the pause, the loading screen.
func waits() -> bool:
	if get_tree().paused or Game.loading != null or Game.state == Game.State.ENDING:
		return true
	return is_instance_valid(Game.hud) and Game.hud._phone.visible


func _process(delta: float) -> void:
	if (current.is_empty() and queue.is_empty()) or waits():
		_card.hide()
		return
	if current.is_empty():
		current = queue.pop_front()
		_t = 0.0
		_title.text = String(current.title).to_upper()
		_text.text = current.text
		Audio.play("hint", -5.0, 0.0)
	_t += delta
	if _t >= TIME:
		current = {}
		_card.hide()
		return
	var shown := smoothstep(0.0, SLIDE, _t) * (1.0 - smoothstep(TIME - SLIDE, TIME, _t))
	var view := get_viewport().get_visible_rect().size
	_card.position = Vector2(view.x - (SIZE.x + 14.0) * shown + (1.0 - shown) * PAD, TOP)
	_card.modulate.a = shown
	_ice.set_shader_parameter("frost", RIM * smoothstep(0.1, 0.9, _t))
	_card.show()
