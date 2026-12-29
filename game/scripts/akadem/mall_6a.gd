extends "res://scripts/akadem/mall.gd"
## Ilyicha 6A: dark brown pavilion on its OSM T-plan. A 12 m arch crosses the plan with closed arched
## portals at both ends; shop glazing, small canopies and signs on the outer walls. Shares mall.gd helpers.
## Plan, heights and signs are estimates from the owner's photos of 29.12.2026 (tools/akadem/REFERENCES.md).

const PAV := "w56009493"
const HUT := "w56009488"
const HUT_BRICK := Color("854334")
const WING := 4.0          # lower shoulders and flat roof
const SPRING := 4.6        # where the arch starts to round
const HALF_ARCH := 1.5
const ARCH_FROM_A := 11.4  # passage-front portal centre, metres from corner A
const BROWN := Color("63433b")
const TRIM := Color("543633")
const PURPLE := Color("8c63ac")
const BLUE := Color("234893")
const GREEN := Color("18f532")
const DARK_GREEN := Color("253132")


static func prepare(map: AkademWorld) -> void:
	for record: Dictionary in map.data.buildings:
		if record.get("osm", "") == HUT:
			record.merge({"hut": true}, true)
			continue
		if record.get("osm", "") != PAV:
			continue
		var polygon := AkademWorld._pts(record.v)
		if polygon.size() != 8:
			push_warning("Mall 6A: OSM outline changed")
			continue
		record.merge({"mall6a": true, "top": 6.2, "roof": "flat", "ws": [], "a": "",
			"c": "#3C2929", "c2": "#3C2929", "c3": "#261F22"}, true)
		var outlines: Array[PackedVector2Array] = [polygon]
		for r: Array in map.data.roofprops.duplicate():
			if _near_outlines(Vector2(r[0], r[2]), outlines, 0.01):
				map.data.roofprops.erase(r)
		for e: Array in map.data.entrances.duplicate():
			if _near_outlines(Vector2(e[0], e[1]), outlines, 0.24):
				map.data.entrances.erase(e)
		for s: Dictionary in map.data.signs.duplicate():
			if _near_outlines(Vector2(s.p[0], s.p[1]), outlines, 0.21):
				map.data.signs.erase(s)


func build(map: AkademWorld) -> void:
	world = map
	material = ShaderMaterial.new()
	material.shader = FINISH
	sign_font = FontVariation.new()
	sign_font.base_font = ThemeDB.fallback_font
	sign_font.variation_embolden = 1.2
	for record: Dictionary in map.data.buildings:
		if record.get("mall6a", false):
			_pavilion(record)
		elif record.get("hut", false):
			_hut(record)


func _pavilion(record: Dictionary) -> void:
	var pts := AkademWorld._pts(record.v)
	var centre := Vector2.ZERO
	for p in pts:
		centre += p
	centre /= pts.size()
	root = Node3D.new()
	root.name = "Pavilion6A"
	root.position = Vector3(centre.x, 0, centre.y)
	root.set_meta("debris", true)
	world.add_child(root)
	world.chunks.append(root)
	skin = AkademKit.Builder.new()
	trim = AkademKit.Builder.new()
	walk = AkademKit.Builder.new()
	high = AkademKit.Builder.new()
	for b in [skin, trim]:
		b.st.set_uv(Vector2.ZERO)
		b.st.set_uv2(Vector2.ZERO)
	_body(pts, centre)
	_commit()


