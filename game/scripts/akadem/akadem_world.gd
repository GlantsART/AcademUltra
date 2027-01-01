class_name AkademWorld
extends Node3D
## Akademgorodok (real map, stage 2: looks) built from res://data/akadem/akadem_proto.json, which
## tools/akadem/build_akadem.py makes from OpenStreetMap. X = east, Z = south, metres.
## Facades are drawn by facade.gdshader; small pieces come from AkademKit and the game's .glb models.

const DATA_PATH := "res://data/akadem/akadem_proto.json"
const FACADE_SHADER := preload("res://scripts/akadem/facade.gdshader")
const GROUND_SHADER := preload("res://scripts/akadem/ground.gdshader")
const Sunc := preload("res://scripts/akadem/sunc.gd")

const KEY_COLOR := {
	"ngu_new": Color(0.2, 0.45, 0.9),
	"ngu_main": Color(0.4, 0.58, 0.88),
	"sunc": Color("399cd6"),
	"dorm4": Color(0.95, 0.55, 0.15),
	"dorm5": Color(0.95, 0.4, 0.15),
	"dom_uchenyh": Color(0.62, 0.35, 0.75),
	"yarche": Color(0.2, 0.72, 0.35),
	"tsvetnoy": Color(0.95, 0.8, 0.2),
	"tsvetnoy_stop": Color(0.95, 0.2, 0.6),
	"spawn": Color(0.9, 0.1, 0.1),
}
const ROAD_Y := {
	"trunk": 0.07, "primary": 0.07, "secondary": 0.065, "tertiary": 0.06, "unclassified": 0.055,
	"residential": 0.055, "living_street": 0.05, "service": 0.045, "pedestrian": 0.04,
	"footway": 0.035, "cycleway": 0.035, "path": 0.03, "track": 0.03, "steps": 0.035, "bridleway": 0.03,
}
const CAR_ROADS := ["trunk", "primary", "secondary", "tertiary", "unclassified", "residential", "living_street", "service"]
const MAIN_ROADS := ["trunk", "primary", "secondary", "tertiary"]
## floor bands in the accent colour (brick houses with light belts, schools)
const ARCH_BANDS := {"stalin": 1.0, "school": 0.8, "institute": 0.35}
## how far each kind of thing is drawn (metres)
const PROP_RANGE := {
	"street_lamp": 330.0, "kit:lamp_ilyicha": 330.0, "kit:lamp_mushroom": 230.0, "bench": 130.0,
	"trash_container": 160.0, "fence_section": 140.0,
	"kit:road_fence": 170.0, "kit:sign_crossing": 170.0, "kit:container_fence": 160.0, "laundry_pole": 150.0,
	"snowman": 140.0, "swing": 200.0, "slide": 200.0, "climber": 200.0, "carousel": 200.0, "sandbox": 170.0,
	"snowdrift_1": 220.0, "snowdrift_2": 220.0, "snowdrift_3": 220.0,
}
const TREE_MODELS := ["pine_tall", "pine_mid", "spruce", "birch", "bush_snow"]
const TREE_NEAR := 190.0
const TREE_FAR := 1500.0
const CHUNK := 120.0  # buildings are grouped into square chunks (culling, and the ending blows them up chunk by chunk)

## Set before build(): the game puts its own "Ярче!" model (with the shop inside) where the OSM box stands,
## and needs no debug labels or beacons.
var game_mode := false

var data: Dictionary
var keypoints: Array = []
var spawn_xf := Transform3D.IDENTITY
var boundary := PackedVector2Array()
var labels_root: Node3D
var beacons_root: Node3D
var signs_root: Node3D
var details_root: Node3D
var breakables: Breakables         # what the car knocks down: road fences, small lamps, road signs
var tree_sway: TreeSway            # trees the car crashed into rock and shed snow
var chunks: Array[Node3D] = []      # building chunk roots, origin at the chunk centre
var domes: Array[Node3D] = []
var boundary_body: StaticBody3D     # invisible wall around the play area
var sunc: Sunc

var _body: StaticBody3D
var _col_faces := PackedVector3Array()  # props, rinks: committed as one trimesh
var _trunk_faces := PackedVector3Array()  # tree trunks: solid, but not part of the navigation mesh
var _store := {}                        # game mode: door, out, half width, depth of the store model
var _foot := {}                         # game mode: chunk (Vector2i) -> footprints of the near buildings, see in_building
var _wall_ring := PackedVector2Array()  # game mode: outline of the outer wall, see wall_ring
var _clear: Array[Vector3] = []         # (x, z, r) circles kept free of trees and props (story sets, SUNC's square)
var _mall_clear_bounds := Rect2()
var _mall_clear_zones: Array[Array] = [] # [bounds, polygon] in world XZ
var _solid_props := {}                  # chunk -> oriented boxes before conversion to hollow triangle shells
var _ground_cs: CollisionShape3D        # the one box the whole ground stands on (until a cellar cuts it)
var _ground_mats: Array[ShaderMaterial] = []
var _ground_outer: MeshInstance3D       # flat snow plane past the map, hidden by prepare_aerial_view
var _treeline: MeshInstance3D           # dark forest band on the horizon, hidden by prepare_aerial_view
var _far_trees: Array[MultiMeshInstance3D] = []  # TreeFar_* chunks, filled in _instances by name
var _ent_chunks := {}                    # CHUNK (Vector2i) -> entrances {p, fwd, half}, see _blank_ranges

const FOREST_BAND := 60.0   # game mode: forest strip between the town outline and the outer wall
const WALL_HEIGHT := 40.0
const GF_SHOP := 1    # ground floor shop front, as in facade.gdshader
const GF_BLANK := 3   # ground floor without windows, as in facade.gdshader
const S_MODERN := 12  # style number, as in facade.gdshader
const S_BLANK := 10   # plain wall, no windows: gable ends (_gables)
const NGU_BLANK_SHELL := ["w463266525"] # old NGU front: ngu_fronts.gd draws the windows, see _blank_codes
const ENT_DEPTH := 3.6  # how far an entrance reaches out of the wall with its porch, m
const ENT_HALF := {0: 1.2, 1: 2.4, 2: 1.3, 3: 4.2, 4: 5.75, 5: 1.55, 6: 1.2, 7: 4.75}   # half width of each entrance kit's canopy, m; 6: side stair, the platform only
## Balcony variants with glazing (a closed shell with collision). Others are open. New closed variants go here.
const BALCONY_ENCLOSED := [1, 2, 5]


func build() -> void:
	var txt := FileAccess.get_file_as_string(DATA_PATH)
	var parsed = JSON.parse_string(txt)
	if not parsed is Dictionary:
		push_error("Cannot read %s — run python tools/akadem/build_akadem.py" % DATA_PATH)
		return
	data = parsed
	preload("res://scripts/akadem/ngu_passages.gd").cut(self)  # arches through the NGU wings, before walls and nav
	preload("res://scripts/akadem/ngu_square.gd").clear(self)  # no trees or props on the NGU square, before props and trees
	keypoints = data.get("keypoints", []).duplicate()
	for p in data.get("boundary", []):
		boundary.append(Vector2(p[0], p[1]))
	var sp: Dictionary = data.get("spawn", {})
	var s: Array = sp.get("p", [0, 0])
	spawn_xf = Transform3D(Basis(Vector3.UP, deg_to_rad(float(sp.get("yaw_deg", 0.0)))), Vector3(s[0], 0, s[1]))
	if game_mode:
		var y: Dictionary = data.get("game", {}).get("yarche", {})
		if y.has("door"):
			_store = {"door": Vector2(y["door"][0], y["door"][1]), "out": Vector2(y["out"][0], y["out"][1]).normalized(),
				"hw": 11.2, "depth": 17.7}
		for wp: Dictionary in data.get("game", {}).get("route", []):
			if wp.get("id") == "dom_uchenyh":
				# Driveway onto Morskoy opposite Ilyicha. Clear the railing and its collider.
				_clear.append(Vector3(132.1, 395.15, 4.0))
			for c in wp.get("clear", []):
				_clear.append(Vector3(float(c[0]), float(c[1]), float(c[2])))

	_body = StaticBody3D.new()
	_body.name = "Collision"
	_body.collision_layer = Game.LAYER_WORLD | Game.LAYER_NAV
	add_child(_body)
	for n in ["Labels", "Beacons", "Signs", "Details"]:
		var node := Node3D.new()
		node.name = n
		add_child(node)
	labels_root = get_node("Labels")
	beacons_root = get_node("Beacons")
	signs_root = get_node("Signs")
	details_root = get_node("Details")
	labels_root.visible = false
	beacons_root.visible = false
	breakables = Breakables.new()
	breakables.name = "Breakables"
	breakables.details_root = details_root
	add_child(breakables)
	tree_sway = TreeSway.new()
	tree_sway.name = "TreeSway"
	add_child(tree_sway)

	var t0 := Time.get_ticks_msec()
	var steps := [_build_ground, _build_roads, _build_markings, _build_buildings, _build_domes, _build_details,
		_build_stops, _build_props, _build_rinks, _build_stadium, _build_signs, _build_trees, _build_treeline, _build_boundary]
	if not game_mode:
		steps += [_build_labels, _build_beacons]
	var times := PackedStringArray()
	for step: Callable in steps:
		var t := Time.get_ticks_msec()
		step.call()
		times.append("%s=%d" % [step.get_method().trim_prefix("_build_"), Time.get_ticks_msec() - t])
		if game_mode and Game.loading:
			await Game.load_progress(12 + roundi(58.0 * times.size() / steps.size()))
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(_col_faces)
	var cs := CollisionShape3D.new()
	cs.name = "SmallThings"
	cs.shape = shape
	_body.add_child(cs)
	if not _trunk_faces.is_empty():
		var trunks := StaticBody3D.new()
		trunks.name = "TreeTrunks"
		trunks.collision_layer = Game.LAYER_WORLD
		trunks.set_meta("trees", true)   # the car tells TreeSway which tree it hit
		var ts := ConcavePolygonShape3D.new()
		ts.backface_collision = true
		ts.set_faces(_trunk_faces)
		var tcs := CollisionShape3D.new()
		tcs.shape = ts
		trunks.add_child(tcs)
		add_child(trunks)
	print("AKADEM_TIMES ", " ".join(times))
	print("AKADEM_BUILT ms=", Time.get_ticks_msec() - t0, " buildings=", data.get("buildings", []).size(),
		" roads=", data.get("roads", []).size(), " trees=", data.get("trees", []).size() / 5,
		" signs=", data.get("signs", []).size())


## The outer wall's outline: the town outline grown by FOREST_BAND in game mode (just the outline otherwise).
func wall_ring() -> PackedVector2Array:
	if not game_mode or boundary.size() < 3:
		return boundary
	if _wall_ring.is_empty():
		var best := 0.0
		for poly in Geometry2D.offset_polygon(boundary, FOREST_BAND, Geometry2D.JOIN_ROUND):
			var area := absf(_area(poly))   # the outline is the biggest piece (any hole lies inside it)
			if area > best:
				best = area
				_wall_ring = poly
		if _wall_ring.is_empty():
			_wall_ring = boundary
	return _wall_ring


static func _area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in poly.size():
		s += poly[i].cross(poly[(i + 1) % poly.size()])
	return s * 0.5


## Is (x, z) kept free for a story set, SUNC's square or the mall's stairs and plazas?
func cleared(x: float, z: float) -> bool:
	for c in _clear:
		if Vector2(x - c.x, z - c.y).length() < c.z:
			return true
	var p := Vector2(x, z)
	if _mall_clear_bounds.has_point(p):
		for zone in _mall_clear_zones:
			if (zone[0] as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, zone[1]):
				return true
	return false


func in_play(p: Vector3) -> bool:
	return Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), boundary)


## Game mode: is (x, z) on the footprint of the store model (plus pad metres)?
func in_store(x: float, z: float, pad := 1.0) -> bool:
	if _store.is_empty():
		return false
	var d := Vector2(x, z) - (_store["door"] as Vector2)
	var o: Vector2 = _store["out"]
	var along := d.dot(Vector2(-o.y, o.x))
	var depth := -d.dot(o)
	return absf(along) < float(_store["hw"]) + pad and depth > -pad and depth < float(_store["depth"]) + pad


