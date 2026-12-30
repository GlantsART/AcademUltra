extends "res://scripts/akadem/stop_tsvetnoy.gd"
## The shops, garages and timber house northwest of the Tsvetnoy stop.

const PAVILION := "w573752989"
const BOOKS := "w984928762"
const ANNEX := "w52018795"
const GARAGES := "w52018794"
const HOUSE := "w52018796"
const SITE_NAMES := {
	PAVILION: "Zhemchuzhnaya34", BOOKS: "BookKiosk", ANNEX: "ShutterAnnex",
	GARAGES: "TurquoiseGarages", HOUSE: "Tashkent",
}
const BOOKS_SHIFT := Vector2(2.368, -1.776) # 1.35 m behind the kiosk to the next garage.
const ARCH_STOP := Vector2(-552.5, 83.88)
const TREE_CUTS := [Vector2(-533.01, 106.99), Vector2(-526.76, 105.97), Vector2(-556.4, 88.99)]
const PAINT := Color("eeede8")
const GREEN_TRIM := Color("218654")
const RED_WOOD := Color("964124")
const GREEN_ROOF := Color("316b53")
const ROOF_EDGE := Color("234b3e")
const DARK_GLASS := Color("332f2a")
const ORANGE_TRIM := Color("b8742f")


static func prepare(map: AkademWorld) -> void:
	var outlines: Array[PackedVector2Array] = []
	for record: Dictionary in map.data.buildings:
		if not SITE_NAMES.has(record.get("osm")):
			continue
		record["zhemchuzhnaya_34"] = true
		outlines.append(AkademWorld._pts(record.v))
		if record.osm == BOOKS:
			for i in record.v.size():
				var p: Array = record.v[i]
				record.v[i] = [p[0] + BOOKS_SHIFT.x, p[1] + BOOKS_SHIFT.y]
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
	_remove_props(map.data.props.get("street_lamp", []), [Vector2(-569.44, 73.15)])
	for at: Vector2 in TREE_CUTS:
		map._clear.append(Vector3(at.x, at.y, 1.2))


static func cuts_tree(at: Vector2) -> bool:
	for centre: Vector2 in TREE_CUTS:
		if at.distance_squared_to(centre) < 1.44:
			return true
	return false


func build_site(map: AkademWorld, shared_finish: ShaderMaterial) -> void:
	world = map
	material = shared_finish
	var has_site := false
	for record: Dictionary in map.data.buildings:
		if not record.get("zhemchuzhnaya_34", false):
			continue
		has_site = true
		var ring := AkademWorld._pts(record.v)
		_begin(SITE_NAMES[record.osm], ring[0], 0.0, world)
		for i in ring.size():
			ring[i] -= Vector2(root.position.x, root.position.z)
		match String(record.osm):
			PAVILION: _pavilion(ring)
			BOOKS: _book_kiosk(ring)
			ANNEX: _shutters(ring)
			GARAGES: _garages(ring)
			HOUSE: _timber_house(ring)
		_finish_site_piece()
	if has_site:
		_orange_kiosk()
		_street_objects()
		_book_stop()


func _finish_site_piece() -> void:
	_log_piece()
	_finish_building()


func _log_piece() -> void:
	print("ZHEMCHUZNAYA ", root.name, " triangles=", skin.count + details.count,
		" meshes=", int(skin.count > 0) + int(details.count > 0))


## A facade frame starts at its left corner; local z is out of the wall.
static func _front(left: Vector2, right: Vector2) -> Transform3D:
	var x := _p((right - left).normalized())
	return Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), _p(left))


func _patch(t: Transform3D, x0: float, x1: float, y0: float, y1: float, color: Color,
		kind := SOLID, offset := 0.014) -> void:
	_panel(skin, t, Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, offset),
		Vector2(x1 - x0, y1 - y0), color, kind)


func _opening(t: Transform3D, x: float, y: float, w: float, h: float,
		frame: Color, glass: Color, door := false) -> void:
	_patch(t, x, x + w, y, y + h, frame)
	var sill := 0.26 if door else 0.065
	_patch(t, x + 0.065, x + w - 0.065, y + sill, y + h - 0.065, glass, GLASS, 0.024)
	if door:
		_patch(t, x + w - 0.15, x + w - 0.11, y + 0.84, y + 1.13, frame, SOLID, 0.034)
	else:
		_patch(t, x + w * 0.37, x + w * 0.37 + 0.046, y + sill, y + h - 0.06, frame, SOLID, 0.034)


func _letters(t: Transform3D, at: Vector3, text: String, size: Vector2, color: Color, far := 65.0) -> void:
	var label := world._sign_label(text, size.y, size.x, color, 1, 0.0015)
	label.transform = t * Transform3D(Basis.IDENTITY, at)
	label.visibility_range_end = far
	root.add_child(label)


func _plain_walls(ring: PackedVector2Array, top: float, color: Color, kind: int,
		bottom := 0.0) -> void:
	for i in ring.size():
		_wall(ring[i], ring[(i + 1) % ring.size()], bottom, top, color, kind, skin, walls)


