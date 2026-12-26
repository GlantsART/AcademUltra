extends RefCounted
## The N* sculpture on its deck (map coordinates: X east, Z south, metres): a hexagonal deck with a snow cap, three seats
## without backs against its faces, the white letter N with a blue edge, the snowflake on a bracket and snow on the stems.
## build() appends to the square's sculpture mesh and to its solid list (box faces for the collider).

const DECK_AT := Vector2(-316.0, -199.75)  # deck centre: on the north-east lawn, about 2 m off the cycleway
const DECK_R := 2.0  # radius to the corners of the hexagon
const DECK_H := 0.55
const DECK_SNOW := 0.02  # snow cap on the deck top
const SEAT_FACES := [0, 2, 4]  # every other hexagon face: these keep the seats clear of the cycleways
const SEAT_LEN := 1.3
const SEAT_DEPTH := 0.6
const SEAT_TOP := 0.45  # seat top above the ground
const SEAT_GAP := 0.02  # the seat's inner edge is this far off the deck wall
const SEAT_LEG_X := 0.52  # legs at x = ±0.52 along the seat
const SEAT_LEG_W := 0.07
const SLAT_W := 0.12
const SLAT_T := 0.035  # slat thickness
const SLAT_Z := [-0.24, -0.08, 0.08, 0.24]  # slat centres across the seat
const SEAT_SNOW := 0.01
const RAIL_Z := -0.27  # bracket rail against the deck wall, at the seat's inner edge
const RAIL_RISE := 0.35  # rail height above the seat top
const RAIL_X := 0.6  # uprights at x = ±0.6
const RAIL_T := 0.04
const LETTER_W := 2.2
const LETTER_H := 2.6
const LETTER_STEM := 0.45
const LETTER_BAR := 1.0  # vertical thickness of the diagonal
const LETTER_D := 0.45  # depth
const LETTER_SHIFT := 1.3  # the letter's bottom-left corner is this far left of the deck centre
const LETTER_FRONT := Vector3(0.87, 0.0, 0.5)  # the front faces the street, away from the tower
const KANT := 0.07  # blue edge round the letter
const STEM_SNOW := 0.1  # snow strip thickness (3 cm of it shows above the blue edge)
const STEM_SNOW_W := 0.1  # the strip is this much wider than the stem
const FLAKE_R := 0.45  # ray tip radius: the snowflake is 0.9 m across
const FLAKE_ROOT := 0.1  # rays start this far from the centre
const FLAKE_NOTCH := 0.14  # radius of the notches between the rays
const FLAKE_ROOT_HALF := 0.035  # half-width of a ray at its root
const FLAKE_TIP_HALF := 0.1  # half-width of a ray at its tip
const KANT_FLAKE := 0.05  # blue edge round the snowflake
const STAR_OFFSET := 0.42  # snowflake centre, right of the letter's right stem
const STAR_DROP := 0.18  # snowflake centre, below the letter's top
const ARM_DROP := 0.55  # bracket starts this far below the letter's top
const ARM_T := 0.07
const WOOD := Color("7a3b25")
const IRON := Color("1f2126")
const SEAM := Color("4a2415")
const SNOW := Color("eef3fa")
const WHITE := Color("ffffff")
const BLUE := Color("2f9bd6")
const STEEL := Color("9aa3ae")


static func build(b: AkademKit.Builder, solid: Array) -> void:
	var deck := Transform3D(Basis.IDENTITY, Vector3(DECK_AT.x, 0.0, DECK_AT.y))
	var top := DECK_H + DECK_SNOW
	b.cyl(Vector3.ZERO, DECK_R, DECK_R, DECK_H, 6, WOOD, false, deck)
	b.cyl(Vector3(0, DECK_H, 0), DECK_R, DECK_R, DECK_SNOW, 6, SNOW, true, deck)
	_deck_prism(solid, deck)
	for k in 6:
		var a := TAU * k / 6.0
		var a2 := TAU * (k + 1) / 6.0
		var v := Vector3(DECK_R * cos(a), top, DECK_R * sin(a))
		var w := Vector3(DECK_R * cos(a2), top, DECK_R * sin(a2))
		var d := w - v
		var mid := (a + a2) * 0.5
		var out_n := Vector3(cos(mid), 0.0, sin(mid))
		for m in [0.25, 0.5, 0.75]:  # dark seams between the boards
			var q := v.lerp(w, m) + out_n * 0.012
			b.box(Vector3.ZERO, Vector3(0.03, DECK_H * 0.9, 0.02), SEAM,
				deck * Transform3D(Basis(Vector3.UP, atan2(-d.z, d.x)), Vector3(q.x, DECK_H * 0.5, q.z)))
		if k in SEAT_FACES:
			_seat(b, solid, deck, Vector3((v.x + w.x) * 0.5, 0.0, (v.z + w.z) * 0.5), out_n)
	_letter(b, solid, Vector3(DECK_AT.x, top, DECK_AT.y))