## Game mode: a building that overlaps the store model, or a small one (the real store's vestibules) on the
## apron in front of its door.
func _blocks_store(b: Dictionary) -> bool:
	if _store.is_empty():
		return false
	var v: Array = b.get("v", [])
	var c := Vector2.ZERO
	for p in v:
		if in_store(float(p[0]), float(p[1]), 0.3):
			return true
		c += Vector2(float(p[0]), float(p[1]))
	c /= maxf(v.size(), 1)
	var d := c - (_store["door"] as Vector2)
	var o: Vector2 = _store["out"]
	var front := d.dot(o)
	var along := absf(d.dot(Vector2(-o.y, o.x)))
	return front > 0.0 and front < 9.0 and along < 9.0 and float(b.get("top", 0.0)) < 6.0


## Game mode: is a spawn point at p inside a closed house or within `radius` of its wall? Only the street level
## counts: raised parts and canopies above head height (base) and roofs below p.y are ignored. The walkable
## store and school are excluded, as StuckWatch uses these footprints to detect players inside solid houses.
func in_building(p: Vector3, radius: float) -> bool:
	var q := Vector2(p.x, p.z)
	for kx in range(floori((q.x - radius) / CHUNK), floori((q.x + radius) / CHUNK) + 1):
		for kz in range(floori((q.y - radius) / CHUNK), floori((q.y + radius) / CHUNK) + 1):
			for fp: Dictionary in _foot.get(Vector2i(kx, kz), []):
				if float(fp["base"]) > p.y + 1.5 or float(fp["top"]) < p.y:
					continue
				if not (fp["rect"] as Rect2).grow(radius).has_point(q):
					continue
				if fp.has("walk_plane") and (fp["walk_plane"] as Plane).distance_to(p) >= -0.025:
					continue  # A foot on a deck or ramp is above its solid volume.
				var inside := false
				for ring: PackedVector2Array in fp["rings"]:
					if Geometry2D.is_point_in_polygon(q, ring):
						inside = not inside   # even-odd: a courtyard ring cancels the outer one
					for i in ring.size():
						if Geometry2D.get_closest_point_to_segment(q, ring[i], ring[(i + 1) % ring.size()]).distance_to(q) < radius:
							return true
				if inside:
					return true
	return false


## Everything the final blast takes down: building chunks and domes (with flying debris), then the street
## furniture, trees and signs (they just sink into the dust).
func destructibles() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n in chunks:
		out.append(n)
	for n in domes:
		out.append(n)
	var stadium := get_node_or_null("Stadium") as Node3D
	if stadium:
		stadium.set_meta("sink", 30.0)
		out.append(stadium)
	for root in [details_root, signs_root]:
		for n in root.get_children():
			if n is Node3D:
				n.set_meta("sink", 30.0)
				out.append(n)
	return out


## Lets the getaway car leave the play area.
func open_boundary() -> void:
	if boundary_body:
		for c in boundary_body.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).set_deferred("disabled", true)


## Replace the flat outskirts with the panorama, keeping the district's low-detail trees.
func prepare_aerial_view(trees: ShaderMaterial) -> void:
	if is_instance_valid(_ground_outer):
		_ground_outer.visible = false
	if is_instance_valid(_treeline):
		_treeline.visible = false
	for mmi in _far_trees:
		if is_instance_valid(mmi):
			mmi.visibility_range_end = 0.0
			mmi.material_override = trees


# ------------------------------------------------------------ helpers

static func _mat(c: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


static func _glow_mat(c: Color, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _commit(st: SurfaceTool, material: Material, node_name: String, collide := false, shadows := true) -> MeshInstance3D:
	st.index()
	var mesh := st.commit()
	if mesh.get_surface_count() == 0:
		return null
	mesh.surface_set_material(0, material)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		cs.shape = mesh.create_trimesh_shape()
		cs.name = node_name + "Shape"
		_body.add_child(cs)
	return mi


func _add_mesh(mesh: ArrayMesh, node_name: String, shadows := true, parent: Node = null) -> MeshInstance3D:
	if mesh == null or mesh.get_surface_count() == 0:
		return null
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else self).add_child(mi)
	return mi


## Flat quad facing up; corners in any winding.
static func _quad_up(st: SurfaceTool, c: Array, y: float) -> void:
	var a: Vector2 = c[0]
	var b: Vector2 = c[1]
	var d: Vector2 = c[2]
	var area := (b - a).cross(d - a)
	var order := [0, 1, 2, 0, 2, 3] if area > 0 else [0, 2, 1, 0, 3, 2]
	for i in order:
		var p: Vector2 = c[i]
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(p.x, y, p.y))


## Left/right offset lines of a polyline (miter joints, capped).
static func _offsets(pts: PackedVector2Array, off: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size():
		var dir: Vector2
		var miter := 1.0
		if i == 0:
			dir = (pts[1] - pts[0]).normalized()
		elif i == pts.size() - 1:
			dir = (pts[i] - pts[i - 1]).normalized()
		else:
			var d0 := (pts[i] - pts[i - 1]).normalized()
			var d1 := (pts[i + 1] - pts[i]).normalized()
			dir = (d0 + d1).normalized()
			if dir == Vector2.ZERO:
				dir = d1
			miter = clampf(1.0 / maxf(absf(Vector2(-dir.y, dir.x).dot(Vector2(-d0.y, d0.x))), 0.01), 1.0, 2.0)
		out.append(pts[i] + Vector2(-dir.y, dir.x) * off * miter)
	return out


static func _ribbon(st: SurfaceTool, pts: PackedVector2Array, width: float, y: float) -> void:
	if pts.size() < 2:
		return
	var left := _offsets(pts, width * 0.5)
	var right := _offsets(pts, -width * 0.5)
	for i in pts.size() - 1:
		_quad_up(st, [left[i], right[i], right[i + 1], left[i + 1]], y)
	for p in [pts[0], pts[pts.size() - 1]]:
		_disc(st, p, width * 0.5, y)


static func _disc(st: SurfaceTool, c: Vector2, r: float, y: float, seg := 10) -> void:
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		# CCW in (x, z) numbers = clockwise when seen from above = front face up
		for p in [c, c + Vector2(cos(a0), sin(a0)) * r, c + Vector2(cos(a1), sin(a1)) * r]:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(p.x, y, p.y))


static func _pts(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in arr:
		out.append(Vector2(float(p[0]), float(p[1])))
	return out


static func _lin(hex: String) -> Color:
	return Color.html(hex).srgb_to_linear()


## Only boxes used for solid collision count, never the bounds of a whole shelter or building.
func in_solid_prop(point: Vector3) -> bool:
	var chunk := Vector2i(floori(point.x / CHUNK), floori(point.z / CHUNK))
	for solid: Dictionary in _solid_props.get(chunk, []):
		if (solid.box as AABB).has_point((solid.inverse as Transform3D) * point):
			return true
	return false


func _remember_solid(xf: Transform3D, box: AABB) -> void:
	# A fully enclosed capsule touches no triangles. Retain only shells large
	# enough to contain it; a small inward margin keeps surface contact out.
	if game_mode:
		var size := box.size * xf.basis.get_scale()
		if size[size.min_axis_index()] >= 0.8:
			var bounds := xf * box
			var solid := {"inverse": xf.affine_inverse(), "box": box.grow(-0.1)}
			for x in range(floori(bounds.position.x / CHUNK), floori(bounds.end.x / CHUNK) + 1):
				for z in range(floori(bounds.position.z / CHUNK), floori(bounds.end.z / CHUNK) + 1):
					var chunk := Vector2i(x, z)
					if not _solid_props.has(chunk):
						_solid_props[chunk] = []
					_solid_props[chunk].append(solid)


func _box_faces(xf: Transform3D, box: AABB) -> void:
	_remember_solid(xf, box)
	var p := box.position
	var e := box.end
	var c := [Vector3(p.x, p.y, p.z), Vector3(e.x, p.y, p.z), Vector3(e.x, p.y, e.z), Vector3(p.x, p.y, e.z),
		Vector3(p.x, e.y, p.z), Vector3(e.x, e.y, p.z), Vector3(e.x, e.y, e.z), Vector3(p.x, e.y, e.z)]
	for f in [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 6, 7]]:
		var a: Vector3 = xf * (c[f[0]] as Vector3)
		var b: Vector3 = xf * (c[f[1]] as Vector3)
		var cc: Vector3 = xf * (c[f[2]] as Vector3)
		var d: Vector3 = xf * (c[f[3]] as Vector3)
		_col_faces.append_array([a, b, cc, a, cc, d])


## A static body with a two-sided trimesh made of `faces` (in the parent's local space).
func _add_collider(parent: Node3D, faces: PackedVector3Array, layers: int, node_name: String) -> void:
	if faces.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = layers
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)


## Instances of one mesh, split into square chunks so frustum culling and draw distances work.
func _instances(mesh: Mesh, xfs: Array, chunk: float, vis_begin: float, vis_end: float, shadows: bool, node_name: String) -> void:
	if xfs.is_empty() or mesh == null:
		return
	var far_tree := node_name.begins_with("TreeFar_")  # read from the name given here, before Godot renames duplicates
	var groups := {}
	for xf: Transform3D in xfs:
		var k := Vector2i(floori(xf.origin.x / chunk), floori(xf.origin.z / chunk))
		if not groups.has(k):
			groups[k] = []
		groups[k].append(xf)
	for k: Vector2i in groups:
		var arr: Array = groups[k]
		var centre := Vector3((k.x + 0.5) * chunk, 0, (k.y + 0.5) * chunk)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = arr.size()
		for i in arr.size():
			var xf: Transform3D = arr[i]
			xf.origin -= centre
			mm.set_instance_transform(i, xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = node_name
		mmi.multimesh = mm
		mmi.position = centre
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_begin = vis_begin
		mmi.visibility_range_end = vis_end
		details_root.add_child(mmi)
		if far_tree:
			_far_trees.append(mmi)


# ------------------------------------------------------------ ground

## Map ground rect in world XZ: position is the min corner, size the extent (data.ground.rect, or a default box).
func ground_rect() -> Rect2:
	var g: Dictionary = data.get("ground", {})
	var r: Array = g.get("rect", [-1000, -1000, 1000, 1000])
	return Rect2(float(r[0]), float(r[1]), float(r[2]) - float(r[0]), float(r[3]) - float(r[1]))


func _build_ground() -> void:
	var g: Dictionary = data.get("ground", {})
	var rect := ground_rect()
	var size := rect.size
	var centre := Vector3(rect.get_center().x, 0, rect.get_center().y)

	var map := MeshInstance3D.new()
	map.name = "GroundMap"
	var pm := PlaneMesh.new()
	pm.size = size
	var m := ShaderMaterial.new()
	m.shader = GROUND_SHADER
	var tex_path := String(g.get("texture", ""))
	if ResourceLoader.exists(tex_path):
		m.set_shader_parameter("albedo_tex", load(tex_path))
	else:
		push_warning("Ground texture not imported yet: run Godot --import once")
		var c: Array = g.get("color", [233, 237, 242])
		m.set_shader_parameter("use_tex", false)
		m.set_shader_parameter("albedo", Color8(int(c[0]), int(c[1]), int(c[2])))
	_ground_mats.append(m)
	pm.material = m
	map.mesh = pm
	map.position = centre
	map.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(map)

	var outer := MeshInstance3D.new()
	outer.name = "GroundOuter"
	var om := PlaneMesh.new()
	om.size = size + Vector2(6000, 6000)
	var c2: Array = g.get("color", [233, 237, 242])
	var omat := ShaderMaterial.new()
	omat.shader = GROUND_SHADER
	omat.set_shader_parameter("use_tex", false)
	omat.set_shader_parameter("albedo", Color8(int(c2[0]) - 8, int(c2[1]) - 6, int(c2[2]) - 3))
	_ground_mats.append(omat)
	om.material = omat
	outer.mesh = om
	outer.position = centre + Vector3(0, -0.03, 0)
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(outer)
	_ground_outer = outer

	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x + 4000, 2, size.y + 4000)
	cs.shape = box
	cs.position = centre + Vector3(0, -1, 0)
	_body.add_child(cs)
	_ground_cs = cs


