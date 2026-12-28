class_name AkademTerrain
extends RefCounted

static var min_height: float = 0.0
static var max_height: float = 0.0
static var _origin := Vector2.ZERO
static var _step := 1.0
static var _width := 0
static var _depth := 0
static var _cm := PackedInt32Array()
const TILE_CELLS := 128  # 128 cells x 8 m = 1024 m render tiles; smaller tiles cost more draw calls than they save


static func setup(t: Dictionary) -> void:
	_width = int(t.get("width", 0))
	_depth = int(t.get("depth", 0))
	_step = float(t.get("step", 0.0))
	var o: Array = t.get("origin", [0, 0])
	_origin = Vector2(float(o[0]), float(o[1]))
	_cm = PackedInt32Array(t.get("cm", []))
	min_height = 0.0
	max_height = 0.0
	if _width < 2 or _depth < 2 or _step <= 0.0 or _cm.size() != _width * _depth:
		_width = 0
		_depth = 0
		_cm.clear()
		return
	for value in _cm:
		min_height = minf(min_height, value * 0.01)
		max_height = maxf(max_height, value * 0.01)


static func height(x: float, z: float) -> float:
	if _width < 2:
		return 0.0
	var u := (x - _origin.x) / _step
	var v := (z - _origin.y) / _step
	if u < 0.0 or v < 0.0 or u > _width - 1 or v > _depth - 1:
		return 0.0
	var ix := mini(floori(u), _width - 2)
	var iz := mini(floori(v), _depth - 2)
	var fx := u - ix
	var fz := v - iz
	var i := iz * _width + ix
	var a := float(_cm[i])
	var b := float(_cm[i + 1])
	var c := float(_cm[i + _width])
	if fx + fz <= 1.0:
		return (a + (b - a) * fx + (c - a) * fz) * 0.01
	var d := float(_cm[i + _width + 1])
	return (d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)) * 0.01


static func at(p: Vector3) -> float:
	return height(p.x, p.z)


static func ground(p: Vector3, offset := 0.0) -> Vector3:
	p.y = height(p.x, p.z) + offset
	return p


