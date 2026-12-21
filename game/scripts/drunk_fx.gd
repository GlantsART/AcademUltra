class_name DrunkFx
extends CanvasLayer
## The drunk view over the 3D picture and under the HUD (drunk.gdshader). Player.drunk drives it; hidden when sober,
## so the screen copy costs nothing then.

const SHADER := preload("res://scripts/drunk.gdshader")

var _rect: ColorRect
var _mat: ShaderMaterial
var _t := 0.0


func _ready() -> void:
	layer = 5   # the HUD is 10
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_rect.material = _mat
	add_child(_rect)
	visible = false


func set_amount(a: float, delta: float) -> void:
	_t += delta
	visible = a > 0.004
	if visible:
		_mat.set_shader_parameter("amount", a)
		_mat.set_shader_parameter("t", _t)
