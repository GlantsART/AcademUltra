extends "res://scripts/akadem/mall.gd"
## Ilyicha 8 (Dom svyazi, post office) and Ilyicha 10 (Zolotaya Dolina, lower storeys only: terrace, canopies,
## shop band, metal projection, mast). Sparks belongs to the link building between them, built here too.
## The 8-storey body of Ilyicha 10 is built by the building pass; these pieces only stand outside its walls.
## Plans and heights are estimates from the owner's photos of 29.12.2026 (tools/akadem/REFERENCES.md).
## Shares the helpers of mall.gd (panels, boxes, windows, stairs, rails, signs, roof and commit) without copying them.

const POST := "w44691753"
const POST_TOP := 8.1
const HOTEL := "w44691752"
const HOTEL_LINK := "w72016476"
const WING_WEST := "w176437541"
const WING_EAST := "w176437550"
const BRICK_SAND := Color("d9c299")
const BRICK_BACK := Color("d2b58c")
const PLINTH := Color("56595a")
const GLASS_TEAL := Color("4c766e")
const FRAME_DARK := Color("273437")
const FRAME_WHITE := Color("e6ebe8")
const BLUE_CANOPY := Color("244d9b")
const CANOPY_GREY := Color("bfc9ca")
const VESTIBULE := Color("828a8f")
const DOOR_RED := Color("482c32")
const PIPE_RUST := Color("b54e27")
const SIGN_POST := Color("214675")
const SIGN_VTB := Color("28618b")
const SIGN_OZON := Color("a14188")
const SIGN_WB := Color("d72d79")
const WOOD := Color("976642")
const IRON := Color("252a2c")
const STEEL := Color("8ca0a3")
const TAHU_RED := Color("bf2839")
const BELT := Color("d1ccad")
const GREEN_PANEL := Color("14674d")
const MAST_RED := Color("804349")
const SPARKS_RED := Color("c12131")
const SPARKS_FRIEZE := Color("a3ae98")
const SHOP_GLASS := Color("476362")
const DOOR_DARK := Color("172629")
const PLATE_BLUE := Color("126699")

## Terrace geometry, metres. Local frame on the SW end v0-v3: u from v0 along the wall, d outward.
const TERRACE_U0 := -5.44
const TERRACE_U1 := 11.61
const TERRACE_H := 1.1      # door threshold level
const TERRACE_D := 2.2      # depth from the wall
const MARCH_U := [-4.6, 4.04, 9.3]
const MARCH_W := 2.0
const MARCH_RUN := 1.6   # ends at d about 3.75, the sidewalk kerb is at about 3.95


## Before the walls are built: take the outlines out of the default pass where a flag says so, and drop the
## automatic entrances, roof props and signs on the outlines of the post office, the hotel and the link.
static func prepare(map: AkademWorld) -> void:
	# The wings of the hotel get their own arcades and ducts (_hotel_wings); their automatic name board is dropped.
	var wings: Array[PackedVector2Array] = []
	for record: Dictionary in map.data.buildings:
		if record.get("osm", "") in [WING_WEST, WING_EAST]:
			wings.append(AkademWorld._pts(record.v))
	for record: Dictionary in map.data.buildings:
		var osm: String = record.get("osm", "")
		if osm == POST:
			var polygon := AkademWorld._pts(record.v)
			if polygon.size() != 6:
				push_warning("Ilyicha 8: OSM outline changed")
				continue
			record.merge({"ilyicha8": true, "top": POST_TOP, "roof": "flat", "ws": [], "a": "",
				"c": "#D9C299", "c2": "#D9C299", "c3": "#56595A"}, true)
		if osm == POST or osm == HOTEL or osm == HOTEL_LINK:
			var outlines: Array[PackedVector2Array] = [AkademWorld._pts(record.v)]
			for r: Array in map.data.roofprops.duplicate():
				if _near_outlines(Vector2(r[0], r[2]), outlines, 0.01):
					map.data.roofprops.erase(r)
			for e: Array in map.data.entrances.duplicate():
				if _near_outlines(Vector2(e[0], e[1]), outlines, 0.24):
					map.data.entrances.erase(e)
			for s: Dictionary in map.data.signs.duplicate():
				var at := Vector2(s.p[0], s.p[1])
				if _near_outlines(at, outlines, 0.21) or _near_outlines(at, wings, 0.6):
					map.data.signs.erase(s)


