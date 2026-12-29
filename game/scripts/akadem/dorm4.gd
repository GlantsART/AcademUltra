extends RefCounted
## Dormitory No.4 (Pirogova 8): the entrance in the inner corner of the annex, a blank annex wall with three big
## windows and pilasters, a plate by the door, snow on the annex roof and a winter-pine mural on the annex end.
## prepare() changes this record only (by OSM id) and drops the old entrance and board; build() adds the new front.
## Local space: x = -v (left when facing the door), y up, z = u (out of the door), origin on the annex wall.

const OSM := "w463272138"
const DOOR_OLD := Vector2(-307.52, -517.71)   # entrance_5 of the old layout
const SIGN_OLD := Vector2(-307.56, -517.65)   # the "Общежитие №4" board over it (kind dorm_canopy)
const ORIGIN := Vector3(-308.2, 0.0, -518.2)  # world point of the annex wall at u = 0, v = 0
const MURAL_W := 12.9                         # the annex end (v = +8.2), u from -12.9 to 0
const MURAL_H := 5.0                          # the parapet on the annex end tops it
const BACK_H := [3.4, 2.6, 4.3, 3.0, 3.8, 2.8, 4.1, 3.2, 2.9]
const FRONT_H := [1.6, 2.4, 3.3, 2.0, 2.9, 1.8, 3.1, 2.2, 2.7, 1.9, 3.3]
const RED_DOTS := [Vector3(2.2, 2.9, 0.35), Vector3(5.6, 3.6, 0.3), Vector3(8.1, 2.2, 0.45),
	Vector3(10.9, 3.9, 0.25), Vector3(6.9, 1.6, 0.28)]
const TEAL_DOTS := [Vector3(1.0, 1.6, 0.14), Vector3(3.9, 4.3, 0.12), Vector3(4.8, 0.7, 0.16),
	Vector3(7.4, 4.5, 0.1), Vector3(9.4, 1.1, 0.18), Vector3(11.2, 2.1, 0.12), Vector3(6.1, 3.2, 0.1),
	Vector3(12.2, 4.4, 0.15)]
# snow cross sections (u, y), extruded along v
const CANOPY_SNOW := [Vector2(0.0, 3.34), Vector2(0.0, 3.7), Vector2(1.5, 3.68), Vector2(2.6, 3.55),
	Vector2(3.12, 3.22), Vector2(3.2, 3.10), Vector2(3.14, 3.00), Vector2(2.95, 2.95)]
const ANNEX_SNOW := [Vector2(-1.5, 3.8), Vector2(-1.5, 4.15), Vector2(-0.3, 4.15), Vector2(0.1, 4.12),
	Vector2(0.3, 4.0), Vector2(0.33, 3.88), Vector2(0.22, 3.8)]
const TEETH := 18   # serrated front edge of the canopy sheet
const POST_U := 2.7
const POST_V := [-1.0, -3.6, -6.2]
const BEAM_BOTTOM := 2.75
const FLAG_COLORS := [Color("eeeae4"), Color("29569b"), Color("ad3338")]

const C_CONC := Color("8c8a84")
const C_TIN := Color("8e9694")
const C_TIN_RIDGE := Color("a2aaa8")
const C_TIN_GROOVE := Color("6f7876")
const C_WHITE := Color("e4e6e2")
const C_RUST := Color("7a4a2e")
const C_METAL := Color("8a8f93")
const C_BLUE := Color("5d6e7c")
const C_GLASS := Color("2a3640")
const C_BRICK_DK := Color("7a3e30")
const C_BRICK := Color("8e4a36")
const C_PVC := Color("c9ccc8")
const C_FRAME := Color("e8e8e4")
const C_BLIND := Color("b9c4c0")
const C_PILASTER := Color("a55a3a")
const C_BASE := Color("5f8a86")
const C_SNOW := Color("eef3f7")
const C_LILAC := Color("7a5c62")
const C_PLINTH := Color("6e5045")
const C_MAILBOX := Color("3e9c96")
const C_PLATE := Color("9ccfc9")
const C_ANNEX_TOP := Color("d8d4ca")
const C_SIGN_TEXT := Color("1f2a33")
const C_MURAL_BG := Color("e9eaea")
const C_SNOW_TOP := Color("f4f6f6")
const C_GREY := Color("bfc2c6")
const C_INK := Color("1b1c20")
const C_RED := Color("b8483e")
const C_TEAL := Color("1fc2ae")