## Game mode: a cellar under the street (the Co.Mein bar). The ground box gives way over `cut` (a rectangle in
## `frame`'s x, z): boxes round it keep the rest of the ground as it was, and over the cut a slab from `slab_y`
## to 0 is left, open over `hole` (the stairwell), where the ground is not drawn either. All of them are boxes
## of the ground body, so everything that tells the ground by its BoxShape3D (StuckWatch) still does.
func cut_ground(frame: Transform3D, cut: Rect2, hole: Rect2, slab_y: float) -> void:
	if _ground_cs == null:
		return
	var box := _ground_cs.shape as BoxShape3D
	var c := _ground_cs.position
	var full := Rect2(c.x - box.size.x * 0.5, c.z - box.size.z * 0.5, box.size.x, box.size.z)
	_body.remove_child(_ground_cs)
	_ground_cs.free()
	_ground_cs = null
	var h := Rect2()
	for k in 4:
		var q := frame * Vector3(cut.position.x + cut.size.x * (k % 2), 0.0, cut.position.y + cut.size.y * (k / 2))
		h = Rect2(q.x, q.z, 0, 0) if k == 0 else h.expand(Vector2(q.x, q.z))
	h = h.grow(0.5)
	# the rest of the ground: four axis-aligned boxes round the cut's bounds
	for r: Rect2 in [Rect2(full.position.x, full.position.y, h.position.x - full.position.x, full.size.y),
			Rect2(h.end.x, full.position.y, full.end.x - h.end.x, full.size.y),
			Rect2(h.position.x, full.position.y, h.size.x, h.position.y - full.position.y),
			Rect2(h.position.x, h.end.y, h.size.x, full.end.y - h.end.y)]:
		_ground_piece(Transform3D.IDENTITY, r, -2.0, 0.0)
	# between those bounds and the cut: four boxes along its sides in its own frame, reaching past the bounds
	var L := h.size.length()
	for r: Rect2 in [Rect2(cut.position.x - L, cut.end.y, cut.size.x + 2.0 * L, L),
			Rect2(cut.position.x - L, cut.position.y - L, cut.size.x + 2.0 * L, L),
			Rect2(cut.end.x, cut.position.y, L, cut.size.y), Rect2(cut.position.x - L, cut.position.y, L, cut.size.y)]:
		_ground_piece(frame, r, -2.0, 0.0)
	# the slab over the cellar, round the stairwell
	for r: Rect2 in [Rect2(cut.position.x, cut.position.y, cut.size.x, hole.position.y - cut.position.y),
			Rect2(cut.position.x, hole.end.y, cut.size.x, cut.end.y - hole.end.y),
			Rect2(cut.position.x, hole.position.y, hole.position.x - cut.position.x, hole.size.y),
			Rect2(hole.end.x, hole.position.y, cut.end.x - hole.end.x, hole.size.y)]:
		_ground_piece(frame, r, slab_y, 0.0)
	for m in _ground_mats:
		m.set_shader_parameter("hole_o", Vector2(frame.origin.x, frame.origin.z))
		m.set_shader_parameter("hole_t", Vector2(frame.basis.x.x, frame.basis.x.z).normalized())
		m.set_shader_parameter("hole_r", Vector4(hole.position.x, hole.position.y, hole.end.x, hole.end.y))


func _ground_piece(frame: Transform3D, r: Rect2, y0: float, y1: float) -> void:
	if r.size.x <= 0.01 or r.size.y <= 0.01:
		return
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(r.size.x, y1 - y0, r.size.y)
	cs.shape = box
	cs.transform = frame * Transform3D(Basis.IDENTITY, Vector3(r.get_center().x, (y0 + y1) * 0.5, r.get_center().y))
	_body.add_child(cs)


# ------------------------------------------------------------ roads, kerbs & markings

func _build_roads() -> void:
	var car := SurfaceTool.new()
	car.begin(Mesh.PRIMITIVE_TRIANGLES)
	var main := SurfaceTool.new()
	main.begin(Mesh.PRIMITIVE_TRIANGLES)
	var walk := SurfaceTool.new()
	walk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var kerb := AkademKit.Builder.new()
	var kerb_col := Color.html("#BDBAB3")
	for r in data.get("roads", []):
		var cls := String(r.get("cls", "footway"))
		var pts := _pts(r.get("pts", []))
		var w := float(r.get("w", 2.0))
		var y := float(ROAD_Y.get(cls, 0.03))
		if cls in MAIN_ROADS:
			_ribbon(main, pts, w, y)
		elif cls in CAR_ROADS:
			_ribbon(car, pts, w, y)
		else:
			_ribbon(walk, pts, w, y)
		if cls in CAR_ROADS and cls != "service" and pts.size() > 1:
			for side in [-1.0, 1.0]:
				_kerb(kerb, pts, side * (w * 0.5 + 0.1), 0.22, 0.14, kerb_col, r.get("spans", {}))
	# Fill the mouths as one patch above every incident ribbon, below the paint.
	for patch in data.get("junctions", []):
		var hull := Geometry2D.convex_hull(_pts(patch[1]))
		var st := main if patch[0] else car
		for i in range(1, hull.size() - 2):
			for p: Vector2 in [hull[0], hull[i], hull[i + 1]]:
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(p.x, 0.071 if patch[0] else 0.056, p.y))
	_commit(main, _mat(Color(0.34, 0.36, 0.39), 0.75), "RoadsMain", false, false)
	_commit(car, _mat(Color(0.44, 0.46, 0.49), 0.8), "RoadsLocal", false, false)
	_commit(walk, _mat(Color(0.74, 0.75, 0.78), 0.9), "Footpaths", false, false)
	_add_mesh(kerb.commit(), "Kerbs", false)


func _kerb(b: AkademKit.Builder, pts: PackedVector2Array, off: float, width: float, h: float, col: Color, spans: Dictionary) -> void:
	var a := _offsets(pts, off - width * 0.5)
	var c := _offsets(pts, off + width * 0.5)
	for i in pts.size() - 1:
		var pa := Vector3(a[i].x, h, a[i].y)
		var pb := Vector3(a[i + 1].x, h, a[i + 1].y)
		var qa := Vector3(c[i].x, h, c[i].y)
		var qb := Vector3(c[i + 1].x, h, c[i + 1].y)
		var d := (pts[i + 1] - pts[i]).normalized()
		var n := Vector3(-d.y, 0, d.x)
		for span in spans.get("%d:%d" % [signf(off), i], [[0, 1]]):
			var p0 := pa.lerp(pb, span[0])
			var p1 := pa.lerp(pb, span[1])
			var q0 := qa.lerp(qb, span[0])
			var q1 := qa.lerp(qb, span[1])
			b.quad(p0, p1, q1, q0, Vector3.UP, col)
			b.quad(p0, p1, p1 - Vector3(0, h, 0), p0 - Vector3(0, h, 0), -n, col.darkened(0.1))
			b.quad(q0, q1, q1 - Vector3(0, h, 0), q0 - Vector3(0, h, 0), n, col.darkened(0.1))


func _build_markings() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in data.get("roads", []):
		if not r.get("mark", false):
			continue
		var pts := _pts(r.get("pts", []))
		var y := float(ROAD_Y.get(String(r.get("cls")), 0.06)) + 0.012
		var acc := 0.0
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var seg := a.distance_to(b)
			if seg < 0.01:
				continue
			var d := (b - a) / seg
			var n := Vector2(-d.y, d.x) * 0.08
			for span in r.get("spans", {}).get("0:%d" % i, [[0, 1]]):
				var start := seg * float(span[0])
				var end := seg * float(span[1])
				var t := start - fmod(acc + start, 9.0)
				while t < end:
					var lo := maxf(start, t)
					var hi := minf(t + 3.0, end)
					if hi - lo > 0.55:
						var p0 := a + d * lo
						var p1 := a + d * hi
						_quad_up(st, [p0 + n, p0 - n, p1 - n, p1 + n], y)
					t += 9.0
			acc += seg
	for c in data.get("crossings", []):
		var p := Vector2(c["p"][0], c["p"][1])
		var d := Vector2(c["d"][0], c["d"][1]).normalized()
		var across := Vector2(-d.y, d.x)
		var half := float(c.get("w", 8.0)) * 0.5 - 0.4
		var k := -half
		while k <= half:
			var q := p + across * k
			var a := d * 1.6
			var b := across * 0.25
			_quad_up(st, [q - a - b, q + a - b, q + a + b, q - a + b], 0.085)
			k += 1.0
	_commit(st, _mat(Color(0.96, 0.96, 0.92), 0.6), "Markings", false, false)


# ------------------------------------------------------------ buildings

func _new_facade_tool() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ch in 4:
		st.set_custom_format(ch, SurfaceTool.CUSTOM_RGBA_FLOAT)
	return st


## Buildings go into 120 m chunks by their centre: one mesh per chunk (walls near the play area, distant
## walls, roofs, undersides as surfaces) and two colliders for the near buildings: walls (also the navigation
## source) and roofs with the undersides of raised parts.
func _build_buildings() -> void:
	preload("res://scripts/akadem/lecture_hall.gd").prepare(self)   # splits the NSU lecture block before its walls are built
	preload("res://scripts/akadem/campus_small.gd").prepare(self)   # ski base flag, booth and base trees, before the walls
	preload("res://scripts/akadem/mall.gd").prepare(self)
	preload("res://scripts/akadem/mall_6a.gd").prepare(self)
	preload("res://scripts/akadem/ilyicha_8_10.gd").prepare(self)
	preload("res://scripts/akadem/dorm4.gd").prepare(self)
	preload("res://scripts/akadem/campus_details.gd").prepare(self)
	preload("res://scripts/akadem/stop_tsvetnoy.gd").prepare(self)
	preload("res://scripts/akadem/zhemchuzhnaya_34.gd").prepare(self)
	var fmat := ShaderMaterial.new()
	fmat.shader = FACADE_SHADER
	var snow := _mat(Color(0.93, 0.95, 0.99), 0.92)
	var grey := _mat(Color(0.55, 0.56, 0.58))
	_ent_chunks.clear()
	for e in data.get("entrances", []):
		if in_store(float(e[0]), float(e[1]), 1.5):
			continue   # not drawn, see _build_details
		var p := Vector2(float(e[0]), float(e[1]))
		var yaw := deg_to_rad(float(e[2]))
		var ck := Vector2i(floori(p.x / CHUNK), floori(p.y / CHUNK))
		if not _ent_chunks.has(ck):
			_ent_chunks[ck] = []
		_ent_chunks[ck].append({"p": p, "fwd": Vector2(sin(yaw), cos(yaw)), "half": float(ENT_HALF.get(int(e[4]), 1.5)),
			"kind": int(e[4])})
	var groups := {}
	for b in data.get("buildings", []):
		if game_mode and (String(b.get("key", "")) == "yarche" or _blocks_store(b)):
			continue   # the store model stands here instead
		var pts := _pts(b.get("v", []))
		if b.get("osm") == Sunc.OSM:
			if sunc:
				continue   # the data has it in two pieces of different height
			sunc = Sunc.new()
			add_child(sunc)
			sunc.build(Sunc.outline(data.buildings))
			chunks.append(sunc)  # shell, glass, lights and furniture sink together in the ending
			if not game_mode:
				keypoints.append(sunc.keypoint())
			# Keep the paved square clear, and retire the generated door spawn on the west wall.
			for c: Vector3 in [Vector3(24, 12, 18), Vector3(22, 32, 11.5), Vector3(-13.8, -7.4, 2.0)]:
				var center := sunc.to_global(Vector3(c.x, 0, c.y))
				_clear.append(Vector3(center.x, center.z, c.z))
			continue
		if b.get("tsvetnoy_shell", false) or b.get("zhemchuzhnaya_34", false):
			continue
		if b.get("mall", false) or b.get("mall6a", false) or b.get("hut", false) or b.get("ilyicha8", false) or b.get("campus_small", false):
			if game_mode and b.get("osm") != "w72016475":
				_add_footprint(b, pts)
			continue  # The mall draws and collides with its own shell.
		var c := Vector2.ZERO
		for p in pts:
			c += p
		c /= maxf(pts.size(), 1)
		var k := Vector2i(floori(c.x / CHUNK), floori(c.y / CHUNK))
		if not groups.has(k):
			var under := SurfaceTool.new()
			under.begin(Mesh.PRIMITIVE_TRIANGLES)
			var roofs := SurfaceTool.new()
			roofs.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[k] = {"play": _new_facade_tool(), "far": _new_facade_tool(), "roof": roofs, "under": under,
				"n_play": 0, "n_far": 0, "n_under": 0, "top": 0.0, "col": PackedVector3Array()}
		var g: Dictionary = groups[k]
		var o := Vector3((k.x + 0.5) * CHUNK, 0, (k.y + 0.5) * CHUNK)
		var near := bool(b.get("play", false)) or String(b.get("key", "")) != ""
		if not near and boundary.size() > 2:
			# "play" is decided by the centre alone: a border house sharing any area with the play zone is near too
			var outer := pts   # one ring: all vertices; with courtyards the outer ring comes first
			var rings: Array = b.get("rings", [])
			if rings.size() > 1:
				outer = PackedVector2Array()
				for i in rings[0]:
					outer.append(pts[int(i)])
			# (in the game: any area inside the outer wall, so the houses of the forest strip are solid too)
			near = not Geometry2D.intersect_polygons(outer, wall_ring()).is_empty()
		# ngu_fronts.gd draws the old front itself: its procedural walls are blank, collision and nav are unchanged.
		var shell: Dictionary = b
		if String(b.get("osm", "")) in NGU_BLANK_SHELL:
			shell = b.duplicate()
			shell["ws"] = _blank_codes(b)
		_facade(g["play"] if near else g["far"], shell, pts, o)
		_gables(g["play"] if near else g["far"], b, o)
		g["n_play" if near else "n_far"] += 1
		if near and game_mode:
			_add_footprint(b, pts)
		if _roof(g["roof"], g["under"], b, o, g["col"], near):
			g["n_under"] += 1
		g["top"] = maxf(float(g["top"]), float(b.get("top", 6.0)))
	for k: Vector2i in groups:
		var g: Dictionary = groups[k]
		var root := Node3D.new()
		root.name = "Chunk_%d_%d" % [k.x, k.y]
		root.position = Vector3((k.x + 0.5) * CHUNK, 0, (k.y + 0.5) * CHUNK)
		root.set_meta("sink", float(g["top"]) + 6.0)
		root.set_meta("debris", true)
		add_child(root)
		var mesh := ArrayMesh.new()
		var mats: Array[Material] = []
		if int(g["n_play"]) > 0:
			(g["play"] as SurfaceTool).commit(mesh)
			mats.append(fmat)
			# the walls are also what the navigation mesh is baked from; the roofs below are not
			_add_collider(root, mesh.get_faces(), Game.LAYER_WORLD | Game.LAYER_NAV, "WallCollision")
		_add_collider(root, g["col"], Game.LAYER_WORLD, "RoofCollision")
		if int(g["n_far"]) > 0:
			(g["far"] as SurfaceTool).commit(mesh)
			mats.append(fmat)
		(g["roof"] as SurfaceTool).index()
		(g["roof"] as SurfaceTool).commit(mesh)
		mats.append(snow)
		if int(g["n_under"]) > 0:
			(g["under"] as SurfaceTool).index()
			(g["under"] as SurfaceTool).commit(mesh)
			mats.append(grey)
		for i in mats.size():
			mesh.surface_set_material(i, mats[i])
		var mi := MeshInstance3D.new()
		mi.name = "Buildings"
		mi.mesh = mesh
		mi.extra_cull_margin = 2.0
		root.add_child(mi)
		chunks.append(root)


