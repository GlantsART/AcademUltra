extends RefCounted
## Two small campus objects outside the generic shell: the abandoned ski base w130632695 (two storeys of grey-beige
## brick, a concrete gallery on its south face, boarded openings) and a white guard booth at (-357,-401), 6 m along x
## and 4.5 m along z, high side to the south, with two steel pipes on the south wall, a door and a mesh fence with
## a gate. prepare() flags the base record and clears the trees inside both; build() draws each as its own shell in
## local space, with simple box colliders.

const BASE := "w130632695"
const BASE_H := 6.3

const BRICK := Color("9c8d74")           # old grey-brown brick
const BRICK_DK := Color("8e8169")        # plinth, cornices
const WIN := Color("2d373d")
const WIN_FRAME := Color("d8d2c4")
const NICHE := Color("2b2e31")           # dark ground-floor niches on the south face
const CONCRETE_COL := Color("7d7566")    # concrete columns and the gallery deck
const GALLERY_UNDER := Color("4a4538")   # shaded underside of the gallery
const SHIELDS := [Color("c8602a"), Color("c6bb9f"), Color("bdb196"), Color("2e5a54")]   # boards over the upper openings, west to east
const PATCH_BLUE := Color("2e4e78")
const PATCH_BRICK := Color("8a5540")
const SNOW := Color("eef3f7")

const BOOTH := Vector2(-357.0, -401.0)
const BOOTH_HX := 3.0                    # half width along x: 6 m
const BOOTH_HZ := 2.25                   # half depth along z: 4.5 m
const BOOTH_LOW := 5.0                   # north wall (-z) and the low end of the roof
const BOOTH_HIGH := 6.5                  # south wall (+z) and the high end of the roof
const BOOTH_OVER := 0.3                  # roof overhang
const BOOTH_WHITE := Color("eceeea")
const DOOR := Color("a9aca4")            # grey-beige door on the south wall
const STEEL := Color("b9c0c6")
const FENCE := Color("1f3d2b")           # dark green mesh posts and rails
const FENCE_BAR := Color("2b4f3a")
const FENCE_E := 4.5                     # east fence line x; the south fence runs from -FENCE_E to FENCE_E
const FENCE_S := 4.0                     # fence line z (east fence z range and south fence line)
const GATE_HALF := 0.65                  # gate centred on the door, 1.3 m wide
const FENCE_H := 1.8
const FENCE_STEP := 1.2                  # sparse bars: the fence is see-through


## Before the generic buildings: flag the base record (the generic walls skip it) and cut the trees on both sites.
static func prepare(map: AkademWorld) -> void:
	var rings := []
	for rec: Dictionary in map.data.buildings:
		if rec.get("osm", "") == BASE:
			rec.merge({"campus_small": true, "top": BASE_H}, true)
			rings.append(_grow(AkademWorld._pts(rec.v), 0.6))
	rings.append(_booth_ring())
	_clear_trees(map, rings)


func build(map: AkademWorld) -> void:
	for rec: Dictionary in map.data.buildings:
		if rec.get("campus_small", false):
			_base(map, rec)
	_booth(map)


## Outline grown by d (mitred); falls back to the outline itself.
static func _grow(poly: PackedVector2Array, d: float) -> PackedVector2Array:
	var o := Geometry2D.offset_polygon(poly, d, Geometry2D.JOIN_MITER)
	if o.size() == 1:
		return o[0]
	return poly


## Rectangle around the booth and its fence, in world plan coordinates.
static func _booth_ring() -> PackedVector2Array:
	var x0 := BOOTH.x - BOOTH_HX - 0.5
	var x1 := BOOTH.x + FENCE_E + 0.5
	var z0 := BOOTH.y - BOOTH_HZ - 0.5
	var z1 := BOOTH.y + FENCE_S + 0.5
	return PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])