func build(map: AkademWorld) -> void:
	world = map
	material = ShaderMaterial.new()
	material.shader = FINISH
	sign_font = FontVariation.new()
	sign_font.base_font = ThemeDB.fallback_font
	sign_font.variation_embolden = 1.2
	for record: Dictionary in map.data.buildings:
		if record.get("ilyicha8", false):
			_post(record)
	var hotel := _find(map, HOTEL)
	if not hotel.is_empty():
		_hotel(hotel, _find(map, HOTEL_LINK))


static func _find(map: AkademWorld, osm: String) -> Dictionary:
	for record: Dictionary in map.data.buildings:
		if record.get("osm", "") == osm:
			return record
	return {}


## One root per block: builders, centre at the outline's centroid, commit at the end.
func _begin(name: String, pts: PackedVector2Array) -> Vector2:
	var centre := Vector2.ZERO
	for p in pts:
		centre += p
	centre /= pts.size()
	root = Node3D.new()
	root.name = name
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
	return centre


func _post(record: Dictionary) -> void:
	var pts := AkademWorld._pts(record.v)
	_begin("PostOffice8", pts)
	var top: float = record.top
	for i in pts.size():
		var a := pts[i]
		var q := pts[(i + 1) % pts.size()]
		var t := _side(a, q, pts)
		var len := a.distance_to(q)
		# Brick shell with a dark plinth and a flat coping; walls collide along the whole outline.
		_panel(t, 0.0, len, 0.0, top, 0.0, BRICK_BACK if i == 3 else BRICK_SAND, BRICK)
		_panel(t, 0.0, len, 0.0, 0.4, 0.025, PLINTH, STONE)
		_wall(t, 0.0, len, 0.0, top, 0.0)
		_cap(t, 0.0, len, top, 0.05, Color("555958"))
	_roof(pts, top)
	# Ilyicha front: edge v1-v2, local x runs from v2 back to v1 (see _front). Tsvetnoy back: v4-v3, from v4.
	_front(_side(pts[1], pts[2], pts), pts[1].distance_to(pts[2]), top)
	_back(_side(pts[4], pts[3], pts))
	_commit_parts()


## Right-handed local frame on the wall a-q: z points out of the outline, x runs along the wall.
## The origin is the end the x axis starts from, so local x = 0 is always at that end.
func _side(a: Vector2, q: Vector2, poly: PackedVector2Array) -> Transform3D:
	var d := (q - a).normalized()
	var n := outward(a, q, poly)
	var z := Vector3(n.x, 0, n.y)
	var x := Vector3(z.z, 0, -z.x)
	var origin := a if x.x * d.x + x.z * d.y > 0.0 else q
	return Transform3D(Basis(x, Vector3.UP, z), _point(origin, 0.0))


