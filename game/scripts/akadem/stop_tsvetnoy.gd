extends RefCounted
## Zhemchuzhnaya shops and the stops at the Vesenny junction.

const FINISH := preload("res://scripts/akadem/stop_tsvetnoy.gdshader")
const MALL := preload("res://scripts/akadem/mall.gd")
const SHOPS := "w85728287"
const FOOD := "w993659040"
const GREEN := "w1257343941"
const NAMES := {SHOPS: "Zhemchuzhnaya32A", FOOD: "FoodMaster", GREEN: "Zhemchuzhnaya34K2"}

const SHOP_CORNER := Vector2(-514.60, 124.32)
const SHOP_YAW := 2.254
const GREY_STOP := Vector2(-534.51, 119.34)
const TERMINUS := Vector2(-518.0, 89.27)
# The stop on the far side of the junction: its pavilion is removed, the bus sign stays.
const NEAR_STOP := Vector2(-489.33, 103.29)
# The platform marker is inside the kiosk. The shelter fits on the island across the lane.
const ARCH_SITE := Vector2(-511.0, 85.53)
const ARCH_YAW := -0.9
const VESENNY := Vector2(-514.01, 132.47)
const CROSSINGS := [Vector2(-514.26, 137.91), Vector2(-518.29, 130.33),
	Vector2(-539.86, 131.26), Vector2(-527.78, 130.56)]

enum { GENERIC_STOP, GREY_SHELTER, ARCH_SHELTER, SIGN_ONLY }
# Surface kind is packed in vertex alpha; the debris cutter preserves it.
enum { SOLID, SHEET, SNOW, RED_GLASS, RED_AWNING, CREAM_FRONT, CREAM_SIDE,
	SEAM, TILES, VESTIBULE, WOOD, WOOD_STREET, WOOD_COURT, LIGHT_WOOD,
	FOOD_MENU, FOOD_SIGN, FOOD_SIDE, GREEN_END, GREEN_SIDE, BUS_SIGN, CROSSING,
	YIELD_SIGN, NO_ENTRY, BUMP_SIGN, GLASS, STONE, RED_DOOR, RED_CUT, VESTIBULE_DOOR }

const WHITE := Color("eee9dc")
const ICE := Color("eff4f8")
const RED := Color("ac2226")
const CREAM := Color("e7cf9e")
const BROWN := Color("67402e")
const DARK := Color("32343a")
const STEEL := Color("919da3")

var world: AkademWorld
var root: Node3D
var material: ShaderMaterial
var skin: AkademKit.Builder
var details: AkademKit.Builder
var walls: AkademKit.Builder
var roofs: AkademKit.Builder
var triangles := 0
var meshes := 0


static func stop_kind(stop: Dictionary) -> int:
	var p: Array = stop["p"]
	var at := Vector2(p[0], p[1])
	if at.distance_squared_to(GREY_STOP) < 0.09:
		return GREY_SHELTER
	if at.distance_squared_to(TERMINUS) < 0.09:
		return ARCH_SHELTER
	if at.distance_squared_to(NEAR_STOP) < 0.09:
		return SIGN_ONLY
	return GENERIC_STOP


static func prepare(map: AkademWorld) -> void:
	var outlines: Array[PackedVector2Array] = []
	for b: Dictionary in map.data.buildings:
		if NAMES.has(b.get("osm")):
			b["tsvetnoy_shell"] = true
			outlines.append(AkademWorld._pts(b.v))
	if outlines.is_empty():
		return
	for e: Array in map.data.entrances.duplicate():
		if MALL._near_outlines(Vector2(e[0], e[1]), outlines, 0.25):
			map.data.entrances.erase(e)
	for r: Array in map.data.roofprops.duplicate():
		if MALL._near_outlines(Vector2(r[0], r[2]), outlines, 0.01):
			map.data.roofprops.erase(r)
	for s: Dictionary in map.data.signs.duplicate():
		if MALL._near_outlines(Vector2(s.p[0], s.p[1]), outlines, 0.21):
			map.data.signs.erase(s)

	map._clear.append_array([
		Vector3(-521.86, 129.06, 1.1), Vector3(-531.28, 118.94, 1.25),
		Vector3(-517.33, 124.14, 1.1), Vector3(-495.81, 127.25, 1.0),
		Vector3(ARCH_SITE.x, ARCH_SITE.y, 2.75),
		Vector3(-535.2, 140.7, 1.2),
	])
	# Fill the gaps between the existing trees without closing the approaches.
	map.data.trees.append_array([
		-508.0, 117.45, 3, 0.74, 0,
		-509.75, 101.3, 2, 0.48, 0,
		-511.15, 99.3, 2, 0.57, 0,
		-512.3, 98.5, 2, 0.43, 0,
	])
	_remove_props(map.data.props.get("kit:sign_crossing", []), CROSSINGS)
	var rails: Array[Vector2] = []
	for p: Vector2 in [Vector2(-543.26, 126.18), Vector2(-544.78, 124.20),
			Vector2(-546.31, 122.22), Vector2(-547.83, 120.24), Vector2(-549.35, 118.26),
			Vector2(-550.88, 116.27), Vector2(-552.4, 114.29), Vector2(-553.92, 112.31),
			Vector2(-555.45, 110.33), Vector2(-528.63, 145.21), Vector2(-527.1, 147.19)]:
		rails.append(p)
	_remove_props(map.data.props.get("kit:road_fence", []), rails)


