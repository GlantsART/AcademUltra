extends RefCounted
## Bake the flat, opaque GLB colours into one draw per rigid part. Never merge
## nodes: hitboxes, animation, reparenting and dismemberment use the original tree.

static func prepare(scene: PackedScene) -> PackedScene:
	var model := scene.instantiate()
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.mesh is ArrayMesh and part.mesh.get_surface_count() > 1:
			part.mesh = _batch(part)
	var result := PackedScene.new()
	var status := result.pack(model)
	model.free()
	return result if status == OK else scene


# Only accept plain materials that differ in name and albedo alone.
static func _compatible(base: StandardMaterial3D, mat: StandardMaterial3D) -> bool:
	if not mat or mat.albedo_texture or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return false
	if not mat.albedo_color.is_equal_approx(Color.hex(mat.albedo_color.to_rgba32())):
		return false
	for property in mat.get_property_list():
		if property.usage & PROPERTY_USAGE_STORAGE and property.name not in ["resource_name", "albedo_color"]:
			if mat.get(property.name) != base.get(property.name):
				return false
	return true


static func _batch(part: MeshInstance3D) -> ArrayMesh:
	var mesh := part.mesh as ArrayMesh
	var base := mesh.surface_get_material(0) as StandardMaterial3D
	if not base or mesh.get_blend_shape_count() or part.material_override:
		return mesh
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices: Array[PackedInt32Array] = []
	var changes := {}
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		if part.get_surface_override_material(i) or not _compatible(base, mat):
			return mesh
		if mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			return mesh
		var fmt := mesh.surface_get_format(i) & ((1 << Mesh.ARRAY_MAX) - 1)
		if fmt != (Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_INDEX):
			return mesh
		var a := mesh.surface_get_arrays(i)
		var offset := vertices.size()
		vertices.append_array(a[Mesh.ARRAY_VERTEX])
		normals.append_array(a[Mesh.ARRAY_NORMAL])
		var c := PackedColorArray()
		c.resize(vertices.size() - offset)
		c.fill(Color.hex(mat.albedo_color.to_rgba32()))
		colors.append_array(c)
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for j in idx.size():
			idx[j] += offset
		indices.append(idx)
		# The imported small meshes use 16-bit index buffers. Keep every
		# surface's LOD switch, changing only its section of the combined draw.
		if c.size() >= 65536:
			return mesh
		for lod: Dictionary in RenderingServer.mesh_get_surface(mesh.get_rid(), i).get("lods", []):
			var data: PackedByteArray = lod.index_data
			var level := PackedInt32Array()
			level.resize(data.size() / 2)
			for j in level.size():
				level[j] = offset + data.decode_u16(j * 2)
			if not changes.has(lod.edge_length):
				changes[lod.edge_length] = {}
			changes[lod.edge_length][i] = level
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = _join(indices)
	var lods := {}
	var distances := changes.keys()
	distances.sort()
	for distance in distances:
		for i in changes[distance]:
			indices[i] = changes[distance][i]
		lods[distance] = _join(indices)
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	result.custom_aabb = mesh.get_aabb()
	var m := base.duplicate() as StandardMaterial3D
	m.albedo_color = Color.WHITE
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	result.surface_set_material(0, m)
	return result


static func _join(parts: Array[PackedInt32Array]) -> PackedInt32Array:
	var result := PackedInt32Array()
	for p in parts:
		result.append_array(p)
	return result
