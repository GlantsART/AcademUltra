extends RefCounted
## Through-passages in the NGU wings: a 4.2 m arch under a road or footway. cut() runs on the map data before the
## walls, colliders and navigation are built. Each base-0 part on a line splits into side pieces (base 0) and the
## piece over the arch (base 4.2, passage: true). Cut points are rounded to 1 mm so neighbours share their edges,
## which is how ngu_fronts finds the jambs.

const HEIGHT := 4.2
const REACH := 9.0  # the cut runs this far past each end of the road segment, m
# [from, to, opening width across the wing, m]. Jamb linings stand 0.25 m proud of the jamb walls (ngu_fronts._jamb).
const PASSAGES := [
	[Vector2(-478.3, -227.2), Vector2(-463.8, -231.7), 6.0],  # west wing, service road
	[Vector2(-446.1, -301.5), Vector2(-436.3, -271.6), 5.0],  # north wing, footway
]
const WING_OSM := "w474129844"  # the courtyard block (also the back of the north and west wings)
const VESTIBULE_OSM := "w474129854"
const VESTIBULE_TOP := 3.34
# Road pieces through the arches: the road stops at each arch wall, so the piece joins the two ends across the
# opening. Same class and height as the neighbours. Each end runs 0.5 m into the neighbour road, along that road's
# own next point (the entries after the ends), so the joint shows no step at the edge.
const LINKS := [
	["service", 3.5, Vector2(-478.29, -227.2), Vector2(-463.78, -231.71), Vector2(-488.08, -223.03), Vector2(-456.8, -233.84)],  # west arch
	["footway", 2.2, Vector2(-443.76, -294.26), Vector2(-438.99, -279.83), Vector2(-444.87, -297.59), Vector2(-436.28, -271.64)],  # north arch
]


## Splits the wing parts on each passage line and keeps props and trees off the opening (AkademWorld._clear).
static func cut(world: AkademWorld) -> void:
	var data: Dictionary = world.data
	for part: Dictionary in data.buildings:
		if part.get("osm") == VESTIBULE_OSM:
			# The old pitched roof would otherwise poke up behind the canopy's pyramid.
			part["top"] = VESTIBULE_TOP
			part["roof"] = "flat"
			part.erase("rv")
			part.erase("rt")
	for line: Array in PASSAGES:
		var a: Vector2 = line[0]
		var b: Vector2 = line[1]
		var u := (b - a).normalized()
		var n := Vector2(-u.y, u.x) * float(line[2]) * 0.5
		var c := (a + b) * 0.5
		var h := u * (a.distance_to(b) * 0.5 + REACH)
		var slot := PackedVector2Array([c - h + n, c + h + n, c + h - n, c - h - n])
		var nu := n.normalized()
		var out: Array = []
		for part: Dictionary in data.buildings:
			if part.base != 0 or not _is_wing(part) or part.rings.size() != 1 or Geometry2D.intersect_polygons(_ring(part), slot).is_empty():
				out.append(part)
				continue
			var src := _ring(part)
			var codes: Array = part.ws[0]
			for poly in Geometry2D.intersect_polygons(src, slot):
				var piece := _piece(part, src, codes, poly, HEIGHT)
				piece["jamb_edges"] = _jamb_edges(piece, c, nu, n.length())
				out.append(piece)
			for poly in Geometry2D.clip_polygons(src, slot):
				out.append(_piece(part, src, codes, poly, 0.0))
		data["buildings"] = out
		# Seven circles along the opening: trees, lamps, fences and bins stay out of the arch.
		for t: float in [-9.0, -6.0, -3.0, 0.0, 3.0, 6.0, 9.0]:
			var p: Vector2 = c + u * t
			world._clear.append(Vector3(p.x, p.y, 3.4))
	for link: Array in LINKS:
		var a: Vector2 = link[2]
		var e: Vector2 = link[3]
		var s: Vector2 = a + (Vector2(link[4]) - a).normalized() * 0.5
		var t: Vector2 = e + (Vector2(link[5]) - e).normalized() * 0.5
		data.roads.append({"cls": link[0], "w": link[1], "pts": [[s.x, s.y], [t.x, t.y]], "mark": false, "oneway": false})