## Local frame of the building: x = -v, y = up, z = u, origin on the annex wall.
static func frame() -> Transform3D:
	var x := Vector3(0.829, 0.0, 0.558).normalized()
	var z := Vector3(-0.558, 0.0, 0.829).normalized()
	return Transform3D(Basis(x, Vector3.UP, z), ORIGIN)


## Local point: u metres out of the door, v metres to the left, height y.
static func _p(u: float, v: float, y := 0.0) -> Vector3:
	return Vector3(-v, y, u)


## Local direction from its u, v, y parts.
static func _dir(du: float, dv: float, dy: float) -> Vector3:
	return Vector3(-dv, dy, du)


## Axis-aligned box given by its u, v, y extents.
static func _box(b: AkademKit.Builder, u0: float, u1: float, v0: float, v1: float,
		y0: float, y1: float, col: Color) -> void:
	b.box(_p((u0 + u1) * 0.5, (v0 + v1) * 0.5, (y0 + y1) * 0.5),
		Vector3(absf(v1 - v0), absf(y1 - y0), absf(u1 - u0)), col, Transform3D.IDENTITY, false)


## Thin square bar from point a to point c (local).
static func _bar(b: AkademKit.Builder, a: Vector3, c: Vector3, r: float, col: Color) -> void:
	var z := (c - a).normalized()
	var x := z.cross(Vector3.UP)
	if x.length() < 0.001:
		x = Vector3.RIGHT
	x = x.normalized()
	var xf := Transform3D(Basis(x, z.cross(x), z), (a + c) * 0.5)
	b.box(Vector3.ZERO, Vector3(2.0 * r, 2.0 * r, a.distance_to(c)), col, xf, false)


## Extrudes a cross section (u, y) from v0 to v1: closed sides and both end caps (v0 is the end with the larger v).
static func _extrude(b: AkademKit.Builder, section: PackedVector2Array, v0: float, v1: float, col: Color) -> void:
	var c := Vector2.ZERO
	for p in section:
		c += p
	c /= section.size()
	for i in section.size():
		var p := section[i]
		var q := section[(i + 1) % section.size()]
		var nrm := Vector2(q.y - p.y, p.x - q.x).normalized()
		if nrm.dot((p + q) * 0.5 - c) < 0.0:
			nrm = -nrm
		b.quad(_p(p.x, v0, p.y), _p(p.x, v1, p.y), _p(q.x, v1, q.y), _p(q.x, v0, q.y),
			_dir(nrm.x, 0.0, nrm.y), col)
	var idx := Geometry2D.triangulate_polygon(section)
	for k in range(0, idx.size(), 3):
		var a := section[idx[k]]
		var m := section[idx[k + 1]]
		var d := section[idx[k + 2]]
		b.tri(_p(a.x, v0, a.y), _p(m.x, v0, m.y), _p(d.x, v0, d.y), _dir(0.0, 1.0, 0.0), col)
		b.tri(_p(a.x, v1, a.y), _p(m.x, v1, m.y), _p(d.x, v1, d.y), _dir(0.0, -1.0, 0.0), col)


## Mural point: mx metres from the left end seen from outside, my up. Each layer stands 1.2 cm off the last.
static func _mp(mx: float, my: float, layer: int) -> Vector3:
	return _p(mx - MURAL_W, 8.27 + 0.012 * layer, my)