static func _remove_props(items: Array, positions: Array) -> void:
	for i in range(items.size() - 5, -1, -5):
		if Vector2(items[i], items[i + 1]) in positions:
			for j in 5:
				items.remove_at(i)


func build(map: AkademWorld) -> void:
	var start := Time.get_ticks_usec()
	world = map
	material = ShaderMaterial.new()
	material.shader = FINISH
	for b: Dictionary in world.data.buildings:
		if not b.get("tsvetnoy_shell", false):
			continue
		var points := AkademWorld._pts(b.v)
		var before := triangles
		var mesh_before := meshes
		match String(b.osm):
			SHOPS:
				_begin(NAMES[SHOPS], SHOP_CORNER, SHOP_YAW, world)
				_shops()
			FOOD, GREEN:
				_begin(NAMES[b.osm], points[0], 0.0, world)
				var ring := PackedVector2Array()
				for p in points:
					ring.append(p - points[0])
				if b.osm == FOOD:
					_food(ring)
				else:
					_green(ring)
		_finish_building()
		print("TSVETNOY ", root.name, " triangles=", triangles - before, " meshes=", meshes - mesh_before)

	for s: Dictionary in world.data.get("stops", []):
		var before := triangles
		match stop_kind(s):
			GREY_SHELTER:
				_begin("TsvetnoyGreyShelter", GREY_STOP, deg_to_rad(float(s.yaw)), world.details_root)
				_grey_shelter()
				print("TSVETNOY grey shelter triangles=", triangles - before)
			ARCH_SHELTER:
				_begin("TsvetnoyTerminus", ARCH_SITE, ARCH_YAW, world.details_root)
				_arch_shelter()
				print("TSVETNOY arch shelter triangles=", triangles - before)
	var street := triangles
	_begin("VesennyStreetFurniture", VESENNY, 0, world.details_root)
	_street()
	var bus_signs: Array = []
	for s: Dictionary in world.data.get("stops", []):
		if stop_kind(s) == GREY_SHELTER:
			# At the curb by the closed end, clear of both entrances.
			var offset := Basis(Vector3.UP, deg_to_rad(float(s.yaw))) * Vector3(-1.65, 0, -1.96)
			bus_signs.append(_sign_xf(GREY_STOP + Vector2(offset.x, offset.z), 0.25))
		elif stop_kind(s) == ARCH_SHELTER:
			var offset := Basis(Vector3.UP, ARCH_YAW) * Vector3(-2.65, 0, -1.82)
			bus_signs.append(_sign_xf(ARCH_SITE + Vector2(offset.x, offset.z), 0.76))
		elif stop_kind(s) == SIGN_ONLY:
			bus_signs.append(_sign_xf(Vector2(-491.8, 101.78), 0.78))
	_emit(skin, "Furniture", false).visibility_range_end = 140.0
	if not bus_signs.is_empty():
		world.breakables.add("sign_bus", _bus_sign_mesh(), bus_signs, false, 200.0)
	print("TSVETNOY street furniture triangles=", triangles - street)
	print("TSVETNOY_BUILT us=", Time.get_ticks_usec() - start, " triangles=", triangles, " meshes=", meshes)


func _begin(node_name: String, position: Vector2, yaw: float, parent: Node3D) -> void:
	root = Node3D.new()
	root.name = node_name
	root.position = _p(position)
	root.rotation.y = yaw
	parent.add_child(root)
	skin = AkademKit.Builder.new()
	details = AkademKit.Builder.new()
	walls = AkademKit.Builder.new()
	roofs = AkademKit.Builder.new()
	# SurfaceTool fixes its vertex format at the first vertex: every builder needs UV from the start.
	for b: AkademKit.Builder in [skin, details, walls, roofs]:
		b.st.set_uv(Vector2.ZERO)


func _emit(builder: AkademKit.Builder, node_name: String, shadows: bool) -> MeshInstance3D:
	var mesh := builder.commit()
	mesh.surface_set_material(0, material)
	triangles += builder.count
	meshes += 1
	return world._add_mesh(mesh, node_name, shadows, root)


func _finish_building() -> void:
	_emit(skin, "Shell", true)
	if details.count:
		_emit(details, "Fixtures", false).visibility_range_end = 65.0
	world._add_collider(root, walls.commit().get_faces(), Game.LAYER_WORLD | Game.LAYER_NAV, "Walls")
	world._add_collider(root, roofs.commit().get_faces(), Game.LAYER_WORLD, "Roofs")
	root.set_meta("sink", 9.0)
	root.set_meta("debris", true)
	world.chunks.append(root)


