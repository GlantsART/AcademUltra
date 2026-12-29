extends RefCounted
## Ilyicha 6. Keep the OSM joins and replace the five generic shells with a single-material skin per block.

const FINISH := preload("res://scripts/akadem/mall.gdshader")
const HALL := "w72016474"
const MARKET := "w44691769"
const LINK := "w72016473"
const ROUND := "w72016475"
const BOOKS := "w72016477"
const HEIGHTS := {HALL: 10.4, MARKET: 9.7, LINK: 6.7, ROUND: 7.95, BOOKS: 8.1}
const NAMES := {HALL: "MallHall", MARKET: "MallMarket", LINK: "MallLink", ROUND: "MallRound", BOOKS: "MallBooks"}
const FRONT_ORIGIN := Vector2(-134.52, 85.06)
const AXIS := Vector2(0.606228, 0.795291)
const STREET := Vector2(0.795291, -0.606228)
const ROUND_CENTRE := Vector2(95.1, -23.2)
const FOUNTAIN := Vector2(-19.84, -13.2)
const DECK_Y := 1.55
const DECK_D := 2.82
const COURT_ROOF := 8.25

enum { PLAIN, METAL, STONE, PAVERS, TILE, GLASS, DARK_GLASS, SNOW, SLATS, BLACK_SHEET, ROUND_GLASS, GRID_GLASS, BRICK, WHITE_GRID, SEAM_TILE, FRAMED_GLASS, TINTED_GLASS, VERTICAL_SLATS, WARM_LAMP }

const SILVER := Color("969da3")
const ALUMINIUM := Color("b0b6b6")
const WHITE := Color("e1e1d9")
const CREAM := Color("bcb09a")
const REAR := Color("dbd2bb")
const TILE_BEIGE := Color("a79c84")
const STONE_GREY := Color("495054")
const STONE_BROWN := Color("534941")
const PAVING := Color("96999b")
const BLACK := Color("20272c")
const ROOF_SNOW := Color("edf3fa")
const WINDOW := Color("c2d4db")

var world: AkademWorld
var root: Node3D
var material: ShaderMaterial
var sign_font: FontVariation
var skin: AkademKit.Builder
var trim: AkademKit.Builder
var walk: AkademKit.Builder
var high: AkademKit.Builder


static func prepare(map: AkademWorld) -> void:
	# One spruce stood on the loading apron between the bookstore and the service hut (photo: parking there).
	# A point circle in the world's clear list, so no other tree is touched and nothing slows down.
	map._clear.append(Vector3(-211.01, 66.99, 1.6))
	var outlines: Array[PackedVector2Array] = []
	for record: Dictionary in map.data.buildings:
		var id: String = record.get("osm", "")
		if not HEIGHTS.has(id):
			continue
		var polygon := AkademWorld._pts(record.v)
		if (id == HALL and polygon.size() != 4) or (id == MARKET and polygon.size() != 8):
			push_warning("Mall: OSM outline changed for %s" % id)
			continue
		outlines.append(polygon)
		record.merge({"mall": true, "top": HEIGHTS[id], "roof": "flat", "ws": [], "a": "",
			"c": "#B4B7B9", "c2": "#B4B7B9", "c3": "#495054"}, true)
	if outlines.is_empty():
		return
	for r: Array in map.data.roofprops.duplicate():
		if _near_outlines(Vector2(r[0], r[2]), outlines, 0.01):
			map.data.roofprops.erase(r)
	for e: Array in map.data.entrances.duplicate():
		if _near_outlines(Vector2(e[0], e[1]), outlines, 0.24):
			map.data.entrances.erase(e)
	for s: Dictionary in map.data.signs.duplicate():
		if _near_outlines(Vector2(s.p[0], s.p[1]), outlines, 0.21):
			map.data.signs.erase(s)
	for label: Dictionary in map.data.labels.duplicate():
		if String(label.text).ends_with("Ильича, 6") and _near_outlines(Vector2(label.p[0], label.p[1]), outlines, 0.01):
			map.data.labels.erase(label)


static func _near_outlines(p: Vector2, outlines: Array[PackedVector2Array], margin: float) -> bool:
	for ring in outlines:
		if Geometry2D.is_point_in_polygon(p, ring):
			return true
		for i in ring.size():
			if Geometry2D.get_closest_point_to_segment(p, ring[i], ring[(i + 1) % ring.size()]).distance_to(p) < margin:
				return true
	return false


func build(map: AkademWorld) -> void:
	world = map
	material = ShaderMaterial.new()
	material.shader = FINISH
	sign_font = FontVariation.new()
	sign_font.base_font = ThemeDB.fallback_font
	sign_font.variation_embolden = 1.2
	for record: Dictionary in map.data.buildings:
		if record.get("mall", false):
			_block(record)


func _block(record: Dictionary) -> void:
	var id: String = record.osm
	var pts := AkademWorld._pts(record.v)
	var centre := Vector2.ZERO
	for p in pts:
		centre += p
	centre /= pts.size()
	if id == ROUND:
		centre = _plan(ROUND_CENTRE.x, ROUND_CENTRE.y)
	root = Node3D.new()
	root.name = NAMES[id]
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
	match id:
		HALL:
			_hall(pts, top)
		MARKET:
			_market(pts, top)
		LINK:
			_link(pts, top)
		ROUND:
			_round(top)
		BOOKS:
			_books(pts, top)
	_commit_parts()


## Commits the builders of the current root: shell and fixtures meshes, walkable and roof colliders.
## Shared with the other blocks that extend this script (ilyicha_8_10.gd).
func _commit_parts() -> void:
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


static func _plan(u: float, v: float) -> Vector2:
	return FRONT_ORIGIN + AXIS * u + STREET * v


func _point(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y) - root.position


## Outward unit normal of the edge a-q of the outline poly (x, z plane), in either order of its ends: a point just
## off the middle of the edge tells the sides apart. The outlines are not convex, so their centre is no guide.
static func outward(a: Vector2, q: Vector2, poly: PackedVector2Array) -> Vector2:
	var d := (q - a).normalized()
	var n := Vector2(d.y, -d.x)
	return -n if Geometry2D.is_point_in_polygon((a + q) * 0.5 + n * 0.05, poly) else n


func _u(p: Vector2) -> float:
	return (p - FRONT_ORIGIN).dot(AXIS)


func _edge(a: Vector2, q: Vector2) -> Transform3D:
	var side := (a - q).normalized()
	var x := Vector3(side.x, 0, side.y)
	return Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), _point((a + q) * 0.5, 0))


func _frame(u: float, v: float, angle := 0.0) -> Transform3D:
	var p := _plan(u, v)
	var frame := _edge(p, p + AXIS)
	return Transform3D(frame.basis.rotated(Vector3.UP, angle), _point(p, 0))


func _shift(t: Transform3D, at: Vector3, yaw := 0.0) -> Transform3D:
	return t * Transform3D(Basis(Vector3.UP, yaw), at)


func _rect_outline(t: Transform3D, rect: Rect2) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for p: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
			Vector2(rect.position.x, rect.end.y)]:
		var at := t * Vector3(p.x, 0, p.y) + root.position
		ring.append(Vector2(at.x, at.z))
	return ring


func _clear_outline(ring: PackedVector2Array) -> void:
	var bounds := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		bounds = bounds.expand(p)
	if world._mall_clear_zones.is_empty():
		world._mall_clear_bounds = bounds
	else:
		world._mall_clear_bounds = world._mall_clear_bounds.merge(bounds)
	world._mall_clear_zones.append([bounds, ring])


func _box_footprint(t: Transform3D, c: Vector3, size: Vector3, walkable := false) -> void:
	if not world.game_mode:
		return
	var half := size * 0.5
	var bottom := t.origin.y + c.y - half.y
	var top := bottom + size.y
	var record := {"base": bottom, "top": top}
	if walkable:
		record["walk_plane"] = Plane(Vector3.UP, top)
	var rect := Rect2(c.x - half.x, c.z - half.z, size.x, size.z)
	world._add_footprint(record, _rect_outline(t, rect))


## Order corners along local U then V. UV is either real metres or the size of one pane.
func _surface(b: AkademKit.Builder, a: Vector3, q: Vector3, r: Vector3, s: Vector3,
		n: Vector3, color: Color, kind: int, size: Vector2) -> void:
	var corners := [a, q, r, s]
	var origin := Vector2.ZERO
	if kind == STONE or kind == TILE or kind == PAVERS or kind == PLAIN:
		origin = Vector2(a.x + a.z, a.y)
	var uv := [origin, origin + Vector2(size.x, 0), origin + size, origin + Vector2(0, size.y)]
	var order := [0, 1, 2, 0, 2, 3]
	if (q - a).cross(s - a).dot(n) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	b.st.set_color(color)
	b.st.set_normal(n)
	b.st.set_uv2(Vector2(kind, fposmod(a.dot(Vector3(0.473, 0.689, 0.317)), 1.0)))
	for i: int in order:
		b.st.set_uv(uv[i])
		b.st.add_vertex(corners[i])
	b.count += 2


func _panel(t: Transform3D, x0: float, x1: float, y0: float, y1: float, z: float,
		color: Color, kind := PLAIN, builder: AkademKit.Builder = null) -> void:
	if x1 - x0 < 0.005 or y1 - y0 < 0.005:
		return
	var size := Vector2.ONE if kind in [GLASS, DARK_GLASS, ROUND_GLASS] else Vector2(x1 - x0, y1 - y0)
	_surface(skin if builder == null else builder, t * Vector3(x0, y0, z), t * Vector3(x1, y0, z),
		t * Vector3(x1, y1, z), t * Vector3(x0, y1, z), t.basis.z, color, kind, size)