## One S_BLANK code per ring vertex: a plain wall with no windows, for the parts listed in NGU_BLANK_SHELL.
func _blank_codes(b: Dictionary) -> Array:
	var codes := []
	for ring: Array in b.get("rings", []):
		var row := []
		row.resize(ring.size())
		row.fill(S_BLANK)
		codes.append(row)
	return codes


func _facade(st: SurfaceTool, b: Dictionary, pts: PackedVector2Array, o: Vector3) -> void:
	var base := float(b.get("base", 0.0))
	var top := float(b.get("top", 6.0))
	var f: Array = b.get("f", [3.0, 3.2, 1.4, 1.5, 0.8])
	var main := _lin(String(b.get("c", "#CCCCCC")))
	var acc := _lin(String(b.get("c2", "#BBBBBB")))
	var plc := _lin(String(b.get("c3", "#888888")))
	var seed := float(b.get("seed", 0.5))
	var pitched := 1.0 if String(b.get("roof", "flat")) == "hip" else 0.0
	var bands := float(b.get("bands", ARCH_BANDS.get(String(b.get("a", "")), 0.0)))   # > 1.5: street floor in the accent colour
	var ws: Array = b.get("ws", [])
	var c0 := Color(float(f[0]), float(f[1]), float(f[2]), float(f[3]))
	var c2 := Color(acc.r, acc.g, acc.b, pitched)
	var c3 := Color(plc.r, plc.g, plc.b, bands)
	var rings: Array = b.get("rings", [])
	for ri in rings.size():
		var ring: Array = rings[ri]
		var codes: Array = ws[ri] if ri < ws.size() else []
		var n := ring.size()
		for i in n:
			var a := pts[int(ring[i])]
			var e := pts[int(ring[(i + 1) % n])]
			var d := e - a
			var L := d.length()
			if L < 0.01:
				continue
			var code := int(codes[i]) if i < codes.size() else 0
			var style := code % 16
			var gf := (code / 16) % 16
			var ends4 := (code & 512) != 0   # four-panel blank end, see facade.gdshader
			var offset := float(code / 1024) / 100.0   # MODERN window pattern offset, centimetres above 1024
			var wall := acc if (code / 256) % 2 == 1 else main
			var nrm := Vector3(d.y, 0, -d.x).normalized()
			var col := Color(wall.r, wall.g, wall.b, seed)
			# street walls are cut into pieces with their own ground floor mode (see _wall_pieces)
			var pieces: Array = _wall_pieces(a, e, L, style, gf, f, ends4) if base < 0.2 else [[0.0, L, gf, 0.0, 0.0]]
			var masks: Array = b.get("window_masks", {}).get(i, []) if ri == 0 else []
			for pc: Array in pieces:
				var c3p := Color(c3.r, c3.g, c3.b, offset) if style == S_MODERN else c3
				for face: Array in _facade_sections(pc[0], pc[1], base, top, masks):
					var u0: float = face[0]
					var u1: float = face[1]
					var y0: float = face[2]
					var y1: float = face[3]
					var c1 := Color(float(style + (16 if face[4] else 0)) + (0.5 if ends4 else 0.0),
						float(f[4]), int(pc[2]), base)
					var p0 := _at(a, e, L, u0)
					var p1 := _at(a, e, L, u1)
					var corners := [[Vector3(p0.x, y0, p0.y) - o, u0], [Vector3(p1.x, y0, p1.y) - o, u1],
						[Vector3(p1.x, y1, p1.y) - o, u1], [Vector3(p0.x, y1, p0.y) - o, u0]]
					for k in [0, 1, 2, 0, 2, 3]:
						var cp: Array = corners[k]
						var pos: Vector3 = cp[0]
						st.set_color(col)
						st.set_uv(Vector2(cp[1], pos.y))
						st.set_uv2(Vector2(L, top))
						st.set_custom(0, c0)
						st.set_custom(1, c1)
						st.set_custom(2, c2)
						st.set_custom(3, c3p)
						st.set_normal(nrm)
						st.add_vertex(pos)


## Tile a wall piece around windowless regions. Keep the original UV origin and dimensions on every tile.
static func _facade_sections(u0: float, u1: float, base: float, top: float, masks: Array) -> Array:
	if masks.is_empty():
		return [[u0, u1, base, top, false]]
	var heights := [base, top]
	for region: Rect2 in masks:
		heights.append(clampf(region.position.y, base, top))
		heights.append(clampf(region.end.y, base, top))
	heights.sort()
	var sections := []
	for row in range(heights.size() - 1):
		var y0: float = heights[row]
		var y1: float = heights[row + 1]
		if y1 <= y0:
			continue
		var y := (y0 + y1) * 0.5
		var cuts := [u0, u1]
		var active: Array[Rect2] = []
		for region: Rect2 in masks:
			if y >= region.position.y and y < region.end.y:
				active.append(region)
				cuts.append(clampf(region.position.x, u0, u1))
				cuts.append(clampf(region.end.x, u0, u1))
		cuts.sort()
		for j in range(cuts.size() - 1):
			var left: float = cuts[j]
			var right: float = cuts[j + 1]
			if right <= left:
				continue
			var mid := Vector2((left + right) * 0.5, y)
			sections.append([left, right, y0, y1, active.any(func(r: Rect2) -> bool: return r.has_point(mid))])
	return sections


## Vertical gable ends of a pitched or hipped roof (rv/rt, |n.y| <= 0.1) go into the facade tool in the wall colour:
## S_BLANK, no bands, no plinth, and top above the ridge so no parapet or snow is drawn across them.
## Same winding and outward normal as _roof's front faces. Collision comes from the wall mesh (WallCollision).
func _gables(st: SurfaceTool, b: Dictionary, o: Vector3) -> void:
	if not b.has("rv"):
		return
	var rv: Array = b["rv"]
	var rt: Array = b["rt"]
	var f: Array = b.get("f", [3.0, 3.2, 1.4, 1.5, 0.8])
	var main := _lin(String(b.get("c", "#CCCCCC")))
	var acc := _lin(String(b.get("c2", "#BBBBBB")))
	var plc := _lin(String(b.get("c3", "#888888")))
	var seed := float(b.get("seed", 0.5))
	var c0 := Color(float(f[0]), float(f[1]), float(f[2]), float(f[3]))
	var c1 := Color(float(S_BLANK), 0.0, 0.0, maxf(float(b.get("base", 0.0)), 0.3))   # base > 0.2: not a street wall
	var c2 := Color(acc.r, acc.g, acc.b, 0.0)   # not pitched: no eave paint, no snow
	var c3 := Color(plc.r, plc.g, plc.b, 0.0)   # no bands
	var gcol: Color = _lin(String(b["gc"])) if b.has("gc") else main   # gable colour (roof profile)
	var cw := Color(gcol.r, gcol.g, gcol.b, seed)
	for i in range(0, rt.size() - 2, 3):
		var q: Array[Vector3] = [
			Vector3(rv[rt[i]][0], rv[rt[i]][1], rv[rt[i]][2]),
			Vector3(rv[rt[i + 1]][0], rv[rt[i + 1]][1], rv[rt[i + 1]][2]),
			Vector3(rv[rt[i + 2]][0], rv[rt[i + 2]][1], rv[rt[i + 2]][2])]
		var n := (q[2] - q[0]).cross(q[1] - q[0]).normalized()
		if n == Vector3.ZERO or absf(n.y) > 0.1:
			continue
		var dir := Vector3(n.z, 0.0, -n.x).normalized()   # along the gable
		var us := [q[0].dot(dir), q[1].dot(dir), q[2].dot(dir)]
		var umin: float = minf(minf(us[0], us[1]), us[2])
		var lw: float = maxf(maxf(us[0], us[1]), us[2]) - umin
		var lt: float = maxf(maxf(q[0].y, q[1].y), q[2].y) + 1.0
		for k in 3:
			st.set_color(cw)
			st.set_uv(Vector2(us[k] - umin, q[k].y))   # absolute height, as the walls
			st.set_uv2(Vector2(lw, lt))
			st.set_custom(0, c0)
			st.set_custom(1, c1)
			st.set_custom(2, c2)
			st.set_custom(3, c3)
			st.set_normal(n)
			st.add_vertex(q[k] - o)


## The wall point u metres from its start corner a. Exact at both corners, so neighbouring pieces meet.
static func _at(a: Vector2, e: Vector2, L: float, u: float) -> Vector2:
	if u <= 0.0:
		return a
	return e if u >= L else a.lerp(e, u / L)


static func _hits(spans: Array, x0: float, x1: float) -> bool:
	for s: Vector3 in spans:
		if s.x < x1 and s.y > x0:
			return true
	return false


