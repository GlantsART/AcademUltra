extends RefCounted
## Lecture halls of NSU (Pirogova 3): five white storeys, a portico on four pillars over an open passage,
## a glass skylight on the roof and a paved plaza to the pavement. prepare() runs before the generic buildings:
## it splits the old record into the main block and the portico, drops the old signs and entrance, moves the
## address plates and clears the birches in front of the facade. build() draws the cladding, windows, portico,
## plaza and roof over the generic walls, like ngu_fronts.gd.

const FRONTS := preload("res://scripts/akadem/ngu_fronts.gd")

const MAIN := "w1085563492"
const PORCH := "w1085563492/portico"
const PASSAGE := "w1579752301"                                      # warm passage to the new block, kept
const MAIN_IDS := [0, 1, 2, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]  # outline without the portico (old vertex ids)
const PORCH_IDS := [2, 3, 4, 5]                                     # portico: back 2-5 (the main wall), front 3-4, sides 2-3, 4-5
const KINDS := {"1-2": "tall", "5-6": "left", "2-5": "back"}       # wall kinds by old vertex pair

const OLD_SIGNS := ["Корпус поточных аудиторий НГУ", "Научная библиотека НГУ"]
const OLD_LABEL := "Корпус поточных аудиторий"
const OLD_DOOR := Vector2(-360.47, -347.76)
const PLATE_SOUTH := Vector2(-362.48, -355.43)
const PLATE_PORCH := Vector2(-362.47, -370.94)
const TITLE := "НАУЧНАЯ БИБЛИОТЕКА\nПРОЕКТНЫЙ ЦЕНТР\nПОТОЧНЫЕ АУДИТОРИИ"
## Birches on the pavement beside the facade (street side), cut once from data.trees.
const TREE_STRIP := Rect2(-353.5, -402.0, 7.5, 66.0)

# Heights, m
const TOP := 18.0             # main block roof
const PORCH_TOP := 13.45      # portico roof
const SOFFIT_FRONT := 7.2     # soffit at the front edge; also the base of the portico record
const SOFFIT_BACK := 5.55     # soffit at the main back wall
const DEPTH := 10.0           # portico depth, front to the main wall (the record is pushed out to this)
const TAMBOUR := 5.0          # closed vestibule: the 5 m next to the main wall; the front 5 m is a colonnade
const DOOR_X := 1.75          # half width of the vestibule door: 3.5 m, the middle span between the inner pillars
const DOOR_TOP := 3.5         # height of the vestibule door
const PLINTH_H := 0.6
const FLOOR_H := 3.6
const SIDE_SILL := 9.6        # portico side windows (north side)
const SIDE_WIN_H := 2.2
const SOUTH_SILL := 9.4       # three nearly square windows on the south side
const SOUTH_W := 1.4
const SOUTH_H := 1.5
const TOP_FLOOR_SILL := 15.3  # 5th floor, seen above the portico
const SHIFT_ODD := 0.7        # odd floors of the main block: windows shifted by this much
const N_Y := 11.3             # centre of the N*, level with the three-line title
const TITLE_Y := 11.3         # centre of the three-line title

# Lengths, m
const CLAD := 0.2             # cladding stands this far off the wall
const PARAPET_W := 0.45
const PARAPET_H := 0.4
const SEAM_STEP := 2.0        # vertical joints of the main block
const PORCH_SEAM := 1.35      # vertical joints of the portico
const PILLAR_IN := 2.45       # inner pillars, centre line; the outer ones stand on the corners
const PILLAR_W := 1.0
const DOOR_HALF := 1.8
const DOOR_H := 3.6
const GLASS_Z := 0.22         # glass sits just in front of the cladding
const FRAME_Z := 0.26
const JOINT_Z := CLAD + 0.005
const SEAM_CLEAR := 0.03      # address plate: gap from a joint
const PLATE_HALF := 0.475     # plate 0.95 m wide
const PLATE_OFF := 0.21       # plate off the wall
const TITLE_H := 3.0          # height of the three-line title box
const TITLE_W := 4.8          # its width; the title is left-aligned on this box
const N_X := -4.3             # centre of the N
const N_W := 1.5
const N_H := 1.7
const STROKE := 0.45          # stroke of the N
const LETTER_D := 0.2         # depth of the letter body; the white face stands 4 mm proud of it
const RAY_W := 0.16
const RAY_L := 0.36
const SKY_HALF := Vector2(8.0, 5.5)   # skylight curb: 16 x 11 m
const SKY_RISE := 3.0
const SKY_CENTRE := Vector2(-379.0, -362.0)
const PLAZA_HALF := 8.0       # plaza: 16 m wide, from PLAZA_Z0 to PLAZA_Z1 out of the portico front
const PLAZA_Z0 := -4.6
const PLAZA_Z1 := 4.0         # from the (moved) portico front: keeps clear of the cycleway at x about -347
const LAMP_Z := 2.0
const FINE_RANGE := 160.0     # joints and frames: own mesh, gone beyond this distance

# Colours
const WALL := Color("d9dde2")
const SOFFIT := Color("c3c9d0")
const WHITE := Color("ffffff")
const EDGE := Color("4a5058")
const SEAM := Color("b3b9c0")
const PLINTH := Color("7c828a")
const FRAME := Color("2c3137")
const GLASS := Color("4f5d69")
const GLASS_DARK := Color("2b3945")
const SNOW := Color("f3f7ff")
const PAVING := Color("a9aeb4")
const POLE := Color("2b2f34")
const INK := Color("20242a")
const CREAM := Color("f2e7c9")       # the N*: cream, not white
const BLUE_PLATE := Color("1f4f9a")  # two blue plates by the vestibule door
const GRILLE := Color("3b4046")      # vestibule grille on the south side
const GRILL_BAR := Color("8a9096")   # its slats


