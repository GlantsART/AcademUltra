class_name MapBuilder
extends Node3D
## Builds the district from res://data/map_layout.json (made by tools/map/gen_map.py).

signal nav_ready

const LAYOUT_PATH := "res://data/map_layout.json"

var layout: Dictionary
var town_poly := PackedVector2Array()
var forest_poly := PackedVector2Array()
var highway := PackedVector2Array()
var drive_marks: Array = []   # turns of the highway with a mark of their own: {"corner", "side", "back"}
var waypoints: Array = []
var spawn_zones: Array = []
var buildings: Array[Node3D] = []
var yarche: Node3D
var red_button: Node3D
var yarche_door := Vector3.ZERO   # world point just outside the door
var yarche_box := AABB()          # store bounds in its local space
var getaway_xf := Transform3D.IDENTITY
var spawn_xf := Transform3D.IDENTITY
var bounds := Rect2()
var nav_region: NavigationRegion3D
var is_nav_ready := false
var mission_props := {}           # story sets by route "mission" (AkademMap): "altar", "dorm" -> Dictionary
## Where grannies appear: [position: Vector3, yaw: float (rad), kind: int] — kind 0 a house door
## (yaw = outwards), kind 1 a bench (yaw = the bench's own, she sits facing its front). Empty: random points.
var spots: Array = []

var _static_root: Node3D
var _tree_body: StaticBody3D
var _tree_shape := CylinderShape3D.new()


func build() -> void:
	layout = _load_layout()
	town_poly = _poly(layout.get("town_polygon", []))
	forest_poly = _poly(layout.get("forest_polygon", []))
	highway = _poly(layout.get("highway", {}).get("points", []))
	waypoints = layout.get("waypoints", [])
	spawn_zones = layout.get("spawn_zones", [])
	bounds = _rect_of(forest_poly)
	for p in highway:
		bounds = bounds.expand(p)
	bounds = bounds.grow(900)

	nav_region = NavigationRegion3D.new()
	nav_region.name = "Nav"
	add_child(nav_region)
	_static_root = nav_region

	_build_ground()
	_build_roads()
	_build_buildings()
	_build_yarche()
	_build_props()
	_build_cars()
	_build_trees()
	_build_snowdrifts()

	var sp: Dictionary = layout.get("spawn", {"pos": [0, 0], "yaw_deg": 0})
	spawn_xf = _xf(sp)
	var gc: Dictionary = layout.get("getaway_car", {"pos": [0, 0], "yaw_deg": 0})
	getaway_xf = _xf(gc)
	_bake_nav()


# ------------------------------------------------------------ helpers

func _load_layout() -> Dictionary:
	if FileAccess.file_exists(LAYOUT_PATH):
		var txt := FileAccess.get_file_as_string(LAYOUT_PATH)
		var d = JSON.parse_string(txt)
		if d is Dictionary:
			return d
		push_error("map_layout.json is not valid JSON, using built-in test layout")
	return _test_layout()