static func _p(point: Vector2, y := 0.0) -> Vector3:
	return Vector3(point.x, y, point.y)


static func _rect(x0: float, z0: float, x1: float, z1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])


static func _out(a: Vector2, b: Vector2) -> Vector3:
	return Vector3.UP.cross(_p(b - a)).normalized()


static func _edge(a: Vector2, b: Vector2) -> Transform3D:
	var z := _out(a, b)
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), _p((a + b) * 0.5))


static func _color(col: Color, kind: int) -> Color:
	return Color(col, kind / 255.0)


func _quad(builder: AkademKit.Builder, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		normal: Vector3, col: Color, kind: int, uv_size: Vector2) -> void:
	var v := [a, b, c, d]
	var uv := [Vector2(uv_size.x, 0), Vector2.ZERO, Vector2(0, uv_size.y), uv_size]
	var order := [0, 1, 2, 0, 2, 3] if (b - a).cross(d - a).dot(normal) <= 0.0 else [0, 2, 1, 0, 3, 2]
	builder.st.set_color(_color(col, kind))
	builder.st.set_normal(normal)
	for i: int in order:
		builder.st.set_uv(uv[i])
		builder.st.add_vertex(v[i])
	builder.count += 2


func _wall(a: Vector2, b: Vector2, bottom: float, top: float, col: Color, kind: int,
		builder: AkademKit.Builder, collision: AkademKit.Builder = null) -> void:
	var n := _out(a, b)
	_quad(builder, _p(a, bottom), _p(b, bottom), _p(b, top), _p(a, top),
		n, col, kind, Vector2(a.distance_to(b), top - bottom))
	if collision != null:
		collision.quad(_p(a, bottom), _p(b, bottom), _p(b, top), _p(a, top), n, Color.WHITE)


func _cap(ring: PackedVector2Array, y: float, col: Color, kind: int, collide := false) -> void:
	var tris := Geometry2D.triangulate_polygon(ring)
	skin.st.set_uv(Vector2.ZERO)
	for i in range(0, tris.size(), 3):
		var a := _p(ring[tris[i]], y)
		var b := _p(ring[tris[i + 1]], y)
		var c := _p(ring[tris[i + 2]], y)
		skin.tri(a, b, c, Vector3.UP, _color(col, kind))
		if collide:
			roofs.tri(a, b, c, Vector3.UP, Color.WHITE)


func _box(builder: AkademKit.Builder, center: Vector3, size: Vector3, col: Color,
		t := Transform3D.IDENTITY, kind := SOLID) -> void:
	builder.st.set_uv(Vector2.ZERO)
	builder.box(center, size, _color(col, kind), t, false)


func _rod(builder: AkademKit.Builder, a: Vector3, b: Vector3, width: float, col: Color) -> void:
	var along := (b - a).normalized()
	var side := (Vector3.UP if absf(along.y) < 0.95 else Vector3.RIGHT).cross(along).normalized()
	var t := Transform3D(Basis(side, along, side.cross(along)), (a + b) * 0.5)
	_box(builder, Vector3.ZERO, Vector3(width, a.distance_to(b), width), col, t)


func _prism(ring: PackedVector2Array, top: float, styles: Array, color: Color,
		collide := true, trim := 0.12) -> void:
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		_wall(a, b, 0.0, top - trim, color, styles[i], skin, walls if collide else null)
		_wall(a, b, top - trim, top, ICE, SNOW, skin, walls if collide else null)
	_cap(ring, top, ICE, SNOW, collide)
	if collide:
		_footprint(ring, top)


func _footprint(ring: PackedVector2Array, top: float) -> void:
	if not world.game_mode:
		return
	var outline := PackedVector2Array()
	for v in ring:
		var p := root.transform * _p(v)
		outline.append(Vector2(p.x, p.z))
	world._add_footprint({"top": top}, outline)


func _shops() -> void:
	var red := PackedVector2Array([Vector2(0, 0.82), Vector2(0.92, 0), Vector2(4.85, 0),
		Vector2(4.85, 5.10), Vector2(0, 5.10)])
	_prism(red, 3.14, [RED_CUT, RED_GLASS, SHEET, SHEET, RED_DOOR], RED)
	_red_entrance(red)
	_prism(_rect(0, 5.10, 13.12, 7.46), 2.74, [SHEET, SHEET, CREAM_SIDE, CREAM_FRONT], CREAM)
	_prism(_rect(4.85, 0, 5.96, 5.10), 2.99, [SEAM, SHEET, SHEET, SHEET], Color("71787a"))
	_prism(_rect(5.96, 0, 13.12, 5.10), 3.38, [TILES, SHEET, SHEET, SHEET], Color("f09c71"))
	_orange_entry()
	_wood_wing()