## Box faces (both sides) for a collider, appended to solid in world space.
static func block(solid: Array, xf: Transform3D, centre: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	var c: Array[Vector3] = []
	for i in 8:
		c.append(xf * (centre + Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z)))
	for f in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		solid.append_array([c[f[0]], c[f[1]], c[f[2]], c[f[0]], c[f[2]], c[f[3]]])


## Hexagonal prism collider over the deck: six side quads and the top and bottom fans.
static func _deck_prism(solid: Array, deck: Transform3D) -> void:
	var ring: Array[Vector3] = []
	for k in 6:
		var a := TAU * k / 6.0
		ring.append(deck * Vector3(DECK_R * cos(a), 0.0, DECK_R * sin(a)))
	var up := Vector3.UP * DECK_H
	for k in 6:
		var p := ring[k]
		var q := ring[(k + 1) % 6]
		solid.append_array([p, q, q + up, p, q + up, p + up])
	for k in range(1, 5):
		solid.append_array([ring[0] + up, ring[k] + up, ring[k + 1] + up, ring[0], ring[k + 1], ring[k]])


## One seat without a back on a deck face: `face_mid` in deck coordinates, `out_n` the outward normal.
static func _seat(b: AkademKit.Builder, solid: Array, deck: Transform3D, face_mid: Vector3, out_n: Vector3) -> void:
	var t := Vector3(out_n.z, 0.0, -out_n.x)  # along the face: t x UP = out_n, so the basis is a rotation
	var xf := deck * Transform3D(Basis(t, Vector3.UP, out_n), face_mid + out_n * (SEAT_GAP + SEAT_DEPTH * 0.5))
	for z in SLAT_Z:
		b.box(Vector3(0, SEAT_TOP - SLAT_T * 0.5, z), Vector3(SEAT_LEN, SLAT_T, SLAT_W), WOOD, xf)
	for x in [-SEAT_LEG_X, SEAT_LEG_X]:
		b.box(Vector3(x, SEAT_TOP * 0.5, 0), Vector3(SEAT_LEG_W, SEAT_TOP, SEAT_DEPTH - 0.1), IRON, xf)
	b.box(Vector3(0, SEAT_TOP + SEAT_SNOW * 0.5, 0), Vector3(SEAT_LEN, SEAT_SNOW, SEAT_DEPTH), SNOW, xf)
	for x in [-RAIL_X, RAIL_X]:
		b.box(Vector3(x, SEAT_TOP + RAIL_RISE * 0.5, RAIL_Z), Vector3(RAIL_T, RAIL_RISE, RAIL_T), IRON, xf)
	b.box(Vector3(0, SEAT_TOP + RAIL_RISE, RAIL_Z), Vector3(2.0 * RAIL_X + RAIL_T, RAIL_T, RAIL_T), IRON, xf)
	block(solid, xf, Vector3(0, SEAT_TOP * 0.5, 0), Vector3(SEAT_LEN, SEAT_TOP, SEAT_DEPTH))


## The white N with its blue edge, the snow on the stems, the snowflake on a bracket. `base` is the deck top
## at the deck centre.
static func _letter(b: AkademKit.Builder, solid: Array, base: Vector3) -> void:
	var front := LETTER_FRONT.normalized()
	var right := Vector3.UP.cross(front)
	var lx := Transform3D(Basis(right, Vector3.UP, front), base - right * LETTER_SHIFT)
	var w := LETTER_W
	var h := LETTER_H
	var s := LETTER_STEM
	var t := LETTER_BAR
	var poly := PackedVector2Array([Vector2(0, 0), Vector2(s, 0), Vector2(s, h - t), Vector2(w - s, 0), Vector2(w, 0),
		Vector2(w, h), Vector2(w - s, h), Vector2(w - s, t), Vector2(s, h), Vector2(0, h)])
	var half := LETTER_D * 0.5
	var nf := lx.basis * Vector3(0, 0, 1)
	var idx := Geometry2D.triangulate_polygon(poly)
	for i in range(0, idx.size(), 3):  # white faces, front and back
		var p0 := poly[idx[i]]
		var p1 := poly[idx[i + 1]]
		var p2 := poly[idx[i + 2]]
		b.tri(lx * Vector3(p0.x, p0.y, half), lx * Vector3(p1.x, p1.y, half), lx * Vector3(p2.x, p2.y, half), nf, WHITE)
		b.tri(lx * Vector3(p0.x, p0.y, -half), lx * Vector3(p1.x, p1.y, -half), lx * Vector3(p2.x, p2.y, -half), -nf, WHITE)
	var ccw := not Geometry2D.is_polygon_clockwise(poly)
	for i in poly.size():  # side walls
		var a3 := poly[i]
		var e3 := poly[(i + 1) % poly.size()]
		var out := _outward(a3, e3, ccw)
		b.quad(lx * Vector3(a3.x, a3.y, half), lx * Vector3(e3.x, e3.y, half), lx * Vector3(e3.x, e3.y, -half),
			lx * Vector3(a3.x, a3.y, -half), lx.basis * Vector3(out.x, out.y, 0.0), BLUE)
	# The blue edge: the outline pushed out by KANT on both faces (one outer vertex per outline vertex).
	var outer := _offset_outline(poly, KANT, ccw)
	for i in poly.size():
		var j := (i + 1) % poly.size()
		for side: float in [1.0, -1.0]:
			var f: float = half * side
			var nrm := lx.basis * Vector3(0.0, 0.0, side)
			b.quad(lx * Vector3(outer[i].x, outer[i].y, f), lx * Vector3(outer[j].x, outer[j].y, f),
				lx * Vector3(poly[j].x, poly[j].y, f), lx * Vector3(poly[i].x, poly[i].y, f), nrm, BLUE)
	for sx in [s * 0.5, w - s * 0.5]:  # snow on the top ends of the stems
		b.box(Vector3.ZERO, Vector3(s + STEM_SNOW_W, STEM_SNOW, LETTER_D - 0.05), SNOW,
			lx * Transform3D(Basis.IDENTITY, Vector3(sx, h + STEM_SNOW * 0.5, 0.0)))
	var star := Vector3(w + STAR_OFFSET, h - STAR_DROP, 0.0)
	_snowflake(b, lx, star)
	# The bracket runs from the right stem to the snowflake's rim, not through it.
	var arm_from := Vector3(w, h - ARM_DROP, 0.0)
	var arm_to := star - (star - arm_from).normalized() * (FLAKE_R - 0.03)
	var span := arm_to - arm_from
	b.box(Vector3.ZERO, Vector3(span.length(), ARM_T, ARM_T), STEEL,
		lx * Transform3D(Basis(Vector3.BACK, atan2(span.y, span.x)), (arm_from + arm_to) * 0.5))
	block(solid, lx, Vector3(w * 0.5, h * 0.5, 0.0), Vector3(w, h, LETTER_D))