static func _poly(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in arr:
		out.append(Vector2(float(p[0]), float(p[1])))
	return out


static func _rect_of(poly: PackedVector2Array) -> Rect2:
	if poly.is_empty():
		return Rect2(-400, -300, 800, 600)
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	return r


static func v3(p: Array, y := 0.0) -> Vector3:
	return Vector3(float(p[0]), y, float(p[1]))


static func _xf(item: Dictionary, scale := 1.0) -> Transform3D:
	var basis := Basis(Vector3.UP, deg_to_rad(float(item.get("yaw_deg", 0.0)))).scaled(Vector3.ONE * scale)
	return Transform3D(basis, v3(item.get("pos", [0, 0])))


func in_town(pos: Vector3) -> bool:
	if town_poly.size() < 3:
		return true
	return Geometry2D.is_point_in_polygon(Vector2(pos.x, pos.z), town_poly)


## Is the point inside the "Ярче!" store (footprint only, height ignored)?
func in_yarche(pos: Vector3, margin := 0.0) -> bool:
	if yarche == null or yarche_box.size == Vector3.ZERO:
		return false
	var l := yarche.global_transform.affine_inverse() * pos
	return l.x > yarche_box.position.x - margin and l.x < yarche_box.end.x + margin \
		and l.z > yarche_box.position.z - margin and l.z < yarche_box.end.z + margin


## Below the street (a story set's cellar: AkademMap).
func in_cellar(_p: Vector3) -> bool:
	return false


## Walkable interiors sheltered from snowfall.
func indoors(p: Vector3) -> bool:
	return in_cellar(p)


## What he walks on at `p`: one of Audio.STEP_KINDS.
func surface(_p: Vector3) -> StringName:
	return &"snow"


## Does a capsule of this radius at `p` overlap a closed house? The old map has no such houses.
func in_building(_p: Vector3, _radius: float) -> bool:
	return false


func _place(model: String, item: Dictionary, collide := true, parent: Node3D = null) -> Node3D:
	var n := Models.instance(model)
	(parent if parent else _static_root).add_child(n)
	n.transform = _xf(item, float(item.get("scale", 1.0)))
	if collide:
		Models.ensure_box_collision(n, 1, 0.05)
	return n


# ------------------------------------------------------------ ground & roads

func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var pm := PlaneMesh.new()
	pm.size = bounds.size
	pm.subdivide_width = 8
	pm.subdivide_depth = 8
	var m := StandardMaterial3D.new()
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.seamless = true
	tex.width = 512
	tex.height = 512
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.86, 0.9, 0.97))
	ramp.set_color(1, Color(1.0, 1.0, 1.0))
	tex.color_ramp = ramp
	m.albedo_texture = tex
	m.uv1_scale = Vector3(bounds.size.x / 40.0, bounds.size.y / 40.0, 1)
	m.roughness = 0.92
	m.albedo_color = Color(0.97, 0.98, 1.0)
	pm.material = m
	ground.mesh = pm
	ground.position = Vector3(bounds.get_center().x, 0, bounds.get_center().y)
	add_child(ground)

	var body := StaticBody3D.new()
	body.name = "GroundBody"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(bounds.size.x, 2, bounds.size.y)
	cs.shape = box
	cs.position = Vector3(bounds.get_center().x, -1, bounds.get_center().y)
	body.add_child(cs)
	_static_root.add_child(body)


func _build_roads() -> void:
	var asphalt := Models.mat(Color(0.42, 0.45, 0.5), 0.75)
	var path_mat := Models.mat(Color(0.8, 0.83, 0.88), 0.9)
	var berm_mat := Models.mat(Color(0.96, 0.97, 1.0), 0.95)
	var line_mat := Models.mat(Color(0.95, 0.95, 0.9), 0.6)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var berms := SurfaceTool.new()
	berms.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in layout.get("roads", []):
		var pts := _poly(r.get("points", []))
		var w := float(r.get("width", 8))
		_ribbon(st, pts, w, 0.03)
		_berm(berms, pts, w * 0.5 + 0.9, 1.6, 0.35)
		_berm(berms, pts, -(w * 0.5 + 0.9), 1.6, 0.35)
	var hw: Dictionary = layout.get("highway", {})
	if highway.size() > 1:
		var hw_w := float(hw.get("width", 12))
		_ribbon(st, highway, hw_w, 0.04)
		_berm(berms, highway, hw_w * 0.5 + 1.2, 2.2, 0.6)
		_berm(berms, highway, -(hw_w * 0.5 + 1.2), 2.2, 0.6)
	_add_mesh(st, asphalt, "Roads")
	_add_mesh(berms, berm_mat, "SnowBerms")

	var ps := SurfaceTool.new()
	ps.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in layout.get("paths", []):
		_ribbon(ps, _poly(p.get("points", [])), float(p.get("width", 3)), 0.02)
	_add_mesh(ps, path_mat, "Paths")

	# dashed centre line on the highway
	if highway.size() > 1:
		var ls := SurfaceTool.new()
		ls.begin(Mesh.PRIMITIVE_TRIANGLES)
		var acc := 0.0
		for i in highway.size() - 1:
			var a := highway[i]
			var b := highway[i + 1]
			var seg := a.distance_to(b)
			var d := (b - a).normalized()
			var t := 0.0
			while t < seg:
				if fmod(acc + t, 9.0) < 4.0:
					var p0 := a + d * t
					var p1 := a + d * minf(t + 1.0, seg)
					_ribbon(ls, PackedVector2Array([p0, p1]), 0.25, 0.05)
				t += 1.0
			acc += seg
		_add_mesh(ls, line_mat, "HighwayLines")