func _pavilion(ring: PackedVector2Array) -> void:
	var front := _front(ring[3], ring[2])
	var length := ring[3].distance_to(ring[2])
	# Recess the doorway, including the collision, rather than painting a hole on the wall.
	for i: int in [0, 1, 3]:
		_wall(ring[i], ring[(i + 1) % ring.size()], 0, 2.87, PAINT if i == 1 else Color("d8d6cf"),
			SOLID, skin, walls)
	var entry := _rect(11.94, -0.26, 12.98, 0.0)
	var stops := [Vector2(length, 0), entry[2], entry[1], entry[0], entry[3], Vector2.ZERO]
	for i in stops.size() - 1:
		var a: Vector3 = front * _p(stops[i])
		var b: Vector3 = front * _p(stops[i + 1])
		_wall(Vector2(a.x, a.z), Vector2(b.x, b.z), 0, 2.87,
			PAINT if i == 0 or i == 4 else DARK_GLASS, SOLID, skin, walls)
	_cap(ring, 2.89, ICE, SNOW, true)
	_footprint(ring, 2.89)
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		_box(skin, Vector3(0, 2.77, 0.012), Vector3(a.distance_to(b) + 0.23, 0.25, 0.27),
			GREEN_TRIM, _edge(a, b))
	for x: float in [0.0, 4.12, 5.57, 6.95, 8.37, 9.8, 11.31, 11.84, 13.00]:
		_box(skin, Vector3(x + 0.055, 1.34, 0.02), Vector3(0.11, 2.64, 0.065), PAINT, front)
	_patch(front, 0.12, 11.93, 0.04, 0.55, Color("564943"))
	_patch(front, 0.35, 1.81, 0.22, 0.46, Color("d66a63"), SOLID, 0.023)
	_patch(front, 0.37, 2.61, 0.58, 2.56, Color("cfc6a8"), SHEET)
	for bay: Vector2 in [Vector2(4.25, 5.50), Vector2(5.66, 6.88), Vector2(7.03, 8.31),
			Vector2(8.48, 9.74), Vector2(9.92, 11.24), Vector2(11.44, 11.78)]:
		_patch(front, bay.x, bay.y, 0.57, 2.55, DARK_GLASS, GLASS)
		_patch(front, bay.x + 0.04, bay.x + 0.10, 0.61, 2.50, Color("51473a"), SOLID, 0.020)
	_patch(front, 4.31, 5.45, 0.66, 2.50, Color("275c4c"), SOLID, 0.029)
	_patch(front, 5.70, 6.82, 0.67, 2.48, Color("cfdfc9"), SOLID, 0.029)
	for y: float in [0.83, 1.06, 1.37, 1.66, 1.91, 2.13, 2.29]:
		_patch(front, 4.40, 5.20, y, y + 0.054, Color("d5dbc0"), SOLID, 0.036)
	for y: float in [0.83, 1.03, 1.84, 2.07]:
		_patch(front, 5.83, 6.65, y, y + 0.08, Color("568071"), SOLID, 0.036)
	_patch(front, 10.08, 10.49, 1.37, 1.81, PAINT, SOLID, 0.029)
	_patch(front, 10.12, 10.45, 1.42, 1.76, GREEN_TRIM, SOLID, 0.036)
	for y: float in [0.16, 0.50]:
		for span: Vector2 in [Vector2(0.10, 2.67), Vector2(4.0, 11.90), Vector2(12.99, length)]:
			_box(skin, Vector3((span.x + span.y) * 0.5, y, 0.075),
				Vector3(span.y - span.x, 0.095, 0.13), GREEN_TRIM, front)
	_box(skin, Vector3(12.46, 2.51, -0.008), Vector3(1.04, 0.29, 0.09), PAINT, front)
	_patch(front, 12.0, 12.92, 2.40, 2.59, DARK_GLASS, GLASS, 0.043)
	_box(skin, Vector3(0, 1.09, 0.28), Vector3(0.058, 2.17, 0.55), Color("8a8350"),
		front * Transform3D(Basis(Vector3.UP, -0.29), Vector3(12.96, 0, -0.12)))
	_box(details, Vector3(13.12, 0.80, 0.17), Vector3(0.062, 1.54, 0.062), PAINT, front)
	_box(details, Vector3(13.12, 1.33, 0.186), Vector3(0.18, 0.23, 0.12), PAINT, front)
	_panel(details, front, Vector3(13.12, 1.375, 0.252), Vector2(0.12, 0.07), Color("85827a"), SOLID)
	_box(skin, Vector3(11.86, 0.02, 0.61), Vector3(2.92, 0.055, 1.22), Color("ad685a"), front)
	_pavilion_boards(front, ring)
	_repair_booth(front)
	_rod(details, front * Vector3(-0.10, 0, 0.13), front * Vector3(-0.10, 3.85, 0.13),
		0.085, Color("32934f"))
	for y: float in [3.02, 3.62]:
		_box(details, Vector3(-0.1, y, 0.15), Vector3(0.34, 0.33, 0.055), PAINT, front)