static func _spike(b: AkademKit.Builder, cx: float, half: float, h: float, layer: int, col: Color) -> void:
	b.tri(_mp(cx - half, 0.0, layer), _mp(cx + half, 0.0, layer), _mp(cx, h, layer), _dir(0.0, 1.0, 0.0), col)


static func _disc(b: AkademKit.Builder, cx: float, cy: float, r: float, layer: int, col: Color) -> void:
	for k in 8:
		var a0 := TAU * k / 8.0
		var a1 := TAU * (k + 1) / 8.0
		b.tri(_mp(cx, cy, layer), _mp(cx + r * cos(a0), cy + r * sin(a0), layer),
			_mp(cx + r * cos(a1), cy + r * sin(a1), layer), _dir(0.0, 1.0, 0.0), col)


## Data only: the old entrance and its board go, the annex wall loses its windows and turns brick.
static func prepare(map: AkademWorld) -> void:
	for record: Dictionary in map.data.buildings:
		if record.get("osm", "") == OSM and float(record.get("top", 0.0)) < 5.0:
			record["c"] = "#8E4A36"   # annex: brick
			record.ws[0][4] = 62      # entrance wall (edge 4): style 14 with the ground row blank
	var entrances: Array = map.data.get("entrances", [])   # tests build a map without these keys
	for e: Array in entrances.duplicate():
		if int(e[4]) == 5 and Vector2(e[0], e[1]).distance_to(DOOR_OLD) < 0.5:
			entrances.erase(e)
	var signs: Array = map.data.get("signs", [])
	for s: Dictionary in signs.duplicate():
		if s.get("kind", "") == "dorm_canopy" and Vector2(s.p[0], s.p[1]).distance_to(SIGN_OLD) < 1.0:
			signs.erase(s)


func build(map: AkademWorld) -> void:
	var root := Node3D.new()
	root.name = "Dorm4"
	root.transform = frame()
	root.set_meta("debris", true)
	root.set_meta("sink", 10.0)
	map.add_child(root)
	map.chunks.append(root)
	var vis := AkademKit.Builder.new()
	var walk := AkademKit.Builder.new()
	var high := AkademKit.Builder.new()
	var pole_col := AkademKit.Builder.new()
	var mural := AkademKit.Builder.new()
	_porch(vis, walk)
	_canopy(vis, high)
	_poles(vis, pole_col)
	_rails(vis)
	_doors(vis)
	_annex(vis)
	_corpus(vis)
	_mural(mural)
	var vis_mesh := vis.commit()
	var mural_mesh := mural.commit()
	var walk_faces := walk.commit().get_faces()
	var high_faces := high.commit().get_faces()
	var pole_faces := pole_col.commit().get_faces()
	var mi := map._add_mesh(vis_mesh, "DormEntrance", false, root)
	if mi:
		mi.visibility_range_end = 160.0
	mi = map._add_mesh(mural_mesh, "DormMural", false, root)
	if mi:
		mi.visibility_range_end = 160.0
	map._add_collider(root, walk_faces, Game.LAYER_WORLD | Game.LAYER_NAV, "DormPorch")
	map._add_collider(root, high_faces, Game.LAYER_WORLD, "DormCanopy")
	map._add_collider(root, pole_faces, Game.LAYER_WORLD, "DormPoles")
	var plate_text := map._sign_label("Общежитие\n№4", 0.5, 0.52, C_SIGN_TEXT, 2, 0.0035)
	plate_text.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), _p(4.2, -8.11, 1.45))
	plate_text.visibility_range_end = 30.0
	root.add_child(plate_text)
	if map.game_mode:
		_footprints(map)