func _add_mesh(st: SurfaceTool, material: Material, mesh_name: String) -> void:
	st.generate_normals()
	var mesh := st.commit()
	if mesh.get_surface_count() == 0:
		return
	mesh.surface_set_material(0, material)
	var mi := MeshInstance3D.new()
	mi.name = mesh_name
	mi.mesh = mesh
	add_child(mi)


static func _ribbon(st: SurfaceTool, pts: PackedVector2Array, width: float, y: float) -> void:
	if pts.size() < 2:
		return
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for i in pts.size():
		var dir: Vector2
		if i == 0:
			dir = (pts[1] - pts[0]).normalized()
		elif i == pts.size() - 1:
			dir = (pts[i] - pts[i - 1]).normalized()
		else:
			dir = ((pts[i] - pts[i - 1]).normalized() + (pts[i + 1] - pts[i]).normalized()).normalized()
		var n := Vector2(-dir.y, dir.x) * width * 0.5
		left.append(Vector3(pts[i].x + n.x, y, pts[i].y + n.y))
		right.append(Vector3(pts[i].x - n.x, y, pts[i].y - n.y))
	for i in pts.size() - 1:
		st.add_vertex(left[i]); st.add_vertex(right[i]); st.add_vertex(left[i + 1])
		st.add_vertex(right[i]); st.add_vertex(right[i + 1]); st.add_vertex(left[i + 1])


## Low snow ridge along a polyline at a signed offset from it.
static func _berm(st: SurfaceTool, pts: PackedVector2Array, offset: float, width: float, height: float) -> void:
	if pts.size() < 2:
		return
	var rows: Array = []
	for i in pts.size():
		var dir: Vector2
		if i == 0:
			dir = (pts[1] - pts[0]).normalized()
		elif i == pts.size() - 1:
			dir = (pts[i] - pts[i - 1]).normalized()
		else:
			dir = ((pts[i] - pts[i - 1]).normalized() + (pts[i + 1] - pts[i]).normalized()).normalized()
		var n := Vector2(-dir.y, dir.x)
		var c := pts[i] + n * offset
		var h := height * (0.7 + 0.3 * sin(float(i) * 1.7))
		var a := c - n * width * 0.5
		var b := c + n * width * 0.5
		rows.append([Vector3(a.x, 0.01, a.y), Vector3(c.x, h, c.y), Vector3(b.x, 0.01, b.y)])
	for i in rows.size() - 1:
		var r0: Array = rows[i]
		var r1: Array = rows[i + 1]
		for k in 2:
			st.add_vertex(r0[k]); st.add_vertex(r1[k]); st.add_vertex(r0[k + 1])
			st.add_vertex(r0[k + 1]); st.add_vertex(r1[k]); st.add_vertex(r1[k + 1])


# ------------------------------------------------------------ objects

func _build_buildings() -> void:
	for b in layout.get("buildings", []):
		var n := _place(String(b.get("model", "khrushchevka_long_a")), b)
		buildings.append(n)