## Ilyicha service hut w56009488: red brick box, charcoal long face with its own abstract painting, red plate.
func _hut(record: Dictionary) -> void:
	var pts := AkademWorld._pts(record.v)
	var centre := Vector2.ZERO
	for p in pts:
		centre += p
	centre /= pts.size()
	root = Node3D.new()
	root.name = "Hut"
	root.position = Vector3(centre.x, 0, centre.y)
	root.set_meta("debris", true)
	world.add_child(root)
	world.chunks.append(root)
	skin = AkademKit.Builder.new()
	trim = AkademKit.Builder.new()
	walk = AkademKit.Builder.new()
	high = AkademKit.Builder.new()
	for b in [skin, trim]:
		b.st.set_uv(Vector2.ZERO)
		b.st.set_uv2(Vector2.ZERO)
	var top: float = record.top
	for i in pts.size():
		var a := pts[i]
		var q := pts[(i + 1) % pts.size()]
		var t := _side(a, q, pts)
		var len := a.distance_to(q)
		_panel(t, 0.0, len, 0.0, top, 0.0, HUT_BRICK, BRICK)
		_wall(t, 0.0, len, 0.0, top, 0.0)
	# Long face 0-3 faces the street: charcoal ground, ochre patches, pale strokes, a composition of its own.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5606
	var lng := _side(pts[0], pts[3], pts)
	var span := pts[0].distance_to(pts[3])
	_panel(lng, 0.15, span - 0.15, 0.60, top - 0.35, 0.02, Color("46494a"))
	for k in 9:
		var x := rng.randf_range(1.0, span - 3.0)
		var y := rng.randf_range(1.0, 2.6)
		var tint := Color("d1b36c") if k % 3 != 0 else Color("e7eef3")
		_panel(lng, x, x + rng.randf_range(0.6, 2.4), y, y + rng.randf_range(0.25, 0.7), 0.035, tint)
	for k in 6:
		var x := rng.randf_range(1.0, span - 4.0)
		var y := rng.randf_range(1.0, 2.8)
		_panel(lng, x, x + rng.randf_range(1.5, 4.0), y, y + 0.03, 0.037, Color("b9c3c8"))
	_roof(pts, top, ROOF_SNOW, SNOW)
	# Narrow red face 0-1 turned to the camera: red plate with two yellow strips, no text.
	var nar := _side(pts[0], pts[1], pts)
	var nl := pts[0].distance_to(pts[1])
	_panel(nar, nl * 0.5 - 0.5, nl * 0.5 + 0.5, 2.0, 2.5, 0.03, Color("b3262e"))
	for y: float in [2.15, 2.34]:
		_panel(nar, nl * 0.5 - 0.35, nl * 0.5 + 0.35, y, y + 0.046, 0.035, Color("f2c230"))
	_panel(nar, nl - 0.67, nl - 0.28, 2.1, 2.36, 0.03, BLACK, VERTICAL_SLATS)
	_commit()


## Local frame at point a, x along a->q, z outward from the outline poly (see mall.gd outward).
func _side(a: Vector2, q: Vector2, poly: PackedVector2Array) -> Transform3D:
	var d := (q - a).normalized()
	var n := outward(a, q, poly)
	return Transform3D(Basis(Vector3(d.x, 0, d.y), Vector3.UP, Vector3(n.x, 0, n.y)), _point(a, 0.0))


func _body(pts: PackedVector2Array, centre: Vector2) -> void:
	var sides: Array[Transform3D] = []
	var lengths := PackedFloat32Array()
	for i in 8:
		var a := pts[i]
		var q := pts[(i + 1) % 8]
		var t := _side(a, q, pts)
		var len := a.distance_to(q)
		sides.append(t)
		lengths.append(len)
		_panel(t, 0.0, len, 0.0, 0.85, 0.0, BROWN, VERTICAL_SLATS)
		_panel(t, 0.0, len, 0.85, WING, 0.0, BROWN, PLAIN)
		_wall(t, 0.0, len, 0.0, WING, 0.0)
	# Glazed shoulders: bookstore side, road side and the H-G end.
	for i: int in [1, 5]:
		_curtain(sides[i], 0.6, lengths[i] - 0.6, 0.02, 1.4, [[0.85, 3.2, ROUND_GLASS]], BLACK, 0.05)
	_roof(pts, WING, ROOF_SNOW, SNOW)
	_passage_front(pts, centre)
	_road_and_back(sides, lengths)


