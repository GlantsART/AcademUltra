extends CanvasLayer

const ART := preload("res://assets/ui/loading.png")
var poster := TextureRect.new()
var percent := Label.new()


func _ready() -> void:
	layer = 120
	var black := ColorRect.new()
	black.color = Color.BLACK
	add_child(black)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	poster.texture = ART
	add_child(poster)
	# Cover the sample digits in the artwork, keeping its original red title.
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
	get_viewport().size_changed.connect(_resize)
	_resize()


func _resize() -> void:
	var view := get_viewport().get_visible_rect().size
	var size := ART.get_size()
	poster.scale = Vector2.ONE * minf(view.x / size.x, view.y / size.y)
	poster.position = (view - size * poster.scale) / 2