## The entrances standing on the wall a-e: Vector3(t0, t1, kind), where t0..t1 is the canopy's span in metres from a.
func _entrances_on(a: Vector2, e: Vector2, L: float) -> Array:
	var d := (e - a) / L
	var nrm := Vector2(d.y, -d.x)
	var out := []
	var lo := Vector2(minf(a.x, e.x), minf(a.y, e.y)) - Vector2.ONE * 6.0
	var hi := Vector2(maxf(a.x, e.x), maxf(a.y, e.y)) + Vector2.ONE * 6.0
	for kx in range(floori(lo.x / CHUNK), floori(hi.x / CHUNK) + 1):
		for kz in range(floori(lo.y / CHUNK), floori(hi.y / CHUNK) + 1):
			for en: Dictionary in _ent_chunks.get(Vector2i(kx, kz), []):
				var p: Vector2 = en["p"]
				var fwd: Vector2 = en["fwd"]
				var rel := p - a
				if absf(rel.dot(nrm)) > 0.3 or nrm.dot(fwd) < 0.8:
					continue
				var t := rel.dot(d)
				var half: float = en["half"]
				out.append(Vector3(t - half, t + half, float(en["kind"])))
	return out


## The pieces of a wall as [u0, u1, ground floor mode, door0, door1], cut where the ground floor mode changes and
## so that each piece holds at most one door. Only street walls (base < 0.2) have ground floor changes:
## - a shop front (GF_SHOP) gets GF_BLANK under the canopy of an entrance of kind 0 or 1 (kind 2 is a real shop);
## - a wall with gf 0 gets GF_BLANK where _blank_ranges says so (bays, ribbon, curtain, pylon, stained panel);
## - MODERN keeps its ground row: its door span goes to the shader, which skips the windows that cross it.
func _wall_pieces(a: Vector2, e: Vector2, L: float, style: int, gf: int, f: Array, ends4 := false) -> Array:
	var spans := _entrances_on(a, e, L)
	var blank := []
	var doors := []
	if gf == GF_SHOP:
		for s: Vector3 in spans:
			if s.z < 1.5:
				blank.append(Vector2(s.x, s.y))
	elif gf == 0:
		if style == S_MODERN:
			for s: Vector3 in spans:
				var door := Vector2(maxf(s.x, 0.0), minf(s.y, L))
				if door.y - door.x > 0.01:
					doors.append(door)
		else:
			blank = _blank_ranges(style, L, f, spans, ends4)
	doors.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	var cuts := [0.0, L]
	for r: Vector2 in blank:
		cuts.append(clampf(r.x, 0.0, L))
		cuts.append(clampf(r.y, 0.0, L))
	for k in range(1, doors.size()):
		cuts.append((doors[k - 1].y + doors[k].x) * 0.5)
	cuts.sort()
	var out := []
	for j in cuts.size() - 1:
		var u0: float = cuts[j]
		var u1: float = cuts[j + 1]
		if u1 <= u0:
			continue   # repeated cut points only: a shorter piece would leave a gap
		var um := (u0 + u1) * 0.5
		var g := gf
		for r: Vector2 in blank:
			if um > r.x and um < r.y:
				g = GF_BLANK
		var door := Vector2.ZERO
		for dr: Vector2 in doors:
			if dr.x < u1 and dr.y > u0:
				door = Vector2(maxf(dr.x, u0), minf(dr.y, u1))
				break
		out.append([u0, u1, g, door.x, door.y])
	return out


## Ground floor ranges (u-metres) of a gf 0 wall to draw with GF_BLANK, for the spans of the entrances on it.
func _blank_ranges(style: int, L: float, f: Array, spans: Array, ends4 := false) -> Array:
	if spans.is_empty():
		return []
	var out := []
	var bay := maxf(float(f[1]), 0.8)
	var ww := float(f[2])
	var nb := floori(L / bay)
	var margin := (L - nb * bay) * 0.5
	match style:
		0, 1, 7, 9, 13, 14, 15:   # PLAIN, PANEL, STRIPS, STAINED, BRICK, MASONRY, TILED: one window per bay (BRICK's sits anywhere in it)
			var hw := (bay * 0.5) if style == 13 else (ww * 0.5 + 0.1)
			for i in nb:
				var c := margin + (i + 0.5) * bay
				if _hits(spans, c - hw, c + hw):
					out.append(Vector2(c - bay * 0.5, c + bay * 0.5))
			if style == 9:   # the stained-glass panel in the middle
				var pw := minf(L * 0.3, 3.6)
				if _hits(spans, L * 0.5 - pw, L * 0.5 + pw):
					out.append(Vector2(L * 0.5 - pw, L * 0.5 + pw))
		2:   # BLANK_PANEL: two windows, one in each half of the wall
			if L > 7.5:
				var off := L * 0.41 if ends4 else L * 0.5 - minf(L * 0.22, 2.6)
				var hw2 := ww * (0.72 if ends4 else 0.85) * 0.5 + 0.1
				if _hits(spans, off - hw2, off + hw2):
					out.append(Vector2(0.0, L * 0.5))
				if _hits(spans, L - off - hw2, L - off + hw2):
					out.append(Vector2(L * 0.5, L))
		3, 4, 8:   # RIBBON, CURTAIN, PYLON: glass across the wall, cut at the door
			for s: Vector3 in spans:
				var r := Vector2(clampf(s.x, 0.0, L), clampf(s.y, 0.0, L))
				if r.y - r.x > 0.01:
					out.append(r)
	return out


## Roof (flat or hipped) and, for raised pieces and eaves, the underside. Returns true if it drew an underside.
## collide: also appends the collision triangles to `faces` (chunk-local): the visible roof and the underside
## of a raised part (base > 0.4), but not the decorative eave undersides.
func _roof(st: SurfaceTool, under: SurfaceTool, b: Dictionary, o: Vector3, faces: PackedVector3Array, collide: bool) -> bool:
	var v: Array = b.get("v", [])
	var base := float(b.get("base", 0.0))
	var top := float(b.get("top", 6.0))
	var drew_under := false
	if b.has("rv"):
		var rv: Array = b["rv"]
		var rt: Array = b["rt"]
		for i in range(0, rt.size() - 2, 3):
			var p0 := Vector3(rv[rt[i]][0], rv[rt[i]][1], rv[rt[i]][2]) - o
			var p1 := Vector3(rv[rt[i + 1]][0], rv[rt[i + 1]][1], rv[rt[i + 1]][2]) - o
			var p2 := Vector3(rv[rt[i + 2]][0], rv[rt[i + 2]][1], rv[rt[i + 2]][2]) - o
			var n := (p2 - p0).cross(p1 - p0).normalized()
			if n.y < -0.1:
				n = -n   # only clearly sloped faces: a near-vertical gable end keeps its outward normal
			if absf(n.y) <= 0.1:
				continue   # gable end: _gables draws it in the wall colour, and the wall collider holds it
			for p in [p0, p1, p2]:
				st.set_normal(n)
				st.add_vertex(p)
				if collide:
					faces.append(p)
			# eave underside, so the overhang is not see-through
			for p in [p2, p1, p0]:
				under.set_normal(Vector3.DOWN)
				under.add_vertex(Vector3(p.x, minf(minf(p0.y, p1.y), p2.y), p.z))
			drew_under = true
	else:
		var tris: Array = b.get("tris", [])
		for i in range(0, tris.size() - 2, 3):
			for k in 3:
				var p = v[int(tris[i + k])]
				var pos := Vector3(float(p[0]), top, float(p[1])) - o
				st.set_normal(Vector3.UP)
				st.add_vertex(pos)
				if collide:
					faces.append(pos)
	if base > 0.4:
		var tris: Array = b.get("tris", [])
		for i in range(0, tris.size() - 2, 3):
			for k in [2, 1, 0]:
				var p = v[int(tris[i + k])]
				var pos := Vector3(float(p[0]), base, float(p[1])) - o
				under.set_normal(Vector3.DOWN)
				under.add_vertex(pos)
				if collide:
					faces.append(pos)
				drew_under = true
	return drew_under


## Remembers a near building's footprint (rings in world XZ, bounds, heights) for in_building, indexed by CHUNK.
func _add_footprint(b: Dictionary, pts: PackedVector2Array) -> void:
	if pts.is_empty():
		return
	var rings := []
	for ring in b.get("rings", []):
		var r := PackedVector2Array()
		for i in ring:
			r.append(pts[int(i)])
		rings.append(r)
	if rings.is_empty():
		rings.append(pts)
	var rect := Rect2(pts[0], Vector2.ZERO)
	for q in pts:
		rect = rect.expand(q)
	var fp := {"rect": rect, "rings": rings, "base": float(b.get("base", 0.0)), "top": float(b.get("top", 6.0))}
	if b.has("walk_plane"):
		fp["walk_plane"] = b["walk_plane"]
	for kx in range(floori(rect.position.x / CHUNK), floori(rect.end.x / CHUNK) + 1):
		for kz in range(floori(rect.position.y / CHUNK), floori(rect.end.y / CHUNK) + 1):
			var k := Vector2i(kx, kz)
			if not _foot.has(k):
				_foot[k] = []
			_foot[k].append(fp)


func _build_domes() -> void:
	for d in data.get("domes", []):
		var bld := AkademKit.Builder.new()
		var c := Vector3(0, float(d["y"]), 0)   # built around the dome's own origin
		var r := float(d["r"])
		var h := float(d["h"])
		var col := Color.html(String(d.get("col", "#C9B25A")))
		var seg := 16
		var rings := 5
		for k in rings:
			var a0 := PI * 0.5 * k / rings
			var a1 := PI * 0.5 * (k + 1) / rings
			for i in seg:
				var b0 := TAU * i / seg
				var b1 := TAU * (i + 1) / seg
				var p00 := c + Vector3(cos(b0) * cos(a0) * r, sin(a0) * h, sin(b0) * cos(a0) * r)
				var p10 := c + Vector3(cos(b1) * cos(a0) * r, sin(a0) * h, sin(b1) * cos(a0) * r)
				var p01 := c + Vector3(cos(b0) * cos(a1) * r, sin(a1) * h, sin(b0) * cos(a1) * r)
				var p11 := c + Vector3(cos(b1) * cos(a1) * r, sin(a1) * h, sin(b1) * cos(a1) * r)
				var n := ((p00 + p10 + p01 + p11) * 0.25 - c).normalized()
				# vertical ribs: every other segment slightly darker
				var cc := col if i % 2 == 0 else col.darkened(0.12)
				if k == rings - 1:
					bld.tri(p00, p10, p01, n, cc)
				else:
					bld.quad(p00, p10, p11, p01, n, cc)
		var m := bld.commit()
		var gold := StandardMaterial3D.new()
		gold.vertex_color_use_as_albedo = true
		gold.vertex_color_is_srgb = true
		gold.metallic = 0.65
		gold.roughness = 0.32
		m.surface_set_material(0, gold)
		var mi := _add_mesh(m, "Dome")
		mi.position = Vector3(d["p"][0], 0, d["p"][1])
		mi.set_meta("sink", float(d["y"]) + h + 6.0)
		_add_collider(mi, m.get_faces(), Game.LAYER_WORLD, "DomeCollision")
		domes.append(mi)
		if d.get("flag", false):
			var fl := MeshInstance3D.new()
			fl.mesh = AkademKit.mesh("flag")
			fl.position = c + Vector3(0, h - 0.1, 0)
			mi.add_child(fl)


## Thousands of balconies: one outer shell for glazing, a floor and three thin rails for open ones.
static func _balcony_faces(kind: int) -> PackedVector3Array:
	var enclosed := BALCONY_ENCLOSED.has(kind)
	var top := 2.145 if enclosed else 0.04
	var width := 1.35
	var front := 1.0
	var faces := PackedVector3Array()
	for y in [-0.14, top]:
		var w := 1.275 if not enclosed and y == top else width
		var z := 0.94 if not enclosed and y == top else (1.02 if enclosed and y == top else front)
		var a := Vector3(-w, y, 0)
		var b := Vector3(w, y, 0)
		var dz := Vector3(0, 0, z)
		faces.append_array([a, b, b + dz, a, b + dz, a + dz])
	var edge := [Vector3(-width, -0.14, 0), Vector3(-width, -0.14, front),
		Vector3(width, -0.14, front), Vector3(width, -0.14, 0)]
	var height := 2.145 if enclosed else (1.025 if kind == 3 else 1.0)
	var up := Vector3.UP * (height + 0.14)
	for i in 3:
		var a: Vector3 = edge[i]
		var b: Vector3 = edge[i + 1]
		faces.append_array([a, b, b + up, a, b + up, a + up])
		if not enclosed:
			var inset := Vector3.UP.cross((b - a).normalized()) * 0.06
			a += up
			b += up
			faces.append_array([a, b, b + inset, a, b + inset, a + inset])
	return faces