func _box(t: Transform3D, c: Vector3, size: Vector3, color: Color, kind := PLAIN,
		builder: AkademKit.Builder = null) -> void:
	var h := size * 0.5
	for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var u := Vector3.UP if absf(n.y) < 0.5 else Vector3.BACK
		var x := u.cross(n)
		var at := c + n * h
		var dx := x * h
		var dy := u * h
		var uv := Vector2.ONE if kind in [GLASS, DARK_GLASS, ROUND_GLASS] else Vector2(dx.length(), dy.length()) * 2.0
		_surface(skin if builder == null else builder, t * (at - dx - dy), t * (at + dx - dy),
			t * (at + dx + dy), t * (at - dx + dy),
			t.basis * n, color, kind, uv)


func _solid_box(t: Transform3D, c: Vector3, size: Vector3, builder: AkademKit.Builder = null) -> void:
	var target := walk if builder == null else builder
	target.box(c, size, WHITE, t, false)


func _wall(t: Transform3D, x0: float, x1: float, y0: float, y1: float, z := 0.0,
		builder: AkademKit.Builder = null) -> void:
	var target := walk if builder == null else builder
	target.quad(t * Vector3(x0, y0, z), t * Vector3(x1, y0, z), t * Vector3(x1, y1, z),
		t * Vector3(x0, y1, z), t.basis.z, WHITE)


func _roof(pts: PackedVector2Array, y: float, color := ROOF_SNOW, kind := SNOW, collide := true,
		collision: AkademKit.Builder = null) -> void:
	var triangles := Geometry2D.triangulate_polygon(pts)
	for j in range(0, triangles.size(), 3):
		var a := _point(pts[triangles[j]], y)
		var q := _point(pts[triangles[j + 1]], y)
		var r := _point(pts[triangles[j + 2]], y)
		if (q - a).cross(r - a).y > 0.0:
			var swap := q
			q = r
			r = swap
		skin.st.set_color(color)
		skin.st.set_normal(Vector3.UP)
		skin.st.set_uv2(Vector2(kind, 0))
		for p in [a, q, r]:
			skin.st.set_uv(Vector2(p.x, p.z))
			skin.st.add_vertex(p)
		skin.count += 1
		if collide:
			var target := high if collision == null else collision
			target.tri(a, q, r, Vector3.UP, WHITE)


func _sign(t: Transform3D, at: Vector3, text: String, w: float, h: float, color: Color,
		backing := Color.TRANSPARENT, outline := Color.TRANSPARENT) -> void:
	var lines := text.split("\n")
	var label := world._sign_label(text, h, w, color, lines.size())
	label.font = sign_font
	label.font_size = 96
	var width := 1.0
	for line in lines:
		width = maxf(width, sign_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x)
	# Size by letter height rather than line spacing; keep the stroke within the sign band.
	label.pixel_size = minf(w * 0.92 / width, h / (0.90 * label.font_size * lines.size()))
	label.outline_size = 5 if outline.a > 0.0 else 0
	label.outline_modulate = outline
	label.visibility_range_end = 135.0
	var depth := 0.036
	if backing.a > 0.0:
		_box(t, at + Vector3(0, 0, 0.037), Vector3(w, h, 0.074), backing)
		depth = 0.096
	label.transform = _shift(t, at + Vector3.BACK * depth)
	if t.basis.determinant() < 0.0:
		label.transform.basis.x = -t.basis.x
	root.add_child(label)


func _pipe(p: Vector3, q: Vector3, radius: float, color: Color, builder: AkademKit.Builder = null) -> void:
	var axis := (q - p).normalized()
	var x := (Vector3.RIGHT if absf(axis.y) > 0.94 else Vector3.UP).cross(axis).normalized()
	var target := trim if builder == null else builder
	target.st.set_uv2(Vector2.ZERO)
	target.st.set_uv(Vector2.ZERO)
	target.cyl(Vector3.ZERO, radius, radius, p.distance_to(q), 6, color, false,
		Transform3D(Basis(x, axis, x.cross(axis)), p))


func _rail(t: Transform3D, p: Vector3, q: Vector3, low := false) -> void:
	var h := 0.88 if low else 1.0
	var up := Vector3.UP * h
	var a := t * p
	var b := t * q
	_pipe(a + up, b + up, 0.033, BLACK, skin)
	for dy: float in [0.29, 0.61]:
		_pipe(a + Vector3.UP * dy, b + Vector3.UP * dy, 0.018, BLACK, skin)
	var n := maxi(1, ceili(a.distance_to(b) / 1.83))
	for i in n + 1:
		var c := a.lerp(b, float(i) / n)
		_pipe(c, c + up, 0.025, BLACK, skin)
	walk.quad(a + Vector3.UP * 0.17, b + Vector3.UP * 0.17, b + up, a + up,
		(b - a).cross(Vector3.UP).normalized(), WHITE)


## Visible risers on a sloped solid, with the collision running exactly between the toe and upper lip.
func _stairs(t: Transform3D, w: float, run: float, rise: float, steps: int, landing: float, color: Color,
		suspended := false, rails := true) -> void:
	var half := w * 0.5
	var h := rise / steps
	var tread := run / steps
	var a := t * Vector3(-half, rise, 0)
	var q := t * Vector3(half, rise, 0)
	var normal := t.basis * Vector3(0, run, rise).normalized()
	for i in steps:
		var y := rise - i * h
		var depth := i * tread
		_box(t, Vector3(0, y - h * 0.52, depth + tread * 0.5), Vector3(w, h * 1.04, tread), color, PAVERS)
	walk.quad(a, q, t * Vector3(half, 0, run), t * Vector3(-half, 0, run), normal, WHITE)
	if world.game_mode and not suspended:
		var record := {"base": t.origin.y, "top": t.origin.y + rise, "walk_plane": Plane(normal, a + root.position)}
		world._add_footprint(record, _rect_outline(t, Rect2(-half, 0, w, run)))
	if landing > 0.0:
		var thickness := 0.23 if suspended else rise
		var platform := Vector3(0, rise - thickness * 0.5, -landing * 0.5)
		var slab := Vector3(w, thickness, landing)
		_box(t, platform, slab, color, PAVERS)
		_solid_box(t, platform, slab)
		if not suspended:
			_box_footprint(t, platform, slab, true)
	for side: float in [-1.0, 1.0]:
		var x := half * side
		var heel := t * Vector3(x, rise, 0)
		var toe := t * Vector3(x, 0, run)
		var bottom := t * Vector3(x, rise - 0.23 if suspended else 0.0, 0)
		var end := toe - Vector3.UP * 0.23 if suspended else toe
		var n := t.basis.x * side
		if suspended:
			var under := t * Vector3(-x, rise - 0.23, 0)
			if side > 0.0:
				walk.quad(bottom, under, t * Vector3(-x, -0.23, run), end, -normal, WHITE)
				_surface(skin, bottom, under, t * Vector3(-x, -0.23, run), end, -normal, color, PLAIN, Vector2(w, run))
			walk.quad(heel, toe, end, bottom, n, WHITE)
			_surface(skin, heel, toe, end, bottom, n, color, PLAIN, Vector2(run, rise))
		else:
			walk.tri(heel, toe, bottom, n, WHITE)
			skin.st.set_uv2(Vector2(PLAIN, 0))
			skin.st.set_uv(Vector2(0.2, 0.4))
			skin.tri(heel, toe, bottom, n, color)
		if rails:
			_rail(t, Vector3(x, rise, 0), Vector3(x, 0, run), true)
			if landing > 0.05:
				_rail(t, Vector3(x, rise, -landing), Vector3(x, rise, 0), true)
	if suspended and landing == 0.0:
		_wall(t, -half, half, rise - 0.23, rise)
	_clear_outline(_rect_outline(t, Rect2(-half, -landing, w, run + landing).grow(0.55)))


func _frame_bar(t: Transform3D, c: Vector3, s: Vector3, color: Color) -> void:
	_box(t, c, s, color, PLAIN, trim)


## Straight sloping surface, solid sides, and a footprint for placement and rescue checks.
func _ramp(t: Transform3D, w: float, run: float, rise: float, color: Color) -> void:
	var half := w * 0.5
	var a := t * Vector3(-half, rise, 0)
	var b := t * Vector3(half, rise, 0)
	var c := t * Vector3(half, -0.04, run)
	var d := t * Vector3(-half, -0.04, run)
	var normal := t.basis * Vector3(0, run, rise + 0.04).normalized()
	_surface(skin, a, b, c, d, normal, color, PAVERS, Vector2(w, run))
	walk.quad(a, b, c, d, normal, WHITE)
	for side: float in [-1.0, 1.0]:
		var x := half * side
		var n := t.basis.x * side
		var heel := t * Vector3(x, rise, 0)
		var toe := t * Vector3(x, -0.04, run)
		var base := t * Vector3(x, -0.04, 0)
		skin.st.set_uv2(Vector2(STONE, 0))
		skin.st.set_uv(Vector2.ZERO)
		skin.tri(base, heel, toe, n, color)
		walk.tri(base, heel, toe, n, WHITE)
	var outline := _rect_outline(t, Rect2(-half, 0, w, run))
	if world.game_mode:
		world._add_footprint({"base": t.origin.y - 0.04, "top": t.origin.y + rise,
			"walk_plane": Plane(normal, a + root.position)}, outline)
	_clear_outline(outline)


