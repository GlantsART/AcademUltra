extends RigidBody3D
## Одна часть тела. Узел вращается вокруг центра масс, а не вокруг точки отрыва.
var joint: Vector3
var home: Transform3D
var hit_mesh: TriangleMesh
var mesh_center: Vector3
var shadow_points := PackedVector3Array()
var part: String
var released := false
var touched := false
var flight_time := 0.0
var _shadow := PackedVector2Array()
var _last_pose: Transform3D

func build(key: String, pivot: Vector3, mesh: Mesh, hulls: Array[PackedVector3Array]) -> void:
	part = key
	name = key
	freeze = true
	collision_layer = 2
	collision_mask = 1
	continuous_cd = true
	linear_damp = 0.18
	angular_damp = 0.55
	mass = 12.0 if part == "torso" else (3.5 if part == "head" else 2.2)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	mesh_center = mesh.get_aabb().get_center()
	position = mesh_center
	visual.position = -position
	add_child(visual)
	joint = pivot - position
	home = transform
	hit_mesh = mesh.generate_triangle_mesh()
	for points in hulls:
		var collider := CollisionShape3D.new()
		var shape := ConvexPolygonShape3D.new()
		shape.margin = 0.002
		shape.points = points
		collider.shape = shape
		collider.position = -position
		add_child(collider)
		# Вершины выпуклой оболочки дают силуэт тени при любом повороте.
		for p in points:
			shadow_points.append(p - position)

func hit_distance(origin: Vector3, direction: Vector3) -> float:
	var ray := transform.affine_inverse()
	var hit := hit_mesh.intersect_ray(ray * origin + mesh_center, ray.basis * direction)
	if hit.is_empty():
		return INF
	return (hit.position - mesh_center).distance_to(ray * origin)

func launch(speed: Vector3, spin: Vector3) -> void:
	released = true
	freeze = false
	linear_velocity = speed
	angular_velocity = spin

func lowest_point() -> float:
	var bottom := INF
	var pose := transform
	for p in shadow_points:
		bottom = minf(bottom, (pose * p).y)
	return bottom

func shadow(camera: Camera3D) -> PackedVector2Array:
	var pose := transform
	if pose == _last_pose and not _shadow.is_empty():
		return _shadow
	_last_pose = pose
	var points := PackedVector2Array()
	for p in pose * shadow_points:
		points.append(camera.unproject_position(p+Vector3(0.54,-1,-0.41)*p.y))
	_shadow = Geometry2D.convex_hull(points)
	return _shadow