## Removes the trees whose centre lies inside one of the rings; the rest of data.trees stays as it is.
static func _clear_trees(map: AkademWorld, rings: Array) -> void:
	if not map.data.has("trees"):
		return
	var trees: Array = map.data["trees"]
	var kept := []
	for i in range(0, trees.size() - 4, 5):
		var p := Vector2(float(trees[i]), float(trees[i + 1]))
		var inside := false
		for r in rings:
			if Geometry2D.is_point_in_polygon(p, r):
				inside = true
				break
		if not inside:
			kept.append_array(trees.slice(i, i + 5))
	map.data["trees"] = kept


## One quad on an outline edge: distances s0..s1 from a, heights y0..y1, pushed out by off along nrm.
static func _face(b: AkademKit.Builder, a: Vector2, e: Vector2, s0: float, s1: float, y0: float, y1: float,
		nrm: Vector2, off: float, col: Color) -> void:
	var len := a.distance_to(e)
	var p0 := a.lerp(e, s0 / len) + nrm * off
	var p1 := a.lerp(e, s1 / len) + nrm * off
	var n := Vector3(nrm.x, 0.0, nrm.y)
	b.quad(Vector3(p0.x, y0, p0.y), Vector3(p1.x, y0, p1.y), Vector3(p1.x, y1, p1.y), Vector3(p0.x, y1, p0.y), n, col)


## Short slab out of an outline edge: top, bottom, outer face and both ends. The bottom takes `under` if given.
static func _slab(b: AkademKit.Builder, a: Vector2, e: Vector2, s0: float, s1: float, y0: float, y1: float,
		nrm: Vector2, out: float, col: Color, under: Color = Color(0.0, 0.0, 0.0, 0.0)) -> void:
	var len := a.distance_to(e)
	var t := (e - a) / len
	var q := [a.lerp(e, s0 / len), a.lerp(e, s1 / len)]
	var c := [q[0], q[1], q[1] + nrm * out, q[0] + nrm * out]
	var n := Vector3(nrm.x, 0.0, nrm.y)
	var up := [Vector3(c[0].x, y1, c[0].y), Vector3(c[1].x, y1, c[1].y), Vector3(c[2].x, y1, c[2].y), Vector3(c[3].x, y1, c[3].y)]
	var dn := [Vector3(c[0].x, y0, c[0].y), Vector3(c[1].x, y0, c[1].y), Vector3(c[2].x, y0, c[2].y), Vector3(c[3].x, y0, c[3].y)]
	b.quad(up[0], up[1], up[2], up[3], Vector3.UP, col)
	b.quad(dn[0], dn[1], dn[2], dn[3], Vector3.DOWN, col if under.a == 0.0 else under)
	b.quad(Vector3(c[2].x, y0, c[2].y), Vector3(c[3].x, y0, c[3].y), up[3], up[2], n, col)
	b.quad(Vector3(c[1].x, y0, c[1].y), Vector3(c[2].x, y0, c[2].y), up[2], up[1], Vector3(t.x, 0.0, t.y), col)
	b.quad(Vector3(c[0].x, y0, c[0].y), Vector3(c[3].x, y0, c[3].y), up[3], up[0], Vector3(-t.x, 0.0, -t.y), col)


## Index of the longest outline edge whose outward normal points south (+z); -1 if none.
static func _south_edge(loc: PackedVector2Array) -> int:
	var n := loc.size()
	var best := -1
	var best_len := -1.0
	for i in n:
		var a: Vector2 = loc[i]
		var e: Vector2 = loc[(i + 1) % n]
		var d := (e - a).normalized()
		var nrm := Vector2(d.y, -d.x)
		if nrm.dot((a + e) * 0.5) < 0.0:
			nrm = -nrm
		if nrm.y > 0.0 and a.distance_to(e) > best_len:
			best_len = a.distance_to(e)
			best = i
	return best