## Shared mullions sit in front of the panes. Rows carry their own tint and heights.
func _curtain(t: Transform3D, x0: float, x1: float, z: float, pitch: float, rows: Array,
		frame_color := ALUMINIUM, narrow := 0.055, glass_color := WINDOW) -> void:
	var n := maxi(1, roundi((x1 - x0) / pitch))
	var bay := (x1 - x0) / n
	var y0: float = rows[0][0]
	var top: float = rows[-1][1]
	for i in n:
		var x := x0 + i * bay
		for row: Array in rows:
			_panel(t, x, x + bay, row[0], row[1], z, glass_color, int(row[2]))
	for i in n + 1:
		_frame_bar(t, Vector3(x0 + i * bay, (y0 + top) * 0.5, z + 0.024),
			Vector3(narrow, top - y0, 0.056), frame_color)
	for row: Array in rows:
		_frame_bar(t, Vector3((x0 + x1) * 0.5, row[0], z + 0.025), Vector3(x1 - x0, narrow, 0.058), frame_color)
	_frame_bar(t, Vector3((x0 + x1) * 0.5, top, z + 0.025), Vector3(x1 - x0, narrow, 0.058), frame_color)


func _door(t: Transform3D, x: float, y: float, z: float, w: float, h: float, color := WHITE) -> void:
	var half := w * 0.5
	_panel(t, x - half, x + half, y, y + h, z, BLACK)
	for leaf: int in [-1, 1]:
		var c := x + leaf * half * 0.5
		_panel(t, c - half * 0.5 + 0.055, c + half * 0.5 - 0.055, y + 0.15, y + h - 0.065, z + 0.024, WINDOW, GLASS)
		_frame_bar(t, Vector3(c, y + 0.095, z + 0.037), Vector3(half, 0.17, 0.05), color)
		var p := t * Vector3(c - leaf * (half * 0.5 - 0.18), y + 0.87, z + 0.11)
		_pipe(p, p + Vector3.UP * 0.38, 0.026, color)
	for mx: float in [x - half, x, x + half]:
		_frame_bar(t, Vector3(mx, y + h * 0.5, z + 0.031), Vector3(0.067, h, 0.065), color)
	_frame_bar(t, Vector3(x, y + h, z + 0.031), Vector3(w + 0.064, 0.075, 0.065), color)


func _window(t: Transform3D, x: float, y: float, w: float, h: float, count: int, z := 0.018,
		color := WHITE) -> void:
	var half := w * 0.5
	_panel(t, x - half - 0.055, x + half + 0.055, y - 0.046, y + h + 0.046, z - 0.004, BLACK)
	_curtain(t, x - half, x + half, z, w / count, [[y, y + h, GLASS]], color, 0.052)
	_frame_bar(t, Vector3(x, y - 0.048, z + 0.057), Vector3(w + 0.14, 0.047, 0.16), color)


func _cap(t: Transform3D, x0: float, x1: float, y: float, z: float, color := SILVER) -> void:
	var x := (x0 + x1) * 0.5
	var w := x1 - x0
	_box(t, Vector3(x, y - 0.042, z - 0.075), Vector3(w, 0.084, 0.20), color)
	_box(t, Vector3(x, y + 0.008, z - 0.077), Vector3(w, 0.022, 0.17), ROOF_SNOW, SNOW)


func _hall(pts: PackedVector2Array, top: float) -> void:
	var front := _edge(pts[2], pts[3])
	var half := pts[2].distance_to(pts[3]) * 0.5
	_hall_metal(front, -half, half, 5.28, top)
	_panel(front, -half, half, 0, DECK_Y + 0.09, 0, STONE_GREY, STONE)
	_curtain(front, -half, half, 0.018, 1.36,
		[[DECK_Y + 0.08, 4.23, GLASS], [4.23, 5.24, GLASS]])
	_wall(front, -half, half, 0, 5.32, 0.045)
	for x: float in [-27.2, -18.2, -6.3, 6.8, 16.4, 27.0]:
		_door(front, x, DECK_Y + 0.028, 0.091, 1.63, 2.23, ALUMINIUM)
	_sign(front, Vector3(-25.15, 6.14, 0.255), "BISCUIT HOUSE", 8.1, 1.06, Color("222426"))
	_sign(front, Vector3(half - 1.28, 4.71, 0.094), "6\nИльича", 0.65, 0.48, WHITE)
	_panel(front, half - 1.61, half - 0.95, 4.47, 4.95, 0.089, Color("254975"))
	_terrace()
	for i: int in [1, 3]:
		var j := (i + 1) % pts.size()
		var t := _edge(pts[i], pts[j])
		var w := pts[i].distance_to(pts[j]) * 0.5
		var court := i == 1
		var exposed := 24.53 if court else 24.05
		var x0 := -w if court else w - exposed
		var x1 := -w + exposed if court else w
		var seam := x1 if court else x0
		var y := COURT_ROOF if court else float(HEIGHTS[LINK])
		_panel(t, seam if court else -w, w if court else seam, y - 0.03, top, 0, REAR, TILE)
		_hall_metal(t, x0, x1, 5.77 if court else 5.28, top)
		_panel(t, x0, x1, 0.0, 0.13, 0.015, STONE_GREY, STONE)
		var rows := [[0.13, 2.25, GLASS], [2.25, 3.14, DARK_GLASS], [3.14, 4.88, GLASS],
			[4.88, 5.73, GLASS]] if court else [[0.13, 2.47, GLASS], [2.47, 4.30, GLASS], [4.30, 5.25, GLASS]]
		_curtain(t, x0, x1, 0.025, 1.22 if court else 1.42, rows)
		_wall(t, x0, x1, 0, 5.82, 0.048)
		_wall(t, seam if court else -w, w if court else seam, y, top, 0, high)
		var door_x := x0 + 9.15 if court else x1 - 10.55
		for off: float in [-1.04, 1.04]:
			_door(t, door_x + off, 0.105, 0.10, 1.74, 2.14)
		var porch := Vector3(door_x, 0.045, 0.66)
		var porch_size := Vector3(5.1, 0.09, 1.32)
		_box(t, porch, porch_size, PAVING, PAVERS)
		_solid_box(t, porch, porch_size)
		_box_footprint(t, porch, porch_size, true)
		_clear_outline(_rect_outline(t, Rect2(door_x - porch_size.x * 0.5, 0, porch_size.x, porch_size.z).grow(0.48)))
		if court:
			for x: float in [x0 + 2.2, x0 + 4.1, x0 + 6.0]:
				_planter(t * Vector3(x, 0, 1.12))
	var rear := _edge(pts[0], pts[1])
	_service(rear, pts[0].distance_to(pts[1]), top, 2)
	_roof(pts, top)
	_vents(pts, top, 18)


func _hall_metal(t: Transform3D, x0: float, x1: float, y: float, top: float) -> void:
	# At the exposed corners adjacent sheets overlap on the mitre beyond the glazing line.
	_panel(t, x0 - 0.25, x1 + 0.25, y, top, 0.25, SILVER, METAL)
	_box(t, Vector3((x0 + x1) * 0.5, y - 0.035, 0.12), Vector3(x1 - x0 + 0.50, 0.073, 0.266), BLACK)
	_box(t, Vector3((x0 + x1) * 0.5, top - 0.039, 0.123), Vector3(x1 - x0 + 0.50, 0.078, 0.257), SILVER)
	_cap(t, x0 - 0.25, x1 + 0.25, top, 0.257)
	_wall(t, x0 - 0.25, x1 + 0.25, y, top, 0.25, high)


func _terrace() -> void:
	var start := 3.15
	var end := 60.37
	var gate_start := 25.8
	var gate_end := 28.35
	var outer := 5.14
	_roof(PackedVector2Array([_plan(0.20, 0.06), _plan(63.32, 0.06),
		_plan(63.32, 5.67), _plan(0.20, 5.67)]), 0.042, Color("858687"), PAVERS, false)
	# The terrace and the return landing form one closed slab; no lip or rail across the turn.
	var slab := PackedVector2Array([_plan(start, 0), _plan(start, DECK_D), _plan(gate_start, DECK_D),
		_plan(gate_start, outer), _plan(gate_end, outer), _plan(gate_end, DECK_D), _plan(end, DECK_D), _plan(end, 0)])
	_ring_wall(slab, 0, DECK_Y - 0.10, STONE_GREY, STONE, false, walk)
	_ring_wall(slab, DECK_Y - 0.10, DECK_Y, PAVING, PAVERS, false, walk)
	_roof(slab, DECK_Y, PAVING, PAVERS, true, walk)
	if world.game_mode:
		world._add_footprint({"top": DECK_Y, "walk_plane": Plane(Vector3.UP, DECK_Y)}, slab)
	var front := _frame(0.0, 0.0)
	_clear_outline(_rect_outline(front, Rect2(-end, 0, end - start, DECK_D).grow(0.44)))
	_clear_outline(_rect_outline(front, Rect2(-gate_end, DECK_D, gate_end - gate_start, outer - DECK_D).grow(0.44)))
	_stairs(_frame(start, DECK_D * 0.5, PI * 0.5), DECK_D - 0.10, 3.0, DECK_Y, 10, 0.0, PAVING)
	_stairs(_frame(end, DECK_D * 0.5, -PI * 0.5), DECK_D - 0.10, 3.0, DECK_Y, 10, 0.0, PAVING)
	var z := DECK_D - 0.09
	_rail(front, Vector3(-start, DECK_Y, z), Vector3(-gate_start, DECK_Y, z))
	_rail(front, Vector3(-gate_end, DECK_Y, z), Vector3(-end, DECK_Y, z))

	var stair := _frame(gate_start, 4.01, PI * 0.5)
	_stairs(stair, 2.26, 3.36, DECK_Y, 10, 0.0, PAVING, false, false)
	for x: float in [-1.09, 1.09]:
		_rail(stair, Vector3(x, DECK_Y, 0), Vector3(x, 0, 3.36))
	_rail(front, Vector3(-gate_start, DECK_Y, outer - 0.04), Vector3(-gate_end, DECK_Y, outer - 0.04))
	_rail(front, Vector3(-gate_end, DECK_Y, outer - 0.04), Vector3(-gate_end, DECK_Y, z))
	_kiosk(_frame(30.12, 3.88))