func _pavilion_boards(front: Transform3D, ring: PackedVector2Array) -> void:
	var boards := [Vector3(2.75, 3.28, 5.50), Vector3(8.45, 3.39, 5.90), Vector3(12.42, 3.30, 1.94)]
	var colors := [Color("f3f1e7"), Color("60402c"), Color("242421")]
	for i in boards.size():
		var b: Vector3 = boards[i]
		var h := [0.75, 1.07, 0.86][i] as float
		_box(skin, Vector3(b.x, b.y, 0.015), Vector3(b.z, h, 0.11), colors[i], front)
	_patch(front, 0.73, 2.10, 3.30, 3.52, Color("e6bd53"), SOLID, 0.074)
	_patch(front, 5.53, 11.37, 2.88, 3.90, colors[1], WOOD, 0.074)
	_letters(front, Vector3(8.45, 3.42, 0.086), "Халапеньо", Vector2(5.25, 0.99), Color("f6e7c8"), 140)
	_letters(front, Vector3(12.42, 3.47, 0.084), "ШАШЛЫК", Vector2(1.78, 0.33), PAINT, 120)
	_letters(front, Vector3(12.42, 3.20, 0.084), "ШАУРМА", Vector2(1.78, 0.34), Color("f2c230"), 120)
	_letters(front, Vector3(10.40, 2.76, 0.155), "ул. Жемчужная, 34", Vector2(1.85, 0.19), PAINT)
	# Sagging white screen above the blank end, with a continuous corrugated face.
	var t := _front(ring[2], ring[1])
	var span := ring[2].distance_to(ring[1]) + 0.85
	_box(skin, Vector3(span * 0.5, 2.88, -0.07), Vector3(span, 0.085, 0.10), PAINT, t)
	_box(skin, Vector3(span - 0.02, 3.28, -0.07), Vector3(0.075, 0.79, 0.10), PAINT, t)
	for i in 8:
		var a := i / 8.0
		var b := (i + 1) / 8.0
		var q := t * Vector3(a * span, 2.85, -0.07)
		var r := t * Vector3(b * span, 2.85, -0.07)
		var upper_q := q + Vector3.UP * (0.79 - 0.24 * sin(a * PI))
		var upper_r := r + Vector3.UP * (0.79 - 0.24 * sin(b * PI))
		for direction: float in [-1.0, 1.0]:
			_quad(skin, q, r, upper_r, upper_q, t.basis.z * direction, PAINT, SHEET,
				Vector2(span / 8, 0.74))


func _repair_booth(front: Transform3D) -> void:
	var booth := _rect(2.69, -0.025, 4.00, 1.19)
	var ring := PackedVector2Array()
	for p in booth:
		var q := front * _p(p)
		ring.append(Vector2(q.x, q.z))
	_plain_walls(ring, 2.23, Color("c9cac4"), SOLID)
	_footprint(ring, 2.44)
	var t := _front(ring[3], ring[2])
	_opening(t, 0.18, 0.035, 0.88, 1.97, PAINT, Color("77766a"), true)
	var side := _front(ring[2], ring[1])
	var repair := ["РЕМОНТ", "СМАРТФОНОВ", "И НОУТБУКОВ"]
	for i in repair.size():
		_letters(side, Vector3(0.60, 1.98 - i * 0.17, 0.025), repair[i],
			Vector2(1.11, 0.23), Color("383932"))
	_patch(side, 0.14, 1.04, 0.15, 1.39, Color("736c62"))
	var top := front * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(3.345, 0, 0.56))
	_barrel(top, 0.68, 0.70, 2.22, 0.24, 6, Color("b7bab7"), true)
	for end: float in [-1.0, 1.0]:
		var c := top * Vector3(end * 0.68, 2.22, 0)
		for i in 6:
			var a := _arc_point(i, 6, 0.70, 2.22, 0.24)
			var b := _arc_point(i + 1, 6, 0.70, 2.22, 0.24)
			skin.st.set_uv(Vector2.ZERO)
			skin.tri(c, top * Vector3(end * 0.68, a.y, a.x), top * Vector3(end * 0.68, b.y, b.x),
				top.basis.x * end, _color(Color("b7bab7"), SOLID))