## Lets the getaway car leave the district (the procedural map has no wall around it).
func open_exit() -> void:
	pass


func _build_yarche() -> void:
	var y: Dictionary = layout.get("yarche", {"pos": [300, 0], "yaw_deg": 0})
	yarche = Models.instance("yarche")
	_static_root.add_child(yarche)
	yarche.transform = _xf(y)
	_finish_yarche()


## Colliders, the red button, the door point and the lights of the placed store model.
func _finish_yarche() -> void:
	if not Models.has_collision(yarche):
		_yarche_collision(yarche)
	red_button = Models.find_prefix(yarche, "RedButton")
	if red_button == null:
		red_button = Node3D.new()
		red_button.name = "RedButton"
		red_button.position = Vector3(0, 1.2, -6)
		yarche.add_child(red_button)
	var box := Models.local_aabb(yarche)
	yarche_box = box
	# Front of the store is local -Z (Blender +Y).
	yarche_door = yarche.global_transform * Vector3(0, 0, box.position.z - 2.5)
	# interior lights
	for i in 3:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.95, 0.85)
		l.light_energy = 1.4
		l.omni_range = 12.0
		l.position = Vector3(-6 + i * 6, maxf(box.end.y - 1.2, 3.0), box.get_center().z)
		yarche.add_child(l)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.1, 0.05)
	glow.light_energy = 2.0
	glow.omni_range = 4.0
	glow.position = Vector3(0, 0.6, 0)
	red_button.add_child(glow)
	buildings.append(yarche)


## Walls with a door gap, for when the model came without its own colliders.
func _yarche_collision(store: Node3D) -> void:
	var box := Models.local_aabb(store)
	var body := StaticBody3D.new()
	store.add_child(body)
	var t := 0.4
	var h := box.size.y
	var x0 := box.position.x
	var x1 := box.end.x
	var zf := box.position.z  # front (local -Z)
	var zb := box.end.z
	var door := 3.2
	var add := func(size: Vector3, center: Vector3):
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		cs.position = center
		body.add_child(cs)
	add.call(Vector3(box.size.x, h, t), Vector3(box.get_center().x, h / 2, zb))
	add.call(Vector3(t, h, box.size.z), Vector3(x0, h / 2, box.get_center().z))
	add.call(Vector3(t, h, box.size.z), Vector3(x1, h / 2, box.get_center().z))
	var side_w := (box.size.x - door) / 2.0
	add.call(Vector3(side_w, h, t), Vector3(x0 + side_w / 2, h / 2, zf))
	add.call(Vector3(side_w, h, t), Vector3(x1 - side_w / 2, h / 2, zf))
	add.call(Vector3(door, h - 2.6, t), Vector3(box.get_center().x, 2.6 + (h - 2.6) / 2, zf))
	add.call(Vector3(box.size.x, t, box.size.z), Vector3(box.get_center().x, h, box.get_center().z))


func _build_props() -> void:
	for p in layout.get("props", []):
		var model := String(p.get("model", "bench"))
		_place(model, p, model != "laundry_pole")
		if model == "street_lamp":
			pass
	for b in layout.get("barricades", []):
		_place("barricade", b)


func _build_cars() -> void:
	for c in layout.get("cars", []):
		_place(String(c.get("model", "car_lada_wreck")), c)


func _build_trees() -> void:
	_tree_body = StaticBody3D.new()
	_tree_body.name = "TreeTrunks"
	add_child(_tree_body)
	_tree_shape.radius = 0.45
	_tree_shape.height = 6.0
	var groups := {}
	for t in layout.get("trees", []):
		var model := String(t.get("model", "pine_tall"))
		if not groups.has(model):
			groups[model] = []
		groups[model].append(_xf(t, float(t.get("scale", 1.0))))
	for model in groups:
		var xfs: Array = groups[model]
		_multimesh(model, xfs, true)
		if model != "bush_snow":
			for xf in xfs:
				var shape_xf := Transform3D(Basis.IDENTITY, xf.origin + Vector3(0, 3, 0))
				PhysicsServer3D.body_add_shape(_tree_body.get_rid(), _tree_shape.get_rid(), shape_xf)