## Ilyicha front. Positions are given as a = metres from v1 along the wall (v1 -> v2); the frame here runs
## from v2, so local x = len - a. A tall glazed band from a=1.8 to 41.5, brick above and below, the small
## two-tier window zone at the far end (a 42-48), the entrance vestibule with its blue canopy, and the
## four signs above the glass.
func _front(t: Transform3D, len: float, top: float) -> void:
	var g0: float = len - 41.5
	var g1: float = len - 1.8
	var bays := roundi((g1 - g0) / 2.5)
	for i in bays:
		var a := lerpf(g0, g1, float(i) / bays)
		var b := lerpf(g0, g1, float(i + 1) / bays)
		var tint := GLASS_TEAL.darkened(0.15) if i % 4 < 2 else GLASS_TEAL
		_panel(t, a, b, 0.9, 5.45, 0.02, tint, TINTED_GLASS)
		if i % 5 == 1:
			_panel(t, a + 0.08, b - 0.08, 2.0, 4.27, 0.026, tint.lightened(0.16), SLATS)
		_frame_bar(t, Vector3(a, 3.175, 0.037), Vector3(0.079, 4.55, 0.055), FRAME_DARK)
		_frame_bar(t, Vector3((a + b) * 0.5, 2.62, 0.034), Vector3(0.034, 3.44, 0.047), FRAME_DARK)
	_frame_bar(t, Vector3(g1, 3.175, 0.037), Vector3(0.079, 4.55, 0.055), FRAME_DARK)
	_frame_bar(t, Vector3((g0 + g1) * 0.5, 4.34, 0.037), Vector3(g1 - g0, 0.060, 0.055), FRAME_DARK)
	_frame_bar(t, Vector3((g0 + g1) * 0.5, 5.45, 0.035), Vector3(g1 - g0, 0.08, 0.06), FRAME_DARK)
	_frame_bar(t, Vector3((g0 + g1) * 0.5, 0.9, 0.035), Vector3(g1 - g0, 0.08, 0.06), FRAME_DARK)
	# Two-tier windows at the hotel end: two white frames per row, a short grey-green canopy between the rows.
	for a: float in [43.4, 45.6]:
		_window(t, len - a, 3.6, 1.5, 1.4, 2, 0.02, FRAME_WHITE)
		_window(t, len - a, 5.9, 1.5, 1.4, 2, 0.02, FRAME_WHITE)
	_box(t, Vector3(len - 44.5, 5.3, 0.4), Vector3(4.5, 0.12, 0.8), Color("7d8c86"))
	# Entrance vestibule (a 10.5-16.9, 1.8 m out, 2.85 m high) with two dark-red doors.
	var vest := Vector3(len - 13.7, 1.425, 0.9)
	_box(t, vest, Vector3(6.4, 2.85, 1.8), VESTIBULE)
	_solid_box(t, vest, Vector3(6.4, 2.85, 1.8))
	for a: float in [13.1, 14.9]:
		var dx: float = len - a
		_panel(t, dx - 0.52, dx + 0.52, 0.0, 2.1, 1.81, DOOR_RED)
		_panel(t, dx - 0.4, dx + 0.4, 0.25, 1.9, 1.82, WINDOW, GLASS)
		_frame_bar(t, Vector3(dx + 0.31, 0.97, 1.85), Vector3(0.045, 0.26, 0.072), FRAME_WHITE)
		_panel(t, dx - 0.32, dx - 0.11, 1.4, 1.56, 1.84, FRAME_WHITE)
	_ramp(_shift(t, Vector3(len - 13.1, 0, 1.78)), 1.10, 0.65, 0.09, PLINTH)
	# One wide blue canopy over both doors: blue front band, grey underside, snow on top.
	var cx: float = len - 14.0
	_box(t, Vector3(cx, 2.95, 1.3), Vector3(7.4, 0.3, 2.6), BLUE_CANOPY)
	_box(t, Vector3(cx, 2.78, 1.3), Vector3(7.4, 0.04, 2.6), CANOPY_GREY)
	_box(t, Vector3(cx, 3.12, 1.3), Vector3(7.4, 0.04, 2.6), ROOF_SNOW, SNOW)
	# Signs in one line above the glass, plain text on plain colour, no logos.
	_sign(t, Vector3(len - 14.0, 6.55, 0.02), "ПОЧТА РОССИИ", 2.9, 0.60, WHITE, SIGN_POST)
	_sign(t, Vector3(len - 11.35, 6.55, 0.02), "ВТБ", 1.25, 0.43, WHITE, SIGN_VTB)
	_sign(t, Vector3(len - 9.25, 6.55, 0.02), "OZON", 2.2, 0.63, WHITE, SIGN_OZON)
	_sign(t, Vector3(len - 5.55, 6.55, 0.02), "WILDBERRIES", 3.6, 0.48, SIGN_WB)
	# Apron in front of the entrance stays free of trees and props.
	_clear_outline(_rect_outline(t, Rect2(len - 19.0, 1.8, 10.0, 2.8).grow(0.3)))