## Ski base: four brick walls, plinth, cornices, snowy roof edge, two rows of windows; on the south face the
## ground storey is dark niches between four concrete columns, the upper openings are boarded, and the gallery stands
## on the south face.
func _base(map: AkademWorld, rec: Dictionary) -> void:
	var pts := AkademWorld._pts(rec.v)
	var centre := Vector2.ZERO
	for p in pts:
		centre += p
	centre /= maxi(pts.size(), 1)
	var loc := PackedVector2Array()
	for p in pts:
		loc.append(p - centre)
	var b := AkademKit.Builder.new()
	var s := AkademKit.Builder.new()
	var n := loc.size()
	var south := _south_edge(loc)
	for i in n:
		var a: Vector2 = loc[i]
		var e: Vector2 = loc[(i + 1) % n]
		var d := (e - a).normalized()
		var nrm := Vector2(d.y, -d.x)
		if nrm.dot((a + e) * 0.5) < 0.0:   # the centre is inside, so the outward side has a positive dot
			nrm = -nrm
		var len := a.distance_to(e)
		_face(b, a, e, 0.0, len, 0.0, BASE_H, nrm, 0.0, BRICK)
		_face(s, a, e, 0.0, len, 0.0, BASE_H, nrm, 0.0, BRICK)
		_face(b, a, e, 0.0, len, 0.0, 0.45, nrm, 0.02, BRICK_DK)
		_slab(b, a, e, 0.0, len, 3.0, 3.15, nrm, 0.12, BRICK_DK)
		_slab(b, a, e, 0.0, len, 6.15, BASE_H, nrm, 0.12, BRICK_DK)
		_slab(b, a, e, 0.0, len, BASE_H, BASE_H + 0.14, nrm, 0.4, SNOW)   # snowy roof edge with its overhang
		if i == south:
			_south_face(b, a, e, len, nrm)
			var depth := 0.0   # the east part of the roof stands a little higher
			for p in loc:
				depth = maxf(depth, (a - p).dot(nrm))
			_slab(b, a, e, 0.0, len * 0.3, BASE_H, BASE_H + 0.3, -nrm, depth, BRICK)
			_slab(b, a, e, -0.2, len * 0.3 + 0.1, BASE_H + 0.3, BASE_H + 0.44, -nrm, depth, SNOW)
		else:
			var count := maxi(1, int(len / 2.4))
			for k in count:
				var sc := (k + 0.5) * len / count
				var s0 := sc - 0.55
				var s1 := sc + 0.55
				for fl: Vector2 in [Vector2(1.0, 2.4), Vector2(4.45, 5.75)]:
					_face(b, a, e, s0 - 0.08, s1 + 0.08, fl.x - 0.08, fl.y + 0.08, nrm, 0.02, WIN_FRAME)
					_face(b, a, e, s0, s1, fl.x, fl.y, nrm, 0.04, WIN)
	var idx := Geometry2D.triangulate_polygon(loc)
	for k in range(0, idx.size(), 3):
		var p0 := loc[idx[k]]
		var p1 := loc[idx[k + 1]]
		var p2 := loc[idx[k + 2]]
		b.tri(Vector3(p0.x, BASE_H, p0.y), Vector3(p1.x, BASE_H, p1.y), Vector3(p2.x, BASE_H, p2.y), Vector3.UP, SNOW)
	_shell(map, centre, b, s, "CampusBase", true)