## The passage front AH (A at x = 0, H at the far end): glazing, doors, canopies, signs, the arch.
func _passage_front(pts: PackedVector2Array, centre: Vector2) -> void:
	var t := _side(pts[0], pts[7], pts)
	var len := pts[0].distance_to(pts[7])
	var rows := [[0.85, 1.62, ROUND_GLASS], [1.62, 2.43, ROUND_GLASS], [2.43, 3.2, ROUND_GLASS]]
	var start := 0.6
	for d: float in [6.2, 14.0, 17.5]:
		_curtain(t, start, d - 0.55, 0.02, 1.18, rows, BLACK, 0.05)
		_curtain(t, d - 0.55, d + 0.55, 0.02, 1.1, [[2.48, 3.2, ROUND_GLASS]], BLACK, 0.05)
		start = d + 0.55
		_door(t, d, 0.3, 0.03, 1.0, 2.1, BLACK)
		_stairs(_shift(t, Vector3(d, 0, 0.50)), 1.24, 0.58, 0.30, 2, 0.50, STONE_GREY, false, false)
	_curtain(t, start, len - 0.6, 0.02, 1.18, rows, BLACK, 0.05)
	# Confectionery canopy and the purple box above it with its sign.
	_box(t, Vector3(6.2, 2.5, 0.22), Vector3(1.9, 0.12, 0.44), PURPLE)
	for x: float in [5.60, 6.80]:
		_frame_bar(t, Vector3(x, 1.42, 0.10), Vector3(0.055, 2.08, 0.055), PURPLE)
	var side_ramp := _shift(t, Vector3(5.59, 0, 0.47), -PI * 0.5)
	_ramp(side_ramp, 0.94, 1.24, 0.30, STONE_GREY)
	_box(t, Vector3(6.0, 4.3, 0.22), Vector3(5.0, 0.6, 0.44), PURPLE)
	_sign(t, Vector3(6.0, 4.3, 0.44), "КУЛИКОВ", 4.0, 0.42, WHITE)
	# Low chamfered marquee, with its straight back flush to the wall.
	var cover := PackedVector2Array()
	for p: Vector2 in [Vector2(-1.1, 0), Vector2(1.1, 0), Vector2(1.1, 0.31),
			Vector2(0.98, 0.50), Vector2(0.75, 0.61), Vector2(-0.75, 0.61),
			Vector2(-0.98, 0.50), Vector2(-1.1, 0.31)]:
		var at := t * Vector3(17.5 + p.x, 0, p.y) + root.position
		cover.append(Vector2(at.x, at.z))
	_roof(cover, 2.60, ROOF_SNOW, SNOW)
	_roof(cover, 2.45, BLACK, PLAIN, false)
	for j in cover.size():
		var a := cover[j]
		var b := cover[(j + 1) % cover.size()]
		_panel(_side(a, b, cover), 0, a.distance_to(b), 2.45, 2.60, 0, BLACK)
	_panel(t, 15.9, 19.4, 3.25, 3.9, 0.02, DARK_GREEN)
	_sign(t, Vector3(17.65, 3.57, 0.02), "ТАБАК", 2.6, 0.45, WHITE)
	_cross(t, Vector3(20.3, 3.60, 0.05), 0.69)
	_box(t, Vector3(14.21, 3.69, 0.12), Vector3(2.45, 0.60, 0.24), TRIM, VERTICAL_SLATS)
	_sign(t, Vector3(14.21, 3.69, 0.25), "DUDNIK", 2.0, 0.42, WHITE)
	var a_to_h := (pts[7] - pts[0])
	var p1 := pts[0] + a_to_h * (ARCH_FROM_A / len)
	var p2 := (pts[3] + pts[4]) * 0.5
	_arch(p1, p2, a_to_h.normalized())


## Road side FG, the H-end, the back end DE: the MICRONET panel and the rear of the pavilion.
func _road_and_back(sides: Array[Transform3D], lengths: PackedFloat32Array) -> void:
	_micronet(sides[6], 0.6, lengths[6] - 0.9)   # G-H end, runs to the corner H (right edge of p04_2)
	_micronet(sides[4], 0.10)   # E-F flank, left of the back portal seen from the south-west (p05_1)
	_micronet(sides[3], lengths[3] - 1.52, 1.42)


## MICRONET board: blue title band with white letters, 4 x 3 colour squares below (cyan, blue, orange).
func _micronet(face: Transform3D, x0: float, width := 3.3) -> void:
	_panel(face, x0, x0 + width, 2.45, 3.15, 0.045, BLUE)
	_sign(face, Vector3(x0 + width * 0.5, 2.8, 0.045), "MICRONET", width * 0.88, 0.42, WHITE)
	var squares := [Color("00a6c3"), Color("233b87"), Color("dd692f"), Color("00a6c3")]
	for r in 3:
		for c in 4:
			var x := x0 + c * width * 0.25
			var y := 0.9 + r * 0.5
			_panel(face, x, x + width * 0.218, y, y + 0.42, 0.045, squares[(c + r) % 4])