func _kiosk(t: Transform3D) -> void:
	var c := Vector3(0, 1.115, 0)
	var size := Vector3(3.25, 2.23, 1.98)
	_box(t, c, size, BLACK, BLACK_SHEET)
	_solid_box(t, c, size)
	_box_footprint(t, c, size)
	_window(t, -0.3, 0.90, 1.74, 1.04, 2, 1.005, BLACK)
	var counter := Vector3(-0.30, 0.91, 1.11)
	var counter_size := Vector3(1.93, 0.09, 0.38)
	_box(t, counter, counter_size, Color("473d33"))
	_solid_box(t, counter, counter_size)
	var canopy := Vector3(0, 2.42, 0.50)
	var canopy_size := Vector3(3.72, 0.16, 3.08)
	_box(t, canopy, canopy_size, BLACK, BLACK_SHEET)
	_solid_box(t, canopy + Vector3.UP * 0.0175, canopy_size + Vector3.UP * 0.035, high)
	_box(t, Vector3(0, 2.515, 0.50), Vector3(3.69, 0.04, 3.02), Color("b8c4ce"), SNOW)
	for x: float in [-1.69, 1.69]:
		_pipe(t * Vector3(x, 0, 1.91), t * Vector3(x, 2.39, 1.91), 0.043, BLACK, skin)
		_solid_box(t, Vector3(x, 1.18, 1.91), Vector3(0.09, 2.36, 0.09))
	_sign(t, Vector3(0, 2.29, 2.047), "Mr. Cup", 2.57, 0.34, Color("f3e3cd"), BLACK)
	_clear_outline(_rect_outline(t, Rect2(-1.86, -1.04, 3.72, 3.16).grow(0.35)))


func _planter(at: Vector3) -> void:
	var t := Transform3D(Basis.IDENTITY, at)
	_box(t, Vector3(0, 0.11, 0), Vector3(0.79, 0.22, 0.72), STONE_BROWN, STONE)
	_box(t, Vector3(0, 0.235, 0), Vector3(0.89, 0.10, 0.80), CREAM, STONE)
	_box(t, Vector3(0, 0.29, 0), Vector3(0.64, 0.025, 0.6), ROOF_SNOW, SNOW)
	_solid_box(t, Vector3(0, 0.13, 0), Vector3(0.83, 0.26, 0.74))


func _market(pts: PackedVector2Array, top: float) -> void:
	var cut := pts[0].lerp(pts[7], pts[1].distance_to(pts[2]) / pts[0].distance_to(pts[7]))
	var tall := PackedVector2Array([pts[0], pts[1], pts[2], cut])
	var low := PackedVector2Array([cut, pts[2], pts[3], pts[4], pts[5], pts[6], pts[7]])
	for i in pts.size():
		var a := pts[i]
		var q := pts[(i + 1) % pts.size()]
		var t := _edge(a, q)
		var w := a.distance_to(q)
		match i:
			0, 1:
				_market_glass(t, w, top, i == 1)
			2:
				_court(t, w, COURT_ROOF)
			4, 5, 6:
				_service(t, w, COURT_ROOF, i)
			7:
				var side := _edge(a, cut)
				_service(side, a.distance_to(cut), COURT_ROOF, 7)
				var street := _edge(cut, q)
				_storefront(street, cut.distance_to(q), top)
	var seam := _edge(pts[2], cut)
	var half := pts[2].distance_to(cut) * 0.5
	_panel(seam, -half, half, COURT_ROOF, top, 0, REAR, TILE)
	_wall(seam, -half, half, COURT_ROOF, top, 0, high)
	_roof(tall, top)
	_roof(low, COURT_ROOF)
	_vents(tall, top, 5)
	_vents(low, COURT_ROOF, 8)
	_roof(PackedVector2Array([_plan(-37.34, -24.49), _plan(-0.02, -24.49), _plan(0, 5.67),
		_plan(-37.34, 5.67)]), 0.041, Color("c9ccce"), PAVERS, false)
	_fountain()
	_spruce(Vector2(-150.9, 73.5))


## Large spruce on the square (photo p04_4). Collision is a box on the trunk only, not the crown.
func _spruce(at: Vector2) -> void:
	var n := Models.instance("spruce")
	n.position = Vector3(at.x, 0, at.y)
	n.scale = Vector3.ONE * 1.1
	world.details_root.add_child(n)
	if not world.game_mode:
		return
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD | Game.LAYER_NAV
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 3.0, 0.7)
	shape.shape = box
	shape.position = Vector3(0, 1.5, 0)
	body.add_child(shape)
	body.position = n.position
	world.details_root.add_child(body)


func _market_glass(t: Transform3D, w: float, top: float, court: bool) -> void:
	var half := w * 0.5
	# Upper glazing: one panel, impost lines drawn by mall.gdshader (1.02 m bays, 1.29 m rows).
	_panel(t, -half, half, 3.15, top - 0.075, 0.0, Color("1d282a"), GRID_GLASS)
	_panel(t, -half, half, 0, 0.115, 0.018, STONE_GREY, STONE)
	_curtain(t, -half, half, 0.011, 1.27, [[0.115, 2.26, TINTED_GLASS], [2.26, 2.86, TINTED_GLASS]],
		ALUMINIUM, 0.055, Color("587572"))
	_box(t, Vector3(-0.10, 3.20, 0.27), Vector3(w + 0.20, 0.68, 0.56), SILVER, METAL)
	_cap(t, -half, half, top, 0.044, Color("85888a"))
	_wall(t, -half, half, 0, top, 0.023)
	if not court:
		return
	var x := -half + 5.03
	var v := _shift(t, Vector3(x, 0, 1.46))
	_panel(t, x - 3.39, x + 3.39, 3.4, 4.44, 0.081, WHITE, SLATS)
	for dx: float in [-1.95, 1.72]:
		_window(t, x + dx, 3.5, 2.55, 0.86, 3, 0.111)
	_curtain(v, -3.38, 3.38, 0, 1.1, [[0.18, 2.36, GLASS], [2.36, 2.87, GLASS]], WHITE)
	_box(v, Vector3(0, 3.00, -0.68), Vector3(7.12, 0.43, 1.93), SILVER)
	_box(v, Vector3(0, 3.23, -0.69), Vector3(7.19, 0.05, 1.96), ROOF_SNOW, SNOW)
	_solid_box(v, Vector3(0, 3.00, -0.68), Vector3(7.12, 0.43, 1.93), high)
	_sign(v, Vector3(0, 3.0, 0.293), "рыба • рис", 4.80, 0.38, WHITE, Color("41484e"))
	_door(v, -0.20, 0.16, 0.058, 2.15, 2.19, ALUMINIUM)
	_door(v, 2.18, 0.16, 0.058, 1.30, 2.19, WHITE)
	for side: float in [-1.0, 1.0]:
		var view := _shift(v, Vector3(side * 3.38, 0, -0.73), side * PI * 0.5)
		_curtain(view, -0.73, 0.73, 0, 0.73, [[0.16, 2.36, GLASS], [2.36, 2.87, GLASS]], WHITE)
		_wall(view, -0.735, 0.735, 0, 2.91, 0.015)
	_wall(v, -3.39, 3.39, 0, 2.85, 0.027)
	_stairs(_shift(v, Vector3(0, 0, 0.31)), 6.78, 0.71, 0.165, 2, 0.31, PAVING, false, false)