## Deck, kerb, the four treads (drawn) and the flight as one walkable slope (collision).
static func _porch(vis: AkademKit.Builder, walk: AkademKit.Builder) -> void:
	_box(vis, 0.0, 1.7, -8.15, -0.75, 0.0, 0.6, C_CONC)
	_box(walk, 0.0, 1.7, -8.15, -0.75, 0.0, 0.6, C_CONC)
	_box(vis, 1.7, 3.0, -8.15, -5.1, 0.0, 0.6, C_CONC)
	_box(walk, 1.7, 3.0, -8.15, -5.1, 0.0, 0.6, C_CONC)
	for i in 3:
		var u0 := 1.7 + 0.3 * i
		_box(vis, u0, u0 + 0.3, -5.1, -0.75, 0.0, 0.45 - 0.15 * i, C_CONC)
	# 26.6 degrees from the deck edge (0.6 m) to the foot (2.9 m): no steps for the agent
	var top := [_p(1.7, -0.75, 0.6), _p(2.9, -0.75, 0.0), _p(2.9, -5.1, 0.0), _p(1.7, -5.1, 0.6)]
	walk.quad(top[0], top[1], top[2], top[3], _dir(0.5, 0.0, 1.0).normalized(), C_CONC)
	walk.tri(_p(1.7, -0.75, 0.0), _p(2.9, -0.75, 0.0), _p(1.7, -0.75, 0.6), _dir(0.0, 1.0, 0.0), C_CONC)
	walk.tri(_p(1.7, -5.1, 0.0), _p(2.9, -5.1, 0.0), _p(1.7, -5.1, 0.6), _dir(0.0, -1.0, 0.0), C_CONC)


## Corrugated sheet with closed ends, rolled snow and a support beam. The sheet and beam are solid.
static func _canopy(vis: AkademKit.Builder, high: AkademKit.Builder) -> void:
	var n := _dir(0.133, 0.0, 1.0).normalized()
	var down := -n * 0.03   # sheet thickness
	var w := 5.8 / 14.0
	for k in 14:
		var v0 := -0.8 - w * k
		var v1 := v0 - w
		var col := C_TIN_RIDGE if k % 2 == 0 else C_TIN_GROOVE
		var a := _p(0.0, v0, 3.35)
		var b := _p(0.0, v1, 3.35)
		var c := _p(3.0, v1, 2.95)
		var d := _p(3.0, v0, 2.95)
		vis.quad(a, b, c, d, n, col)
		vis.quad(a + down, b + down, c + down, d + down, -n, col)
	for v in [-0.8, -6.6]:
		var outward := _dir(0.0, 1.0 if v > -3.0 else -1.0, 0.0)
		vis.quad(_p(0.0, v, 3.35), _p(3.0, v, 2.95), _p(3.0, v, 2.95) + down, _p(0.0, v, 3.35) + down,
			outward, C_TIN)
	# collision: top and underside, so the sheet is solid from both sides
	high.quad(_p(0.0, -0.8, 3.35), _p(0.0, -6.6, 3.35), _p(3.0, -6.6, 2.95), _p(3.0, -0.8, 2.95), n, C_TIN)
	high.quad(_p(0.0, -0.8, 3.35) + down, _p(0.0, -6.6, 3.35) + down, _p(3.0, -6.6, 2.95) + down,
		_p(3.0, -0.8, 2.95) + down, -n, C_TIN)
	# serrated front edge: one tooth per 0.32 m, tips alternate 2.80 and 2.86
	var tw := 5.8 / TEETH
	var fn := _dir(1.0, 0.0, 0.0)
	for k in TEETH:
		var v0 := -0.8 - tw * k
		var tip := 2.8 if k % 2 == 0 else 2.86
		var t0 := _p(3.0, v0, 2.95)
		var t1 := _p(3.0, v0 - tw, 2.95)
		var t2 := _p(3.03, v0 - tw * 0.5, tip)
		vis.tri(t0, t1, t2, fn, C_TIN)
		vis.tri(t0, t1, t2, -fn, C_TIN)
	_box(vis, 2.96, 3.0, -6.6, -0.8, 2.92, 2.96, C_TIN)
	# The beam crosses all three posts and bites into the underside of the sheet.
	for b: AkademKit.Builder in [vis, high]:
		_box(b, POST_U - 0.1, POST_U + 0.1, -6.58, -0.82, BEAM_BOTTOM, 2.98, C_WHITE)
	# snow on top: 0.35 m at the wall, rolled over the front edge
	_extrude(vis, PackedVector2Array(CANOPY_SNOW), -0.8, -6.6, C_SNOW)