static func build(world: AkademWorld) -> void:
	var rect := world.ground_rect()
	if _width < 2:
		# Old data and the map prototype remain flat.
		var width := ceili(rect.size.x / 8.0) + 1
		var depth := ceili(rect.size.y / 8.0) + 1
		var flat := PackedInt32Array()
		flat.resize(width * depth)
		setup({"origin": [rect.position.x, rect.position.y], "step": 8.0,
			"width": width, "depth": depth, "cm": flat})
	var g: Dictionary = world.data.get("ground", {})
	var mat := ShaderMaterial.new()
	mat.shader = world.GROUND_SHADER
	var tex_path := String(g.get("texture", ""))
	if ResourceLoader.exists(tex_path):
		mat.set_shader_parameter("albedo_tex", load(tex_path))
	else:
		var color: Array = g.get("color", [233, 237, 242])
		mat.set_shader_parameter("use_tex", false)
		mat.set_shader_parameter("albedo", Color8(int(color[0]), int(color[1]), int(color[2])))
	world._ground_mats.append(mat)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	vertices.resize(_width * _depth)
	normals.resize(_width * _depth)
	uvs.resize(_width * _depth)
	for z in _depth:
		for x in _width:
			var i := z * _width + x
			var px := _origin.x + x * _step
			var pz := _origin.y + z * _step
			vertices[i] = Vector3(px, _cm[i] * 0.01, pz)
			uvs[i] = Vector2((px - rect.position.x) / rect.size.x, (pz - rect.position.y) / rect.size.y)
			var xl := maxi(x - 1, 0)
			var xr := mini(x + 1, _width - 1)
			var zu := maxi(z - 1, 0)
			var zd := mini(z + 1, _depth - 1)
			var dx := float(_cm[z * _width + xr] - _cm[z * _width + xl]) * 0.01 / ((xr - xl) * _step)
			var dz := float(_cm[zd * _width + x] - _cm[zu * _width + x]) * 0.01 / ((zd - zu) * _step)
			normals[i] = Vector3(-dx, 1.0, -dz).normalized()
	var indices := PackedInt32Array()
	indices.resize((_width - 1) * (_depth - 1) * 6)
	var n := 0
	for z in _depth - 1:
		for x in _width - 1:
			var i := z * _width + x
			indices[n] = i
			indices[n + 1] = i + 1
			indices[n + 2] = i + _width
			indices[n + 3] = i + 1
			indices[n + 4] = i + _width + 1
			indices[n + 5] = i + _width
			n += 6
	# Full mesh is only the source of collision faces; it is not added to the scene.
	var full := ArrayMesh.new()
	full.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(vertices, normals, uvs, indices))
	# Render tiles share the global vertex numbers at their edges; cell diagonals are the same.
	var patterns := {}
	for tz in range(0, _depth - 1, TILE_CELLS):
		for tx in range(0, _width - 1, TILE_CELLS):
			var nx := mini(TILE_CELLS, _width - 1 - tx)
			var nz := mini(TILE_CELLS, _depth - 1 - tz)
			var size := Vector2i(nx, nz)
			if not patterns.has(size):
				patterns[size] = _tile_indices(nx, nz)
			var tv := PackedVector3Array()
			var tn := PackedVector3Array()
			var tu := PackedVector2Array()
			for row in range(tz, tz + nz + 1):
				var start := row * _width + tx
				tv.append_array(vertices.slice(start, start + nx + 1))
				tn.append_array(normals.slice(start, start + nx + 1))
				tu.append_array(uvs.slice(start, start + nx + 1))
			var tile := ArrayMesh.new()
			tile.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(tv, tn, tu, patterns[size]))
			tile.surface_set_material(0, mat)
			var mi := MeshInstance3D.new()
			mi.name = "GroundMap_%d_%d" % [tx, tz]
			mi.mesh = tile
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			world.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.name = "Terrain"
	cs.set_meta(&"terrain", true)
	var has_bar := false
	if world.game_mode:
		for wp: Dictionary in world.data.get("game", {}).get("route", []):
			if String(wp.get("mission", "")) == "bar":
				has_bar = true
				break
	if has_bar:
		cs.set_meta(&"terrain_faces", full.get_faces())
	else:
		cs.shape = full.create_trimesh_shape()
	world._body.add_child(cs)
	_build_outer(world, rect, g)


static func _arrays(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array,
		idx: PackedInt32Array) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	return arrays


# Local indices of a tile of nx x nz cells, same diagonals as the full grid.
static func _tile_indices(nx: int, nz: int) -> PackedInt32Array:
	var w := nx + 1
	var out := PackedInt32Array()
	out.resize(nx * nz * 6)
	var n := 0
	for z in nz:
		for x in nx:
			var i := z * w + x
			out[n] = i
			out[n + 1] = i + 1
			out[n + 2] = i + w
			out[n + 3] = i + 1
			out[n + 4] = i + w + 1
			out[n + 5] = i + w
			n += 6
	return out


static func _build_outer(world: AkademWorld, rect: Rect2, g: Dictionary) -> void:
	var inner := Rect2(_origin, Vector2((_width - 1) * _step, (_depth - 1) * _step))
	var full := rect.merge(inner).grow(3000.0)
	var strips: Array[Rect2] = [
		Rect2(full.position.x, full.position.y, inner.position.x - full.position.x, full.size.y),
		Rect2(inner.end.x, full.position.y, full.end.x - inner.end.x, full.size.y),
		Rect2(inner.position.x, full.position.y, inner.size.x, inner.position.y - full.position.y),
		Rect2(inner.position.x, inner.end.y, inner.size.x, full.end.y - inner.end.y)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in strips:
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end,
			Vector2(r.position.x, r.end.y)]
		for k in [0, 1, 2, 0, 2, 3]:
			var p: Vector2 = corners[k]
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(p.x, 0.0, p.y))
		_piece(world, Transform3D.IDENTITY, r, -2.0, 0.0)
	var color: Array = g.get("color", [233, 237, 242])
	var mat := ShaderMaterial.new()
	mat.shader = world.GROUND_SHADER
	mat.set_shader_parameter("use_tex", false)
	mat.set_shader_parameter("albedo", Color8(int(color[0]) - 8, int(color[1]) - 6, int(color[2]) - 3))
	world._ground_mats.append(mat)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	var outer := MeshInstance3D.new()
	outer.name = "GroundOuter"
	outer.mesh = mesh
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(outer)
	world._ground_outer = outer


