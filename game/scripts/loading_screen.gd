extends CanvasLayer

const ART := preload("res://assets/ui/loading.png")
const Palette := preload("res://scripts/menu_palette.gd")
const BAR := 224.0
var poster := TextureRect.new()
var percent := Label.new()
var _bar := ColorRect.new()


func _ready() -> void:
	layer = 120
	var black := ColorRect.new()
	black.color = Color.BLACK
	add_child(black)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	poster.texture = ART
	# the title's red becomes ice (loading_ice.gdshader); the grannies and the rest of the artwork are untouched
	var ice := ShaderMaterial.new()
	ice.shader = preload("res://scripts/loading_ice.gdshader")
	ice.set_shader_parameter("snow", Palette.SNOW)
	ice.set_shader_parameter("ice", Palette.ICE)
	poster.material = ice
	add_child(poster)
	# Cover the sample digits in the artwork, keeping its title.
	var field := ColorRect.new()
	field.color = Color.BLACK
	field.position = Vector2(684, 474)
	field.size = Vector2(304, 72)
	poster.add_child(field)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Arial Black", "Arial", "DejaVu Sans"])
	font.font_weight = 900
	percent.add_theme_font_override("font", font)
	percent.add_theme_font_size_override("font_size", 62)
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	percent.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	field.add_child(percent)
	percent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# a thin ice line under the figures (poster coordinates: below the digits, on the black): how far the loading has come
	var track := ColorRect.new()
	track.color = Color(Palette.DEEP, 0.45)
	track.position = Vector2(684 + 40, 556)
	track.size = Vector2(BAR, 4)
	poster.add_child(track)
	_bar.color = Palette.ICE
	_bar.position = track.position
	_bar.size = Vector2(0, 4)
	poster.add_child(_bar)
	get_viewport().size_changed.connect(_resize)
	_resize()


func _process(_delta: float) -> void:
	_bar.size.x = BAR * clampf(percent.text.trim_suffix("%").to_float() / 100.0, 0.0, 1.0)


func _resize() -> void:
	var view := get_viewport().get_visible_rect().size
	var size := ART.get_size()
	poster.scale = Vector2.ONE * minf(view.x / size.x, view.y / size.y)
	poster.position = (view - size * poster.scale) / 2