func _book_kiosk(ring: PackedVector2Array) -> void:
	_prism(ring, 3.31, [SHEET, SHEET, SHEET, SHEET], Color("e2dfd6"))
	var t := _front(ring[1], ring[0])
	var length := ring[1].distance_to(ring[0])
	_patch(t, 0.06, 1.98, 0.13, 2.48, Color("e0ddd3"), SHEET)
	_patch(t, 1.99, 2.80, 0.10, 2.49, Color("959890"))
	_patch(t, 2.16, 2.54, 1.52, 1.73, PAINT, SOLID, 0.025)
	_patch(t, 2.82, 4.67, 0.13, 2.48, Color("e0ddd3"), SHEET)
	_patch(t, 4.69, length - 0.02, 0.06, 2.49, Color("265a90"), SHEET)
	var end := _front(ring[0], ring[3])
	_patch(end, 0, 1.57, 0.07, 3.03, Color("2c5985"), SHEET)
	var left := _front(ring[2], ring[1])
	_patch(left, 0, 0.10, 0.02, 2.75, Color("975147"))
	# A tilted canopy: the low lip projects in front of the shallow door.
	_slab(t * Vector3(-0.15, 3.35, -0.04), t * Vector3(length + 0.15, 3.35, -0.04),
		t * Vector3(length + 0.15, 2.55, 0.61), t * Vector3(-0.15, 2.55, 0.61),
		Color("f3efe6"), SOLID, 0.075, true, Color("b8b5ac"), true)
	_box(skin, Vector3(length * 0.5, 3.345, 0.012), Vector3(length + 0.28, 0.05, 0.10),
		Color("ad5b4c"), t)
	var sign := t * Transform3D(Basis(Vector3.RIGHT, -atan2(0.65, 0.80)), Vector3(0, 2.99, 0.2525))
	_letters(sign, Vector3(2.37, 0, 0.011), "Книги", Vector2(2.65, 0.68), Color("843327"), 110)
	for span: Vector2 in [Vector2(0.10, 1.83), Vector2(2.96, length - 0.08)]:
		_rod(details, t * Vector3(span.x, 0.87, 0.29), t * Vector3(span.y, 0.87, 0.29), 0.034, STEEL)
		for x: float in [span.x, span.y]:
			_rod(details, t * Vector3(x, 0.01, 0.29), t * Vector3(x, 0.87, 0.29), 0.035, STEEL)
	_box(details, Vector3(4.25, 0.44, 0.43), Vector3(1.74, 0.070, 0.35), Color("735649"), t)
	for x: float in [3.53, 4.97]:
		_box(details, Vector3(x, 0.20, 0.42), Vector3(0.054, 0.40, 0.27), DARK, t)


func _shutters(ring: PackedVector2Array) -> void:
	_prism(ring, 2.65, [SOLID, SOLID, SOLID, SOLID], Color("e5e2d9"))
	var t := _front(ring[0], ring[3])
	for x: float in [0.68, 2.09]:
		_patch(t, x - 0.05, x + 1.25, 0.17, 2.16, Color("a7a69e"))
		var shutter := t * Transform3D(Basis(Vector3.BACK, PI * 0.5),
			Vector3(x + 0.60, 1.17, 0.024))
		_panel(skin, shutter, Vector3.ZERO, Vector2(1.83, 1.2), Color("d0cfc6"), SHEET)
	_patch(t, 5.9, 7.05, 0.16, 2.41, PAINT)
	_patch(t, 6.92, 6.98, 0.25, 2.31, Color("aaa79d"), SOLID, 0.023)
	_box(skin, Vector3(3.68, 2.39, 0.026), Vector3(7.37, 0.34, 0.10), ORANGE_TRIM, t)
	_box(skin, Vector3(3.70, 2.61, 0.054), Vector3(7.53, 0.13, 0.45), Color("b69a76"), t)


func _garages(ring: PackedVector2Array) -> void:
	_prism(ring, 2.71, [SHEET, SHEET, SHEET, SOLID], Color("d4ccbd"), true, 0.07)
	var t := _front(ring[0], ring[3])
	var length := ring[0].distance_to(ring[3])
	const FRIEZE_BOTTOM := 1.99
	_patch(t, 0.01, length - 0.01, FRIEZE_BOTTOM, 2.48, ORANGE_TRIM, WOOD)
	_patch(t, 0.01, length - 0.01, 2.52, 2.63, Color("705b4b"))
	for i in 12:
		var x := (i + 0.5) * length / 12.0
		_patch(t, x - 0.055, x + 0.055, 0.06, FRIEZE_BOTTOM, Color("775e48"))
	var left := length - 17.4
	var right := length - 15.1
	_patch(t, left, right, 0.055, 1.98, Color("4a5651"), SOLID, 0.024)
	for span: Vector2 in [Vector2(left + 0.055, left + 1.13), Vector2(left + 1.17, right - 0.055)]:
		_patch(t, span.x, span.y, 0.09, 1.93, Color("8cc9b6"), SOLID, 0.033)
	_patch(t, left + 1.05, left + 1.25, 0.88, 1.00, DARK, SOLID, 0.040)