static func cut_ground(world: AkademWorld, frame: Transform3D, cut: Rect2, hole: Rect2, slab_y: float) -> void:
	var cs := world._body.get_node_or_null("Terrain") as CollisionShape3D
	if cs == null or not cs.has_meta(&"terrain_faces"):
		return
	var polygon := PackedVector2Array()
	for p in [cut.position, Vector2(cut.end.x, cut.position.y), cut.end, Vector2(cut.position.x, cut.end.y)]:
		var q: Vector3 = frame * Vector3(p.x, 0.0, p.y)
		polygon.append(Vector2(q.x, q.z))
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for p in polygon:
		bounds = bounds.expand(p)
	var x0 := clampi(floori((bounds.position.x - _origin.x) / _step), 0, _width - 2)
	var x1 := clampi(floori((bounds.end.x - _origin.x) / _step), 0, _width - 2)
	var z0 := clampi(floori((bounds.position.y - _origin.y) / _step), 0, _depth - 2)
	var z1 := clampi(floori((bounds.end.y - _origin.y) / _step), 0, _depth - 2)
	var faces: PackedVector3Array = cs.get_meta(&"terrain_faces")
	cs.remove_meta(&"terrain_faces")
	var end := faces.size()
	var patch := PackedVector3Array()
	# Descending cell order keeps every not-yet-removed cell at its original index.
	for z in range(z1, z0 - 1, -1):
		for x in range(x1, x0 - 1, -1):
			var i := (z * (_width - 1) + x) * 6
			end -= 6
			if i != end:
				for k in 6:
					faces[i + k] = faces[end + k]
			var a := Vector2(_origin.x + x * _step, _origin.y + z * _step)
			var cell := PackedVector2Array([a, a + Vector2(_step, 0), a + Vector2(_step, _step), a + Vector2(0, _step)])
			for poly in Geometry2D.clip_polygons(cell, polygon):
				var tris := Geometry2D.triangulate_polygon(poly)
				for j in tris:
					var p: Vector2 = poly[j]
					patch.append(Vector3(p.x, height(p.x, p.y), p.y))
	faces.resize(end)
	faces.append_array(patch)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	cs.shape = shape
	for r: Rect2 in [Rect2(cut.position.x, cut.position.y, cut.size.x, hole.position.y - cut.position.y),
			Rect2(cut.position.x, hole.end.y, cut.size.x, cut.end.y - hole.end.y),
			Rect2(cut.position.x, hole.position.y, hole.position.x - cut.position.x, hole.size.y),
			Rect2(hole.end.x, hole.position.y, cut.end.x - hole.end.x, hole.size.y)]:
		_piece(world, frame, r, slab_y, 0.0)
	for m in world._ground_mats:
		m.set_shader_parameter("hole_o", Vector2(frame.origin.x, frame.origin.z))
		m.set_shader_parameter("hole_t", Vector2(frame.basis.x.x, frame.basis.x.z).normalized())
		m.set_shader_parameter("hole_r", Vector4(hole.position.x, hole.position.y, hole.end.x, hole.end.y))


static func _piece(world: AkademWorld, frame: Transform3D, r: Rect2, y0: float, y1: float) -> void:
	if r.size.x <= 0.01 or r.size.y <= 0.01 or y1 <= y0:
		return
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(r.size.x, y1 - y0, r.size.y)
	cs.shape = box
	cs.transform = frame * Transform3D(Basis.IDENTITY, Vector3(r.get_center().x, (y0 + y1) * 0.5, r.get_center().y))
	cs.set_meta(&"terrain", true)
	world._body.add_child(cs)