func _red_entrance(ring: PackedVector2Array) -> void:
	var lip := PackedVector2Array([Vector2(-0.47, 0.58), Vector2(0.70, -0.48),
		Vector2(4.79, -0.48), Vector2(4.79, 5.10), Vector2(-0.47, 5.10)])
	for i in 2:
		_red_apron(lip[i], lip[i + 1], ring[i], ring[i + 1])
	_red_apron(lip[4], Vector2(-0.47, 2.82), ring[4], Vector2(0, 2.82))
	_red_apron(Vector2(-0.47, 1.01), lip[0], Vector2(0, 1.01), ring[0])
	_red_apron_end(lip[2], ring[2], Vector3.RIGHT)
	_red_apron_end(lip[4], ring[4], Vector3.BACK)

	var entry := _rect(-0.64, 1.01, 0.02, 2.82)
	for i in entry.size():
		_wall(entry[i], entry[(i + 1) % entry.size()], 2.07, 3.42, RED, SHEET, skin)
		_wall(entry[i], entry[(i + 1) % entry.size()], 3.42, 3.54, ICE, SNOW, skin)
	_cap(entry, 3.54, ICE, SNOW)
	_soffit(entry, 2.07, Color("72252a"))
	roofs.quad(Vector3(-0.40, 3.54, 1.01), Vector3(0.02, 3.54, 1.01),
		Vector3(0.02, 3.54, 2.82), Vector3(-0.40, 3.54, 2.82), Vector3.UP, Color.WHITE)
	_box(roofs, Vector3(-0.18, 2.76, 1.91), Vector3(0.44, 1.37, 1.81), Color.WHITE)

	# The stove flue and the two display counters share the small-detail mesh.
	details.st.set_uv(Vector2.ZERO)
	details.cyl(Vector3(0.74, 2.98, 4.88), 0.14, 0.14, 0.58, 8, _color(STEEL, SOLID))
	details.cyl(Vector3(0.74, 3.54, 4.88), 0.23, 0.16, 0.09, 8, _color(ICE, SOLID))
	_counter(Vector3(3.16, 0, -0.25), 1.87, 0)
	_counter(Vector3(-0.24, 0, 3.82), 1.93, PI * 0.5)