## South face: dark niches between four concrete columns below, two of them walled up (graffiti, newer brick), and
## boarded openings above. The edge runs east to west.
static func _south_face(b: AkademKit.Builder, a: Vector2, e: Vector2, len: float, nrm: Vector2) -> void:
	_face(b, a, e, 0.0, len, 0.45, 3.0, nrm, 0.02, NICHE)
	for fill: Array in [[0.15, 0.38, PATCH_BRICK, 0.5, 1.7], [0.62, 0.85, PATCH_BLUE, 0.6, 2.0]]:
		var s0: float = fill[0] * len
		var s1: float = fill[1] * len
		_face(b, a, e, s0, s1, 0.0, 3.05, nrm, 0.05, BRICK)
		_face(b, a, e, s0 + 0.45, s1 - 0.45, fill[3], fill[4], nrm, 0.07, fill[2])
	for t: float in [0.15, 0.38, 0.62, 0.85]:
		var p: Vector2 = a.lerp(e, t) + nrm * 0.3
		b.cyl(Vector3(p.x, 0.0, p.y), 0.3, 0.3, 3.05, 6, CONCRETE_COL)
	var count := maxi(1, int(len / 2.4))
	for k in count:
		var sc := (k + 0.5) * len / count
		_face(b, a, e, sc - 0.85, sc + 0.85, 4.45, 5.75, nrm, 0.04, SHIELDS[(count - 1 - k) % SHIELDS.size()])
		_slab(b, a, e, sc - 0.95, sc + 0.95, 4.35, 4.45, nrm, 0.14, SNOW)
	_slab(b, a, e, 0.4, len - 0.4, 3.05, 3.2, nrm, 1.3, CONCRETE_COL, GALLERY_UNDER)   # the gallery deck

## Guard booth: white box, 6 m along x and 4.5 m along z, with a single-slope roof that is high (6.5 m) on the south
## wall and low (5 m) on the north wall. The south wall has a grey-beige door and two steel pipes; a mesh fence runs
## along the east side and the south side, with a gate in front of the door. Only the box has collision.
func _booth(map: AkademWorld) -> void:
	var b := AkademKit.Builder.new()
	var s := AkademKit.Builder.new()
	var hx := BOOTH_HX
	var hz := BOOTH_HZ
	var lo := BOOTH_LOW
	var hi := BOOTH_HIGH
	# walls: north (-z, low, Vector3.FORWARD), south (+z, high, Vector3.BACK), east and west trapezoids
	var walls := [
		[Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, lo, -hz), Vector3(-hx, lo, -hz), Vector3.FORWARD],
		[Vector3(-hx, 0, hz), Vector3(hx, 0, hz), Vector3(hx, hi, hz), Vector3(-hx, hi, hz), Vector3.BACK],
		[Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), Vector3(-hx, hi, hz), Vector3(-hx, lo, -hz), Vector3.LEFT],
		[Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(hx, hi, hz), Vector3(hx, lo, -hz), Vector3.RIGHT],
	]
	for w: Array in walls:
		b.quad(w[0], w[1], w[2], w[3], w[4], BOOTH_WHITE)
		s.quad(w[0], w[1], w[2], w[3], w[4], BOOTH_WHITE)
	s.quad(Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz), Vector3.UP, BOOTH_WHITE)
	# roof: a 0.2 m slab on the wall tops, rising towards the south, 0.3 m overhang, white edge, snow on top
	var ro := BOOTH_OVER
	var slope := (hi - lo) / (2.0 * hz)
	var low := lo - slope * ro
	var high := hi + slope * ro
	var under := [Vector3(-hx - ro, low, -hz - ro), Vector3(hx + ro, low, -hz - ro), Vector3(hx + ro, high, hz + ro),
		Vector3(-hx - ro, high, hz + ro)]
	var roof_n := Vector3(0, 1, -slope).normalized()
	var up := Vector3(0, 0.2, 0)
	b.quad(under[0], under[1], under[2], under[3], -roof_n, BOOTH_WHITE)
	b.quad(under[0] + up, under[1] + up, under[2] + up, under[3] + up, roof_n, SNOW)
	var edges := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
	for i in 4:
		var c0: Vector3 = under[i]
		var c1: Vector3 = under[(i + 1) % 4]
		b.quad(c0, c1, c1 + up, c0 + up, edges[i], BOOTH_WHITE)	# door on the south wall: grey-beige, 1.3 x 2.1 m, centred
	b.quad(Vector3(-0.65, 0, hz + 0.02), Vector3(0.65, 0, hz + 0.02), Vector3(0.65, 2.1, hz + 0.02),
		Vector3(-0.65, 2.1, hz + 0.02), Vector3.BACK, DOOR)
	# two thick steel pipes on the south wall, from the upper third up; the right one stands 0.7 m above the roof
	var py := 4.3
	b.cyl(Vector3(-hx + 0.35, py, hz + 0.12), 0.175, 0.175, hi - py, 8, STEEL)
	b.cyl(Vector3(0.9, py, hz + 0.12), 0.175, 0.175, hi + 0.7 - py, 8, STEEL)
	# mesh fence: east side and south side with a gate in front of the door
	_fence_run(b, Vector2(FENCE_E, -FENCE_S), Vector2(FENCE_E, FENCE_S))
	_fence_run(b, Vector2(-FENCE_E, FENCE_S), Vector2(-GATE_HALF, FENCE_S))
	_fence_run(b, Vector2(GATE_HALF, FENCE_S), Vector2(FENCE_E, FENCE_S))
	for gy: float in [0.4, 1.0, 1.6]:   # gate bars across the opening
		b.box(Vector3(0.0, gy, FENCE_S), Vector3(2.0 * GATE_HALF, 0.04, 0.04), FENCE, Transform3D.IDENTITY, false)
	if map.game_mode:
		var ring := PackedVector2Array([BOOTH + Vector2(-hx, -hz), BOOTH + Vector2(hx, -hz), BOOTH + Vector2(hx, hz),
			BOOTH + Vector2(-hx, hz)])
		map._add_footprint({"base": 0.0, "top": hi}, ring)
	_shell(map, BOOTH, b, s, "CampusBooth", true)