static func _is_wing(part: Dictionary) -> bool:
	return part.get("key") == "ngu_new" or part.get("osm") == WING_OSM


static func _ring(part: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in part.rings[0]:
		out.append(Vector2(float(part.v[int(i)][0]), float(part.v[int(i)][1])))
	return out


## One piece of a cut part: the same fields, its own outline, roof triangles and per-edge wall codes.
static func _piece(part: Dictionary, src: PackedVector2Array, codes: Array, poly: PackedVector2Array,
		base: float) -> Dictionary:
	var q := PackedVector2Array()
	for p in poly:
		var r := Vector2(roundf(p.x * 1000.0) / 1000.0, roundf(p.y * 1000.0) / 1000.0)
		if q.is_empty() or q[q.size() - 1].distance_to(r) > 0.001:
			q.append(r)
	if q.size() > 1 and q[0].distance_to(q[q.size() - 1]) < 0.001:
		q.remove_at(q.size() - 1)
	if Geometry2D.is_polygon_clockwise(q) != Geometry2D.is_polygon_clockwise(src):
		q.reverse()
	# Wall codes of the original edge that each new edge lies on; the cut faces get the default.
	var new_codes := []
	for i in q.size():
		var mid := (q[i] + q[(i + 1) % q.size()]) * 0.5
		var code := 0
		for j in src.size():
			if Geometry2D.get_closest_point_to_segment(mid, src[j], src[(j + 1) % src.size()]).distance_to(mid) < 0.01:
				code = int(codes[j]) if j < codes.size() else 0
				break
		new_codes.append(code)
	# Keep the winding of the original roof triangles so the faces point the same way.
	var ref := _side(part.v, part.tris)
	var tris := []
	var idx := Geometry2D.triangulate_polygon(q)
	for i in range(0, idx.size() - 2, 3):
		var t := [idx[i], idx[i + 1], idx[i + 2]]
		if _tri_side(q[t[0]], q[t[1]], q[t[2]]) != ref:
			t = [t[0], t[2], t[1]]
		tris.append_array(t)
	var verts := []
	var ring := []
	for i in q.size():
		verts.append([q[i].x, q[i].y])
		ring.append(i)
	var piece := part.duplicate(true)
	piece["v"] = verts
	piece["rings"] = [ring]
	piece["tris"] = tris
	piece["ws"] = [new_codes]
	piece["base"] = base
	piece["passage"] = true
	return piece


## Edges of an arch piece that lie on the two long sides of the opening (the jambs), not its seams with other parts.
static func _jamb_edges(piece: Dictionary, c: Vector2, nu: Vector2, half: float) -> Array:
	var out := []
	var v: Array = piece.v
	for j in v.size():
		var p := Vector2(v[j][0], v[j][1])
		var e := Vector2(v[(j + 1) % v.size()][0], v[(j + 1) % v.size()][1])
		var sp := (p - c).dot(nu)
		var se := (e - c).dot(nu)
		# Both ends on the same long side: a jamb runs along the road, a seam across it.
		if sp * se > 0.0 and absf(absf(sp) - half) < 0.01 and absf(absf(se) - half) < 0.01:
			out.append(j)
	return out


static func _tri_side(a: Vector2, b: Vector2, c: Vector2) -> int:
	return 1 if (b - a).cross(c - a) > 0.0 else -1


## Orientation of the original roof triangles (+1 or -1), read from the first triangle.
static func _side(v: Array, tris: Array) -> int:
	var a := Vector2(float(v[int(tris[0])][0]), float(v[int(tris[0])][1]))
	var b := Vector2(float(v[int(tris[1])][0]), float(v[int(tris[1])][1]))
	var c := Vector2(float(v[int(tris[2])][0]), float(v[int(tris[2])][1]))
	return _tri_side(a, b, c)