func _red_apron(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	var normal := (_out(a, b) + Vector3.UP * 0.54).normalized()
	var uv_size := Vector2(a.distance_to(b), 1.0)
	_quad(skin, _p(a, 2.23), _p(b, 2.23), _p(d, 3.13), _p(c, 3.13),
		normal, Color("992730"), RED_AWNING, uv_size)
	_quad(skin, _p(a, 2.18), _p(b, 2.18), _p(d, 3.08), _p(c, 3.08),
		-normal, Color("72252a"), SOLID, uv_size)
	_wall(a, b, 2.18, 2.23, Color("72252a"), SHEET, skin)


func _red_apron_end(a: Vector2, b: Vector2, normal: Vector3) -> void:
	_quad(skin, _p(a, 2.18), _p(b, 3.08), _p(b, 3.13), _p(a, 2.23),
		normal, Color("72252a"), SOLID, Vector2.ONE)


func _soffit(ring: PackedVector2Array, y: float, col: Color) -> void:
	_quad(skin, _p(ring[0], y), _p(ring[1], y), _p(ring[2], y), _p(ring[3], y),
		Vector3.DOWN, col, SOLID, Vector2.ONE)


func _counter(at: Vector3, length: float, yaw: float) -> void:
	var t := Transform3D(Basis(Vector3.UP, yaw), at)
	_box(details, Vector3(0, 0.76, 0), Vector3(length, 0.065, 0.34), Color("543330"), t)
	for x: float in [-length * 0.44, length * 0.44]:
		for z: float in [-0.12, 0.12]:
			_box(details, Vector3(x, 0.37, z), Vector3(0.047, 0.74, 0.047), Color("8d2525"), t)


func _orange_entry() -> void:
	var ring := PackedVector2Array([Vector2(11.01, 0.03), Vector2(11.38, -0.72),
		Vector2(12.63, -0.72), Vector2(13.03, 0.03)])
	for i in 3:
		_wall(ring[i], ring[i + 1], 0.16, 2.37, WHITE,
			VESTIBULE_DOOR if i == 1 else VESTIBULE, skin, walls)
	_footprint(ring, 3.78)
	var box := PackedVector2Array([Vector2(10.94, 0.13), Vector2(11.30, -0.81),
		Vector2(12.72, -0.81), Vector2(13.11, 0.13)])
	for i in box.size():
		_wall(box[i], box[(i + 1) % box.size()], 2.37, 3.70, Color("fb8c50"), SHEET, skin, roofs)
		_wall(box[i], box[(i + 1) % box.size()], 3.70, 3.79, ICE, SNOW, skin)
	_cap(box, 3.79, ICE, SNOW, true)
	_soffit(box, 2.37, Color("795747"))
	var step := _rect(10.96, -1.08, 13.05, 0.01)
	for i in step.size():
		_wall(step[i], step[(i + 1) % step.size()], 0, 0.16, Color("59514b"), STONE, skin)
	_cap(step, 0.16, Color("7d7770"), STONE, true)


func _wood_wing() -> void:
	var ring := PackedVector2Array([Vector2(13.12, 0), Vector2(17.45, 0), Vector2(17.45, 3.0),
		Vector2(19.90, 3.0), Vector2(19.90, 17.90), Vector2(13.12, 17.90), Vector2(13.12, 7.46)])
	_prism(ring, 2.93, [WOOD_STREET, WOOD, WOOD, WOOD, WOOD, WOOD_COURT, WOOD], BROWN)
	_prism(_rect(17.45, 0, 19.90, 3.0), 2.60, [LIGHT_WOOD, WOOD, WOOD, WOOD], Color("b78348"))
	_box(skin, Vector3(12.98, 2.85, 12.70), Vector3(0.42, 0.13, 10.78), Color("405552"))
	_box(skin, Vector3(12.97, 2.95, 12.70), Vector3(0.46, 0.08, 10.82), ICE, Transform3D.IDENTITY, SNOW)
	_gable(Vector3(13.95, 2.98, 12.73), 5.2, 4.5, 1.36, PI * 0.5)
	_gable(Vector3(15.42, 2.94, 0.15), 3.2, 3.94, 1.36, 0.0)

	# Ladder leans against the eave, clear of the door.
	for z: float in [7.58, 8.03]:
		_rod(details, Vector3(12.45, 0.02, z), Vector3(13.00, 2.91, z), 0.051, Color("aaa59a"))
	for i in 8:
		var y := 0.25 + 0.33 * i
		var x := lerpf(12.45, 13.00, y / 2.91)
		_rod(details, Vector3(x, y, 7.58), Vector3(x, y, 8.03), 0.038, Color("aaa59a"))
	_box(details, Vector3(12.99, 0.079, 8.91), Vector3(0.38, 0.158, 1.18), Color("7d7874"))


func _gable(at: Vector3, depth: float, width: float, height: float, yaw: float) -> void:
	var t := Transform3D(Basis(Vector3.UP, yaw), at)
	var half := width * 0.5
	var ridge_y := height + 0.08
	var eave_y := 0.035
	var thickness := Vector3.UP * 0.10
	var wall_y := lerpf(ridge_y, eave_y, half / (half + 0.20)) - thickness.y + 0.01
	var timber := Color("793d2c")
	var fascia := Color("405452")
	# The infill follows the underside of both pitches and overlaps the flat roof below.
	for z: float in [0.0, depth]:
		var n := -t.basis.z if z == 0.0 else t.basis.z
		var l := t * Vector3(-half, wall_y, z)
		var r := t * Vector3(half, wall_y, z)
		_quad(skin, t * Vector3(-half, -0.08, z), t * Vector3(half, -0.08, z),
			r, l, n, timber, SOLID, Vector2(width, 0.15))
		skin.st.set_uv(Vector2.ZERO)
		skin.tri(l, r, t * Vector3(0, ridge_y - thickness.y + 0.01, z), n, _color(timber, SOLID))
	for side: float in [-1.0, 1.0]:
		var x := side * (half + 0.20)
		var a := t * Vector3(0, ridge_y, -0.19)
		var b := t * Vector3(0, ridge_y, depth + 0.19)
		var c := t * Vector3(x, eave_y, depth + 0.19)
		var d := t * Vector3(x, eave_y, -0.19)
		var normal := t.basis * Vector3(side * (ridge_y - eave_y) / absf(x), 1, 0).normalized()
		var uv_size := Vector2(depth + 0.38, half + 0.20)
		_quad(skin, a, b, c, d, normal, ICE, SNOW, uv_size)
		_quad(skin, a - thickness, b - thickness, c - thickness, d - thickness,
			-normal, fascia, SOLID, uv_size)
		_quad(skin, a, d, d - thickness, a - thickness, -t.basis.z, fascia, SOLID, Vector2.ONE)
		_quad(skin, b, c, c - thickness, b - thickness, t.basis.z, fascia, SOLID, Vector2.ONE)
		_quad(skin, c, d, d - thickness, c - thickness, t.basis.x * side, fascia, SOLID, Vector2.ONE)
		_quad(skin, t * Vector3(side * half, -0.08, 0), t * Vector3(side * half, -0.08, depth),
			t * Vector3(side * half, wall_y, depth), t * Vector3(side * half, wall_y, 0),
			t.basis.x * side, timber, SOLID, Vector2(depth, 0.15))
		roofs.quad(a, b, c, d, normal, Color.WHITE)


func _food(ring: PackedVector2Array) -> void:
	_prism(ring, 2.93, [SHEET, FOOD_SIDE, FOOD_MENU, SHEET], Color("a6a196"))
	var front := _edge(ring[2], ring[3])
	var w := ring[2].distance_to(ring[3]) + 0.10
	_box(skin, Vector3(0, 2.52, -0.018), Vector3(w, 0.53, 0.18), Color("242941"), front)
	_panel(skin, front, Vector3(0, 2.55, 0.082), Vector2(w - 0.07, 0.43), Color("242941"), FOOD_SIGN)
	_box(skin, Vector3(0, 2.87, -0.07), Vector3(w + 0.09, 0.16, 0.34), ICE, front, SNOW)
	_box(skin, Vector3(0.59, 3.07, -0.57), Vector3(0.78, 0.37, 0.51), Color("7d8484"), front)
	_box(skin, Vector3(0.59, 3.32, -0.57), Vector3(0.90, 0.15, 0.63), ICE, front, SNOW)

	var side := _edge(ring[1], ring[2])
	var edge := [Vector2(-0.06, 2.51), Vector2(0.51, 2.48), Vector2(0.91, 2.39),
		Vector2(1.08, 2.33), Vector2(1.16, 2.26), Vector2(1.18, 2.18)]
	for i in edge.size() - 1:
		var a: Vector2 = edge[i]
		var b: Vector2 = edge[i + 1]
		_roof_strip(side, a, b, 2.22, true, 0.035, i == edge.size() - 2)
	_box(skin, Vector3(-0.12, 1.03, 0.16), Vector3(2.24, 0.075, 0.40), Color("9c8a6d"), side)
	for x: float in [-0.94, 0.70]:
		_rod(skin, side * Vector3(x, 0.77, 0.02), side * Vector3(x, 1.0, 0.32), 0.043, DARK)
	for x: float in [-1.50, 1.51]:
		_box(skin, Vector3(x, 2.08, 0.012), Vector3(0.10, 0.15, 0.035), DARK, side)
		_rod(skin, side * Vector3(x, 2.08, 0.02), side * Vector3(x, 2.33, 0.81), 0.048, DARK)


func _green(ring: PackedVector2Array) -> void:
	_prism(ring, 3.09, [GREEN_SIDE, GREEN_END, SHEET, SHEET], Color("235a3a"), true, 0.16)


func _roof_strip(t: Transform3D, a: Vector2, b: Vector2, half_width: float, collide: bool,
		snow_lift: float, cap_end: bool, cap_start := false) -> void:
	var q := t * Vector3(-half_width, a.y, a.x)
	var r := t * Vector3(half_width, a.y, a.x)
	var s := t * Vector3(half_width, b.y, b.x)
	var v := t * Vector3(-half_width, b.y, b.x)
	var n := (v - q).cross(r - q).normalized()
	var snow := Vector3.UP * snow_lift
	_quad(skin, q + snow, r + snow, s + snow, v + snow, n, ICE, SNOW,
		Vector2(half_width * 2, a.distance_to(b)))
	var lip := Vector3.UP * 0.10
	_quad(skin, q - lip, r - lip, s - lip, v - lip, -n, STEEL, SOLID, Vector2.ONE)
	for side: float in [-1.0, 1.0]:
		var p0 := q if side < 0.0 else r
		var p1 := v if side < 0.0 else s
		_quad(skin, p0 - lip, p1 - lip, p1 + snow, p0 + snow, t.basis.x * side, ICE, SNOW, Vector2.ONE)
	if cap_end:
		_quad(skin, v - lip, s - lip, s + snow, v + snow, t.basis.z, ICE, SNOW, Vector2.ONE)
	if cap_start:
		_quad(skin, q - lip, r - lip, r + snow, q + snow, -t.basis.z, ICE, SNOW, Vector2.ONE)
	if collide:
		roofs.quad(q, r, s, v, n, Color.WHITE)


func _panel(builder: AkademKit.Builder, t: Transform3D, at: Vector3, size: Vector2, col: Color, kind: int) -> void:
	var dx := Vector3.RIGHT * size.x * 0.5
	var dy := Vector3.UP * size.y * 0.5
	_quad(builder, t * (at + dx - dy), t * (at - dx - dy), t * (at - dx + dy),
		t * (at + dx + dy), t.basis.z, col, kind, size)


func _stop_box(body_name: String, center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = body_name
	body.position = center
	body.collision_layer = Game.LAYER_WORLD | Game.LAYER_NAV
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	root.add_child(body)


func _stop_wall(body_name: String, center: Vector3, size: Vector3, col: Color) -> void:
	_box(skin, center, size, col)
	for side: float in [-1.0, 1.0]:
		var end := size.x < size.z
		var t := Transform3D(Basis(Vector3.UP, side * PI * 0.5 if end else (0.0 if side > 0 else PI)), center)
		_panel(skin, t, Vector3(0, 0, (size.x if end else size.z) * 0.5 + 0.002),
			Vector2(size.z if end else size.x, size.y), col, SHEET)
	_stop_box(body_name, center, size)


func _grey_shelter() -> void:
	var paint := Color("929a9d")
	var frame := Color("535f67")
	_stop_wall("Back", Vector3(0, 1.16, 0.98), Vector3(4.87, 2.28, 0.085), paint)
	_stop_wall("Side", Vector3(-2.43, 1.16, 0.01), Vector3(0.09, 2.28, 1.98), paint)
	for x: float in [-2.45, 2.45]:
		for z: float in [-0.96, 0.99]:
			var at := Vector3(x, 1.28, z)
			_box(skin, at, Vector3(0.095, 2.56, 0.09), frame)
			_stop_box("Post", at, Vector3(0.095, 2.56, 0.09))
	_box(skin, Vector3(0, 2.64, 0.0), Vector3(5.43, 0.22, 2.42), Color("b5bec1"))
	_box(skin, Vector3(0, 2.78, 0.0), Vector3(5.51, 0.12, 2.52), ICE, Transform3D.IDENTITY, SNOW)
	_stop_box("Roof", Vector3(0, 2.67, 0), Vector3(5.27, 0.28, 2.28))
	_box(skin, Vector3(0.25, 0.44, 0.63), Vector3(3.20, 0.10, 0.38), Color("685a4e"))
	_stop_box("Bench", Vector3(0.25, 0.44, 0.63), Vector3(3.20, 0.10, 0.38))
	for x: float in [-0.94, 1.44]:
		_box(skin, Vector3(x, 0.20, 0.63), Vector3(0.08, 0.40, 0.31), frame)
	_box(skin, Vector3(-2.478, 1.45, -0.16), Vector3(0.012, 0.25, 0.20), Color("b95238"))
	_emit(skin, "Canopy", true)
	world.breakables.add_stop(root, [] as Array[Node3D])
	root.get_node("Roof").collision_layer &= ~Game.LAYER_NAV


func _arch_shelter() -> void:
	var frame := Color("2c424a")
	_stop_wall("Back", Vector3(0.80, 1.03, 0.97), Vector3(2.43, 1.87, 0.10), Color("104f9d"))
	_stop_wall("Side", Vector3(1.96, 1.03, 0.19), Vector3(0.09, 1.87, 1.62), Color("104f9d"))
	for x: float in [-1.99, 1.99]:
		for z: float in [-0.99, 0.99]:
			var at := Vector3(x, 1.175, z)
			_box(skin, at + Vector3.UP * 0.04, Vector3(0.075, 2.43, 0.075), frame)
			_stop_box("Post", at, Vector3(0.075, 2.35, 0.075))
		_box(skin, Vector3(x, 2.12, 0), Vector3(0.074, 0.07, 2.06), frame)
	_box(skin, Vector3(0, 2.31, 0.99), Vector3(4.12, 0.065, 0.065), frame)
	_box(skin, Vector3(0, 2.31, -0.99), Vector3(4.12, 0.065, 0.065), frame)
	var last := Vector2(-1.2, 2.38)
	for i in range(1, 9):
		var f := i / 4.0 - 1.0
		var next := Vector2(f * 1.20, 2.38 + 0.43 * (1.0 - f * f))
		_roof_strip(Transform3D.IDENTITY, last, next, 2.12, false, 0.095, i == 8, i == 1)
		for x: float in [-2.02, 2.02]:
			_rod(skin, Vector3(x, last.y - 0.12, last.x), Vector3(x, next.y - 0.12, next.x), 0.055, frame)
		last = next
	# Keep the arched collision close to the underside, above the walkable gap.
	for i in range(1, 9):
		var f := (i - 0.5) / 4.0 - 1.0
		_stop_box("Roof%d" % i, Vector3(0, 2.31 + 0.43 * (1.0 - f * f), f * 1.2), Vector3(4.20, 0.11, 0.30))
	_emit(skin, "Canopy", true)
	world.breakables.add_stop(root, [] as Array[Node3D])
	for i in range(1, 9):
		root.get_node("Roof%d" % i).collision_layer &= ~Game.LAYER_NAV


func _street() -> void:
	var lane := Vector2(0.801, -0.598).normalized()
	var nw := Vector2(lane.y, -lane.x)
	_fence_row(nw * 3.63 + lane * 2.70, lane, 5)
	_fence_row(-nw * 3.42 + lane * 2.75, lane, 10)
	_fence_row(-nw * 3.42 - lane * 4.85, -lane, 2)   # a third one would stand on Zhemchuzhnaya street
	var avenue := Vector2(-0.610, -0.793).normalized()
	_fence_row(Vector2(-542.5, 127.16) - VESENNY, avenue, 9)
	_fence_row(Vector2(-535.6, 143.7) - VESENNY, -avenue, 5)
	var to_stop := Vector2(-0.631, -0.776)
	_low_rails(SHOP_CORNER + to_stop * 5.8 + Vector2(-1.86, 1.52) - VESENNY, to_stop, 4.85)
	_low_rails(SHOP_CORNER + to_stop * 13.6 + Vector2(-1.86, 1.52) - VESENNY, to_stop, 3.90)
	for i in CROSSINGS.size():
		var yaw := [-54.0, 126.0, -142.4, 37.6][i] as float
		var t := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), _p(CROSSINGS[i] - VESENNY))
		var pole_h := 3.43 if i == 1 else 2.76
		_box(skin, Vector3(0, pole_h * 0.5, 0), Vector3(0.071, pole_h, 0.071), STEEL, t)
		_sign(t, 2.36, Vector2(0.87, 0.87), Color("e9e633"), CROSSING)
		if i == 1:
			_sign(t, 3.11, Vector2(0.73, 0.63), Color("dfe5e7"), YIELD_SIGN)
		if i == 2:
			_sign(t, 1.64, Vector2(0.61, 0.49), Color("2364b3"), BUMP_SIGN)
	var round_sign := Transform3D(Basis(Vector3.UP, 0.76), _p(Vector2(-492.45, 104.75) - VESENNY))
	_box(skin, Vector3(0, 1.35, 0), Vector3(0.064, 2.70, 0.064), STEEL, round_sign)
	_sign(round_sign, 2.62, Vector2(0.79, 0.79), Color("e9ebe4"), NO_ENTRY)