func _build_details() -> void:
	preload("res://scripts/akadem/ngu_fronts.gd").new().build(self)
	preload("res://scripts/akadem/ngu_square.gd").build(self)
	preload("res://scripts/akadem/lecture_hall.gd").build(self)
	preload("res://scripts/akadem/campus_small.gd").new().build(self)
	preload("res://scripts/akadem/mall.gd").new().build(self)
	preload("res://scripts/akadem/mall_6a.gd").new().build(self)
	preload("res://scripts/akadem/ilyicha_8_10.gd").new().build(self)
	preload("res://scripts/akadem/dorm4.gd").new().build(self)
	preload("res://scripts/akadem/campus_details.gd").new().build(self)
	var tsvetnoy := preload("res://scripts/akadem/stop_tsvetnoy.gd").new()
	tsvetnoy.build(self)
	preload("res://scripts/akadem/zhemchuzhnaya_34.gd").new().build_site(self, tsvetnoy.material)
	for wp in data.get("game", {}).get("route", []):
		if wp["id"] == "dom_uchenyh":
			preload("res://scripts/akadem/house_front.gd").build(self, MapBuilder.v3(wp.door), MapBuilder.v3(wp.pos))
	var groups := {}
	var high := PackedVector3Array()
	var low := PackedVector3Array()
	var ents: Array = data.get("entrances", [])
	for e in ents:
		if in_store(float(e[0]), float(e[1]), 1.5) or (sunc and sunc.contains(Vector3(e[0], 0, e[1]), 0.5)):
			continue
		var kind := int(e[4])
		var name := "entrance_%d" % kind
		if kind == 0 and (int(absf(float(e[0]) * 7.0 + float(e[1]) * 3.0)) % 3 == 0):
			name = "entrance_0b"
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(e[2]))), Vector3(e[0], float(e[3]), e[1]))
		if not groups.has(name):
			groups[name] = []
		groups[name].append(xf)
		if kind == 6:   # the rails of the side stair: drawn, no collision (see the loop below)
			_fill_side_stair(xf)
			if not groups.has("entrance_6_rail"):
				groups["entrance_6_rail"] = []
			groups["entrance_6_rail"].append(xf)
		if kind == 7:   # the posts of the No. 5 portal: WORLD collision only (see the loop below)
			if not groups.has("entrance_7_post"):
				groups["entrance_7_post"] = []
			groups["entrance_7_post"].append(xf)
		if kind == 3:
			_remember_solid(xf, AABB(Vector3(-4, 0, 0), Vector3(8, 4, 5)))
	for name in groups:
		var far := 260.0 if name != "entrance_3" and name != "entrance_4" else 900.0
		var mesh := AkademKit.mesh(name)
		_instances(mesh, groups[name], 120.0, 0.0, far, true, name)
		if name.ends_with("_post"):   # posts: WORLD collision only, kept out of the nav bake
			for xf: Transform3D in groups[name]:
				high.append_array(xf * mesh.get_faces())
			continue
		if name == "entrance_6":
			continue   # solid boxes instead of faces (_fill_side_stair)
		if name == "entrance_5" or name.ends_with("_rail"):
			continue   # No collider over the dorm mission's approach; the wall behind the door stays solid. Rails: none.
		# Split the kit once per model. Only steps, walls and pillars go into the nav bake.
		var faces := mesh.get_faces()
		var porch := PackedVector3Array()
		var canopy := PackedVector3Array()
		for j in range(0, faces.size(), 3):
			var dest := porch if minf(faces[j].y, minf(faces[j + 1].y, faces[j + 2].y)) < 2.4 else canopy
			dest.append_array([faces[j], faces[j + 1], faces[j + 2]])
		for xf: Transform3D in groups[name]:
			low.append_array(xf * porch)
			high.append_array(xf * canopy)
	groups.clear()
	var bal: Array = data.get("balconies", [])
	for i in range(0, bal.size() - 4, 5):
		var name := "balcony_%d" % int(bal[i + 4])
		if not groups.has(name):
			groups[name] = []
		groups[name].append(Transform3D(Basis(Vector3.UP, deg_to_rad(float(bal[i + 3]))),
			Vector3(bal[i], bal[i + 1], bal[i + 2])))
	for name in groups:
		_instances(AkademKit.mesh(name), groups[name], 120.0, 0.0, 300.0, true, name)
		var kind := int(String(name).trim_prefix("balcony_"))
		var shell := _balcony_faces(kind)
		for xf: Transform3D in groups[name]:
			high.append_array(xf * shell)
			if BALCONY_ENCLOSED.has(kind):
				_remember_solid(xf, AABB(Vector3(-1.35, -0.14, 0), Vector3(2.7, 2.285, 1)))
	groups.clear()
	for r in data.get("roofprops", []):
		if sunc and sunc.contains(Vector3(r[0], 0, r[2]), 1.0):   # also the star in front of its wall: it has its own
			continue
		var name := "roof_%d" % int(r[4])
		if not groups.has(name):
			groups[name] = []
		groups[name].append(Transform3D(Basis(Vector3.UP, deg_to_rad(float(r[3]))), Vector3(r[0], r[1], r[2])))
	for name in groups:
		var mesh := AkademKit.mesh(name)
		_instances(mesh, groups[name], 150.0, 0.0, 600.0, true, name)
		var faces := mesh.get_faces()
		for xf: Transform3D in groups[name]:
			high.append_array(xf * faces)
			if name != "roof_1":  # the aerial is mostly air
				_remember_solid(xf, mesh.get_aabb())
	_add_collider(self, low, Game.LAYER_WORLD | Game.LAYER_NAV, "Porches")
	_add_collider(self, high, Game.LAYER_WORLD, "CanopiesBalconiesRoofs")


## The collision of the high porch. As a shell of faces, like the other entrances, it kept whoever appeared inside;
## solid boxes push him out, and the search for a free place (Director._body_fits) sees them.
func _fill_side_stair(xf: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.name = "SideStair"
	body.collision_layer = Game.LAYER_WORLD | Game.LAYER_NAV
	body.collision_mask = 0
	for box: AABB in AkademKit.side_stair_boxes():
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = box.size
		shape.position = box.get_center()
		body.add_child(shape)
	add_child(body)
	body.transform = xf


# ------------------------------------------------------------ bus stops

func _build_stops() -> void:
	var sign_mesh := AkademKit.mesh("sign_bus")
	var poles: Array = []
	var tsvetnoy := preload("res://scripts/akadem/stop_tsvetnoy.gd")
	for s in data.get("stops", []):
		var kind: int = tsvetnoy.stop_kind(s)
		if kind != tsvetnoy.GENERIC_STOP:
			continue   # built by stop_tsvetnoy.gd
		var p := Vector3(s["p"][0], 0, s["p"][1])
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(s.get("yaw", 0.0)))), p)
		var key := bool(s.get("key", false))
		var play := bool(s.get("play", false))
		if s.get("shelter", "") == "ilyicha":
			_build_ilyicha_shelter(xf, play)
			poles.append(xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-3.35, 0, -1.2)))
			continue
		var n := Models.instance("bus_stop")
		n.transform = xf
		details_root.add_child(n)
		if play:
			Models.ensure_box_collision(n, Game.LAYER_WORLD | Game.LAYER_NAV, 0.3)
		poles.append(xf * Transform3D(Basis(Vector3.UP, PI), Vector3(2.7, 0, -1.3)))
		# name board on the roof edge, facing the road (local -Z)
		var name := String(s.get("name", ""))
		var board := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(maxf(2.2, 0.2 * name.length() + 0.6), 0.42, 0.05)
		bm.material = _mat(Color.html("#F4F2EC") if not key else Color.html("#FFE14D"), 0.6)
		board.mesh = bm
		board.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, 3.3, -0.55))
		details_root.add_child(board)
		var l := _sign_label(name, 0.36, bm.size.x - 0.2, Color.html("#14325E"), 1, 0.004)
		l.transform = xf * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 3.3, -0.58))
		l.visibility_range_end = 400.0 if key else 120.0
		signs_root.add_child(l)
		breakables.add_stop(n, [board, l] as Array[Node3D])   # the car smashes the pavilion to pieces
	breakables.add("sign_bus", sign_mesh, poles, false, 200.0)


func _build_ilyicha_shelter(xf: Transform3D, play: bool) -> void:
	var root := Node3D.new()
	root.name = "IlyichaShelter"
	root.transform = xf
	details_root.add_child(root)
	var mesh := AkademKit.mesh("shelter_ilyicha")
	if mesh.surface_get_material(1) == null:
		mesh.surface_set_material(1, _glow_mat(Color("#9DAFB8"), 0.22))
	_add_mesh(mesh, "Canopy", false, root)
	var roof: StaticBody3D
	if play:
		for part in [
			["PavilionBack", Vector3(0, 1.20, 0.76), Vector3(3.68, 2.4, 0.16)],
			["PavilionRoof", Vector3(0, 2.57, 0), Vector3(4.15, 0.30, 2.0)],
			["PavilionSeat", Vector3(0, 0.24, 0.46), Vector3(3.1, 0.48, 0.4)],
			["PavilionBin", Vector3(-2.3, 0.24, 0.56), Vector3(0.36, 0.48, 0.32)],
		]:
			var body := StaticBody3D.new()
			body.name = part[0]
			body.position = part[1]
			body.collision_layer = Game.LAYER_WORLD | Game.LAYER_NAV
			body.collision_mask = 0
			var collider := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = part[2]
			collider.shape = shape
			body.add_child(collider)
			root.add_child(body)
			if body.name == "PavilionRoof":
				roof = body
	var label := _sign_label('Гостиница "Золотая Долина"', 0.21, 3.25, Color("#F1F3F1"), 1, 0.002)
	label.transform = xf * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 2.24, -0.925))
	label.visibility_range_end = 120.0
	signs_root.add_child(label)
	breakables.add_stop(root, [label] as Array[Node3D])
	if roof != null:
		roof.collision_layer &= ~Game.LAYER_NAV


# ------------------------------------------------------------ props (game models + kit)

func _build_props() -> void:
	var props: Dictionary = data.get("props", {})
	for model: String in props:
		var arr: Array = props[model]
		var mesh: ArrayMesh
		if model.begins_with("kit:"):
			mesh = AkademKit.mesh(model.trim_prefix("kit:"))
		else:
			mesh = AkademKit.baked(model)
		var aabb := mesh.get_aabb()
		var xfs: Array = []
		var thin := model.contains("lamp") or model.contains("sign") or model == "laundry_pole"
		var breakable := Breakables.KINDS.has(model)
		var loose: Array = []   # breakable, but walkers pass through (no collision flag in the data)
		for i in range(0, arr.size() - 4, 5):
			if in_store(float(arr[i]), float(arr[i + 1]), 1.5) or cleared(float(arr[i]), float(arr[i + 1])):
				continue
			var s := float(arr[i + 3])
			var basis := Basis(Vector3.UP, deg_to_rad(float(arr[i + 2])))
			if model == "fence_section":
				basis = basis * Basis.from_scale(Vector3(s, 1, 1))
			else:
				basis = basis.scaled(Vector3.ONE * s)
			var xf := Transform3D(basis, Vector3(arr[i], 0, arr[i + 1]))
			if breakable:
				(xfs if int(arr[i + 4]) == 1 else loose).append(xf)
				continue
			xfs.append(xf)
			if int(arr[i + 4]) == 1:
				if thin:
					_box_faces(xf, AABB(Vector3(-0.15, 0, -0.15), Vector3(0.3, minf(aabb.size.y, 4.0), 0.3)))
				else:
					_box_faces(xf, aabb.grow(-0.05))
		var far := float(PROP_RANGE.get(model, 260.0 if model.begins_with("car_") else 180.0))
		if breakable:
			breakables.add(model, mesh, xfs, true, far)
			breakables.add(model, mesh, loose, false, far)
			continue
		_instances(mesh, xfs, 120.0, 0.0, far, not model.begins_with("snowdrift"), model)