## Before the generic buildings: main block and portico as two records, old titles, entrance, roof props and
## birches go; the address plates move off the cladding joints.
static func prepare(world: AkademWorld) -> void:
	var src := _find(world, MAIN)
	if src.is_empty() or src.v.size() != 16:
		return
	var pts := AkademWorld._pts(src.v)
	var hall := Hall.new()
	hall.world = world
	# Push the portico front out to DEPTH: its front points 3-4 move along the outward normal of the OSM front.
	var fr0 := hall.frame(pts[3], pts[4])
	var depth0 := -(fr0.affine_inverse() * Vector3(pts[2].x, 0.0, pts[2].y)).z
	var push := Vector2(fr0.basis.z.x, fr0.basis.z.z) * (DEPTH - depth0)
	var porch_pts := pts.duplicate()
	porch_pts[3] += push
	porch_pts[4] += push
	hall.fr = hall.frame(porch_pts[3], porch_pts[4])   # portico front 3-4, after the push
	var c := hall.centroid(pts)
	world.data.buildings.erase(src)
	world.data.buildings.append(_part(src, MAIN_IDS, pts, 0.0, TOP, MAIN))
	world.data.buildings.append(_part(src, PORCH_IDS, porch_pts, SOFFIT_FRONT, PORCH_TOP, PORCH))
	for s: Dictionary in world.data.signs.duplicate():
		if OLD_SIGNS.has(s.get("text", "")) and Vector2(s.p[0], s.p[1]).distance_to(c) < 40.0:
			world.data.signs.erase(s)
	for l: Dictionary in world.data.labels.duplicate():
		if String(l.get("text", "")).begins_with(OLD_LABEL) and Vector2(l.p[0], l.p[1]).distance_to(c) < 40.0:
			world.data.labels.erase(l)
	for e: Array in world.data.entrances.duplicate():
		if Vector2(e[0], e[1]).distance_to(OLD_DOOR) < 0.5:
			world.data.entrances.erase(e)
	# The old roof vents stood in the middle of the new skylight.
	for r: Array in world.data.roofprops.duplicate():
		if float(r[1]) > 15.0 and Geometry2D.is_point_in_polygon(Vector2(r[0], r[2]), pts):
			world.data.roofprops.erase(r)
	world.data.roofprops.append([-392.0, TOP, -370.0, 0.0, 0])
	world.data.roofprops.append([-392.0, TOP, -350.0, 90.0, 0])
	hall.place_plates(world, pts)
	hall.clear_trees(world)


static func build(world: AkademWorld) -> void:
	var main := _find(world, MAIN)
	var porch := _find(world, PORCH)
	if main.is_empty() or porch.is_empty():
		return
	var hall := Hall.new()
	hall.world = world
	hall.run(main, porch)


static func _find(world: AkademWorld, osm: String) -> Dictionary:
	for b: Dictionary in world.data.buildings:
		if b.get("osm") == osm:
			return b
	return {}


## A record for the part of the old outline given by old vertex ids: same keys, flat roof, no arch bands.
static func _part(src: Dictionary, ids: Array, pts: PackedVector2Array, base: float, top: float, osm: String) -> Dictionary:
	var v := []
	var local := PackedVector2Array()
	var idx := []
	for i: int in ids:
		v.append([pts[i].x, pts[i].y])
		local.append(pts[i])
		idx.append(idx.size())
	var tris := []
	for t in Geometry2D.triangulate_polygon(local):
		tris.append(t)
	var r := src.duplicate()
	r.merge({"v": v, "rings": [idx], "tris": tris, "base": base, "top": top, "osm": osm, "ws": [], "a": "",
		"c": "#D9DDE2", "c2": "#D9DDE2", "c3": "#8A867E"}, true)
	return r


