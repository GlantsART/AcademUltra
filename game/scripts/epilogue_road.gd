extends MapBuilder
## Separate winter highway beyond the blast. The original Niva keeps its suspension and controls.

const LENGTH := 3600.0
const PLAIN := 3000.0        # one flat snow plain, wider than the view: no edge and no terrain under the road
const FAR_TREES := 16000     # the forest beyond the verges, so the plain does not end in an empty horizon


func _ready() -> void:
	var road := StaticBody3D.new()
	add_child(road)
	# the plain's top is at y=-0.04; the asphalt, the lines and the posts sit clearly above it
	_strip(road, Vector3(PLAIN, 0.4, LENGTH), Vector3(0, -0.24, 0), Color("e4edf4"))
	_strip(road, Vector3(13, 0.12, LENGTH), Vector3(0, -0.06, 0), Color("454e59"))
	var trees := []
	var posts := []
	var reflectors := []
	var marks := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7346
	for side in [-1, 1]:
		_strip(null, Vector3(0.14, 0.012, LENGTH), Vector3(5.85*side, 0.02, 0), Color("dde2e4"))
		_strip(road, Vector3(0.18, 0.55, LENGTH), Vector3(7.5*side, 0.35, 0), Color("929fab"))
		for z in range(-1800, 1800, 8):
			posts.append(Transform3D(Basis.IDENTITY, Vector3(7.5*side, 0.45, z)))
			reflectors.append(Transform3D(Basis.IDENTITY, Vector3(7.5*side, 0.8, z)))
			for i in 6:
				var basis := Basis(Vector3.UP, rng.randf_range(-PI, PI)).scaled(Vector3.ONE * rng.randf_range(0.72, 1.36))
				trees.append(Transform3D(basis, Vector3(side*rng.randf_range(10, 64), -0.1, z+rng.randf_range(0, 8))))
	for z in range(-1800, 1800, 9):
		marks.append(Transform3D(Basis.IDENTITY, Vector3(0, 0.03, z)))
	_repeat(Vector3(0.16, 0.012, 3.6), Color("eae8d8"), marks)
	_repeat(Vector3(0.24, 0.94, 0.18), Color("dbe2e8"), posts)
	_repeat(Vector3(0.25, 0.15, 0.19), Color("e96328"), reflectors)
	_multimesh("pine_tall", trees, true)
	var far_trees := []
	for i in FAR_TREES:
		var basis := Basis(Vector3.UP, rng.randf_range(-PI, PI)).scaled(Vector3.ONE * rng.randf_range(0.8, 1.5))
		var x := rng.randf_range(70.0, 700.0) * (1.0 if i % 2 else -1.0)
		far_trees.append(Transform3D(basis, Vector3(x, -0.1, rng.randf_range(-1800.0, 1800.0))))
	_multimesh("pine_tall", far_trees, false)


func _strip(body: StaticBody3D, size: Vector3, at: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = Models.mat(color)
	var strip := MeshInstance3D.new()
	strip.mesh = mesh
	strip.position = at
	add_child(strip)
	if body:
		var shape := BoxShape3D.new()
		shape.size = size
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = at
		body.add_child(collider)


func _repeat(size: Vector3, color: Color, transforms: Array) -> void:
	var box := BoxMesh.new()
	box.size = size
	box.material = Models.mat(color)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = box
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	add_child(node)