## Tsvetnoy back (local x from v4): six tall dark windows, one orange pipe, plain brick between.
func _back(t: Transform3D) -> void:
	for x: float in [3.6, 5.9, 8.1, 10.3, 12.6, 14.8]:
		_window(t, x, 4.0, 1.6, 1.85, 2, 0.02, FRAME_DARK)
	_pipe(t * Vector3(6.7, 2.7, 0.3), t * Vector3(6.7, 7.3, 0.3), 0.075, PIPE_RUST)
	for y: float in [3.15, 6.65]:
		_box(t, Vector3(6.7, y, 0.015), Vector3(0.19, 0.19, 0.05), PIPE_RUST)
		_pipe(t * Vector3(6.7, y, 0.02), t * Vector3(6.7, y, 0.30), 0.045, PIPE_RUST)


## Ilyicha 10, lower storeys only. Local frame on the short SW side v0-v3 (u from v0, d outward to Tsvetnoy).
## The body of the building stays where the building pass puts it; everything here stands outside its walls.
## Terrace: deck top at the door threshold (TERRACE_H), on open dark posts; the space under it is closed by a
## collision-only box. Three marches go DOWN from the outer edge to the snow, outside the sidewalk (d up to about 3.75).
func _hotel(record: Dictionary, link: Dictionary) -> void:
	var pts := AkademWorld._pts(record.v)
	var centre := _begin("Ilyicha10", pts)
	var top: float = record.top
	var t := _side(pts[0], pts[3], pts)
	var span := Vector3(TERRACE_U1 - TERRACE_U0, TERRACE_H, TERRACE_D)
	var mid := Vector3((TERRACE_U0 + TERRACE_U1) * 0.5, TERRACE_H * 0.5, TERRACE_D * 0.5)
	# The upper face joins the slopes without a vertical lip in the stair openings.
	var heel := TERRACE_D - 0.05
	walk.quad(t * Vector3(TERRACE_U0, TERRACE_H, 0), t * Vector3(TERRACE_U1, TERRACE_H, 0),
		t * Vector3(TERRACE_U1, TERRACE_H, heel), t * Vector3(TERRACE_U0, TERRACE_H, heel), Vector3.UP, WHITE)
	var closure := heel - 0.65
	_solid_box(t, Vector3(mid.x, mid.y, closure * 0.5), Vector3(span.x, TERRACE_H, closure))
	var start := TERRACE_U0
	for u: float in MARCH_U:
		var end := u - MARCH_W * 0.5
		if end > start:
			_solid_box(t, Vector3((start + end) * 0.5, mid.y, TERRACE_D * 0.5),
				Vector3(end - start, TERRACE_H, TERRACE_D))
		start = u + MARCH_W * 0.5
	_solid_box(t, Vector3((start + TERRACE_U1) * 0.5, mid.y, TERRACE_D * 0.5),
		Vector3(TERRACE_U1 - start, TERRACE_H, TERRACE_D))
	_box_footprint(t, mid, span, true)
	# Visible deck: boards on top, open dark posts underneath (ground and shadow show through).
	_box(t, Vector3(mid.x, TERRACE_H - 0.06, mid.z), Vector3(span.x, 0.12, TERRACE_D), WOOD, SLATS)
	var i := 0
	while TERRACE_U0 + 0.2 + i * 2.0 < TERRACE_U1 - 0.1:
		var u := TERRACE_U0 + 0.2 + i * 2.0
		_pipe(t * Vector3(u, 0.0, 0.12), t * Vector3(u, TERRACE_H - 0.12, 0.12), 0.05, IRON)
		_pipe(t * Vector3(u, 0.0, TERRACE_D - 0.12), t * Vector3(u, TERRACE_H - 0.12, TERRACE_D - 0.12), 0.05, IRON)
		i += 1
	# Three marches: origin on the ground, the top edge at the deck's outer edge.
	for uc: float in MARCH_U:
		var march := _shift(t, Vector3(uc, 0.0, heel))
		_stairs(march, MARCH_W, MARCH_RUN, TERRACE_H, 8, 0.0, WOOD)
	# Railing along the outer edge: dark posts, a wooden top rail, a dark bar; gaps where the marches leave.
	var x := TERRACE_U0
	for uc: float in MARCH_U:
		_edge_rail(t, x, uc - MARCH_W * 0.5 - 0.1)
		x = uc + MARCH_W * 0.5 + 0.1
	_edge_rail(t, x, TERRACE_U1)
	# Opaque piers mask the standard glazing only below the belt.
	_panel(t, TERRACE_U0, TERRACE_U1, 0.04, 4.31, 0.032, Color("e0c18b"), BRICK)
	for u: float in [-3.3, -1.1, 5.75]:
		_shop_glass(t, u - 0.85, u + 0.85, TERRACE_H, 4.29, 0.044)
	for u: float in [2.4, 9.1]:
		_panel(t, u - 0.95, u + 0.95, TERRACE_H, 4.29, 0.043, DOOR_DARK)
		_shop_glass(t, u - 0.92, u + 0.92, TERRACE_H + 2.14, 4.29, 0.05)
		_door(t, u, TERRACE_H, 0.077, 1.78, 2.10, FRAME_DARK)
	# Light belt, one continuous strip over all openings (top of the openings is 4.3, belt 4.3-4.65).
	_box(t, Vector3(3.085, 4.475, 0.125), Vector3(17.05, 0.35, 0.25), BELT)
	# Large snow canopy over the middle window on posts, black marquee over the door.
	_box(t, Vector3(5.75, 3.35, 1.1), Vector3(4.1, 0.12, 2.2), IRON)
	_box(t, Vector3(5.75, 3.44, 1.1), Vector3(4.14, 0.04, 2.2), ROOF_SNOW, SNOW)
	for u: float in [5.35, 7.6]:
		var post := Vector3(u, (TERRACE_H + 3.30) * 0.5, 2.1)
		_box(t, post, Vector3(0.08, 3.30 - TERRACE_H, 0.08), IRON)
		_solid_box(t, post, Vector3(0.08, 3.30 - TERRACE_H, 0.08), high)
	_box(t, Vector3(9.15, 3.05, 0.4), Vector3(2.0, 0.3, 0.8), BLACK)
	_box(t, Vector3(9.15, 3.22, 0.4), Vector3(2.02, 0.04, 0.82), ROOF_SNOW, SNOW)
	# Metal projection with the red «Teahupoo» sign and the blue «10» plate at its left end.
	_box(t, Vector3(-2.72, 4.28, -0.20), Vector3(5.44, 1.17, 0.48), BRICK_SAND, BRICK)
	_box(t, Vector3(-2.72, 5.05, 0.24), Vector3(5.44, 0.9, 0.72), STEEL, METAL)
	_sign(t, Vector3(-2.5, 5.05, 0.62), "Teahupoo\nCOFFEE", 1.7, 0.95, TAHU_RED)
	_sign(t, Vector3(-5.02, 3.80, 0.055), "10", 0.42, 0.62, WHITE, PLATE_BLUE)
	# Small red sign on the brick left of the middle window.
	_sign(t, Vector3(0.8, 3.25, 0.045), "SPOT&CHOO'S", 0.65, 0.2, Color("c0392b"))
	_parking_front(_side(pts[0], pts[1], pts), _side(pts[1], pts[2], pts), pts[1].distance_to(pts[2]))
	_hotel_wings(t, _find(world, "w176437541"), _find(world, "w176437550"))
	_roof_mast(pts, centre, top)
	if not link.is_empty():
		_sparks(link)
	_commit_parts()