func _timber_house(ring: PackedVector2Array) -> void:
	# v4 is a 4.6 cm kink in the wall. The two roof faces span the four major corners.
	var main := PackedVector2Array([ring[0], ring[1], ring[2], ring[3]])
	_timber_walls(main, 3.2)
	_gabled_roof(main, 3.2, 6.4, 0.32)
	var flank := _front(main[0], main[3])
	var len := main[0].distance_to(main[3])
	for u: float in [1.25, 7.65, 10.20, 12.8, 15.3]:
		_opening(flank, len - u - 0.50, 0.92, 1.0, 1.25, PAINT, DARK_GLASS)
	var rear := _front(main[1], main[0])
	for u: float in [2.55, 6.85]:
		_opening(rear, u, 0.98, 1.02, 1.14, PAINT, DARK_GLASS)
	var far_side := _front(main[2], main[1])
	for u: float in [2.0, 5.86, 9.72, 13.58]:
		_opening(far_side, u, 0.98, 1.10, 1.16, PAINT, DARK_GLASS)
	_vestibule(flank, len - 5.35, 1.70, 1.22, true)

	var along := (main[2] - main[3]).normalized()
	var out := Vector2(-along.y, along.x)
	var o := main[3]
	var annex := PackedVector2Array([o, o + along * 8, o + along * 8 + out * 6, o + out * 6])
	_lean_to(annex, out, along)
	var near := _front(annex[0], annex[3])
	_white_door(near, 0.45, 0.045, 0.94)
	_opening(near, 1.85, 1.01, 0.84, 1.04, PAINT, DARK_GLASS)
	var outer := _front(annex[3], annex[2])
	for u: float in [2.0, 5.45]:
		_opening(outer, u, 0.97, 1.12, 1.10, PAINT, DARK_GLASS)
	_vestibule(near, 4.8, 2.40, 2.3, false)


func _timber_walls(ring: PackedVector2Array, top: float) -> void:
	_plain_walls(ring, top, RED_WOOD, WOOD)
	_footprint(ring, top)


func _white_door(t: Transform3D, x: float, bottom: float, width: float) -> void:
	_patch(t, x, x + width, bottom, bottom + 2.06, Color("bab6a8"))
	_patch(t, x + 0.057, x + width - 0.057, bottom + 0.045, bottom + 2.00, PAINT, SOLID, 0.025)
	_patch(t, x + 0.18, x + width - 0.18, bottom + 1.15, bottom + 1.87, DARK_GLASS, GLASS, 0.037)
	_patch(t, x + width - 0.18, x + width - 0.09, bottom + 0.96, bottom + 1.02, DARK, SOLID, 0.037)


func _vestibule(t: Transform3D, x: float, width: float, depth: float, named: bool) -> void:
	var ring := PackedVector2Array()
	for p in _rect(x - width * 0.5, -0.035, x + width * 0.5, depth):
		var v := t * _p(p)
		ring.append(Vector2(v.x, v.z))
	var face := _front(ring[3], ring[2])
	if named:
		_timber_walls(ring, 2.57)
		_white_door(face, width * 0.5 - 0.48, 0.12, 0.96)
	else:
		_open_vestibule(ring, face, width)
	_gabled_roof(ring, 2.57, 3.32, 0.16)
	_box(skin, Vector3(width * 0.5, 0.06, 0.105), Vector3(1.09, 0.12, 0.22), Color("8b776a"), face)
	_box(roofs, Vector3(width * 0.5, 0.06, 0.105), Vector3(1.09, 0.12, 0.22), Color.WHITE, face)
	if named:
		_letters(face, Vector3(width * 0.5, 2.41, 0.026), "Ташкент", Vector2(1.59, 0.47), Color("fff3d6"))
	else:
		_box(details, Vector3(width * 0.5, 2.71, 0.049), Vector3(0.36, 0.12, 0.10), PAINT, face)


func _open_vestibule(ring: PackedVector2Array, face: Transform3D, width: float) -> void:
	const WALL_TOP := 2.57
	const DOOR_TOP := 2.20
	var left := width * 0.5 - 0.48
	var right := width * 0.5 + 0.48
	for i: int in [0, 1, 3]:
		_wall(ring[i], ring[(i + 1) % ring.size()], 0, WALL_TOP, RED_WOOD, WOOD, skin, walls)
	# Keep the original solid footprint; the recess and leaf are part of the facade.
	_wall(ring[2], ring[3], 0, WALL_TOP, Color.WHITE, SOLID, walls)
	_footprint(ring, WALL_TOP)
	_patch(face, 0.0, left, 0, WALL_TOP, RED_WOOD, WOOD, 0.0)
	_patch(face, right, width, 0, WALL_TOP, RED_WOOD, WOOD, 0.0)
	_patch(face, left, right, DOOR_TOP, WALL_TOP, RED_WOOD, WOOD, 0.0)
	_patch(face, left, right, 0, DOOR_TOP, Color("252522"), SOLID, -0.21)
	for jamb: float in [left + 0.024, right - 0.024]:
		_box(skin, Vector3(jamb, DOOR_TOP * 0.5, -0.093), Vector3(0.048, DOOR_TOP, 0.23),
			Color("dfd8c8"), face)
	_box(skin, Vector3(width * 0.5, DOOR_TOP - 0.024, -0.093), Vector3(0.864, 0.048, 0.23),
		Color("dfd8c8"), face)
	var leaf := face * Transform3D(Basis(Vector3.UP, 0.38), Vector3(right - 0.145, 1.14, -0.077))
	_box(skin, Vector3.ZERO, Vector3(0.18, 2.01, 0.12), Color("80746a"), leaf)
	_box(details, Vector3(-0.05, 0, 0.103), Vector3(0.033, 0.46, 0.033), PAINT, leaf)
	for y: float in [-0.20, 0.20]:
		_box(details, Vector3(-0.05, y, 0.077), Vector3(0.033, 0.033, 0.04), PAINT, leaf)


