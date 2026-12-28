extends RefCounted

const PATH := "res://data/akadem/terrain_roads.bin"


static func _buffer(file: FileAccess) -> PackedByteArray:
	var size := file.get_32()
	var compressed := file.get_32()
	if size > 200000000 or compressed > file.get_length() - file.get_position():
		return PackedByteArray()
	var bytes := file.get_buffer(compressed)
	if size == 0:
		return PackedByteArray()
	return bytes.decompress(size, FileAccess.COMPRESSION_DEFLATE)


static func _mesh(file: FileAccess, material: Material) -> ArrayMesh:
	# Buffers are always read in full so a bad tile does not shift the stream.
	var vertices := _buffer(file)
	var normals := _buffer(file)
	var indices := _buffer(file)
	if vertices.is_empty() or indices.is_empty() or vertices.size() % 12 != 0 \
			or normals.size() != vertices.size() or indices.size() % 12 != 0:
		push_error("Invalid baked road tile: " + PATH)
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices.to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = normals.to_vector3_array()
	arrays[Mesh.ARRAY_INDEX] = indices.to_int32_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


static func build(world: AkademWorld) -> void:
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null:
		push_error("Missing baked roads: " + PATH)
		return
	if file.get_buffer(4).get_string_from_ascii() != "ARD2":
		push_error("Invalid baked road header: " + PATH)
		return
	var names := ["RoadsMain", "RoadsLocal", "Footpaths", "Kerbs", "KerbSides", "Markings"]
	var colors := [Color(0.34, 0.36, 0.39), Color(0.44, 0.46, 0.49),
		Color(0.74, 0.75, 0.78), Color.html("#BDBAB3"), Color.html("#BDBAB3").darkened(0.1),
		Color(0.96, 0.96, 0.92)]
	var roughness := [0.75, 0.8, 0.9, 0.85, 0.85, 0.6]
	for i in names.size():
		# One material per layer, shared by all its tiles.
		var mat := world._mat(colors[i], roughness[i])
		var count := file.get_32()
		if count > 65536:
			push_error("Invalid baked road tile count: " + PATH)
			return
		for n in count:
			var mesh := _mesh(file, mat)
			if mesh:
				world._add_mesh(mesh, "%s_%d" % [names[i], n], false)