func _fence_row(at: Vector2, axis: Vector2, count: int) -> void:
	var yaw := atan2(-axis.y, axis.x)
	var pitch := 2.52
	for i in count:
		var t := Transform3D(Basis(Vector3.UP, yaw), _p(at + axis * (i * pitch)))
		_box(skin, Vector3(0, 0.39, 0), Vector3(0.074, 0.87, 0.073), STEEL, t)
		_box(skin, Vector3(pitch * 0.5, 0.77, 0), Vector3(pitch, 0.042, 0.053), STEEL, t)
		_box(skin, Vector3(pitch * 0.5, 0.803, 0), Vector3(pitch, 0.029, 0.058), ICE, t)
		# The X lattice is two flat ribbons per cell, facing both ways: cheap, and it reads as crossed bars.
		for cell in 2:
			var x := cell * pitch * 0.5
			for side: float in [-1.0, 1.0]:
				_ribbon(t, Vector3(x + 0.63 - side * 0.61, 0.055, 0), Vector3(x + 0.63 + side * 0.61, 0.65, 0))
	_box(skin, _p(at + axis * count * pitch, 0.39), Vector3(0.073, 0.87, 0.073), STEEL)


# Flat diagonal bar in the fence plane (local x along the fence, y up), 0.028 m wide, both faces.
func _ribbon(t: Transform3D, a: Vector3, b: Vector3) -> void:
	var v := Vector2(b.x - a.x, b.y - a.y).normalized()
	var n := Vector3(-v.y, v.x, 0.0) * 0.014
	var q := [t * (a - n), t * (a + n), t * (b + n), t * (b - n)]
	_quad(skin, q[0], q[1], q[2], q[3], t.basis.z, STEEL, SOLID, Vector2(0.03, 0.9))
	_quad(skin, q[0], q[1], q[2], q[3], -t.basis.z, STEEL, SOLID, Vector2(0.03, 0.9))