func _build_rinks() -> void:
	var b := AkademKit.Builder.new()
	var white := Color.html("#F1F2EF")
	var blue := Color.html("#2F5DA8")
	var red := Color.html("#C8362F")
	var green := Color.html("#3E5E4A")
	for rk in data.get("rinks", []):
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(rk[2]))), Vector3(rk[0], 0, rk[1]))
		var w := float(rk[3])
		var d := float(rk[4])
		var kind := int(rk[5])
		if kind == 0:  # hockey box: white boards with a blue rail, goals at the ends
			var hw := w * 0.5
			var hd := d * 0.5
			var ch := minf(3.0, minf(hw, hd) * 0.4)
			var poly := [Vector2(-hw + ch, -hd), Vector2(hw - ch, -hd), Vector2(hw, -hd + ch), Vector2(hw, hd - ch),
				Vector2(hw - ch, hd), Vector2(-hw + ch, hd), Vector2(-hw, hd - ch), Vector2(-hw, -hd + ch)]
			for i in poly.size():
				var p0: Vector2 = poly[i]
				var p1: Vector2 = poly[(i + 1) % poly.size()]
				var seg := p0.distance_to(p1)
				var mid := (p0 + p1) * 0.5
				var ang := atan2(-(p1.y - p0.y), p1.x - p0.x)
				var bx := xf * Transform3D(Basis(Vector3.UP, ang), Vector3(mid.x, 0, mid.y))
				var gap := 1.6 if i == 0 else 0.0  # door
				var half := (seg - gap) * 0.5
				for sgn in ([-1.0, 1.0] if gap > 0 else [0.0]):
					var off: float = sgn * (gap * 0.5 + half * 0.5)
					var blen := half if gap > 0 else seg
					b.box(Vector3(off, 0.55, 0), Vector3(blen, 1.1, 0.08), white, bx)
					b.box(Vector3(off, 1.12, 0), Vector3(blen, 0.06, 0.12), blue, bx)
					b.box(Vector3(off, 0.08, 0), Vector3(blen, 0.16, 0.1), blue, bx)
					_box_faces(bx, AABB(Vector3(off - blen * 0.5, 0, -0.06), Vector3(blen, 1.15, 0.12)))
			for sx in [-1.0, 1.0]:
				var gx := xf * Transform3D(Basis(Vector3.UP, PI * 0.5 * sx), Vector3(sx * (hw - 2.2), 0, 0))
				b.box(Vector3(-0.9, 0.6, 0), Vector3(0.06, 1.2, 0.06), red, gx)
				b.box(Vector3(0.9, 0.6, 0), Vector3(0.06, 1.2, 0.06), red, gx)
				b.box(Vector3(0, 1.2, 0), Vector3(1.86, 0.06, 0.06), red, gx)
				b.box(Vector3(0, 0.6, 0.5), Vector3(1.8, 1.1, 0.02), Color(0.9, 0.9, 0.9), gx)
		else:  # tennis court: tall fence posts and rails
			var hw := w * 0.5 + 1.0
			var hd := d * 0.5 + 1.0
			var corners := [Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(hw, hd), Vector2(-hw, hd)]
			for i in 4:
				var p0: Vector2 = corners[i]
				var p1: Vector2 = corners[(i + 1) % 4]
				var seg := p0.distance_to(p1)
				var ang := atan2(-(p1.y - p0.y), p1.x - p0.x)
				var mid := (p0 + p1) * 0.5
				var bx := xf * Transform3D(Basis(Vector3.UP, ang), Vector3(mid.x, 0, mid.y))
				var k := int(seg / 3.0)
				for j in k + 1:
					b.box(Vector3(-seg * 0.5 + j * seg / maxf(k, 1), 1.5, 0), Vector3(0.07, 3.0, 0.07), green, bx)
				for y in [0.1, 1.5, 2.95]:
					b.box(Vector3(0, y, 0), Vector3(seg, 0.04, 0.04), green, bx)
				_box_faces(bx, AABB(Vector3(-seg * 0.5, 0, -0.05), Vector3(seg, 3.0, 0.1)))
	_add_mesh(b.commit(), "Rinks")


# ------------------------------------------------------------ NSU stadium

static func _oval(b: AkademKit.Builder, xf: Transform3D, straight: float, radius: float, width: float, y: float, col: Color) -> void:
	# Tangent straights connect the two semicircles; a zero straight gives the centre circle.
	var last_a := Vector3.ZERO
	var last_b := Vector3.ZERO
	for i in 51:
		var side := 1.0 if i < 25 or i == 50 else -1.0
		var v := Vector3.BACK.rotated(Vector3.UP, (i % 25) * PI / 24.0) * side
		var centre := Vector3(side * straight, y, 0)
		var a := xf * (centre + v * (radius - width * 0.5))
		var outer := xf * (centre + v * (radius + width * 0.5))
		if i > 0 and not a.is_equal_approx(last_a):
			b.quad(last_a, last_b, outer, a, Vector3.UP, col)
		last_a = a
		last_b = outer


static func _stripe(b: AkademKit.Builder, xf: Transform3D, x: float, z: float, w: float, d: float, col: Color) -> void:
	var c := Vector3(x, 0.065, z)
	var u := Vector3.RIGHT * w * 0.5
	var v := Vector3.BACK * d * 0.5
	b.quad(xf * (c - u - v), xf * (c + u - v), xf * (c + u + v), xf * (c - u + v), Vector3.UP, col)


func _stadium_box(b: AkademKit.Builder, xf: Transform3D, centre: Vector3, size: Vector3, col: Color) -> void:
	b.box(centre, size, col, xf, false)
	_box_faces(xf, AABB(centre - size * 0.5, size))


func _build_stadium() -> void:
	var s: Dictionary = data.get("stadium", {})
	if s.is_empty():
		return
	var b := AkademKit.Builder.new()
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(s.yaw)), Vector3(s.p[0], 0, s.p[1]))
	var inner := float(s.inner)
	var outer := float(s.outer)
	var hx := float(s.field[0])
	var hz := float(s.field[1])
	var white := Color.html("#FCFCF6")
	var steel := Color.html("#455465")
	var paint := Color.html("#325566")
	_oval(b, xf, s.straight, (inner + outer) * 0.5, outer - inner, 0.045, Color.html("#B27670"))
	for i in 6:
		_oval(b, xf, s.straight, lerpf(inner, outer, i / 5.0), 0.14, 0.065, white)
	_oval(b, xf, 0, 7.3, 0.26, 0.065, white)
	_stripe(b, xf, 0, 0, 0.25, 2 * hz, white)
	_stripe(b, xf, 0, 0, 0.65, 0.65, white)
	for end: float in [-1.0, 1.0]:
		_stripe(b, xf, 0, end * hz, 2 * hx, 0.26, white)
		_stripe(b, xf, end * hx, 0, 0.26, 2 * hz, white)
		_stripe(b, xf, end * 31, end * (outer + inner) / 2, 0.22, outer - inner, white)
		for box: Vector2 in [Vector2(13.2, 16.1), Vector2(4.4, 7.3)]:
			_stripe(b, xf, end * (hx - box.x), 0, 0.24, box.y * 2, white)
			for side: float in [-1.0, 1.0]:
				_stripe(b, xf, end * (hx - box.x / 2), side * box.y, box.x, 0.24, white)
		_stripe(b, xf, end * (hx - 8.8), 0, 0.5, 0.5, white)
		for side: float in [-1.0, 1.0]:
			_stadium_box(b, xf, Vector3(end * hx, 1.2, 3.5 * side), Vector3(0.16, 2.4, 0.16), white)
			_stadium_box(b, xf, Vector3(end * (hx + 0.85), 0.07, 3.5 * side), Vector3(1.7, 0.14, 0.14), steel)
			if s.lit:
				var pole := xf * Transform3D(Basis.IDENTITY, Vector3(end * 38, 0, side * (outer + 2.3)))
				_stadium_box(b, pole, Vector3(0, 7, 0), Vector3(0.32, 14, 0.32), steel)
				_stadium_box(b, pole, Vector3(0, 14, 0), Vector3(3.5, 1.5, 0.4), steel)
				for lamp in 4:
					b.box(Vector3(lamp * 0.84 - 1.26, 14, -side * 0.24), Vector3(0.7, 1.2, 0.13), white, pole)
		_stadium_box(b, xf, Vector3(end * hx, 2.4, 0), Vector3(0.16, 0.16, 7.16), white)
		_stadium_box(b, xf, Vector3(end * (hx + 1.7), 0.07, 0), Vector3(0.14, 0.14, 7.1), steel)
	# The mapped grandstand was previously extruded as an office block.
	var depth := minf(float(s.depth), 6.4) / 8  # leave a gap to the sports hall behind the top row
	var length := 2 * float(s.stand[1])
	for row in 8:
		var h := (row + 1) * 0.42
		var z := outer + 0.6 + depth * (row + 0.5)
		_stadium_box(b, xf, Vector3(s.stand[0], h / 2, z), Vector3(length, h, depth), Color.html("#C7CDD3"))
		for k in 4:
			var x := float(s.stand[0]) + length * (k - 1.5) / 4
			b.box(Vector3(x, h - 0.19, z - depth / 2), Vector3(length / 4 - 1, 0.28, 0.045), paint, xf)
			b.box(Vector3(x, h, z - 0.18), Vector3(length / 4 - 1, 0.03, 0.5), white, xf)
	# A granny's body cannot take the 0.42 m risers, so the paths must go round. An unseen lid for the nav
	# bake only: too steep to walk on itself, too low over the rows (< agent_height) to leave them walkable,
	# and below the eyes of a player standing there (the gun's sun ray also reads LAYER_NAV).
	var lid := AkademKit.Builder.new()
	var half := length * 0.5 + 0.1
	for row in 8:
		var y := (row + 1) * 0.42 + 0.7
		var z := outer + 0.6 + depth * row
		for k in 2:
			var z0 := z + depth * 0.5 * k
			var z1 := z0 + depth * 0.5
			var y0 := y + 0.4 * k
			var y1 := y + 0.4 * (1 - k)
			var p := xf * Vector3(s.stand[0] - half, y0, z0)
			var q := xf * Vector3(s.stand[0] + half, y0, z0)
			var n := xf.basis * Vector3(0, z1 - z0, y0 - y1).normalized()
			lid.quad(p, q, xf * Vector3(s.stand[0] + half, y1, z1), xf * Vector3(s.stand[0] - half, y1, z1), n, Color.WHITE)
	_add_collider(self, lid.commit().get_faces(), Game.LAYER_NAV, "GrandstandNavLid")
	# Sand multi-sport area w45782787 east of the track, inside the four mapped paths.
	var courts := Transform3D(Basis(Vector3.UP, deg_to_rad(25)), Vector3(11.7, 0, -623.5))
	for z: float in [-10.5, 10.5]:
		var court := courts * Transform3D(Basis.IDENTITY, Vector3(0, 0, z))
		for sign_x: float in [-1.0, 1.0]:
			_stripe(b, court, 0, sign_x * 6, 26, 0.18, paint)
			_stripe(b, court, sign_x * 13, 0, 0.18, 12, paint)
			_stripe(b, court, sign_x * 7, 0, 0.15, 12, paint)
		_stripe(b, court, 0, 0, 14, 0.15, paint)
		_stadium_box(b, court, Vector3(0, 0.55, 0), Vector3(0.09, 1.1, 13), steel)
		b.box(Vector3(0, 1.1, 0), Vector3(0.12, 0.09, 13), white, court)
	_add_mesh(b.commit(), "Stadium")


# ------------------------------------------------------------ signs & plates

## A flat text label (no billboard) sized to fit a w x h box, facing +Z.
func _sign_label(text: String, h: float, w: float, col: Color, lines := 1, ps := 0.004) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = ps
	var longest := 1
	for line in text.split("\n"):
		longest = maxi(longest, line.length())
	var fs := minf(h * 0.7 / lines / ps, w * 0.95 / (0.6 * longest * ps))
	l.font_size = clampi(int(fs), 8, 512)
	l.outline_size = 0
	l.modulate = col
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.double_sided = false
	l.shaded = false
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return l