## Railing along the outer edge of the deck between u0 and u1.
func _edge_rail(t: Transform3D, u0: float, u1: float) -> void:
	if u1 - u0 < 0.1:
		return
	var n := maxi(1, ceili((u1 - u0) / 1.5))
	for k in n + 1:
		var u := u0 + (u1 - u0) * float(k) / n
		_pipe(t * Vector3(u, TERRACE_H, TERRACE_D - 0.06), t * Vector3(u, TERRACE_H + 0.95, TERRACE_D - 0.06), 0.03, IRON)
	_pipe(t * Vector3(u0, TERRACE_H + 0.45, TERRACE_D - 0.06), t * Vector3(u1, TERRACE_H + 0.45, TERRACE_D - 0.06), 0.02, IRON)
	_box(t, Vector3((u0 + u1) * 0.5, TERRACE_H + 0.95, TERRACE_D - 0.06), Vector3(u1 - u0, 0.07, 0.07), WOOD)
	_wall(t, u0, u1, TERRACE_H + 0.16, TERRACE_H + 0.97, TERRACE_D - 0.06, high)


func _shop_glass(t: Transform3D, x0: float, x1: float, y0: float, y1: float, z: float) -> void:
	_panel(t, x0, x1, y0, y1, z, SHOP_GLASS.darkened(0.3), TINTED_GLASS)
	# Two thin mullions in the thirds of the pane.
	for k: float in [1.0 / 3.0, 2.0 / 3.0]:
		_frame_bar(t, Vector3(lerpf(x0, x1, k), (y0 + y1) * 0.5, z + 0.012), Vector3(0.04, y1 - y0, 0.05), FRAME_DARK)
	_frame_bar(t, Vector3((x0 + x1) * 0.5, y1 - 0.05, z + 0.015),
		Vector3(x1 - x0, 0.05, 0.044), FRAME_DARK)