## Three white posts (collision only as thin cylinders, no navigation), rusted feet, a drainpipe.
static func _poles(vis: AkademKit.Builder, pole_col: AkademKit.Builder) -> void:
	for v: float in POST_V:
		var base := 0.6 if v < -5.1 else 0.0   # the right post sits on the deck, the others at the foot of the stairs
		var height := BEAM_BOTTOM + 0.02 - base
		vis.cyl(_p(POST_U, v, base), 0.05, 0.05, height, 6, C_WHITE)
		pole_col.cyl(_p(POST_U, v, base), 0.08, 0.08, height, 8, C_WHITE)
		_box(vis, POST_U - 0.1, POST_U + 0.1, v - 0.1, v + 0.1, base, base + 0.1, C_RUST)
	var drain_v: float = POST_V[0] - 0.15
	vis.cyl(_p(POST_U, drain_v, 0.42), 0.045, 0.045, BEAM_BOTTOM + 0.02 - 0.42, 6, C_WHITE)
	for y: float in [0.58, 2.3]:
		_bar(vis, _p(POST_U, POST_V[0], y), _p(POST_U, drain_v, y), 0.018, C_METAL)


## Two handrails with no collision: from the deck edge down to the foot of the flight.
static func _rails(vis: AkademKit.Builder) -> void:
	for v: float in [-1.0, -3.6]:
		_bar(vis, _p(1.6, v, 1.5), _p(2.9, v, 0.9), 0.02, C_METAL)
		_bar(vis, _p(1.6, v, 0.6), _p(1.6, v, 1.5), 0.02, C_METAL)
		_bar(vis, _p(2.9, v, 0.0), _p(2.9, v, 0.9), 0.02, C_METAL)


## Blue door with a dark glazed top, brick pier, light PVC door, brick column, stained-glass panel.
static func _doors(vis: AkademKit.Builder) -> void:
	_box(vis, 0.0, 0.06, -1.95, -3.2, 0.6, 2.8, C_BLUE)
	_box(vis, 0.06, 0.08, -2.05, -3.1, 1.95, 2.65, C_GLASS)
	_box(vis, 0.0, 0.08, -2.28, -2.32, 0.6, 2.8, C_GLASS)
	_box(vis, 0.0, 0.05, -3.2, -4.0, 0.6, 3.3, C_BRICK_DK)
	_box(vis, 0.0, 0.06, -4.0, -5.6, 0.6, 2.85, C_PVC)
	_box(vis, 0.06, 0.08, -4.1, -5.5, 1.25, 2.55, C_GLASS)
	_box(vis, 0.06, 0.10, -4.1, -5.5, 2.27, 2.35, C_PVC)
	_box(vis, 0.06, 0.10, -4.76, -4.68, 0.65, 2.27, C_PVC)
	_box(vis, 0.10, 0.15, -4.84, -4.80, 1.48, 1.64, C_METAL)
	_box(vis, 0.0, 0.3, -5.6, -6.1, 0.6, 2.0, C_BRICK_DK)
	_box(vis, 0.0, 0.06, -6.1, -8.15, 0.9, 2.85, C_FRAME)
	_box(vis, 0.06, 0.08, -6.2, -7.1, 1.0, 2.75, C_GLASS)
	_box(vis, 0.06, 0.08, -7.2, -8.05, 1.0, 2.75, C_GLASS)