## Passage face towards the bookstore and 6A: glass to the ground, a light metal belt, dark glazing above,
## and a glass tambour with a short ramp at the bookstore end (local +x is the cut corner).
func _storefront(t: Transform3D, w: float, top: float) -> void:
	var half := w * 0.5
	_panel(t, -half, half, 0, 0.115, 0.018, STONE_GREY, STONE)
	_curtain(t, -half, half, 0.011, 1.27, [[0.115, 2.26, TINTED_GLASS], [2.26, 2.86, TINTED_GLASS]],
		ALUMINIUM, 0.077, Color("5d827d"))
	_box(t, Vector3(0, 3.20, 0.32), Vector3(w + 0.2, 0.68, 0.64), SILVER, METAL)
	_box(t, Vector3(0, 3.55, 0.32), Vector3(w + 0.22, 0.02, 0.66), ROOF_SNOW, SNOW)
	_panel(t, -half, half, 3.3, top - 0.075, 0.02, Color("1d282a"), GRID_GLASS)
	_cap(t, -half, half, top, 0.044, Color("85888a"))
	_wall(t, -half, half, 0, top, 0.023)
	var v := _shift(t, Vector3(half - 3.4, 0.40, 0))
	_box(v, Vector3(0, -0.20, 0.8), Vector3(5.2, 0.40, 1.6), STONE_GREY, STONE)
	_solid_box(v, Vector3(0, 1.23, 0.8), Vector3(5.2, 3.26, 1.6))
	_box_footprint(v, Vector3(0, 1.23, 0.8), Vector3(5.2, 3.26, 1.6))
	_box(v, Vector3(0, 1.42, 0.8), Vector3(5.2, 2.84, 1.6), WINDOW, GLASS)
	_box(v, Vector3(0, 2.99, 0.85), Vector3(5.38, 0.33, 1.76), SILVER, METAL)
	_panel(v, -2.28, 2.28, 3.15, 3.71, 0.04, WHITE, VERTICAL_SLATS)
	_curtain(v, -2.6, 2.6, 1.612, 1.30, [[0.0, 2.12, TINTED_GLASS], [2.12, 2.82, TINTED_GLASS]],
		WHITE, 0.055, Color("5d7878"))
	var end := _shift(v, Vector3(-2.60, 0, 0.80), -PI * 0.5)
	_curtain(end, -0.80, 0.0, 0.015, 0.80, [[0.0, 2.12, TINTED_GLASS], [2.12, 2.82, TINTED_GLASS]],
		WHITE, 0.055, Color("6c8b85"))
	_curtain(end, 0.0, 0.80, 0.015, 0.80, [[2.17, 2.82, TINTED_GLASS]], WHITE, 0.055, Color("5d7878"))
	_door(end, 0.40, 0, 0.045, 0.76, 2.12, WHITE)
	var access := _shift(end, Vector3(0.19, -0.40, 0))
	var landing := Vector3(0, 0.20, 0.48)
	var slab := Vector3(1.32, 0.40, 1.02)
	_box(access, landing, slab, STONE_GREY, STONE)
	_solid_box(access, landing, slab)
	_box_footprint(access, landing, slab, true)
	_ramp(_shift(access, Vector3(0, 0, 0.97)), 1.32, 2.7, 0.40, PAVING)
	for x: float in [-0.65, 0.65]:
		_rail(access, Vector3(x, 0.4, 0.2), Vector3(x, 0.4, 0.97), true)
		_rail(access, Vector3(x, 0.4, 0.97), Vector3(x, 0, 3.67), true)
	# Small amber strokes in an original display behind the corner pane.
	for j in 3:
		var x := -half + 0.65 + j * 0.32
		_panel(t, x, x + 0.035, 1.56, 2.09, 0.027, Color("dcaa62"), WARM_LAMP)
		_panel(t, x, x + 0.21, 2.05, 2.09, 0.028, Color("dcaa62"), WARM_LAMP)


func _court(t: Transform3D, w: float, top: float) -> void:
	var half := w * 0.5
	_panel(t, -half, half, 0, 0.56, 0, STONE_BROWN, STONE)
	_curtain(t, -half, half, 0.024, 1.45, [[0.55, 2.77, GLASS], [2.77, 3.08, GLASS]])
	_panel(t, -half, half, 3.08, 4.03, 0.06, CREAM)
	_curtain(t, -half, half, 0.025, 1.46, [[4.03, 6.46, GLASS], [6.46, 6.81, GLASS]], ALUMINIUM, 0.055)
	_panel(t, -half, half, 6.81, top, 0.064, CREAM)
	_parapet_slots(t, half, top, 0.441, 0.068)
	_cap(t, -half, half, top, 0.083)
	_wall(t, -half, half, 0, top, 0.045)
	var main_door := 19.39 - half
	_stairs(_shift(t, Vector3(main_door, 0, 0.56)), 2.9, 1.28, 0.55, 4, 0.56, Color("826459"), false, false)
	for side: float in [-1.0, 1.0]:
		var x := main_door + side * 1.39
		_rail(t, Vector3(x, 0.55, 0.42), Vector3(x, 0.0, 1.84), true)
	for x: float in [main_door, -half + 2.22, half - 8.0]:
		_door(t, x, 0.55, 0.077, 1.92, 2.23, ALUMINIUM)
	# Red marching stair along the wall towards the grocery end, rising about 2 m, with a blind top landing (p04_4).
	var xr := half - 2.5
	var stair := Transform3D(Basis(t.basis.z, Vector3.UP, -t.basis.x), t * Vector3(xr, 0, 0.85))
	_stairs(stair, 1.2, 3.4, 2.0, 8, 0.9, Color("602930"), false, true)
	# Sign centred between SHURUBOR (ends at x 13.55) and the corner glass, above the stair top.
	_sign(t, Vector3(15.0, 3.55, 0.065), "АПТЕКА", 3.0, 0.45, WHITE, Color("b3262e"))
	_sign(t, Vector3(15.0, 6.96, 0.070), "2 ЭТАЖ", 1.5, 0.25, BLACK)
	# Separate slots across the 0.95 m sign band, including the one over the entrance.
	_sign(t, Vector3(-15.59, 3.55, 0.065), "ХАН БУЗ", 5.14, 0.76, WHITE, Color("512422"))
	_sign(t, Vector3(-10.10, 3.55, 0.065), "Новомир оптика", 5.19, 0.69, Color("7d2049"))
	_sign(t, Vector3(-5.14, 3.55, 0.065), "Cupcake Stories", 4.18, 0.70, Color("fcf1e4"), Color("503b37"))
	_sign(t, Vector3(-1.61, 3.55, 0.065), "квартирка", 2.43, 0.63, BLACK)
	_sign(t, Vector3(main_door, 3.55, 0.065), "ВХОД", 1.53, 0.58, BLACK)
	_sign(t, Vector3(4.65, 3.55, 0.065), "ГРИЛЬ №1", 4.67, 0.76, WHITE, Color("302b26"))
	_sign(t, Vector3(11.50, 3.55, 0.065), "SHURUBOR", 4.10, 0.68, Color("313640"))


func _parapet_slots(t: Transform3D, half: float, top: float, pitch: float, z: float) -> void:
	var n := maxi(1, roundi(2.0 * half / pitch))
	for i in n:
		var x := lerpf(-half, half, (i + 0.5) / n)
		_panel(t, x - 0.083, x + 0.083, top - 0.324, top - 0.253, z, BLACK, PLAIN, trim)