func _parking_front(nw: Transform3D, ne: Transform3D, end_len: float) -> void:
	var rail_color := Color("c5cecb")
	# Corner glazing and continuous sheet-metal header below the hotel windows.
	for face in [[nw, 22.0], [ne, end_len]]:
		var t: Transform3D = face[0]
		var w: float = face[1]
		_panel(t, 0, w, 0.06, 3.83, 0.042, SHOP_GLASS, TINTED_GLASS)
		var n := roundi(w / 1.5)
		for j in n + 1:
			var x := w * float(j) / n
			if t == nw and (absf(x - 3.0) < 1.06 or absf(x - 15.5) < 1.06):
				continue
			_frame_bar(t, Vector3(x, 1.94, 0.057), Vector3(0.052, 3.75, 0.054), rail_color)
		_frame_bar(t, Vector3(w * 0.5, 3.05, 0.066), Vector3(w, 0.064, 0.055), rail_color)
		_box(t, Vector3(w * 0.5, 4.15, 0.31), Vector3(w, 0.65, 0.64), BELT, VERTICAL_SLATS)
		_box(t, Vector3(w * 0.5, 3.83, 0.34), Vector3(w, 0.07, 0.70), WHITE)
	_box(nw, Vector3(-0.30, 4.15, 0.31), Vector3(0.61, 0.65, 0.64), BELT, VERTICAL_SLATS)
	_box(nw, Vector3(15.5, 4.14, 0.642), Vector3(10, 0.53, 0.048), GREEN_PANEL)
	_sign(nw, Vector3(15.5, 4.14, 0.671), "ЗОЛОТАЯ ДОЛИНА", 7.0, 0.38, Color("e9dfb0"))
	for x: float in [3.0, 15.5]:
		_door(nw, x, 0.80, 0.11, 2.05, 2.18, FRAME_WHITE)
	var slab := Vector3(21.5, 0.80, 2.24)
	var platform := Vector3(11.0, 0.40, 1.12)
	_box(nw, platform, slab, STONE_GREY, STONE)
	_solid_box(nw, platform, slab)
	_box_footprint(nw, platform, slab, true)
	# The ramp runs parallel to the facade and meets its own level landing past the upper lip.
	var ramp := Transform3D(Basis(nw.basis.z, Vector3.UP, -nw.basis.x), nw * Vector3(13.0, 0, 3.10))
	_ramp(ramp, 1.70, 11.8, 0.80, PAVING)
	var landing := Vector3(13.75, 0.40, 3.10)
	var landing_size := Vector3(1.50, 0.80, 1.74)
	_box(nw, landing, landing_size, PAVING, STONE)
	_solid_box(nw, landing, landing_size)
	_box_footprint(nw, landing, landing_size, true)
	_stairs(_shift(nw, Vector3(17.45, 0, 2.23)), 4.35, 1.65, 0.80, 5, 0.0, PAVING, false, false)
	for span in [[0.26, 13.0], [14.5, 15.27], [19.63, 21.75]]:
		_parking_rail(nw, Vector3(span[0], 0.8, 2.23), Vector3(span[1], 0.8, 2.23))
	_parking_rail(nw, Vector3(1.2, 0, 3.94), Vector3(13.0, 0.8, 3.94))
	_parking_rail(nw, Vector3(13.0, 0.8, 3.94), Vector3(14.5, 0.8, 3.94))
	_clear_outline(_rect_outline(nw, Rect2(0.25, 0.0, 21.5, 3.94)))