## Annex front: three big windows with a frame, blinds, transom and two mullions; four brick pilasters;
## the base strip, the snow roll on the roof edge and the corner, the parapet on the end.
static func _annex(vis: AkademKit.Builder) -> void:
	for c: float in [5.5, 2.85, 0.23]:
		_box(vis, 0.0, 0.06, c - 1.05, c + 1.05, 3.33, 3.45, C_FRAME)
		_box(vis, 0.0, 0.06, c - 1.05, c + 1.05, 1.55, 1.67, C_FRAME)
		_box(vis, 0.0, 0.06, c - 1.05, c - 0.93, 1.55, 3.45, C_FRAME)
		_box(vis, 0.0, 0.06, c + 0.93, c + 1.05, 1.55, 3.45, C_FRAME)
		_box(vis, 0.0, 0.03, c - 0.93, c + 0.93, 1.67, 3.33, C_BLIND)
		_box(vis, 0.0, 0.06, c - 0.93, c + 0.93, 2.98, 3.04, C_FRAME)
		for m: float in [-0.35, 0.35]:
			_box(vis, 0.0, 0.06, c + m - 0.02, c + m + 0.02, 1.67, 2.98, C_FRAME)
	for c: float in [6.85, 4.18, 1.52, -1.1]:
		_box(vis, 0.0, 0.1, c - 0.275, c + 0.275, 0.0, 3.8, C_PILASTER)
	_box(vis, 0.0, 0.04, -0.75, 8.2, 0.0, 0.2, C_BASE)
	_extrude(vis, PackedVector2Array(ANNEX_SNOW), 8.2, -8.2, C_SNOW)
	_box(vis, 0.0, 1.0, -8.2, -6.6, 3.3, 3.9, C_SNOW)
	_box(vis, -MURAL_W, 0.0, 8.14, 8.26, 3.8, MURAL_H, C_ANNEX_TOP)


## Corpus wall by the door: lilac first floor on a brown plinth, two windows in it, mailbox, the plate.
static func _corpus(vis: AkademKit.Builder) -> void:
	_box(vis, 0.0, 5.6, -8.2, -8.16, 1.0, 3.6, C_LILAC)
	_box(vis, 0.0, 5.6, -8.2, -8.17, 0.0, 1.0, C_PLINTH)
	_window(vis, 0.4, 1.4, 2.0, 3.2, 1)     # narrow, two leaves, by the corner
	_window(vis, 3.5, 4.9, 2.0, 3.2, 2)     # three leaves, above the plate
	_box(vis, 0.8, 1.2, -8.2, -8.08, 1.25, 1.7, C_MAILBOX)
	_box(vis, 3.925, 4.475, -8.2, -8.12, 1.1, 1.8, C_PLATE)   # 4 cm off the lilac face, no z-fight
	_flag(vis)
	# Wall bracket and downward-facing floodlight above and right of the plate.
	_box(vis, 5.34, 5.47, -8.21, -8.14, 4.56, 4.71, C_METAL)
	_bar(vis, _p(5.405, -8.17, 4.63), _p(5.405, -7.9, 4.72), 0.025, C_SIGN_TEXT)
	_box(vis, 5.28, 5.53, -8.01, -7.78, 4.69, 4.80, C_SIGN_TEXT)
	_box(vis, 5.31, 5.50, -7.98, -7.81, 4.68, 4.70, C_FRAME)


## Tricolour on the angled wall mount, with a fold and visible faces on both sides.
static func _flag(vis: AkademKit.Builder) -> void:
	_bar(vis, _p(4.6, -8.21, 3.44), _p(4.6, -7.20, 4.45), 0.022, C_METAL)
	var top := [_p(4.6, -7.28, 4.37), _p(4.88, -7.29, 4.30), _p(5.14, -7.36, 4.11)]
	var bottom := [_p(4.6, -7.83, 3.82), _p(4.88, -7.62, 3.70), _p(5.14, -7.60, 3.51)]
	for i in 2:
		for band in FLAG_COLORS.size():
			var t0 := float(band) / FLAG_COLORS.size()
			var t1 := float(band + 1) / FLAG_COLORS.size()
			var a: Vector3 = top[i].lerp(bottom[i], t0)
			var b: Vector3 = top[i + 1].lerp(bottom[i + 1], t0)
			var c: Vector3 = top[i + 1].lerp(bottom[i + 1], t1)
			var d: Vector3 = top[i].lerp(bottom[i], t1)
			var n := (b - a).cross(d - a).normalized()
			vis.quad(a, b, c, d, n, FLAG_COLORS[band])
			vis.quad(a, b, c, d, -n, FLAG_COLORS[band])