func _gabled_roof(ring: PackedVector2Array, top: float, ridge: float, over: float) -> void:
	var rear := (ring[0] + ring[1]) * 0.5
	var front := (ring[2] + ring[3]) * 0.5
	var along := (front - rear).normalized() * over
	for ends: Array in [[ring[0], ring[1], rear], [ring[2], ring[3], front]]:
		_gable_end(ends[0], ends[1], ends[2], top, ridge - 0.065)
	for side: Array in [[ring[0], ring[3]], [ring[1], ring[2]]]:
		var a: Vector2 = side[0]
		var b: Vector2 = side[1]
		var slope := (ridge - top) / rear.distance_to(a)
		var eave_y := top - slope * over + 0.09
		_green_pitch(_p(rear - along, ridge), _p(front + along, ridge),
			_p(b + (b - front).normalized() * over + along, eave_y),
			_p(a + (a - rear).normalized() * over - along, eave_y))


func _gable_end(a: Vector2, b: Vector2, peak: Vector2, wall_top: float, peak_y: float) -> void:
	_wood_triangle(_p(a, wall_top), _p(b, wall_top), _p(peak, peak_y),
		_out(a, b), Color("713523"))


func _wood_triangle(a: Vector3, b: Vector3, c: Vector3, n: Vector3, color: Color) -> void:
	var along := (b - a).normalized()
	skin.st.set_color(_color(color, WOOD))
	skin.st.set_normal(n)
	for p: Vector3 in [a, b, c]:
		skin.st.set_uv(Vector2((p - a).dot(along), p.y))
		skin.st.add_vertex(p)
	skin.count += 1


func _lean_to(ring: PackedVector2Array, out: Vector2, along: Vector2) -> void:
	const HIGH := 3.98
	const LOW := 2.93
	const THICK := 0.08
	const OVERHANG := 0.30
	var depth := ring[1].distance_to(ring[2])
	var wall_top := lerpf(HIGH, LOW, depth / (depth + OVERHANG)) - THICK
	_timber_walls(ring, wall_top)
	# Return the high wall to the gable line instead of leaving the sheet open behind it.
	_wall(ring[0], ring[1], wall_top, HIGH - THICK, RED_WOOD, WOOD, skin)
	_wood_triangle(_p(ring[1], wall_top), _p(ring[2], wall_top), _p(ring[1], HIGH - THICK),
		_out(ring[1], ring[2]), RED_WOOD)
	_wood_triangle(_p(ring[3], wall_top), _p(ring[0], wall_top), _p(ring[0], HIGH - THICK),
		_out(ring[3], ring[0]), RED_WOOD)
	_green_pitch(_p(ring[0], HIGH),
		_p(ring[1] + along * 0.27, HIGH),
		_p(ring[2] + along * 0.27 + out * OVERHANG, LOW),
		_p(ring[3] - along * 0.27 + out * OVERHANG, LOW), THICK, true)


func _green_pitch(a: Vector3, b: Vector3, c: Vector3, d: Vector3, thick := 0.08, close_high := false) -> void:
	_slab(a, b, c, d, GREEN_ROOF, SHEET, thick, true, ROOF_EDGE, close_high)
	var n := _up_normal(a, b, d)
	var lift := n * 0.012
	for strip: Vector2 in [Vector2(0.0, 0.052), Vector2(0.92, 1.0)]:
		_quad(skin, a.lerp(d, strip.x) + lift, b.lerp(c, strip.x) + lift,
			b.lerp(c, strip.y) + lift, a.lerp(d, strip.y) + lift, n, ICE, SNOW, Vector2.ONE)


static func _up_normal(a: Vector3, b: Vector3, d: Vector3) -> Vector3:
	var n := (b - a).cross(d - a).normalized()
	return n if n.y >= 0.0 else -n


## A low roof panel, with an underside, three exposed edges and a world-only collider.
func _slab(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, kind: int, thick: float,
		collide := true, trim := ROOF_EDGE, ridge_edge := false) -> void:
	var n := _up_normal(a, b, d)
	var drop := Vector3.UP * thick
	var uv := Vector2(a.distance_to(b), a.distance_to(d))
	_quad(skin, a, b, c, d, n, color, kind, uv)
	_quad(skin, a - drop, b - drop, c - drop, d - drop, -n, trim, SOLID, uv)
	var corners := [a, b, c, d]
	var centre := (a + b + c + d) * 0.25
	for i in range(0 if ridge_edge else 1, 4):
		var p: Vector3 = corners[i]
		var q: Vector3 = corners[(i + 1) % 4]
		var outward := (p + q) * 0.5 - centre
		outward.y = 0.0
		_quad(skin, p, q, q - drop, p - drop, outward.normalized(), trim, SOLID, Vector2.ONE)
	if collide:
		roofs.quad(a, b, c, d, n, Color.WHITE)