func _parking_rail(t: Transform3D, a: Vector3, b: Vector3) -> void:
	var p := t * a
	var q := t * b
	for y: float in [0.45, 0.90]:
		_pipe(p + Vector3.UP * y, q + Vector3.UP * y, 0.026, FRAME_WHITE)
	var n := ceili(p.distance_to(q) / 1.9)
	for i in n + 1:
		var at := p.lerp(q, float(i) / n)
		_pipe(at, at + Vector3.UP * 0.9, 0.031, FRAME_WHITE)
	high.quad(p + Vector3.UP * 0.15, q + Vector3.UP * 0.15,
		q + Vector3.UP * 0.9, p + Vector3.UP * 0.9, (q - p).cross(Vector3.UP).normalized(), WHITE)


func _hotel_wings(terrace: Transform3D, west: Dictionary, east: Dictionary) -> void:
	if not west.is_empty():
		var pts := AkademWorld._pts(west.v)
		var t := _side(pts[1], pts[2], pts)
		var top: float = west.top
		for x: float in [4.6, 8.1, 11.6, 15.1]:
			var arch := PackedVector2Array([Vector2(x - 1.39, 0.55), Vector2(x + 1.39, 0.55)])
			for i in 9:
				var q := Vector2.from_angle(PI * float(i) / 8)
				arch.append(Vector2(x, 2.3) + q * 1.39)
			for i in range(1, arch.size() - 1):
				skin.st.set_uv2(Vector2(PLAIN, 0))
				skin.st.set_uv(Vector2.ZERO)
				skin.tri(t * Vector3(arch[0].x, arch[0].y, 0.035), t * Vector3(arch[i].x, arch[i].y, 0.035),
					t * Vector3(arch[i + 1].x, arch[i + 1].y, 0.035), t.basis.z, FRAME_WHITE)
			_panel(t, x - 1.05, x + 1.05, 0.69, 2.78, 0.048, Color("236693"), TINTED_GLASS)
			_frame_bar(t, Vector3(x, 1.74, 0.058), Vector3(0.06, 2.09, 0.045), FRAME_WHITE)
		_box(t, Vector3(9.85, 0.72, 0.36), Vector3(13.4, 0.13, 0.72), Color("236693"))
		for x: float in [20.4, 21.8]:
			var c := Vector3(x, top * 0.5 + 0.56, 0.29)
			_box(t, c, Vector3(0.60, top + 0.40, 0.56), STEEL, METAL)
			_box(t, Vector3(x, top + 0.86, -0.35), Vector3(0.60, 0.58, 1.83), STEEL, METAL)
			_solid_box(t, c, Vector3(0.60, top + 0.40, 0.56), high)
	if not east.is_empty():
		var pts := AkademWorld._pts(east.v)
		var end := 11.61 + pts[0].distance_to(pts[3])
		_panel(terrace, 11.61, end, 0, float(east.top), 0.035, BRICK_SAND, BRICK)
		_panel(terrace, 12.74, 14.32, 0.13, 2.31, 0.048, Color("31778a"), VERTICAL_SLATS)
		_panel(terrace, 12.66, 14.40, 2.46, 3.02, 0.05, BLACK, VERTICAL_SLATS)
		_box(terrace, Vector3(13.53, 2.37, 0.27), Vector3(1.92, 0.11, 0.56), STEEL, METAL)