## A window proud of a wall at v = -8.16: white frame, dark glass, mullions (1 or 2 vertical bars).
static func _window(vis: AkademKit.Builder, u0: float, u1: float, y0: float, y1: float, mullions: int) -> void:
	_box(vis, u0, u1, -8.16, -8.12, y1 - 0.08, y1, C_FRAME)
	_box(vis, u0, u1, -8.16, -8.12, y0, y0 + 0.08, C_FRAME)
	_box(vis, u0, u0 + 0.07, -8.16, -8.12, y0, y1, C_FRAME)
	_box(vis, u1 - 0.07, u1, -8.16, -8.12, y0, y1, C_FRAME)
	_box(vis, u0 + 0.07, u1 - 0.07, -8.16, -8.14, y0 + 0.08, y1 - 0.08, C_GLASS)
	for m in mullions:
		var u := u0 + (u1 - u0) * (m + 1) / (mullions + 1)
		_box(vis, u - 0.03, u + 0.03, -8.16, -8.13, y0 + 0.08, y1 - 0.08, C_FRAME)


## Own winter-pine mural: vertex colours only, so no new material. Layers keep the shapes from z-fighting.
static func _mural(b: AkademKit.Builder) -> void:
	var n := _dir(0.0, 1.0, 0.0)
	var w := MURAL_W
	b.quad(_mp(0.0, 0.0, 0), _mp(w, 0.0, 0), _mp(w, MURAL_H, 0), _mp(0.0, MURAL_H, 0), n, C_MURAL_BG)
	b.quad(_mp(0.0, 4.75, 1), _mp(w, 4.75, 1), _mp(w, MURAL_H, 1), _mp(0.0, MURAL_H, 1), n, C_SNOW_TOP)
	for i in BACK_H.size():
		_spike(b, 0.7 + 1.45 * i, 0.55, BACK_H[i], 2, C_GREY)
	for i in FRONT_H.size():
		_spike(b, 0.5 + 1.2 * i, 0.6, FRONT_H[i], 3, C_INK)
	b.quad(_mp(0.0, 0.0, 3), _mp(w, 0.0, 3), _mp(w, 1.1, 3), _mp(0.0, 1.1, 3), n, C_INK)
	for d: Vector3 in RED_DOTS:
		_disc(b, d.x, d.y, d.z, 4, C_RED)
	for d: Vector3 in TEAL_DOTS:
		_disc(b, d.x, d.y, d.z, 5, C_TEAL)


## Solid volumes for the in_building test (game mode only, like the mall): deck, kerb and the flight.
static func _footprints(map: AkademWorld) -> void:
	var xf := frame()
	var flat := Plane(Vector3.UP, 0.6)
	var slope := Plane(xf.basis * _dir(0.5, 0.0, 1.0).normalized(), xf * _p(1.7, -0.75, 0.6))
	_foot(map, xf, 0.0, 1.7, -8.15, -0.75, 0.6, flat)
	_foot(map, xf, 1.7, 3.0, -8.15, -5.1, 0.6, flat)
	_foot(map, xf, 1.7, 2.9, -5.1, -0.75, 0.6, slope)


static func _foot(map: AkademWorld, xf: Transform3D, u0: float, u1: float, v0: float, v1: float,
		top: float, plane: Plane) -> void:
	var ring := PackedVector2Array()
	for p: Vector3 in [_p(u0, v0), _p(u1, v0), _p(u1, v1), _p(u0, v1)]:
		var w := xf * p
		ring.append(Vector2(w.x, w.z))
	map._add_footprint({"base": 0.0, "top": top, "walk_plane": plane}, ring)