func _orange_kiosk() -> void:
	# Keep walking gaps on both sides, between the vestibule and the shops at 32A.
	_begin("OrangeKiosk", Vector2(-531.07, 109.94), 0, world)
	var right := Vector2(0.573, 0.819).normalized() * 3.4
	var inward := Vector2(0.819, -0.573).normalized() * 2.3
	var ring := PackedVector2Array([right, Vector2.ZERO, inward, right + inward])
	const EAVE := 3.06
	const RIDGE := 3.24
	const THICK := 0.04
	const LAP := 0.008
	const WALL_TOP := EAVE - THICK + LAP
	_plain_walls(ring, WALL_TOP, Color("cd914e"), WOOD, 0.075)
	for i in ring.size():
		_wall(ring[i], ring[(i + 1) % ring.size()], 0, 0.075, Color("514033"), SOLID, skin, walls)
	_footprint(ring, 3.10)
	var t := _front(Vector2.ZERO, right)
	var brown := Color("543923")
	_opening(t, 0.20, 0.73, 1.22, 1.59, brown, DARK_GLASS)
	_opening(t, 1.65, 0.73, 1.38, 1.59, brown, DARK_GLASS)
	_patch(t, 0.285, 0.66, 0.86, 2.14, Color("bf5729"), SOLID, 0.045)
	for y: float in [0.95, 1.20, 1.48, 1.75]:
		_patch(t, 1.78, 2.95, y, y + 0.045, Color("cbc2a3"), SOLID, 0.045)
		for i in 6:
			var x := 1.82 + i * 0.17
			_patch(t, x, x + 0.11, y + 0.047, y + 0.12, Color("d8d3bf").darkened((i % 3) * 0.12),
				SOLID, 0.046)
	for x: float in [0.82, 2.34]:
		_box(skin, Vector3(x, 2.38, 0.060), Vector3(1.37, 0.12, 0.15), Color("99938a"), t)
	_box(skin, Vector3(1.70, 2.80, 0.046), Vector3(3.51, 0.51, 0.16), Color("e8c27a"), t)
	for x: float in [1.08, 2.3]:
		_rod(details, t * Vector3(x, 2.57, 0.13), t * Vector3(x + 0.07, 3.05, 0.13),
			0.021, Color("ba955c"))
	var end := _front(right, right + inward)
	_opening(end, 0.34, 0.09, 0.80, 2.10, brown, Color("41423a"), true)
	var mid := inward * 0.5
	_gable_end(ring[3], ring[0], mid + right, WALL_TOP, RIDGE - THICK + LAP)
	_gable_end(ring[1], ring[2], mid, WALL_TOP, RIDGE - THICK + LAP)
	# The gables lap into the soffit; the small overhang keeps their faces off the fascia plane.
	var rake := right.normalized() * 0.02
	var eave := inward.normalized() * 0.02
	var a := _p(mid - rake, RIDGE)
	var b := _p(mid + right + rake, RIDGE)
	_slab(a, b, _p(right + rake - eave, EAVE), _p(-rake - eave, EAVE),
		Color("684233"), SHEET, THICK, true, brown)
	_slab(a, b, _p(right + inward + rake + eave, EAVE), _p(inward - rake + eave, EAVE),
		Color("684233"), SHEET, THICK, true, brown)
	_finish_site_piece()


func _street_objects() -> void:
	var a := Vector2(-551.8, 71.6)
	var b := Vector2(-549.6, 70.0)
	_begin("GarageDriveFence", a, 0.0, world.details_root)
	var t := _front(Vector2.ZERO, b - a)
	var length := a.distance_to(b)
	var iron := Color("343735")
	for i in 16:
		var x := length * i / 15.0
		var thick := 0.064 if i == 0 or i == 15 else 0.024
		_box(details, Vector3(x, 0.70, 0), Vector3(thick, 1.4, thick), iron, t)
	for y: float in [0.16, 1.29]:
		_box(details, Vector3(length * 0.5, y, 0), Vector3(length, 0.042, 0.046), iron, t)
	# Decorative fence parallel to the driveway: no new collision across it.
	_log_piece()
	_emit(details, "Fence", false).visibility_range_end = 65.0

	_begin("CutPine", Vector2(-550.0, 70.8), 0, world.details_root)
	var bark := Color("88755e")
	skin.st.set_uv(Vector2.ZERO)
	skin.cyl(Vector3.ZERO, 0.36, 0.22, 3.5, 7, _color(bark, SOLID))
	var t1 := Transform3D(Basis(Vector3.BACK, 0.17), Vector3(0, 3.46, 0))
	skin.cyl(Vector3.ZERO, 0.23, 0.13, 3.33, 7, _color(bark.lightened(0.10), SOLID), true, t1)
	var t2 := Transform3D(Basis(Vector3.BACK, -0.52), Vector3(-0.26, 4.73, 0.025))
	skin.cyl(Vector3.ZERO, 0.15, 0.06, 1.55, 6, _color(bark, SOLID), true, t2)
	var t3 := Transform3D(Basis(Vector3.BACK, 0.61), Vector3(-0.47, 6.18, -0.02))
	skin.cyl(Vector3.ZERO, 0.104, 0.024, 0.72, 6, _color(bark, SOLID), true, t3)
	_trunk_scars()
	_stop_box("Trunk", Vector3(-0.02, 2.22, 0), Vector3(0.57, 4.44, 0.57))
	root.get_node("Trunk").collision_layer = Game.LAYER_WORLD
	_log_piece()
	_emit(skin, "Timber", true)
	_emit(details, "BarkScars", false).visibility_range_end = 65.0


