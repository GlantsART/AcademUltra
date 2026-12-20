extends MultiMeshInstance2D
## Один вызов отрисовки на весь слой. Пятна добавляются один раз, без
## повторной загрузки их координат при движении тел и теней.
var count := 0

func _init(color: Color, capacity: int, round_shape := true) -> void:
	self_modulate = color
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.instance_count = capacity
	multimesh.visible_instance_count = 0
	var mesh := QuadMesh.new()
	mesh.size = Vector2(2,2)
	multimesh.mesh = mesh
	if round_shape:
		var ink := ShaderMaterial.new()
		ink.shader = preload("res://scripts/menu_drop.gdshader")
		material = ink

func put(p: Vector2, half_size: Vector2, angle := 0.0) -> void:
	if count == multimesh.instance_count:
		var buffer := multimesh.buffer
		multimesh.instance_count *= 2
		buffer.resize(buffer.size()*2)
		multimesh.buffer = buffer
	multimesh.set_instance_transform_2d(count,Transform2D(angle,half_size,0.0,p))
	count += 1

func flush() -> void:
	multimesh.visible_instance_count = count
