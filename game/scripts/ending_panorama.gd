extends RefCounted
## Prepare the panorama while the car leaves town. Only CPU buffers and noise
## slices are built on the worker. All scene and GPU resources stay on the main thread.

const Landscape := preload("res://scripts/ending_landscape.gd")
const Roads := preload("res://scripts/ending_roads.gd")
const BLAST_SHADER := preload("res://scripts/ending_blast.gdshader")
const TREE_SHADER := preload("res://scripts/ending_forest.gdshader")

var _terrain := Landscape.new()
var _roads := Roads.new()
var _forest := preload("res://scripts/ending_forest.gd").new()
var _turbulence: Array[Image]
var _billows: Array[Image]


## Shader resources are lazy. Have the renderer prepare them while loading
## the map so the cut from the car to the aerial camera doesn't stall on them.
static func warm_shaders() -> void:
	for shader: Shader in [BLAST_SHADER, TREE_SHADER, Landscape.SHADER, Roads.SHADER]:
		shader.get_rid()


func build(rect: Rect2, map_roads: Array) -> void:
	_terrain.build(rect)
	_roads.build(_terrain, rect, map_roads)
	_forest.plant(_terrain, rect, _roads)
	_build_clouds()


func _build_clouds() -> void:
	var eddies := FastNoiseLite.new()
	eddies.frequency = 0.095
	eddies.seed = 235
	eddies.fractal_octaves = 3
	_turbulence = eddies.get_seamless_image_3d(96, 96, 96)
	var lobes := FastNoiseLite.new()
	lobes.noise_type = FastNoiseLite.TYPE_CELLULAR
	lobes.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	lobes.fractal_octaves = 1
	lobes.frequency = 0.12
	_billows = lobes.get_seamless_image_3d(64, 64, 64)


## Called on the main thread after the worker finishes. No scene nodes until the cut.
func upload_forest() -> bool:
	return _forest.upload(1000)  # ~1 ms per frame


func attach(parent: Node3D, trees: ShaderMaterial) -> void:
	_terrain.attach(parent)
	_roads.attach(parent)
	_forest.attach(parent, trees)


func bind_clouds(blast: ShaderMaterial) -> void:
	if _turbulence.is_empty():  # The old map has no background landscape task.
		_build_clouds()
	blast.set_shader_parameter("turbulence", _volume(_turbulence))
	blast.set_shader_parameter("billows", _volume(_billows))


func _volume(slices: Array[Image]) -> ImageTexture3D:
	var texture := ImageTexture3D.new()
	var side := slices.size()
	texture.create(slices[0].get_format(), side, side, side, false, slices)
	return texture