## Everything drawn for the block: skin mesh (vertex colours), joints on their own mesh, collision, one sign label.
class Hall:
	var world: AkademWorld
	var root: Node3D
	var fr := Transform3D.IDENTITY       # portico front: origin at its middle, +Z out, +X to the right seen from outside
	var half := 6.75                     # half the portico front
	var depth := 4.5                     # portico depth, front to the main back wall
	var b := AkademKit.Builder.new()     # skin, glass, pillars, soffit, plaza, roof
	var fine := AkademKit.Builder.new()  # joints, frames, mullions: own mesh, drawn to FINE_RANGE
	var solid := AkademKit.Builder.new() # collision only
	var fronts = FRONTS.new()            # ngu_fronts helpers: _rib and the sink reserve

	func run(main: Dictionary, porch: Dictionary) -> void:
		var pa := AkademWorld._pts(main.v)
		var pb := AkademWorld._pts(porch.v)
		root = world.get_node("Chunk_%d_%d" % [floori(centroid(pa).x / AkademWorld.CHUNK),
			floori(centroid(pa).y / AkademWorld.CHUNK)])
		fr = frame(pb[1], pb[2])
		half = pb[1].distance_to(pb[2]) * 0.5
		var back := fr.affine_inverse() * Vector3(pa[2].x, 0.0, pa[2].y)
		depth = -back.z

		# Main block: skin and plinth along the cladding ring, windows per wall, parapet on the roof edge.
		var om := offset_ring(pa, CLAD)
		var n := pa.size()
		for i in n:
			var a: Vector2 = pa[i]
			var e: Vector2 = pa[(i + 1) % n]
			var key := "%d-%d" % [MAIN_IDS[i], MAIN_IDS[(i + 1) % n]]
			var t := frame(a, e)
			var length := a.distance_to(e)
			var blocked := Vector2(0, -1)
			if key == "8-9":
				blocked = passage_span(t)
			facade(t, i, length, String(KINDS.get(key, "normal")), blocked)
			band(om, i, Vector2(0.0, 0.0), PLINTH_H, PLINTH, plinth_gaps(key, length))
			band(om, i, Vector2(PLINTH_H, PLINTH_H), TOP, WALL)
		parapet(pa, TOP)

		# Portico: the front is open below the soffit; cladding above it. Each side is closed from the ground
		# in the vestibule (the 5 m by the main wall) and open below the soffit in the colonnade.
		var op := offset_ring(pb, CLAD)
		band(op, 1, Vector2(soffit_y(op[1]), soffit_y(op[2])), PORCH_TOP, WALL)   # front, edge 1
		side_walls(op, 0)
		side_walls(op, 2)
		for j in [0, 2]:
			side_windows(pb[j], pb[j + 1])
		porch_joints()
		porch_seams(pb)
		parapet(pb, PORCH_TOP)
		portico()
		vestibule(pb)
		plaza()
		skylight(pa)

		var mesh := b.commit()
		var mi := world._add_mesh(mesh, "LectureHall", true, root)
		if mi:
			mi.position = -root.position
			world._add_collider(mi, solid.commit().get_faces(), Game.LAYER_WORLD | Game.LAYER_NAV, "LectureSolid")
		var mf := world._add_mesh(fine.commit(), "LectureHallFine", false, root)
		if mf:
			mf.position = -root.position
			mf.visibility_range_end = FINE_RANGE
		# EndingSequence sinks the chunk by up to 0.12 rad around its own origin: the sink reserve is measured
		# in chunk-local coordinates, like ngu_fronts does for its meshes (the mesh itself stays in world space).
		var local := PackedVector3Array()
		for v in mesh.get_faces():
			local.append(v - root.position)
		fronts._reserve_sink(local, root)

	func centroid(pts: PackedVector2Array) -> Vector2:
		var c := Vector2.ZERO
		for p in pts:
			c += p
		return c / maxf(pts.size(), 1)

	## Wall frame: origin at the edge middle, +Z out of the building, +X to the right seen from outside.
	func frame(a: Vector2, e: Vector2) -> Transform3D:
		var x := Vector3(a.x - e.x, 0, a.y - e.y).normalized()
		return Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), Vector3((a.x + e.x) * 0.5, 0, (a.y + e.y) * 0.5))

	func v3(p: Vector2, y: float) -> Vector3:
		return Vector3(p.x, y, p.y)

	## Soffit height above the point (plan coordinates): SOFFIT_FRONT at the front, SOFFIT_BACK at the main wall.
	func soffit_y(p: Vector2) -> float:
		var local := fr.affine_inverse() * Vector3(p.x, 0.0, p.y)
		var k := clampf(-local.z / depth, 0.0, 1.0)
		return lerpf(SOFFIT_FRONT, SOFFIT_BACK, k)

	## Outline pushed out by d with mitred corners (Geometry2D.offset_polygon), vertices kept in ring order.
	func offset_ring(ring: PackedVector2Array, d: float) -> PackedVector2Array:
		var polys: Array = Geometry2D.offset_polygon(ring, d, Geometry2D.JOIN_MITER)
		if polys.size() != 1 or polys[0].size() != ring.size():
			push_warning("lecture_hall: offset of the outline changed its vertex count")
			return ring
		var o: PackedVector2Array = polys[0]
		var out := PackedVector2Array()
		for i in ring.size():
			var best := 0
			var bd := INF
			for j in o.size():
				var dd := ring[i].distance_squared_to(o[j])
				if dd < bd:
					bd = dd
					best = j
			out.append(o[best])
		return out

	## Outward strip along edge i of ring o, from bottoms (per end) up to y1, with gaps cut out (metres from the start).
	func band(o: PackedVector2Array, i: int, bottoms: Vector2, y1: float, col: Color, gaps: Array = []) -> void:
		var a: Vector2 = o[i]
		var e: Vector2 = o[(i + 1) % o.size()]
		var length := a.distance_to(e)
		var nrm := frame(a, e).basis.z
		var cur := 0.0
		for g in gaps:
			var gv: Vector2 = g
			if gv.x > cur:
				strip_piece(a, e, length, bottoms, y1, cur, gv.x, nrm, col)
			cur = maxf(cur, gv.y)
		if cur < length:
			strip_piece(a, e, length, bottoms, y1, cur, length, nrm, col)

	func strip_piece(a: Vector2, e: Vector2, length: float, bottoms: Vector2, y1: float,
			s0: float, s1: float, nrm: Vector3, col: Color) -> void:
		var p0 := a.lerp(e, s0 / length)
		var p1 := a.lerp(e, s1 / length)
		var yb0 := lerpf(bottoms.x, bottoms.y, s0 / length)
		var yb1 := lerpf(bottoms.x, bottoms.y, s1 / length)
		b.quad(v3(p0, yb0), v3(p1, yb1), v3(p1, y1), v3(p0, y1), nrm, col)

	func plinth_gaps(key: String, length: float) -> Array:
		if key == "2-5":   # the main door, centred on the back wall
			return [Vector2(length * 0.5 - DOOR_HALF, length * 0.5 + DOOR_HALF)]
		if key == "5-6":   # two doors near the start of the wall
			return [Vector2(1.1, 3.9)]
		return []

	## Parapet from the wall line outward, with a snow cap and a bottom face, mitred round the corners.
	func parapet(ring: PackedVector2Array, y0: float) -> void:
		var o := offset_ring(ring, PARAPET_W)
		var y1 := y0 + PARAPET_H
		var n := ring.size()
		for i in n:
			var j := (i + 1) % n
			band(o, i, Vector2(y0, y0), y1, WALL)
			b.quad(v3(ring[i], y1), v3(ring[j], y1), v3(o[j], y1), v3(o[i], y1), Vector3.UP, SNOW)
			b.quad(v3(ring[i], y0), v3(ring[j], y0), v3(o[j], y0), v3(o[i], y0), Vector3.DOWN, WALL)

	## Local x range (on the wall t) of the warm passage to the new block, with a margin.
	func passage_span(t: Transform3D) -> Vector2:
		var lo := INF
		var hi := -INF
		for rec: Dictionary in world.data.buildings:
			if rec.get("osm") != PASSAGE:
				continue
			for q in AkademWorld._pts(rec.v):
				var local := t.affine_inverse() * Vector3(q.x, 0, q.y)
				if absf(local.z) < 3.0:
					lo = minf(lo, local.x)
					hi = maxf(hi, local.x)
		if hi <= lo:
			return Vector2(0, -1)
		return Vector2(lo - 0.8, hi + 0.8)

	## Window columns of one wall: widths 0.8, 1.6, 3.4, 0.8 m in a repeating order, the same on every floor.
	func columns(length: float, wi: int) -> Array[Vector2]:
		var cols: Array[Vector2] = []
		var widths := [0.8, 1.6, 3.4, 0.8]
		var x := -length * 0.5 + 1.2
		var k := wi % 4
		while true:
			var w: float = widths[k % 4]
			if x + w > length * 0.5 - 1.2:
				break
			cols.append(Vector2(x, w))
			x += w + 1.4
			k += 1
		return cols

	func facade(t: Transform3D, wi: int, length: float, kind: String, blocked: Vector2) -> void:
		seams(t, length)
		var cols := columns(length, wi)
		if kind == "back":
			# The door in the back wall; above the portico only the 5th floor shows.
			opening(t, -DOOR_HALF, DOOR_HALF, 0.0, DOOR_H, GLASS_DARK, 1)
			row(t, cols, wi, TOP_FLOOR_SILL, false, blocked, Vector2(0, -1))
			return
		for f in 5:
			var tall := kind == "tall" and f == 0
			var sill := 0.6 if tall else FLOOR_H * f + 0.9
			var skip := Vector2(0, -1)
			if kind == "left" and f == 0:
				# Two narrow doors and one wide window, counted from the portico end.
				opening(t, length * 0.5 - 2.4, length * 0.5 - 1.2, 0.0, 2.4, GLASS_DARK, 1)
				opening(t, length * 0.5 - 3.8, length * 0.5 - 2.6, 0.0, 2.4, GLASS_DARK, 1)
				opening(t, length * 0.5 - 8.4, length * 0.5 - 5.0, 0.9, 2.6, GLASS, 3)
				skip = Vector2(length * 0.5 - 9.0, length * 0.5 + 1.0)
			# odd floors are shifted against the even ones
			row(t, cols, wi, sill, tall, blocked, skip, SHIFT_ODD if f % 2 == 1 else 0.0, length)

	## One floor: the same columns on one sill line. Square windows are 1.6 m, the others 1.7 m high.
	## A shifted row drops the columns that would reach the wall ends.
	func row(t: Transform3D, cols: Array[Vector2], wi: int, sill: float, tall: bool, blocked: Vector2, skip: Vector2,
			shift := 0.0, length := 0.0) -> void:
		for k in cols.size():
			var x := cols[k].x + shift
			var w := cols[k].y
			if shift != 0.0 and (x < -length * 0.5 + 1.0 or x + w > length * 0.5 - 1.0):
				continue
			if skip.x < skip.y and x + w > skip.x and x < skip.y:
				continue
			var h := 2.6 if tall else (1.6 if w == 1.6 else 1.7)
			var hit := blocked.x < blocked.y and x < blocked.y and x + w > blocked.x and sill < 6.8 and sill + h > 3.0
			if hit:
				continue
			var mullions := 3 if w > 3.0 else (1 if w > 1.0 else 0)
			opening(t, x, x + w, sill, sill + h, GLASS if rnd(wi, k) < 0.6 else GLASS_DARK, mullions)

	## Dark frame, glass and mullions of one opening. Glass and frame are on the wall, just proud of the cladding.
	func opening(t: Transform3D, x0: float, x1: float, y0: float, y1: float, col: Color, mullions: int) -> void:
		var w := x1 - x0
		var h := y1 - y0
		var xc := (x0 + x1) * 0.5
		var yc := (y0 + y1) * 0.5
		fine.box(Vector3(xc, y1 - 0.035, FRAME_Z), Vector3(w, 0.07, 0.04), FRAME, t, true)
		fine.box(Vector3(xc, y0 + 0.035, FRAME_Z), Vector3(w, 0.07, 0.04), FRAME, t, true)
		fine.box(Vector3(x0 + 0.035, yc, FRAME_Z), Vector3(0.07, h - 0.14, 0.04), FRAME, t, true)
		fine.box(Vector3(x1 - 0.035, yc, FRAME_Z), Vector3(0.07, h - 0.14, 0.04), FRAME, t, true)
		panel(t, x0 + 0.07, x1 - 0.07, y0 + 0.07, y1 - 0.07, GLASS_Z, col)
		for k in mullions:
			fine.box(Vector3(x0 + w * (k + 1) / (mullions + 1), yc, FRAME_Z), Vector3(0.05, h - 0.14, 0.04), FRAME, t, true)

	## Flat panel on the wall plane at depth z, x0..x1 along the wall, y0..y1 up.
	func panel(t: Transform3D, x0: float, x1: float, y0: float, y1: float, z: float, col: Color) -> void:
		b.quad(t * Vector3(x0, y0, z), t * Vector3(x1, y0, z), t * Vector3(x1, y1, z), t * Vector3(x0, y1, z),
			t.basis.z, col)

	func rnd(a: int, k: int) -> float:
		return fposmod(sin(a * 12.9898 + k * 78.233) * 43758.5453, 1.0)

	## Vertical joints every SEAM_STEP and a horizontal joint at each floor line.
	func seams(t: Transform3D, length: float) -> void:
		var n := maxi(1, roundi(length / SEAM_STEP))
		for i in range(1, n):
			var x := -length * 0.5 + length * i / n
			for k in 5:
				var lo := PLINTH_H if k == 0 else FLOOR_H * k + 0.04
				var hi := FLOOR_H * (k + 1) - 0.04
				fine.box(Vector3(x, (lo + hi) * 0.5, JOINT_Z), Vector3(0.03, hi - lo, 0.01), SEAM, t, true)
		for k in range(1, 5):
			fine.box(Vector3(0, FLOOR_H * k, JOINT_Z), Vector3(length, 0.03, 0.01), SEAM, t, true)

	## Side windows of the portico: three narrow on the left, two wide on the right, and the side joints.
	func side_windows(a: Vector2, e: Vector2) -> void:
		var t := frame(a, e)
		var length := a.distance_to(e)
		var mid := fr.affine_inverse() * Vector3((a.x + e.x) * 0.5, 0.0, (a.y + e.y) * 0.5)
		if t.basis.z.z > 0.0:
			# south side: three nearly square windows, lower than the north ones
			for x: float in [-2.6, 0.0, 2.6]:
				var col := GLASS if rnd(int(x * 10.0) + 60, 3) < 0.6 else GLASS_DARK
				opening(t, x - SOUTH_W * 0.5, x + SOUTH_W * 0.5, SOUTH_SILL, SOUTH_SILL + SOUTH_H, col, 1)
		else:
			var spans: Array = [[-1.5, 0.9], [0.0, 0.9], [1.5, 0.9]] if mid.x < 0.0 else [[-1.1, 1.9], [1.1, 1.9]]
			for sp: Array in spans:
				var x: float = sp[0]
				var w: float = sp[1]
				var col := GLASS if rnd(int(x * 10.0) + 40, 7) < 0.6 else GLASS_DARK
				opening(t, x - w * 0.5, x + w * 0.5, SIDE_SILL, SIDE_SILL + SIDE_WIN_H, col, 1 if w > 1.0 else 0)
		var sn := maxi(1, roundi(length / PORCH_SEAM))
		for k in range(1, sn):
			var x := -length * 0.5 + length * k / sn
			var pw := t * Vector3(x, 0.0, CLAD)
			var yb := soffit_y(Vector2(pw.x, pw.z))
			var h := PORCH_TOP - yb
			fine.box(Vector3(x, yb + h * 0.5, JOINT_Z), Vector3(0.03, h, 0.01), SEAM, t, true)

	## One side of the portico (edge j of the offset ring; edge 0 starts at the back, edge 2 at the front).
	## The vestibule part runs from the ground to the roof and is solid; the colonnade part is open below the soffit.
	func side_walls(o: PackedVector2Array, j: int) -> void:
		var a: Vector2 = o[j]
		var e: Vector2 = o[(j + 1) % o.size()]
		var length := a.distance_to(e)
		var nrm := frame(a, e).basis.z
		var k := TAMBOUR / depth
		var closed := Vector2(0.0, k * length) if j == 0 else Vector2((1.0 - k) * length, length)
		var open := Vector2(k * length, length) if j == 0 else Vector2(0.0, (1.0 - k) * length)
		var p0 := a.lerp(e, closed.x / length)
		var p1 := a.lerp(e, closed.y / length)
		var q := [v3(p0, 0.0), v3(p1, 0.0), v3(p1, PORCH_TOP), v3(p0, PORCH_TOP)]
		b.quad(q[0], q[1], q[2], q[3], nrm, WALL)
		solid.quad(q[0], q[1], q[2], q[3], nrm, WALL)
		strip_piece(a, e, length, Vector2(soffit_y(a), soffit_y(e)), PORCH_TOP, open.x, open.y, nrm, WALL)
		if j == 2:
			# dark plinth along the vestibule side, under the grille, as on the main block (a hair proud of the wall)
			var n2 := Vector2(nrm.x, nrm.z) * 0.01
			strip_piece(a + n2, e + n2, length, Vector2(0.0, 0.0), PLINTH_H, closed.x, closed.y, nrm, PLINTH)

	## Horizontal joints of the portico: front and both sides, above the soffit.
	func porch_seams(pb: PackedVector2Array) -> void:
		for y: float in [9.0, 12.9]:   # above and below the three-line title, which sits between 10.5 and 12.1
			fine.box(Vector3(0.0, y, JOINT_Z), Vector3(2.0 * half, 0.03, 0.01), SEAM, fr, true)
			for j in [0, 2]:
				var a: Vector2 = pb[j]
				var e: Vector2 = pb[j + 1]
				fine.box(Vector3(0.0, y, JOINT_Z), Vector3(a.distance_to(e), 0.03, 0.01), SEAM, frame(a, e), true)

	## Vestibule: front wall at TAMBOUR with a glass door (2.5 m wide, passable), two blue plates, and the grille
	## on the south side of the vestibule (the side with the +Z normal, edge 2).
	func vestibule(pb: PackedVector2Array) -> void:
		var zt := -TAMBOUR
		var k := TAMBOUR / depth
		var half_back := 0.5 * pb[0].distance_to(pb[3])
		var ht := lerpf(half, half_back, k) + CLAD
		var yt := lerpf(SOFFIT_FRONT, SOFFIT_BACK, k)
		var zc := zt - 0.1   # the wall is 0.2 m thick, behind the face at zt
		for s: float in [-1.0, 1.0]:
			var x0 := DOOR_X if s > 0.0 else -ht
			var x1 := ht if s > 0.0 else -DOOR_X
			_wall_box(Vector3((x0 + x1) * 0.5, yt * 0.5, zc), Vector3(x1 - x0, yt, 0.2))
		_wall_box(Vector3(0.0, (DOOR_TOP + yt) * 0.5, zc), Vector3(2.0 * DOOR_X, yt - DOOR_TOP, 0.2))
		# vertical joints of the vestibule wall, as on the portico front, skipping the door
		var sn := roundi(2.0 * half / PORCH_SEAM)
		for k2 in range(1, sn):
			var jx := -half + 2.0 * half * k2 / sn
			if absf(jx) > DOOR_X + 0.1:
				fine.box(Vector3(jx, yt * 0.5, zt + 0.005), Vector3(0.03, yt, 0.01), SEAM, fr, true)
		var door := fr * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, zt))
		opening(door, -DOOR_X, DOOR_X, 0.0, DOOR_TOP, GLASS_DARK, 1)
		fine.box(Vector3(0.0, 2.9, FRAME_Z), Vector3(2.0 * DOOR_X, 0.05, 0.04), FRAME, door, true)
		# two vertical blue plates on the front faces of the middle pillars, 1.3-1.9 m up
		for s: float in [-1.0, 1.0]:
			b.box(Vector3(s * PILLAR_IN, 1.6, CLAD + 0.012), Vector3(0.39, 0.6, 0.02), BLUE_PLATE, fr, false)
		# small black lights 3.8 m up: on the four pillars and on the vestibule wall beside the door
		for lx: float in [-half + PILLAR_W * 0.5, -PILLAR_IN, PILLAR_IN, half - PILLAR_W * 0.5]:
			b.box(Vector3(lx, 3.8, CLAD + 0.04), Vector3(0.12, 0.16, 0.08), INK, fr, false)
		for s: float in [-1.0, 1.0]:
			b.box(Vector3(s * 3.2, 3.8, zt + 0.03), Vector3(0.12, 0.16, 0.08), INK, fr, false)
		# grille: 4 m by 2.6 m with seven slats, against the main wall (2.2 m from it) on the south side of the vestibule
		var a: Vector2 = pb[2]
		var e: Vector2 = pb[3]
		var c := a.lerp(e, 1.0 - 2.2 / depth)
		var xf := Transform3D(frame(a, e).basis, Vector3(c.x, 0.0, c.y))
		fine.box(Vector3(0.0, 3.1, CLAD + 0.03), Vector3(4.0, 2.6, 0.04), GRILLE, xf, true)
		for i in 7:
			fine.box(Vector3(0.0, 2.0 + 0.4 * i, CLAD + 0.06), Vector3(3.9, 0.05, 0.03), GRILL_BAR, xf, true)

	## Solid wall box of the vestibule: drawn and collides.
	func _wall_box(c: Vector3, s: Vector3) -> void:
		b.box(c, s, WALL, fr, false)
		solid.box(c, s, WALL, fr, false)

	## Vertical joints on the portico front.
	func porch_joints() -> void:
		var sn := roundi(2.0 * half / PORCH_SEAM)
		for k in range(1, sn):
			var x := -half + 2.0 * half * k / sn
			fine.box(Vector3(x, (SOFFIT_FRONT + PORCH_TOP) * 0.5, JOINT_Z), Vector3(0.03, PORCH_TOP - SOFFIT_FRONT, 0.01),
				SEAM, fr, true)

	## Four pillars flush with the portico front, a sloped soffit, the N* and the three-line title.
	func portico() -> void:
		var pz := CLAD - PILLAR_W * 0.5
		for x in [-half + PILLAR_W * 0.5, half - PILLAR_W * 0.5, -PILLAR_IN, PILLAR_IN]:
			b.box(Vector3(x, SOFFIT_FRONT * 0.5, pz), Vector3(PILLAR_W, SOFFIT_FRONT, PILLAR_W), WALL, fr, true)
			solid.box(Vector3(x, SOFFIT_FRONT * 0.5, pz), Vector3(PILLAR_W, SOFFIT_FRONT, PILLAR_W), WALL, fr, true)
			fine.box(Vector3(x, SOFFIT_FRONT * 0.5, JOINT_Z), Vector3(0.03, SOFFIT_FRONT, 0.01), SEAM, fr, true)

		var z_back := -depth + CLAD
		var p1 := fr * Vector3(-half, SOFFIT_FRONT, CLAD)
		var p2 := fr * Vector3(half, SOFFIT_FRONT, CLAD)
		var p3 := fr * Vector3(half, SOFFIT_BACK, z_back)
		var p4 := fr * Vector3(-half, SOFFIT_BACK, z_back)
		var nrm := (p2 - p1).cross(p4 - p1).normalized()
		if nrm.y > 0.0:
			nrm = -nrm
		b.quad(p1, p2, p3, p4, nrm, SOFFIT)
		var sn := roundi(2.0 * half / PORCH_SEAM)
		var off := nrm * 0.004
		for k in range(1, sn):
			var x := -half + 2.0 * half * k / sn
			fine.quad(fr * Vector3(x - 0.015, SOFFIT_FRONT, CLAD) + off, fr * Vector3(x + 0.015, SOFFIT_FRONT, CLAD) + off,
				fr * Vector3(x + 0.015, SOFFIT_BACK, z_back) + off, fr * Vector3(x - 0.015, SOFFIT_BACK, z_back) + off,
				nrm, SEAM)

		# N*: white letter with dark sides, 0.2 m proud of the cladding.
		var x0 := N_X - N_W * 0.5
		var x1 := N_X + N_W * 0.5
		var yb := N_Y - N_H * 0.5
		var yt := N_Y + N_H * 0.5
		var h := STROKE * 0.5
		stroke(Vector2(x0 + h, yb), Vector2(x0 + h, yt), STROKE, CREAM)
		stroke(Vector2(x1 - h, yb), Vector2(x1 - h, yt), STROKE, CREAM)
		stroke(Vector2(x0 + h, yt), Vector2(x1 - h, yb), STROKE, CREAM)
		var sc := Vector2(x1 + 0.42, yt + 0.02)
		for k in 5:
			var ang := PI * 0.5 + TAU * k / 5.0
			stroke(sc, sc + Vector2(cos(ang), sin(ang)) * RAY_L, RAY_W, CREAM)
		# Title: 0.7 m lines, 4.8 m wide, left-aligned from 1 m right of the N (its origin is the left edge).
		var lab: Label3D = world._sign_label(TITLE, TITLE_H, TITLE_W, INK, 3, 0.0055)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		lab.line_spacing = 33.0      # airy lines, as on the photo
		lab.outline_size = 8         # heavier letters
		lab.outline_modulate = INK
		place(lab, fr * Transform3D(Basis.IDENTITY, Vector3(x1 + 1.0, TITLE_Y, CLAD + 0.01)))

	## One flat letter stroke from p to q in the front plane: a dark body and a white face in front of it.
	func stroke(p: Vector2, q: Vector2, w: float, face := WHITE) -> void:
		var d := q - p
		var c := (p + q) * 0.5
		var body := fr * Transform3D(Basis(Vector3.BACK, d.angle()), Vector3(c.x, c.y, CLAD + LETTER_D * 0.5))
		b.box(Vector3.ZERO, Vector3(d.length(), w, LETTER_D), EDGE, body, false)
		var nrm := Vector2(-d.y, d.x).normalized() * w * 0.5
		var z := CLAD + LETTER_D + 0.004
		b.quad(fr * Vector3(p.x + nrm.x, p.y + nrm.y, z), fr * Vector3(q.x + nrm.x, q.y + nrm.y, z),
			fr * Vector3(q.x - nrm.x, q.y - nrm.y, z), fr * Vector3(p.x - nrm.x, p.y - nrm.y, z), fr.basis.z, face)

	func place(node: Node3D, xf: Transform3D) -> void:
		node.transform = Transform3D(xf.basis, xf.origin - root.position)
		root.add_child(node)

	## Paved plaza from under the portico to the pavement, in the portico frame. Two modern lamps at its sides.
	func plaza() -> void:
		var size := Vector3(PLAZA_HALF * 2.0, 0.04, PLAZA_Z1 - PLAZA_Z0)
		var c := Vector3(0.0, 0.02, (PLAZA_Z0 + PLAZA_Z1) * 0.5)
		b.box(c, size, PAVING, fr, true)
		solid.box(c, size, PAVING, fr, true)
		for i in range(-1, 5):   # paving rows 2 m apart
			fine.box(Vector3(0, 0.05, 2.0 * i), Vector3(PLAZA_HALF * 2.0, 0.02, 0.05), SEAM, fr, true)
		for lx in [-8.6, 8.6]:
			lamp(lx)

	## Lamp post: a solid pole, an arm and a head, with their undersides.
	func lamp(lx: float) -> void:
		var sgn := signf(lx)
		var base := Vector3(lx, 0.0, LAMP_Z)
		b.cyl(base, 0.07, 0.06, 6.5, 6, POLE, true, fr)
		solid.cyl(base, 0.07, 0.06, 6.5, 6, POLE, true, fr)
		b.box(Vector3(lx - sgn * 1.1, 6.35, LAMP_Z), Vector3(2.2, 0.1, 0.12), POLE, fr, false)
		b.box(Vector3(lx - sgn * 2.1, 6.2, LAMP_Z), Vector3(0.7, 0.14, 0.3), INK, fr, false)   # black fitting

	## Snowy roof with a glass pyramid skylight 16 x 11 m at the curb, SKY_RISE m high.
	func skylight(pa: PackedVector2Array) -> void:
		var u := Vector3(0.262, 0.0, 0.965)
		var v := Vector3(0.965, 0.0, -0.262)
		var sky := Transform3D(Basis(v, Vector3.UP, u), Vector3(SKY_CENTRE.x, TOP, SKY_CENTRE.y))
		for corner: Vector3 in [Vector3(-SKY_HALF.x, 0, -SKY_HALF.y), Vector3(SKY_HALF.x, 0, -SKY_HALF.y),
				Vector3(SKY_HALF.x, 0, SKY_HALF.y), Vector3(-SKY_HALF.x, 0, SKY_HALF.y)]:
			var w := sky * corner
			if not Geometry2D.is_point_in_polygon(Vector2(w.x, w.z), pa):
				push_warning("lecture_hall: skylight corner %s is off the roof" % [w])
		cube(sky, Vector3(0.0, 0.25, SKY_HALF.y), Vector3(SKY_HALF.x * 2.0 + 0.3, 0.5, 0.3), FRAME)
		cube(sky, Vector3(0.0, 0.25, -SKY_HALF.y), Vector3(SKY_HALF.x * 2.0 + 0.3, 0.5, 0.3), FRAME)
		cube(sky, Vector3(SKY_HALF.x, 0.25, 0.0), Vector3(0.3, 0.5, SKY_HALF.y * 2.0 + 0.3), FRAME)
		cube(sky, Vector3(-SKY_HALF.x, 0.25, 0.0), Vector3(0.3, 0.5, SKY_HALF.y * 2.0 + 0.3), FRAME)
		var ix := SKY_HALF.x - 0.3
		var iz := SKY_HALF.y - 0.3
		var base := [Vector3(-ix, 0.5, -iz), Vector3(ix, 0.5, -iz), Vector3(ix, 0.5, iz), Vector3(-ix, 0.5, iz)]
		var apex := Vector3(0.0, SKY_RISE, 0.0)
		for i in 4:
			var p: Vector3 = base[i]
			var q: Vector3 = base[(i + 1) % 4]
			var nrm := (q - p).cross(apex - p).normalized()
			if nrm.dot((p + q + apex) / 3.0 - Vector3(0, 1.0, 0)) < 0.0:
				nrm = -nrm
			b.tri(sky * p, sky * q, sky * apex, sky.basis * nrm, GLASS)
			fronts._rib(sky * p, sky * apex, 0.12, FRAME, b)

	func cube(t: Transform3D, c: Vector3, s: Vector3, col: Color) -> void:
		b.box(c, s, col, t, true)

	## Address plates: the one on the portico goes to the back wall (the front is open above the soffit),
	## the others stay on the wall and sit 3 cm off the nearest joint.
	func place_plates(world_: AkademWorld, pa: PackedVector2Array) -> void:
		var n := pa.size()
		for s: Dictionary in world_.data.signs:
			if s.get("kind") != "plate":
				continue
			var p := Vector2(s.p[0], s.p[1])
			if p.distance_to(PLATE_PORCH) < 0.3:
				var a2: Vector2 = pa[2]
				var e2: Vector2 = pa[3]
				var l2 := a2.distance_to(e2)
				var s2 := clampf(l2 * 0.5 + 2.6, 0.0, l2 - PLATE_HALF)
				var t2 := frame(a2, e2)
				var n2 := Vector2(t2.basis.z.x, t2.basis.z.z)
				var q2 := a2.lerp(e2, s2 / l2) + n2 * PLATE_OFF
				s.p = [q2.x, q2.y]
				s.yaw = float(s.yaw) + 180.0
				continue
			var best := -1
			var bd := INF
			var bq := Vector2.ZERO
			for i in n:
				var q := Geometry2D.get_closest_point_to_segment(p, pa[i], pa[(i + 1) % n])
				if p.distance_to(q) < bd:
					bd = p.distance_to(q)
					best = i
					bq = q
			if bd > 1.0:
				continue
			var a: Vector2 = pa[best]
			var e: Vector2 = pa[(best + 1) % n]
			var length := a.distance_to(e)
			var along := a.distance_to(bq)
			var segs := maxi(1, roundi(length / SEAM_STEP))
			var s_new := along
			for k in range(0, segs + 1):
				var lk := length * k / segs
				if absf(along - lk) < 0.6:
					var dir := signf(along - lk)
					if dir == 0.0:
						dir = 1.0
					s_new = clampf(lk + dir * (SEAM_CLEAR + PLATE_HALF), 0.0, length)
					break
			var t := frame(a, e)
			var nw := Vector2(t.basis.z.x, t.basis.z.z)
			var np := a.lerp(e, s_new / length) + nw * PLATE_OFF
			s.p = [np.x, np.y]

	## Trees cut once from data.trees: the plaza in front of the portico and the strip of birches on the pavement.
	func clear_trees(world_: AkademWorld) -> void:
		var plaza_poly := PackedVector2Array()
		for p: Vector3 in [Vector3(-PLAZA_HALF, 0, PLAZA_Z0), Vector3(PLAZA_HALF, 0, PLAZA_Z0),
				Vector3(PLAZA_HALF, 0, PLAZA_Z1), Vector3(-PLAZA_HALF, 0, PLAZA_Z1)]:
			var w: Vector3 = fr * p
			plaza_poly.append(Vector2(w.x, w.z))
		var strip_poly := PackedVector2Array([TREE_STRIP.position, Vector2(TREE_STRIP.end.x, TREE_STRIP.position.y),
			TREE_STRIP.end, Vector2(TREE_STRIP.position.x, TREE_STRIP.end.y)])
		var zones := [[TREE_STRIP, strip_poly], [rect_of(plaza_poly), plaza_poly]]
		if not world_.data.has("trees"):
			return
		var trees: Array = world_.data["trees"]
		var kept := []
		for i in range(0, trees.size() - 4, 5):
			var p := Vector2(float(trees[i]), float(trees[i + 1]))
			if not in_zones(p, zones):
				kept.append_array(trees.slice(i, i + 5))
		world_.data["trees"] = kept

	func rect_of(poly: PackedVector2Array) -> Rect2:
		var r := Rect2(poly[0], Vector2.ZERO)
		for p in poly:
			r = r.expand(p)
		return r

	func in_zones(p: Vector2, zones: Array) -> bool:
		for z in zones:
			var rect: Rect2 = z[0]
			if rect.has_point(p) and Geometry2D.is_point_in_polygon(p, z[1]):
				return true
		return false