func _build_signs() -> void:
	# boards are chunked: a visibility range is measured to the instance, so one map-wide mesh would vanish
	const CH := 120.0
	var chunks := {}
	for s in data.get("signs", []):
		if in_store(float(s["p"][0]), float(s["p"][1]), 1.5) or (sunc and sunc.contains(Vector3(s["p"][0], 0, s["p"][1]), 0.5)):
			continue   # the store and school have their own signs
		var kind := String(s.get("kind", "shop"))
		var yaw := deg_to_rad(float(s.get("yaw", 0.0)))
		var y := float(s.get("y", 3.0))
		var w := float(s.get("w", 2.0))
		var h := float(s.get("h", 0.8))
		var out := 3.32 if kind == "canopy" else 0.0
		if kind == "dorm_canopy":
			out = 1.98
		var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(s["p"][0], y, s["p"][1])) \
			* Transform3D(Basis.IDENTITY, Vector3(0, 0, out))
		var text := String(s.get("text", ""))
		var fg := Color.html(String(s.get("fg", "#FFFFFF")))
		var bg_hex := String(s.get("bg", ""))
		var far := 110.0
		match kind:
			"plate":
				far = 45.0
			"name", "dorm_canopy":
				far = 70.0
			"letters", "board", "big", "canopy":
				far = 500.0
		if kind != "letters" and kind != "canopy" and bg_hex != "":
			var bg := Color.html(bg_hex)
			var ck := Vector2i(floori(float(s["p"][0]) / CH), floori(float(s["p"][1]) / CH))
			if not chunks.has(ck):
				chunks[ck] = AkademKit.Builder.new()
			var boards: AkademKit.Builder = chunks[ck]
			var lxf := Transform3D(Basis.IDENTITY, -Vector3((ck.x + 0.5) * CH, 0, (ck.y + 0.5) * CH)) * xf
			boards.box(Vector3(0, 0, -0.06), Vector3(w, h, 0.1), bg, lxf)
			if kind == "plate":
				boards.box(Vector3(0, 0, -0.005), Vector3(w - 0.06, h - 0.06, 0.01), bg.lightened(0.08), lxf)
		var lines := text.count("\n") + 1
		if kind == "plate":
			var parts := text.split("\n")
			var num := _sign_label(parts[0], h * 0.62, w * 0.9, fg, 1, 0.002)
			num.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.14, 0.004))
			num.visibility_range_end = far
			signs_root.add_child(num)
			if parts.size() > 1:
				var st := _sign_label(parts[1], h * 0.34, w * 0.92, fg, 1, 0.002)
				st.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, -h * 0.29, 0.004))
				st.visibility_range_end = far
				signs_root.add_child(st)
			continue
		var l := _sign_label(text, h, w * 0.94, fg, lines, 0.004 if kind != "letters" else 0.006)
		if kind == "name" and text.length() > 22:
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.width = w * 0.92 / l.pixel_size
			l.font_size = clampi(int(h * 0.3 / l.pixel_size), 8, 256)
		if kind == "letters":
			l.outline_size = 2
			l.outline_modulate = fg.darkened(0.4)
		l.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.006))
		l.visibility_range_end = far
		signs_root.add_child(l)
	for ck in chunks:
		var mi := _add_mesh(chunks[ck].commit(), "SignBoards", false, signs_root)
		if mi:
			mi.position = Vector3((ck.x + 0.5) * CH, 0, (ck.y + 0.5) * CH)
			mi.visibility_range_end = 260.0


# ------------------------------------------------------------ trees

func _build_trees() -> void:
	var trees: Array = data.get("trees", [])
	var near_meshes: Array = []
	var far_meshes: Array = []
	var far_scale: Array = []
	var far_names := ["far_pine", "far_pine", "far_spruce", "far_birch", ""]
	for i in TREE_MODELS.size():
		var nm := AkademKit.baked(TREE_MODELS[i])
		near_meshes.append(nm)
		if far_names[i] != "":
			var fm := AkademKit.mesh(far_names[i])
			far_meshes.append(fm)
			far_scale.append(nm.get_aabb().end.y / maxf(fm.get_aabb().end.y, 0.1))
		else:
			far_meshes.append(null)
			far_scale.append(1.0)
	var near_xf: Array = [[], [], [], [], []]
	var far_xf: Array = [[], [], [], [], []]
	var ring := PackedVector2Array()
	for k in 6:
		ring.append(Vector2(cos(TAU * k / 6), sin(TAU * k / 6)) * 0.35)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in range(0, trees.size() - 4, 5):
		var x := float(trees[i])
		var z := float(trees[i + 1])
		if in_store(x, z, 2.0):
			continue
		var kind := clampi(int(trees[i + 2]), 0, 4)
		var s := float(trees[i + 3])
		var p := Vector2(x, z)
		if cleared(x, z):
			# Reserve the orientation draws of the trees removed at Zhemchuzhnaya 34.
			if preload("res://scripts/akadem/zhemchuzhnaya_34.gd").cuts_tree(p) and not _at_entrance(p, s if kind == 4 else 0.4):
				rng.randf()
			continue
		if _at_entrance(p, s if kind == 4 else 0.4):
			continue
		var collide := int(trees[i + 4]) == 1 and kind != 4
		var rot := Basis(Vector3.UP, rng.randf() * TAU)
		var pos := Vector3(x, 0, z)
		(near_xf[kind] as Array).append(Transform3D(rot.scaled(Vector3.ONE * s), pos))
		if far_meshes[kind] != null:
			(far_xf[kind] as Array).append(Transform3D(rot.scaled(Vector3.ONE * s * float(far_scale[kind])), pos))
		if collide:  # hexagonal trunk prism, 6 m tall
			for k in 6:
				var a := ring[k] + Vector2(x, z)
				var b := ring[(k + 1) % 6] + Vector2(x, z)
				_trunk_faces.append_array([Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3(b.x, 6, b.y),
					Vector3(a.x, 0, a.y), Vector3(b.x, 6, b.y), Vector3(a.x, 6, a.y)])
	for k in TREE_MODELS.size():
		var near_end := TREE_NEAR if k != 4 else 140.0
		var before := details_root.get_child_count()
		_instances(near_meshes[k], near_xf[k], 100.0, 0.0, near_end, true, "Tree_" + TREE_MODELS[k])
		if k != 4:   # bushes have no trunk to hit
			for c in range(before, details_root.get_child_count()):
				tree_sway.add(details_root.get_child(c) as MultiMeshInstance3D, (near_meshes[k] as Mesh).get_aabb().end.y)
		if far_meshes[k] != null:
			_instances(far_meshes[k], far_xf[k], 100.0, near_end, TREE_FAR, false, "TreeFar_" + TREE_MODELS[k])


## Is a bush or a trunk of this radius under the canopy of a house entrance, or right before its porch?
func _at_entrance(p: Vector2, radius: float) -> bool:
	for kx in range(floori((p.x - 8.0) / CHUNK), floori((p.x + 8.0) / CHUNK) + 1):
		for kz in range(floori((p.y - 8.0) / CHUNK), floori((p.y + 8.0) / CHUNK) + 1):
			for en: Dictionary in _ent_chunks.get(Vector2i(kx, kz), []):
				var rel: Vector2 = p - (en["p"] as Vector2)
				var fwd: Vector2 = en["fwd"]
				var out := rel.dot(fwd)
				if out > -1.0 and out < ENT_DEPTH + radius and absf(rel.cross(fwd)) < float(en["half"]) + radius:
					return true
	return false


## Dark forest edge on the horizon, so the snow plane never shows past the mapped area.
func _build_treeline() -> void:
	var rect := ground_rect()
	var x0 := rect.position.x + 30.0
	var z0 := rect.position.y + 30.0
	var x1 := rect.end.x - 30.0
	var z1 := rect.end.y - 30.0
	var b := AkademKit.Builder.new()
	var col := Color.html("#3E5A4C")
	var snowcol := Color.html("#DDE6EE")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var sides := [[Vector2(x0, z0), Vector2(x1, z0)], [Vector2(x1, z0), Vector2(x1, z1)],
		[Vector2(x1, z1), Vector2(x0, z1)], [Vector2(x0, z1), Vector2(x0, z0)]]
	var centre := Vector2((x0 + x1) * 0.5, (z0 + z1) * 0.5)
	for side in sides:
		var a: Vector2 = side[0]
		var e: Vector2 = side[1]
		var L := a.distance_to(e)
		var d := (e - a) / L
		var t := 0.0
		while t < L:
			var w := rng.randf_range(6.0, 11.0)
			var p0 := a + d * t
			var p1 := a + d * minf(t + w, L)
			var pm := (p0 + p1) * 0.5
			var h := rng.randf_range(17.0, 27.0)
			var inward := (centre - pm).normalized()
			var n := Vector3(inward.x, 0.15, inward.y).normalized()
			var apex := Vector3(pm.x, h, pm.y)
			b.tri(Vector3(p0.x, 0, p0.y), Vector3(p1.x, 0, p1.y), apex, n, col)
			b.tri(Vector3(p0.x, 0, p0.y), Vector3(p1.x, 0, p1.y), apex, -n, col.darkened(0.2))
			b.tri(apex + Vector3(-d.x, -2.6, -d.y) * 1.0, apex + Vector3(d.x, -2.6, d.y) * 1.0, apex, n, snowcol)
			t += w * 0.6
	var mi := _add_mesh(b.commit(), "Treeline", false)
	if mi:
		mi.extra_cull_margin = 50.0
	_treeline = mi


# ------------------------------------------------------------ boundary (invisible) & debug overlays

## The wall stands FOREST_BAND metres outside the town outline: the player can step out of town into the
## forest (where the director's forest ambush gets him), but not walk off the map. High enough that no
## shotgun jump clears it.
func _build_boundary() -> void:
	var faces := PackedVector3Array()
	var ring := wall_ring()
	var n := ring.size()
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		var a0 := Vector3(a.x, -1, a.y)
		var b0 := Vector3(b.x, -1, b.y)
		var b1 := Vector3(b.x, WALL_HEIGHT, b.y)
		var a1 := Vector3(a.x, WALL_HEIGHT, a.y)
		faces.append_array([a0, b0, b1, a0, b1, a1])
	boundary_body = StaticBody3D.new()
	boundary_body.name = "Boundary"
	boundary_body.collision_layer = Game.LAYER_WORLD | Game.LAYER_NAV
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	boundary_body.add_child(cs)
	add_child(boundary_body)


func _label(text: String, pos: Vector3, size: int, color: Color, far: float, through := false) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.font_size = size
	l.pixel_size = 0.01
	l.outline_size = maxi(4, size / 6)
	l.modulate = color
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = through
	l.double_sided = true
	if far > 0:
		l.visibility_range_end = far
	labels_root.add_child(l)
	return l


func _build_labels() -> void:
	for lb in data.get("labels", []):
		var p := Vector3(lb["p"][0], float(lb.get("y", 3.0)), lb["p"][1])
		if sunc and sunc.contains(p):
			p.y = Sunc.Kit.GROUND + 5 * Sunc.Kit.RISE + 2.5
		match String(lb.get("kind", "")):
			"key":
				_label(String(lb["text"]), p, 260, KEY_COLOR.get(String(lb.get("key", "")), Color.WHITE).lightened(0.3), 0.0, true)
			"tsvetnoy":
				_label(String(lb["text"]), p, 90, Color(1.0, 0.9, 0.4), 260.0)
			"street":
				_label(String(lb["text"]), p, 70, Color(0.9, 0.95, 1.0), 160.0)
			_:
				_label(String(lb["text"]), p, 70, Color(1, 1, 1), 170.0)
	for s in data.get("stops", []):
		var key := bool(s.get("key", false))
		var p := Vector3(s["p"][0], 4.2, s["p"][1])
		_label("🚌 " + String(s.get("name", "")), p, 110 if key else 70,
			KEY_COLOR["tsvetnoy_stop"].lightened(0.3) if key else Color(0.75, 0.85, 1.0), 0.0 if key else 200.0, key)


func _build_beacons() -> void:
	for k in keypoints:
		var id := String(k.get("id", ""))
		var look: Array = k.get("beacon", k.get("p"))
		var col: Color = KEY_COLOR.get(id, Color.WHITE)
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.8
		cyl.bottom_radius = 0.8
		cyl.height = 160.0
		cyl.radial_segments = 8
		cyl.material = _glow_mat(col, 0.35)
		mi.mesh = cyl
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(look[0], 80.0, look[1])
		beacons_root.add_child(mi)
		_label(String(k.get("name", "")), Vector3(look[0], 22.0, look[1]), 220, col.lightened(0.35), 0.0, true) \
			.reparent(beacons_root)