## Point on the roof plane: s metres from v1 along the long NW wall (v1 -> v0), inset towards the centre.
func _roof_point(pts: PackedVector2Array, centre: Vector2, s: float, inset: float, y: float) -> Vector3:
	var p := pts[1] + (pts[0] - pts[1]).normalized() * s
	p += (centre - p).normalized() * inset
	return _point(p, y)


## Red lattice mast on the roof (four legs, three rings) at s≈13, and a thin grey antenna at s≈28.
func _roof_mast(pts: PackedVector2Array, centre: Vector2, top: float) -> void:
	var base := _roof_point(pts, centre, 13.0, 1.5, top)
	var h := 6.5
	var k := 0.5
	var corners: Array[Vector3] = [Vector3(-k, 0, -k), Vector3(k, 0, -k), Vector3(k, 0, k), Vector3(-k, 0, k)]
	for c: Vector3 in corners:
		_pipe(base + c, base + c + Vector3(0, h, 0), 0.05, MAST_RED)
	for y: float in [2.0, 4.0, h]:
		for i in 4:
			var p := base + corners[i] + Vector3(0, y, 0)
			var q := base + corners[(i + 1) % 4] + Vector3(0, y, 0)
			_pipe(p, q, 0.03, MAST_RED)
	var ant := _roof_point(pts, centre, 28.0, 1.5, top)
	_pipe(ant, ant + Vector3(0, 3.0, 0), 0.035, Color("858a8c"))


## Sparks: canopy with a pale green frieze and red sign over a 9 m run on the link's north-east side (v2-v3),
## three dark tall windows and a door on the wall behind, posts on the outer edge.
func _sparks(link: Dictionary) -> void:
	var lp := AkademWorld._pts(link.v)
	var t := _side(lp[2], lp[3], lp)
	_panel(t, 0.0, lp[2].distance_to(lp[3]), 0.0, float(link.top), 0.028, BRICK_BACK, BRICK)
	_box(t, Vector3(5.5, 3.45, 2.40), Vector3(9.0, 0.9, 0.24), SPARKS_FRIEZE)
	_sign(t, Vector3(3.0, 3.59, 2.53), "Sparks", 2.2, 0.6, SPARKS_RED)
	_box(t, Vector3(5.5, 3.05, 1.25), Vector3(9.0, 0.12, 2.5), IRON)
	var slab := Vector3(9.0, 0.16, 2.70)
	var floor_at := Vector3(5.5, 0.08, 1.34)
	_box(t, floor_at, slab, CANOPY_GREY, PAVERS)
	_solid_box(t, floor_at, slab)
	_box_footprint(t, floor_at, slab, true)
	for u: float in [1.08, 5.5, 9.88]:
		var post := Vector3(u, 1.55, 2.38)
		var size := Vector3(0.075, 2.9, 0.075)
		_frame_bar(t, post, size, CANOPY_GREY)
		_solid_box(t, post, size)
	for j in 9:
		_box(t, Vector3(1.55 + 0.98 * j, 2.97, 2.12), Vector3(0.085, 0.065, 0.085),
			Color("f8b66b"), WARM_LAMP, trim)
	for u: float in [1.6, 4.2, 6.8]:
		_panel(t, u, u + 1.4, 0.6, 2.8, 0.041, Color("222b2c"), GLASS)
	_door(t, 9.18, 0.16, 0.055, 1.36, 2.16, FRAME_DARK)