## Snowflake: white on both faces, a blue edge behind it on both faces.
static func _snowflake(b: AkademKit.Builder, lx: Transform3D, centre: Vector3) -> void:
	var flake := _flake()
	var edge: PackedVector2Array = Geometry2D.offset_polygon(flake, KANT_FLAKE, Geometry2D.JOIN_ROUND)[0]
	var flake_idx := Geometry2D.triangulate_polygon(flake)
	var edge_idx := Geometry2D.triangulate_polygon(edge)
	for sgn: float in [1.0, -1.0]:
		var nrm := lx.basis * Vector3(0.0, 0.0, sgn)
		for i in range(0, edge_idx.size(), 3):
			b.tri(_plane(lx, centre, edge[edge_idx[i]], 0.01 * sgn), _plane(lx, centre, edge[edge_idx[i + 1]], 0.01 * sgn),
				_plane(lx, centre, edge[edge_idx[i + 2]], 0.01 * sgn), nrm, BLUE)
		for i in range(0, flake_idx.size(), 3):
			b.tri(_plane(lx, centre, flake[flake_idx[i]], 0.02 * sgn), _plane(lx, centre, flake[flake_idx[i + 1]], 0.02 * sgn),
				_plane(lx, centre, flake[flake_idx[i + 2]], 0.02 * sgn), nrm, WHITE)


## Snowflake outline: five rays, each wider at its tip than at its root, with a notch between neighbours. Centre at 0.
static func _flake() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 5:
		var ang := PI * 0.5 + TAU * k / 5.0
		var dir := Vector2(cos(ang), sin(ang))
		var side := Vector2(-dir.y, dir.x)
		var notch := ang - TAU * 0.5 / 5.0
		pts.append(Vector2(cos(notch), sin(notch)) * FLAKE_NOTCH)
		pts.append(dir * FLAKE_ROOT - side * FLAKE_ROOT_HALF)
		pts.append(dir * FLAKE_R - side * FLAKE_TIP_HALF)
		pts.append(dir * FLAKE_R + side * FLAKE_TIP_HALF)
		pts.append(dir * FLAKE_ROOT + side * FLAKE_ROOT_HALF)
	return pts


## A point of a flat outline in the letter's plane, offset by `centre`, at depth z.
static func _plane(lx: Transform3D, centre: Vector3, p: Vector2, z: float) -> Vector3:
	return lx * Vector3(centre.x + p.x, centre.y + p.y, z)


## Unit normal of the edge a→b, pointing out of the outline (ccw: the outline runs counter-clockwise).
static func _outward(a: Vector2, b: Vector2, ccw: bool) -> Vector2:
	var d := b - a
	return (Vector2(d.y, -d.x) if ccw else Vector2(-d.y, d.x)).normalized()


## The outline pushed out by `d` at every vertex (a miter). One vertex per vertex, so the edges still pair up.
static func _offset_outline(poly: PackedVector2Array, d: float, ccw: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in poly.size():
		var cur := poly[i]
		var n1 := _outward(poly[(i - 1 + poly.size()) % poly.size()], cur, ccw)
		var n2 := _outward(cur, poly[(i + 1) % poly.size()], ccw)
		out.append(cur + (n1 + n2) / (1.0 + n1.dot(n2)) * d)
	return out