func _build_snowdrifts() -> void:
	var groups := {}
	for s in layout.get("snowdrifts", []):
		var model := String(s.get("model", "snowdrift_1"))
		if not groups.has(model):
			groups[model] = []
		groups[model].append(_xf(s, float(s.get("scale", 1.0))))
	for model in groups:
		_multimesh(model, groups[model], false)


## Splits instances into 90 m chunks so frustum culling and visibility ranges work.
func _multimesh(model: String, xfs: Array, shadows: bool) -> void:
	var chunks := {}
	for xf in xfs:
		var o: Vector3 = (xf as Transform3D).origin
		var key := Vector2i(floori(o.x / 90.0), floori(o.z / 90.0))
		if not chunks.has(key):
			chunks[key] = []
		chunks[key].append(xf)
	for key in chunks:
		_multimesh_chunk(model, chunks[key], shadows)


func _multimesh_chunk(model: String, xfs: Array, shadows: bool) -> void:
	var far := 650.0 if model.begins_with("pine") or model == "spruce" else 320.0
	for part in Models.mesh_parts(model):
		var mesh: Mesh = part[0]
		var local: Transform3D = part[1]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, (xfs[i] as Transform3D) * local)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "MM_" + model
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = far
		mmi.visibility_range_end_margin = 40.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(mmi)


# ------------------------------------------------------------ navigation

func _bake_nav() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.5
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 40.0
	nm.region_min_size = 4.0
	var town := _rect_of(town_poly).grow(40)
	nm.filter_baking_aabb = AABB(Vector3(town.position.x, -2, town.position.y), Vector3(town.size.x, 12, town.size.y))
	nav_region.navigation_mesh = nm
	NavigationServer3D.map_set_cell_size(get_world_3d().navigation_map, 0.5)
	NavigationServer3D.map_set_cell_height(get_world_3d().navigation_map, 0.25)
	nav_region.bake_finished.connect(_on_baked)
	nav_region.bake_navigation_mesh(true)


func _on_baked() -> void:
	is_nav_ready = true
	nav_ready.emit()
	print("NAV_BAKED polygons=", nav_region.navigation_mesh.get_polygon_count())


# ------------------------------------------------------------ fallback layout

func _test_layout() -> Dictionary:
	var d := {
		"town_polygon": [[-200, -120], [220, -140], [260, 120], [-180, 140]],
		"forest_polygon": [[-340, -260], [360, -280], [400, 260], [-320, 280]],
		"spawn": {"pos": [-170, 0], "yaw_deg": -90},
		"yarche": {"pos": [200, 0], "yaw_deg": 90},
		"getaway_car": {"pos": [180, 25], "yaw_deg": -90},
		"highway": {"width": 12, "points": [[180, 30], [260, 40], [400, 60], [600, 40], [900, 0], [1300, 0]]},
		"roads": [{"width": 8, "points": [[-200, 0], [0, 10], [180, 0]]}],
		"buildings": [], "trees": [], "props": [], "cars": [], "snowdrifts": [],
		"waypoints": [
			{"pos": [-60, 5], "radius": 12, "hint": "Иди по улице к магазину", "arena_kills": 8},
			{"pos": [180, 0], "radius": 6, "hint": "Войди в «Ярче!» и нажми красную кнопку", "arena_kills": 0}],
		"spawn_zones": [{"center": [0, 60], "radius": 20}, {"center": [0, -60], "radius": 20}],
	}
	for i in 6:
		d["buildings"].append({"model": "khrushchevka_long_a", "pos": [-120 + i * 55, 45 if i % 2 == 0 else -45], "yaw_deg": 0 if i % 2 == 0 else 180})
	return d