func _ring(p: Vector2, r: float, n: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in n:
		points.append(p + Vector2.from_angle(TAU * i / n) * r)
	return points


func _ring_wall(pts: PackedVector2Array, y0: float, y1: float, color: Color, kind: int, inward := false,
		collision: AkademKit.Builder = null) -> void:
	for i in pts.size():
		var a := pts[i]
		var q := pts[(i + 1) % pts.size()]
		var t := _edge(q, a) if inward else _edge(a, q)
		var half := a.distance_to(q) * 0.5
		_panel(t, -half, half, y0, y1, 0, color, kind)
		if collision != null:
			_wall(t, -half, half, y0, y1, 0, collision)


func _annulus(a: PackedVector2Array, b: PackedVector2Array, y: float, up: Vector3, color: Color, kind: int,
		collision: AkademKit.Builder = null) -> void:
	for i in a.size():
		var j := (i + 1) % a.size()
		var p := _point(a[i], y)
		var q := _point(a[j], y)
		var r := _point(b[j], y)
		var s := _point(b[i], y)
		_surface(skin, p, q, r, s, up, color, kind, Vector2(p.distance_to(q), p.distance_to(s)))
		if collision != null:
			collision.quad(p, q, r, s, up, WHITE)


func _fountain() -> void:
	var c := _plan(FOUNTAIN.x, FOUNTAIN.y)
	var outer := _ring(c, 3.28, 48)
	var inner := _ring(c, 2.99, 48)
	var base := _ring(c, 3.22, 48)
	_ring_wall(base, 0, 0.49, STONE_GREY, STONE, false, walk)
	_ring_wall(outer, 0.49, 0.63, Color("858683"), STONE, false, walk)
	_ring_wall(inner, 0.10, 0.63, Color("517a96"), TILE, true, walk)
	_annulus(outer, inner, 0.63, Vector3.UP, PAVING, STONE, walk)
	_annulus(outer, base, 0.49, Vector3.DOWN, STONE_GREY, STONE, walk)
	_roof(inner, 0.19, Color("e6edf5"), SNOW, true, walk)
	var spindle := _ring(c, 0.54, 20)
	_ring_wall(spindle, 0.19, 0.44, Color("66889e"), STONE, false, walk)
	_roof(spindle, 0.44, ROOF_SNOW, SNOW, true, walk)
	_pipe(_point(c, 0.44), _point(c, 0.56), 0.049, SILVER)
	if world.game_mode:
		var rings := []
		for offset: int in [0, base.size()]:
			var ring := []
			for i in base.size():
				ring.append(i + offset)
			rings.append(ring)
		world._add_footprint({"top": 0.49, "rings": rings}, base + inner)
		world._add_footprint({"base": 0.49, "top": 0.63, "rings": rings, "walk_plane": Plane(Vector3.UP, 0.63)}, outer + inner)
		world._add_footprint({"top": 0.19, "walk_plane": Plane(Vector3.UP, 0.19)}, inner)
		world._add_footprint({"base": 0.19, "top": 0.44, "walk_plane": Plane(Vector3.UP, 0.44)}, spindle)
	_clear_outline(_ring(c, 4.28, 32))


func _service(t: Transform3D, w: float, top: float, section: int) -> void:
	var half := w * 0.5
	# The hall's rear wall to Tsvetnoy takes the same seam tile as the bookstore, not whitewash.
	# The loading wall (section 6) takes the same seam tile, with brick insets as in the photo.
	if section == 2 or section == 6:
		_panel(t, -half, half, 0, top, 0, TILE_BEIGE, SEAM_TILE)
	else:
		_panel(t, -half, half, 0, top, 0, REAR, TILE)
	_panel(t, -half, half, 0, 0.42, 0.012, Color("8e8b81"), STONE)
	_cap(t, -half, half, top, 0.032, Color("767573"))
	_wall(t, -half, half, 0, top)
	_parapet_slots(t, half, top, 0.43, 0.009)
	if w < 5.0:
		return
	var tower := -half + 1.25 if section == 6 else w * 0.10
	var tower2 := -w * 0.28
	var towers: Array[float] = []
	if w > 19.0:
		towers.append(tower)
	if w > 42.0:
		towers.append(tower2)
	var bays := maxi(2, roundi(w / 2.63))
	var pitch := w / bays
	for i in bays:
		var x := (i + 0.5) * pitch - half
		var stair := false
		for k in towers:
			stair = stair or absf(x - k) < 2.1
		if stair:
			continue
		var ochre := Color("ba9e75") if i % 6 < 4 else Color("bf9990")
		var width := pitch * (0.78 if i % 4 != 1 else 0.59)
		if section == 6 and i % 3 == 1:
			# Red brick inset between the window pairs, as on the loading wall in the photo.
			_panel(t, x - pitch * 0.5, x + pitch * 0.5, top - 2.12, top - 0.59, 0.012, Color("a4482e"), BRICK)
		else:
			_panel(t, x - pitch * 0.5, x + pitch * 0.5, top - 2.12, top - 0.59, 0.009, ochre)
		_window(t, x, top - 2.04, width, 1.28, 3 if i % 3 == 0 else 2)
		if section not in [6, 7] and i % 8 != 0:
			var mw := pitch * (0.92 if i % 5 != 1 else 0.58)
			_panel(t, x - pitch * 0.5, x + pitch * 0.5, top - 5.01, top - 3.52, 0.01, ochre.lightened(0.12))
			_window(t, x, top - 4.95, mw, 1.36, 3 if mw > 1.85 else 2)
		if i % 8 in [1, 2] and i + 1 < bays and (i + section) % 3 != 0:
			_dock(t, x, pitch * 0.84, i % 3)
		elif i % 5 == 4:
			_door(t, x, 0.065, 0.047, 1.25, 2.0, Color("75685b"))
		else:
			_window(t, x, 0.64, width, 1.43 if i % 3 == 1 else 1.15, 2)
		if (i + 2 * section) % 4 == 0:
			_ac(t, Vector3(x + 0.32, top - 2.26, 0.21))
		if section not in [6, 7] and (i + section) % 3 == 0:
			_ac(t, Vector3(x - 0.35, top - 5.05, 0.21))
	# The towers stand 0.72 m above the roof, on the loading wall (section 6) only 0.2 m.
	var rise := 0.2 if section == 6 else 0.72
	for x in towers:
		var size := Vector3(2.02, top + rise, 1.04)
		var c := Vector3(x, size.y * 0.5, 0.44)
		_box(t, c, size, REAR, TILE)
		_panel(t, x - 0.73, x + 0.73, 0.35, top + rise - 0.30, 0.968,
			Color("a4482e") if section == 6 else WHITE, BRICK if section == 6 else PLAIN)
		_cap(t, x - 1.04, x + 1.04, top + rise, 0.985)
		_box(t, Vector3(x, top + rise + 0.024, 0.44), Vector3(2.0, 0.05, 1.04), ROOF_SNOW, SNOW)
		if section == 6:
			_window(t, x, top - 2.20, 1.32, 1.25, 2, 0.98)
			_window(t, x, top - 4.44, 1.02, 0.63, 3, 0.98)
		else:
			_window(t, x, top - 3.05, 1.09, 0.66, 2, 0.98)
		_solid_box(t, c, size)
		_clear_outline(_rect_outline(t, Rect2(x - 1.01, -0.08, 2.02, 1.04).grow(0.34)))
	_service_lines(t, w, top, towers)
	if section == 6:   # the 26.6 m loading wall (vertices 7-6 in the OSM plan), facing the driveway
		_box(t, Vector3(half - 5.65, top + 0.36, -0.99), Vector3(10.9, 0.72, 2.0), TILE_BEIGE, SEAM_TILE)
		_box(t, Vector3(half - 5.65, top + 0.74, -0.99), Vector3(10.94, 0.04, 2.04), ROOF_SNOW, SNOW)
		_solid_box(t, Vector3(half - 5.65, top + 0.36, -0.99), Vector3(10.9, 0.72, 2.0), high)
		_long_canopy(t, w)
		_loading_entry(t, -half + 1.7, false)


## Long canopy over the loading bay on dark posts; no collision, the bay below stays open.
func _long_canopy(t: Transform3D, w: float) -> void:
	var half := w * 0.5
	var x0 := -half + 4.0
	var x1 := half - 0.55
	_box(t, Vector3((x0 + x1) * 0.5, 3.55, 0.78), Vector3(x1 - x0, 0.16, 1.56), Color("2e3336"), SLATS)
	_box(t, Vector3((x0 + x1) * 0.5, 3.66, 0.78), Vector3(x1 - x0 + 0.04, 0.03, 1.6), ROOF_SNOW, SNOW)
	# Posts stand between the openings: the first one on the joint of the gates (2.87-5.10 and 5.54-7.77 m).
	for x: float in [-half + 5.32, -half + 12.8, half * 0.63, x1 - 0.1]:
		var post := Vector3(x, 1.74, 1.45)
		var size := Vector3(0.12, 3.48, 0.12)
		_frame_bar(t, post, size, Color("323739"))
		_solid_box(t, post, size)
	# Above the canopy: brick insets between the window pairs, three air units and a large fan unit.
	for x: float in [-half + 8.0, -half + 15.0]:
		_panel(t, x, x + 1.4, 4.2, 5.4, 0.012, Color("a4482e"), BRICK)
	for x: float in [-half + 3.0, -half + 11.6, -half + 19.5]:
		_ac(t, Vector3(x, 4.6, 0.2))
	var unit := Vector3(-half + 23.0, 4.8, 0.45)
	_box(t, unit, Vector3(1.9, 1.0, 0.9), Color("c9c3b6"), PLAIN, trim)
	for dx: float in [-0.45, 0.45]:
		_pipe(t * Vector3(unit.x + dx, unit.y, 0.92), t * Vector3(unit.x + dx, unit.y, 0.97), 0.28,
			Color("3c4247"), trim)


## Two shallow annexes on the service wall, a dark sheet one and a brick one, with an exhaust pipe.
## Depth stays at 1.1–1.4 m so the driveway keeps its width; both have walk collision.
func _loading_entry(t: Transform3D, x: float, gate: bool) -> void:
	var size := Vector3(4.0, 2.45, 1.0) if gate else Vector3(2.6, 2.20, 1.12)
	var centre := Vector3(x, size.y * 0.5, size.z * 0.5)
	_box(t, centre, size, Color("4a3a31") if gate else Color("a65e3e"), PLAIN if gate else BRICK)
	_solid_box(t, centre, size)
	_box_footprint(t, centre, size)
	_box(t, Vector3(x, size.y + 0.054, centre.z), Vector3(size.x + 0.18, 0.11, size.z + 0.18), ROOF_SNOW, SNOW)
	var half_door := 1.4 if gate else 0.47
	_panel(t, x - half_door, x + half_door, 0.03, size.y - 0.16, size.z + 0.01, Color("2c2521"), VERTICAL_SLATS)


func _service_lines(t: Transform3D, w: float, top: float, towers: Array[float]) -> void:
	var half := w * 0.5
	var n := ceili(w / 2.05)
	var y := minf(top - 5.28, 3.52)
	if y < 0.72:
		return
	for k in 3:
		var p := Vector3.ZERO
		for i in n + 1:
			var x := -half + w * i / n
			var z := 0.075 + 0.026 * k
			for tower in towers:
				if absf(x - tower) < 1.45:
					z += 0.99
					break
			var q := t * Vector3(x, y + k * 0.09 + sin(i * 1.8 + k * 0.7) * 0.06, z)
			if i > 0:
				_pipe(p, q, 0.023 if k == 0 else 0.016, Color("494743"))
			p = q
	var x := -half + w * 0.69
	var a := t * Vector3(x, 0.42, 0.173)
	var q := t * Vector3(x, top + 0.44, 0.173)
	_pipe(a, q, 0.082, SILVER, skin)
	_pipe(q, q + t.basis.z * 0.24, 0.083, SILVER, skin)
	_pipe(a, t * Vector3(x - 0.15, 0.10, 0.32), 0.081, SILVER, skin)


func _dock(t: Transform3D, x: float, w: float, style: int) -> void:
	var y := 2.23
	var col := [Color("746455"), Color("684f44"), Color("96918b")][style] as Color
	var centre := Vector3(x, 1.32, 0.27)
	var size := Vector3(w + 0.23, 2.64, 0.54)
	_box(t, centre, size, Color("c9c3b6"), TILE)
	_panel(t, x - w * 0.5, x + w * 0.5, 0.045, y, 0.546, col, SLATS if style != 0 else PLAIN)
	if style == 0:
		for xx: float in [x - w * 0.43, x, x + w * 0.43]:
			_frame_bar(t, Vector3(xx, y * 0.5, 0.575), Vector3(0.062, y, 0.068), col.darkened(0.22))
	_box(t, Vector3(x, 2.57, 0.60), Vector3(w + 0.35, 0.17, 1.15), SILVER, SLATS)
	_box(t, Vector3(x, 2.685, 0.61), Vector3(w + 0.37, 0.054, 1.14), ROOF_SNOW, SNOW)
	_solid_box(t, centre, size)
	_solid_box(t, Vector3(x, 2.58, 0.60), Vector3(w + 0.35, 0.19, 1.15), high)
	_clear_outline(_rect_outline(t, Rect2(x - (w + 0.35) * 0.5, 0.0, w + 0.35, 1.15).grow(0.26)))


func _ac(t: Transform3D, at: Vector3) -> void:
	var c := Color("d0cfc3")
	_box(t, at, Vector3(0.68, 0.50, 0.39), c, PLAIN, trim)
	var f := _shift(t, at + Vector3(-0.075, -0.15, 0.2))
	_panel(f, -0.17, 0.17, 0, 0.302, 0.001, Color("545854"), SLATS, trim)
	for x: float in [-0.22, 0.23]:
		_frame_bar(t, at + Vector3(x, -0.27, -0.016), Vector3(0.04, 0.055, 0.44), SILVER)


func _vents(pts: PackedVector2Array, top: float, count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(roundi(pts[0].x * pts[0].y * 191.0))
	var rect := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		rect = rect.expand(p)
	var placed: Array[Vector2] = []
	for i in count * 12:
		if placed.size() == count:
			break
		var p := rect.position + rect.size * Vector2(rng.randf(), rng.randf())
		var free := true
		for d: Vector2 in [Vector2(-0.91, 0), Vector2(0.91, 0), Vector2(0, 0.91), Vector2(0, -0.91)]:
			free = free and Geometry2D.is_point_in_polygon(p + d, pts)
		for q in placed:
			free = free and q.distance_to(p) > 2.7
		if not free:
			continue
		placed.append(p)
		var t := Transform3D(Basis(Vector3.UP, -0.92), _point(p, top))
		var h := rng.randf_range(0.40, 1.04)
		var w := rng.randf_range(0.64, 1.00)
		if i % 3 == 0:
			_box(t, Vector3(0, h * 0.42, 0), Vector3(w * 1.53, h * 0.84, w * 0.85), SILVER)
			_panel(t, -w * 0.61, w * 0.61, 0.13, h * 0.74, w * 0.427, Color("5b6368"), SLATS)
			_box(t, Vector3(0, h * 0.84, 0), Vector3(w * 1.58, 0.09, w * 0.89), ROOF_SNOW, SNOW)
		else:
			var color := Color("795b52") if i % 4 == 1 else SILVER
			_box(t, Vector3(0, 0.10, 0), Vector3(w + 0.12, 0.20, w + 0.12), BLACK)
			_box(t, Vector3(0, h * 0.5, 0), Vector3(w * 0.76, h, w * 0.76), color, SLATS)
			_box(t, Vector3(0, h + 0.04, 0), Vector3(w, 0.13, w), color)
			_box(t, Vector3(0, h + 0.115, 0), Vector3(w, 0.05, w), ROOF_SNOW, SNOW)


func _link(pts: PackedVector2Array, top: float) -> void:
	for i in pts.size():
		var a := pts[i]
		var q := pts[(i + 1) % pts.size()]
		var w := a.distance_to(q)
		var t := _edge(a, q)
		var half := w * 0.5
		if t.basis.z.dot(Vector3(STREET.x, 0, STREET.y)) > 0.95 and w > 4.0:
			var x0 := -half
			var x1 := half
			_panel(t, x0, x1, 0, 0.15, 0.012, STONE_GREY, STONE)
			_curtain(t, x0, x1, 0.013, 1.22, [[0.15, 2.44, GLASS], [2.44, 2.96, GLASS]])
			_panel(t, x0, x1, 2.96, 3.89, 0.044, WHITE)
			_panel(t, x0, x1, 3.89, top, 0.010, CREAM, TILE)
			_box(t, Vector3(0, top - 0.36, 0.045), Vector3(w, 0.60, 0.09), WHITE)
			var pairs := maxi(1, roundi(w / 3.38))
			for j in pairs:
				var x := lerpf(-half, half, (j + 0.5) / pairs)
				_window(t, x, 4.04, minf(w / pairs * 0.73, 2.14), 1.53, 2, 0.046)
			if w > 6.0:
				var label := "Альфа-Банк" if _u(a) > 70.0 else "ECCO"
				var color := Color("be1821") if label == "Альфа-Банк" else Color("1d252a")
				_sign(t, Vector3(0.32, 3.42, 0.052), label, minf(w * 0.81, 6.55), 0.79, color)
				_door(t, -0.58, 0.055, 0.076, 1.85, 2.27, ALUMINIUM)
			if _u(a) > 70.0 and w > 8.0:
				var y := top - 0.35
				_sign(t, Vector3(0.32, y, 0.106), "ВИЛКА ЛОЖКА", 7.07, 0.55, Color("283626"))
				_vilka_mark(t, Vector3(-3.68, y, 0.104))
			_cap(t, x0, x1, top, 0.078)
			_wall(t, x0, x1, 0, top, 0.035)
		elif w > 17.0 and t.basis.z.dot(Vector3(STREET.x, 0, STREET.y)) < -0.9:
			_service(t, w, top, 9)
		else:
			_panel(t, -half, half, 0, top, 0, REAR, TILE)
			_wall(t, -half, half, 0, top)
			_cap(t, -half, half, top, 0.03)
	_roof(pts, top)
	_vents(pts, top, 7)
	var penthouse := _frame(80.2, -33.82)
	_box(penthouse, Vector3(0, top + 0.42, 0), Vector3(7.3, 0.84, 2.5), REAR, TILE)
	for x: float in [-2.4, -0.80, 0.80, 2.4]:
		_panel(penthouse, x - 0.63, x + 0.63, top + 0.25, top + 0.57, 1.252, BLACK, SLATS)
	_box(penthouse, Vector3(0, top + 0.87, 0), Vector3(7.42, 0.07, 2.56), ROOF_SNOW, SNOW)
	_solid_box(penthouse, Vector3(0, top + 0.44, 0), Vector3(7.3, 0.88, 2.50), high)


func _vilka_mark(t: Transform3D, at: Vector3) -> void:
	skin.st.set_uv2(Vector2.ZERO)
	skin.st.set_uv(Vector2.ZERO)
	var mark := t * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at)
	skin.cyl(Vector3.ZERO, 0.232, 0.232, 0.045, 18, Color("4c8b26"), true, mark)
	_box(t, at + Vector3(-0.055, -0.025, 0.052), Vector3(0.032, 0.237, 0.012), WHITE)
	for x: float in [-0.084, -0.055, -0.026]:
		_box(t, at + Vector3(x, 0.072, 0.052), Vector3(0.014, 0.100, 0.012), WHITE)
	_box(t, at + Vector3(0.065, -0.028, 0.052), Vector3(0.032, 0.25, 0.012), WHITE)


func _round(top: float) -> void:
	var centre := _plan(ROUND_CENTRE.x, ROUND_CENTRE.y)
	var stone := _ring(centre, 7.19, 28)
	var band := _ring(centre, 8.02, 28)
	var glass := _ring(centre, 7.78, 28)
	var disk := _ring(centre, 9.20, 64)
	var soffit := _ring(centre, 7.67, 64)
	_ring_wall(stone, 0, 3.38, STONE_BROWN, STONE)
	_ring_wall(band, 3.24, 4.05, Color("aca699"), PLAIN)
	_annulus(band, stone, 3.24, Vector3.DOWN, CREAM, PLAIN, high)
	_annulus(band, glass, 4.05, Vector3.UP, WHITE, PLAIN, high)
	_ring_wall(disk, top - 0.105, top, Color("6c6c66"), PLAIN, false, high)
	_annulus(disk, soffit, top - 0.106, Vector3.DOWN, Color("c7c2b3"), PLAIN, high)
	_roof(disk, top)
	_vents(disk, top, 5)
	for i in glass.size():
		var j := (i + 1) % glass.size()
		var t := _edge(glass[i], glass[j])
		var half := glass[i].distance_to(glass[j]) * 0.5
		var pane := [[4.065, 7.04, ROUND_GLASS], [7.04, top - 0.115, ROUND_GLASS]]
		_curtain(t, -half, half, 0.001, 2.0 * half, pane, Color("858783"), 0.048)
		_wall(t, -half, half, 4.04, top - 0.10, 0.006, high)
		_wall(_edge(stone[i], stone[j]), -stone[i].distance_to(stone[j]) * 0.5, stone[i].distance_to(stone[j]) * 0.5, 0, 3.24)
		_wall(_edge(band[i], band[j]), -band[i].distance_to(band[j]) * 0.5, band[i].distance_to(band[j]) * 0.5, 3.24, 4.05, 0, high)
		if t.basis.z.dot(Vector3(STREET.x, 0, STREET.y)) > 0.60 and i % 4 != 0:
			var window := _edge(stone[i], stone[j])
			_window(window, 0, 2.53, 1.45, 0.45, 2, 0.012, Color("8c8e83"))
	var ohara := _round_sign_frame(-2.95, 7.48)
	_sign(ohara, Vector3(0, 3.65, 0.075), "O’HARA", 3.10, 0.69, Color("af243d"), Color.TRANSPARENT, Color("fff9ed"))
	var restaurant := _round_sign_frame(1.57, 7.88)
	_sign(restaurant, Vector3(0, 3.65, 0.073), "Аджикинежаль", 4.78, 0.68, Color("633618"))
	var mast := _point(centre, top) + Vector3(-2.2, 0, 4.40)
	_pipe(mast, mast + Vector3.UP * 1.75, 0.031, SILVER, skin)
	_pipe(mast + Vector3.UP * 1.49, mast + Vector3(0.36, 1.49, 0), 0.018, SILVER)
	_round_annex(stone)
	_roof(PackedVector2Array([_plan(63.50, -23.95), _plan(94.7, -26.0), _plan(106.5, -23.30),
		_plan(105.7, -8.35), _plan(85.7, -10.35), _plan(63.50, -12.0)]), 0.042, Color("92918d"), TILE, false)


func _round_sign_frame(u: float, v: float) -> Transform3D:
	return _frame(ROUND_CENTRE.x + u, ROUND_CENTRE.y + v, atan2(-u, v))


func _round_annex(stone: PackedVector2Array) -> void:
	var connection := _frame(88.8, -28.0)
	var c := Vector3(0, 1.69, 0)
	var s := Vector3(6.7, 3.38, 4.77)
	_box(connection, c, s, CREAM, TILE)
	_solid_box(connection, c, s)
	_box(connection, Vector3(0, 3.41, 0), Vector3(6.78, 0.06, 4.85), ROOF_SNOW, SNOW)
	# An exposed entrance under the ring, beside the lower link.
	var entry := _frame(89.3, -18.90, 0.55)
	var p := Vector3(0, 1.61, -0.48)
	var vestibule := Vector3(2.47, 3.22, 1.50)
	_box(entry, p, vestibule, BLACK, DARK_GLASS)
	_window(entry, 0, 2.21, 2.29, 0.82, 2, 0.287, ALUMINIUM)
	_door(entry, 0, 0.04, 0.294, 2.23, 2.12, ALUMINIUM)
	_solid_box(entry, p, vestibule)
	var shop := _frame(102.98, -27.85)
	var shop_c := Vector3(0, 1.69, 0)
	var shop_size := Vector3(6.89, 3.38, 9.10)
	_box(shop, shop_c, shop_size, BLACK, PLAIN)
	_solid_box(shop, shop_c, shop_size)
	for side: float in [-1.0, 1.0]:
		var front := _shift(shop, Vector3(side * shop_size.x * 0.5, 0, 0), side * PI * 0.5)
		var w := shop_size.z * 0.5
		_panel(front, -w, w, 0, 0.25, 0.012, CREAM, STONE)
		_curtain(front, -w, w, 0.018, 1.15, [[0.25, 2.70, GLASS], [2.70, 2.91, GLASS]], ALUMINIUM)
		_panel(front, -w, w, 2.91, 3.38, 0.055, Color("253f51"), SLATS)
		if side < 0.0:
			_sign(front, Vector3(0, 3.14, 0.061), "К О Л Б А", 5.46, 0.42, WHITE)
			_door(front, 0.38, 0.16, 0.081, 1.43, 2.24, BLACK)
			_stairs(_shift(front, Vector3(0.38, 0, 0.38)), 2.05, 0.57, 0.17, 2, 0.38, PAVING, false, false)
	var short := _shift(shop, Vector3(0, 0, shop_size.z * 0.5))
	var half := shop_size.x * 0.5
	_curtain(short, -half, half, 0.018, 1.07, [[0.26, 2.68, ROUND_GLASS], [2.68, 2.91, ROUND_GLASS]], ALUMINIUM)
	_panel(short, -half, half, 0.0, 0.26, 0.018, CREAM, STONE)
	_panel(short, -half, half, 2.91, 3.38, 0.055, Color("253f51"), SLATS)
	_box(shop, Vector3(0, 3.42, 0), Vector3(shop_size.x + 0.10, 0.08, shop_size.z + 0.1), ROOF_SNOW, SNOW)
	# The entire landing is outside the curved glazing. The new lobby joins it behind a closed door.
	var stairs := _frame(101.27, -15.27)
	_stairs(stairs, 2.47, 7.40, 4.06, 26, 1.33, PAVING, true)
	var top_entry := _frame(101.27, -16.60)
	_box(top_entry, Vector3(0, 5.88, -1.36), Vector3(2.47, 3.62, 2.72), Color("383b37"), ROUND_GLASS)
	_door(top_entry, 0, 4.067, 0.024, 2.08, 2.31, ALUMINIUM)
	_wall(top_entry, -1.235, 1.235, 4.06, 7.69, 0.047)
	for side: float in [-1.0, 1.0]:
		var face := _shift(top_entry, Vector3(side * 1.235, 0, -1.36), side * PI * 0.5)
		_wall(face, -1.36, 1.36, 4.06, 7.69)
	_solid_box(top_entry, Vector3(0, 7.63, -1.36), Vector3(2.47, 0.12, 2.72), high)
	_clear_outline(_rect_outline(shop, Rect2(-shop_size.x * 0.5, -shop_size.z * 0.5, shop_size.x, shop_size.z).grow(0.35)))
	if world.game_mode:
		# The overhanging upper floor doesn't occupy the surrounding ground for spawns.
		world._add_footprint({"top": 3.38}, stone)
		_box_footprint(connection, c, s)
		_box_footprint(shop, shop_c, shop_size)
		_box_footprint(entry, p, vestibule)


func _books(pts: PackedVector2Array, top: float) -> void:
	for i in pts.size():
		var a := pts[i]
		var q := pts[(i + 1) % pts.size()]
		var t := _edge(a, q)
		var half := a.distance_to(q) * 0.5
		# Edge 1 faces Tsvetnoy in beige seam tile, edge 2 is a plain white end wall.
		if i == 1:
			_panel(t, -half, half, 0, top, 0, TILE_BEIGE, SEAM_TILE)
		elif i == 2:
			_panel(t, -half, half, 0, top, 0, Color("dfe3e1"), PLAIN)
		else:
			_panel(t, -half, half, 0, top, 0, CREAM, TILE)
		_panel(t, -half, half, 0, 0.35, 0.016, STONE_GREY, STONE)
		_cap(t, -half, half, top, 0.035)
		_wall(t, -half, half, 0, top, 0.02)
		if i == 0:
			continue
		if i == 1:
			_books_street(t, half, top)
		elif i == 2:
			# Three narrow dark doors at the ground, no windows and no loading dock on this end.
			for x: float in [-half + 1.75, half - 3.7, half - 2.1]:
				_panel(t, x - 0.47, x + 0.47, 0.05, 2.25, 0.03, Color("1d1f22"))
		elif i == 3:
			# Front with the sign: glass to the ground, a white sign band, then a nearly full-height upper glass tier.
			var frame := Color("293738")
			var door := minf(3.45, half - 1.25)
			_curtain(t, -half + 0.48, door - 0.86, 0.024, 1.28,
				[[0.31, 2.98, TINTED_GLASS]], frame, 0.055, Color("506c66"))
			_curtain(t, -half + 0.48, half - 0.48, 0.024, 1.28,
				[[3.84, 5.95, TINTED_GLASS]], frame, 0.055, Color("628680"))
			_panel(t, door - 0.86, half - 0.48, 0.35, 2.98, 0.025, frame)
			_door(t, door, 0.05, 0.086, 1.72, 2.86, frame)
			_box(t, Vector3(0, 3.40, 0.09), Vector3(2.0 * half - 0.90, 0.82, 0.18), Color("e8ebee"))
			_sign(t, Vector3(0, 3.40, 0.19), "ЧИТАЙ-ГОРОД", 3.40, 0.35, Color("1f4f9a"))
			_panel(t, half - 0.48, half, 0, 3.0, 0.033, STONE_GREY, STONE)
	_roof(pts, top)
	_vents(pts, top, 2)


## Street side of the bookstore (edge 1). Local +half is the vertex next to the grocery.
func _books_street(t: Transform3D, half: float, top: float) -> void:
	# Beige pylon with two vent pipes and a box at the junction with the grocery.
	var pylon := Vector3(half - 0.8, top * 0.5, 0.3)
	_box(t, pylon, Vector3(1.6, top, 0.6), TILE_BEIGE, SEAM_TILE)
	_solid_box(t, pylon, Vector3(1.6, top, 0.6))
	_box(t, Vector3(half - 0.8, 2.6, 0.85), Vector3(1.1, 1.1, 0.5), Color("96918b"), PLAIN)
	# Upper band below the cornice: two window groups with brown frames and green glass, brick pier between.
	# The right group runs up to the pylon.
	var groups := [[-half + 0.32, -0.34], [0.34, half - 1.7]]
	for g: Array in groups:
		_panel(t, g[0] - 0.05, g[1] + 0.05, 4.45, 4.58, 0.05, Color("c9c4b8"))
		_panel(t, g[0], g[1], 4.6, 7.1, 0.03, Color("4a7062"), TINTED_GLASS)
		for i in 6:
			var x := lerpf(g[0], g[1], float(i) / 5)
			_frame_bar(t, Vector3(x, 5.85, 0.045), Vector3(0.055, 2.5, 0.06), BLACK)
		_frame_bar(t, Vector3((g[0] + g[1]) * 0.5, 6.52, 0.045), Vector3(g[1] - g[0], 0.06, 0.06), BLACK)
	_panel(t, -0.34, 0.34, 4.6, 7.1, 0.02, Color("854334"), BRICK)
	var pipe := t * Vector3(0, 0.6, 0.24)
	var elbow := t * Vector3(0, top + 0.53, 0.24)
	_pipe(pipe, elbow, 0.103, Color("494743"))
	_pipe(elbow, t * Vector3(0, top + 0.80, 0.44), 0.103, Color("494743"))
	_pipe(t * Vector3(0, top + 0.80, 0.44), t * Vector3(0, top + 0.80, 0.62), 0.103, Color("494743"))
	_loading_entry(t, half - 5.05, true)
	# Row of small dark vents under the cornice.
	for k in 15:
		var x := -half + 0.45 + k * 0.42
		_panel(t, x, x + 0.22, 7.45, 7.7, 0.03, Color("1b2326"))
	# Ground floor by the corner: white poster with a blue band, a cabinet, a dark window.
	_panel(t, -half + 0.4, -half + 1.7, 1.0, 2.4, 0.03, Color("eef0f0"))
	_panel(t, -half + 0.5, -half + 1.6, 1.9, 2.05, 0.035, Color("1f4f9a"))
	_panel(t, -half + 1.9, -half + 2.7, 0.4, 2.3, 0.03, Color("5b4a3e"))
	_panel(t, -half + 3.0, -half + 4.6, 0.9, 2.6, 0.03, Color("1d282a"), FRAMED_GLASS)