func _trunk_scars() -> void:
	for i in 7:
		var t := Transform3D(Basis(Vector3.UP, i * TAU / 7.0), Vector3.ZERO)
		var a := t * Vector3(0, 0.15 + (i % 3) * 0.43, 0.357 - (i % 3) * 0.018)
		var b := t * Vector3(0, 2.82 - (i % 2) * 0.46, 0.25 + (i % 2) * 0.021)
		_rod(details, a, b, 0.024, Color("695744"))


static func _arc_point(i: int, segments: int, half: float, eave: float, rise: float) -> Vector2:
	var f := 2.0 * i / segments - 1.0
	return Vector2(half * f, eave + rise * (1.0 - f * f))


func _barrel(t: Transform3D, half_width: float, half_depth: float, eave: float, rise: float,
		segments: int, color: Color, collide := false) -> void:
	for i in segments:
		var p := _arc_point(i, segments, half_depth, eave, rise)
		var q := _arc_point(i + 1, segments, half_depth, eave, rise)
		var a := t * Vector3(-half_width, p.y, p.x)
		var b := t * Vector3(half_width, p.y, p.x)
		var c := t * Vector3(half_width, q.y, q.x)
		var d := t * Vector3(-half_width, q.y, q.x)
		_slab(a, b, c, d, color, SHEET, 0.06, collide, color.darkened(0.12), i == 0)


func _book_stop() -> void:
	_begin("BookKioskShelter", ARCH_STOP, 0.64, world.details_root)
	var frame := Color("7b7465")
	var paint := Color("a49d89")
	_stop_wall("Back", Vector3(0, 1.08, -0.83), Vector3(3.48, 2.16, 0.071), paint)
	_stop_wall("Side", Vector3(-1.69, 1.08, -0.15), Vector3(0.073, 2.16, 1.38), paint)
	for x: float in [-1.72, 1.72]:
		for z: float in [-0.83, 0.78]:
			var at := Vector3(x, 1.115, z)
			_box(skin, at, Vector3(0.074, 2.23, 0.074), frame)
			_stop_box("Post", at, Vector3(0.074, 2.23, 0.074))
	for z: float in [-0.84, 0.80]:
		_box(skin, Vector3(0, 2.23, z), Vector3(3.60, 0.071, 0.075), frame)
	_barrel(Transform3D.IDENTITY, 1.8, 0.91, 2.29, 0.30, 6, Color("b2ab97"))
	for x: float in [-1.74, -0.58, 0.58, 1.74]:
		for i in 6:
			var a := _arc_point(i, 6, 0.91, 2.29, 0.30)
			var b := _arc_point(i + 1, 6, 0.91, 2.29, 0.30)
			_rod(skin, Vector3(x, a.y, a.x), Vector3(x, b.y, b.x), 0.037, Color("c6bfae"))
	for x: float in [-0.85, 0, 0.85]:
		_box(skin, Vector3(x, 1.08, -0.785), Vector3(0.045, 2.16, 0.043), frame)
	for y: float in [0.22, 0.81]:
		_box(skin, Vector3(0, y, -0.784), Vector3(3.43, 0.042, 0.042), frame)
	var bench := Vector3(0.11, 0.43, -0.57)
	_box(skin, bench, Vector3(2.62, 0.085, 0.38), Color("70614d"))
	_stop_box("Bench", bench, Vector3(2.62, 0.085, 0.38))
	for x: float in [-0.90, 1.04]:
		_box(skin, Vector3(x, 0.21, -0.57), Vector3(0.07, 0.42, 0.30), frame)
	_stop_box("Roof", Vector3(0, 2.39, 0), Vector3(3.6, 0.21, 1.82))
	_log_piece()
	_emit(skin, "Canopy", true)
	world.breakables.add_stop(root, [] as Array[Node3D])
	root.get_node("Roof").collision_layer &= ~Game.LAYER_NAV
