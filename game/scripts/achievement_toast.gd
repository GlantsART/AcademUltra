extends CanvasLayer
## The card "Достижение получено": slides in at the top right corner. It makes room for the agent's call and for the
## revenge tasks, which have the same corner, and stays under them meanwhile. Several wait in a queue; the queue stands
## still during the ending and the pause.

const Page := preload("res://scripts/achievements_page.gd")
const Palette := preload("res://scripts/menu_palette.gd")
const SIZE := Vector2(426, 88)
const TOP := 24.0
const TOP_UNDER := 236.0   # below the call and the tasks
const PAD := 24.0
const SLIDE := 0.35
const TIME := 5.0      # on the screen, the slides included
const RIM := 0.3       # how far the ice comes in from the edges: the middle stays dark under the text

var queue: Array[Dictionary] = []
var current := {}
var _t := 0.0
var _y := TOP
var _card := Control.new()
var _ice := ShaderMaterial.new()
var _title := Label.new()
var _text := Label.new()


func _ready() -> void:
	layer = 110   # over the HUD (10) and the menus (100): after a victory the last cards come there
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
	badge.position = Vector2(50, SIZE.y * 0.5 + 1.0)
	badge.draw.connect(func(): Page.badge(badge, Vector2.ZERO, 20.0, true))
	_card.add_child(badge)
	var title_font := SystemFont.new()
	title_font.font_names = PackedStringArray(["Impact", "Arial Black", "Arial"])
	var text_font := SystemFont.new()
	text_font.font_names = PackedStringArray(["Segoe UI", "Arial"])
	text_font.font_weight = 600
	var caption := Label.new()
	caption.text = "ДОСТИЖЕНИЕ ПОЛУЧЕНО"
	_line(caption, title_font, 12, Palette.ICE, 14)
	_line(_title, title_font, 20, Color.WHITE, 28)
	_line(_text, text_font, 14, Palette.FROST, 54)


func _line(label: Label, font: Font, px: int, color: Color, y: float) -> void:
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(Palette.INK, 0.9))
	label.add_theme_constant_override("outline_size", 4)
	label.position = Vector2(80, y)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(label)


func push(achievement: Dictionary) -> void:
	queue.append(achievement)


## Nobody looks there: the ending, the pause, the loading screen.
func waits() -> bool:
	return get_tree().paused or Game.loading != null or Game.state == Game.State.ENDING


func _place() -> float:
	if is_instance_valid(Game.hud) and (Game.hud._phone.visible or (Game.hud.rage and Game.hud.rage.panel.is_visible_in_tree())):
		return TOP_UNDER
	return TOP


func _process(delta: float) -> void:
	if (current.is_empty() and queue.is_empty()) or waits():
		_card.hide()
		return
	if current.is_empty():
		current = queue.pop_front()
		_t = 0.0
		_y = _place()
		_title.text = String(current.title).to_upper()
		_text.text = current.text
		Audio.play("hint", -5.0, 0.0)
	_t += delta
	if _t >= TIME:
		current = {}
		_card.hide()
		return
	var shown := smoothstep(0.0, SLIDE, _t) * (1.0 - smoothstep(TIME - SLIDE, TIME, _t))
	_y = lerpf(_y, _place(), minf(1.0, delta * 10.0))
	var view := get_viewport().get_visible_rect().size
	_card.position = Vector2(view.x - (SIZE.x + 14.0) * shown + (1.0 - shown) * PAD, _y)
	_card.modulate.a = shown
	_ice.set_shader_parameter("frost", RIM * smoothstep(0.1, 0.9, _t))
	_card.show()