func _arch(p1: Vector2, p2: Vector2, lat: Vector2) -> void:
	var axis := (p2 - p1).normalized()
	var front := p1 - axis * 0.12
	var back := p2 + axis * 0.12
	var length := front.distance_to(back)
	var profile := PackedVector2Array([Vector2(-HALF_ARCH, 0), Vector2(HALF_ARCH, 0), Vector2(HALF_ARCH, SPRING)])
	for i in range(1, 9):
		var ang := PI * i / 8.0
		profile.append(Vector2(HALF_ARCH * cos(ang), SPRING + HALF_ARCH * sin(ang)))
	for i in profile.size():
		var p := profile[i]
		var q := profile[(i + 1) % profile.size()]
		var n2 := Vector2(q.y - p.y, p.x - q.x).normalized()
		if n2.dot((p + q) * 0.5 - Vector2(0, 2.8)) < 0.0:
			n2 = -n2
		var n := Vector3(lat.x * n2.x, n2.y, lat.y * n2.x)
		var top := (p.y + q.y) * 0.5 > SPRING + 0.9
		var color := ROOF_SNOW if top else TRIM
		var kind := SNOW if top else METAL
		var a0 := _point(front + lat * p.x, p.y)
		var a1 := _point(front + lat * q.x, q.y)
		var b1 := _point(back + lat * q.x, q.y)
		var b0 := _point(back + lat * p.x, p.y)
		_surface(skin, a0, a1, b1, b0, n, color, kind, Vector2(p.distance_to(q), length))
	var lat3 := Vector3(lat.x, 0, lat.y)
	var axis3 := Vector3(axis.x, 0, axis.y)
	# Front portal: closed door between two glazed strips, arch sign above.
	var t_front := Transform3D(Basis(lat3, Vector3.UP, -axis3), _point(front, 0.0))
	_face_poly(t_front, profile, TRIM, PLAIN, true)
	for side: float in [-1.0, 1.0]:
		var x := side * 0.93
		_curtain(t_front, x - 0.35, x + 0.35, 0.03, 0.7,
			[[0.52, 2.15, ROUND_GLASS], [2.15, 3.06, ROUND_GLASS], [3.06, 4.41, ROUND_GLASS]], BLACK)
	_curtain(t_front, -0.55, 0.55, 0.036, 0.55,
		[[2.22, 3.06, ROUND_GLASS], [3.06, 4.41, ROUND_GLASS]], BLACK)
	_door(t_front, 0.0, 0.0, 0.05, 1.06, 2.14, BLACK)
	_sign(t_front, Vector3(0.0, 4.85, 0.0), "KAZANOVA", 2.0, 0.4, WHITE, Color("141414"))
	# Back portal on the DE side: closed door under a green cross.
	var t_back := Transform3D(Basis(lat3, Vector3.UP, axis3), _point(back, 0.0))
	_face_poly(t_back, profile, TRIM, PLAIN, true)
	_panel(t_back, -1.33, 1.33, 3.72, 4.56, 0.042, BLUE)
	_panel(t_back, -1.33, 1.33, 3.71, 3.87, 0.048, WHITE)
	for side: float in [-1.0, 1.0]:
		var x := side * 1.04
		_panel(t_back, x - 0.33, x + 0.33, 0.50, 2.01, 0.043, DARK_GREEN, VERTICAL_SLATS)
		_panel(t_back, x - 0.33, x + 0.33, 2.05, 3.53, 0.044, Color("42635e"), TINTED_GLASS)
	_door(t_back, 0.0, 0.0, 0.03, 1.4, 2.1, BLACK)
	_cross(t_back, Vector3(0.0, 3.2, 0.04), 0.85)


## A convex or concave flat polygon in the local x-y plane of t, facing +z of t.
func _face_poly(t: Transform3D, pts: PackedVector2Array, color: Color, kind: int, collide: bool) -> void:
	var n := t.basis.z
	var tris := Geometry2D.triangulate_polygon(pts)
	for j in range(0, tris.size(), 3):
		var a := t * Vector3(pts[tris[j]].x, pts[tris[j]].y, 0.0)
		var q := t * Vector3(pts[tris[j + 1]].x, pts[tris[j + 1]].y, 0.0)
		var r := t * Vector3(pts[tris[j + 2]].x, pts[tris[j + 2]].y, 0.0)
		if (q - a).cross(r - a).dot(n) > 0.0:
			var swap := q
			q = r
			r = swap
		skin.st.set_color(color)
		skin.st.set_normal(n)
		skin.st.set_uv2(Vector2(kind, 0))
		for v in [a, q, r]:
			skin.st.set_uv(Vector2(v.x + v.z, v.y))
			skin.st.add_vertex(v)
		skin.count += 1
		if collide:
			walk.tri(a, q, r, n, WHITE)


## Two bars of bright green with no lamp.
func _cross(t: Transform3D, at: Vector3, size: float) -> void:
	_box(t, at, Vector3(size, size * 0.26, 0.04), GREEN)
	_box(t, at, Vector3(size * 0.26, size, 0.04), GREEN)


func _commit() -> void:
	var reserve := 6.0
	for b in [skin, trim]:
		if b.count == 0:
			continue
		var mesh: ArrayMesh = b.commit()
		mesh.surface_set_material(0, material)
		var instance := world._add_mesh(mesh, "Shell" if b == skin else "Fixtures", b == skin, root)
		if b == trim:
			instance.visibility_range_end = 125.0
		var bounds := mesh.get_aabb()
		var extent := bounds.position.abs().max(bounds.end.abs())
		reserve = maxf(reserve, bounds.end.y + 0.12 * (extent.x + extent.z) + 0.5)
	root.set_meta("sink", reserve)
	if walk.count > 0:
		world._add_collider(root, walk.commit().get_faces(), Game.LAYER_WORLD | Game.LAYER_NAV, "Walkable")
	if high.count > 0:
		world._add_collider(root, high.commit().get_faces(), Game.LAYER_WORLD, "RoofAndOverhangs")