func _low_rails(at: Vector2, axis: Vector2, length: float) -> void:
	var red := Color("833332")
	for i in 3:
		var p := _p(at + axis * (length * i / 2.0))
		_rod(skin, p, p + Vector3.UP * 0.49, 0.040, red)
	for y: float in [0.25, 0.49]:
		_rod(skin, _p(at, y), _p(at + axis * length, y), 0.037, red)


func _sign(t: Transform3D, y: float, size: Vector2, col: Color, kind: int) -> void:
	_box(skin, Vector3(0, y - size.y * 0.30, 0), Vector3(0.045, 0.09, 0.088), STEEL, t)
	_panel(skin, t, Vector3(0, y, 0.046), size, col, kind)
	var back := t * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -0.047))
	_panel(skin, back, Vector3(0, y, 0), size, Color("78878e"),
		kind if kind in [YIELD_SIGN, NO_ENTRY, BUS_SIGN] else SOLID)


func _sign_xf(position: Vector2, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), _p(position))


## One mesh for all bus signs here: the car knocks them down like the generic ones.
func _bus_sign_mesh() -> Mesh:
	skin = AkademKit.Builder.new()
	skin.st.set_uv(Vector2.ZERO)
	_box(skin, Vector3(0, 1.25, 0), Vector3(0.064, 2.5, 0.060), STEEL, Transform3D.IDENTITY)
	_sign(Transform3D.IDENTITY, 2.5, Vector2(0.53, 0.89), Color("1668ad"), BUS_SIGN)
	var mesh := skin.commit()
	mesh.surface_set_material(0, material)
	triangles += skin.count
	meshes += 1
	return mesh