## One straight run of mesh fence from p0 to p1 (plan coordinates): posts every ~2.25 m, a top and a bottom rail,
## and sparse vertical bars every FENCE_STEP.
static func _fence_run(b: AkademKit.Builder, p0: Vector2, p1: Vector2) -> void:
	var len := p0.distance_to(p1)
	var t := (p1 - p0) / len
	var rot := Basis(Vector3.UP, atan2(-t.y, t.x))
	var mid := (p0 + p1) * 0.5
	var xf := Transform3D(rot, Vector3(mid.x, 0.0, mid.y))
	var posts := maxi(1, roundi(len / 2.25))
	for k in range(0, posts + 1):
		var p := p0.lerp(p1, float(k) / posts)
		b.cyl(Vector3(p.x, 0.0, p.y), 0.04, 0.04, FENCE_H, 4, FENCE)
	b.box(Vector3(0.0, FENCE_H, 0.0), Vector3(len, 0.05, 0.05), FENCE, xf, false)
	b.box(Vector3(0.0, 0.05, 0.0), Vector3(len, 0.05, 0.05), FENCE, xf, false)
	var along := 0.0
	while along <= len + 0.01:
		var p := p0.lerp(p1, along / len)
		b.cyl(Vector3(p.x, 0.0, p.y), 0.015, 0.015, FENCE_H, 3, FENCE_BAR)
		along += FENCE_STEP


## Commits one shell under a root at its own centre (local space, like the other chunks), with its collider,
## debris flag and sink reserve (the same rule as NguFronts._reserve_sink, in local space).
static func _shell(map: AkademWorld, centre: Vector2, drawn: AkademKit.Builder, solid: AkademKit.Builder,
		node_name: String, nav: bool) -> void:
	var root := Node3D.new()
	root.name = node_name
	root.position = Vector3(centre.x, 0.0, centre.y)
	root.set_meta("debris", true)
	map.add_child(root)
	map.chunks.append(root)
	var mesh := drawn.commit()
	map._add_mesh(mesh, node_name + "Mesh", true, root)
	var layers := Game.LAYER_WORLD | (Game.LAYER_NAV if nav else 0)
	map._add_collider(root, solid.commit().get_faces(), layers, node_name + "Collider")
	var depth := 6.0
	for v in mesh.get_faces():
		depth = maxf(depth, v.y + 0.12 * (absf(v.x) + absf(v.z)) + 0.5)
	root.set_meta("sink", depth)
