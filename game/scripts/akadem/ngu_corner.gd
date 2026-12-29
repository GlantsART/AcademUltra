extends RefCounted
## The courtyard corner under the platform of part 809 (ngu_fronts._dome hands it over): a glass bay on the yard
## side from the canopy up to the platform top, with a snowy cap; the entrance "2" under the canopy; an open lattice
## roof with a flag (the far builder: it stays visible at any distance); a clear yard around the door.
## Points are in the chunk of the platform (ngu_fronts.batch), like the rest. Shared colours and sizes come from
## ngu_fronts (f.CHARCOAL, f.SNOW, ...); the colours here are only the ones it does not have.

const CENTRE := Vector2(-476.54, -269.39) # platform centre (data.domes)
const YARD := 28.0 # bearing of the yard from the corner, degrees (x to z)
const BAY_OFFS := [-90.0, -54.0, -18.0, 18.0, 54.0, 90.0] # bay corners, bearings from YARD; its back is inside the block
const BAY_R := 6.4 # just outside the platform's rim (about 6.1 m)
const CANOPY_Y := 4.2 # the bay stands on the canopy top
const CANOPY_LOW := 3.2 # underside of the canopy (a 1 m band)
const CANOPY_HALF := 7.0 # the canopy is 14 m wide
const BAY_GLASS := Color("35495c")
const CAP_DEPTH := 0.12 # snow on top of the bay
const MAST_TOP := 2.9 # flagpole top above the lattice crown; the flag hangs from 2.7 m
const COLUMN := Color("a09f9d")
const CANOPY_STONE := Color("c5ab92")
const ENTRY_GLASS := Color("3a4048")
const ENTRY_FRAME := Color("202226")
const DARK_GRANITE := Color("555654")
const STAIR_STONE := Color("747a7b")
const PARAPET_STONE := Color("8f8b88")
const PLAQUE := Color("2a6fc9")
const PARAPET_W := 1.2
const PARAPET_H := 1.16
const LANDING_Y := 0.56
const STAIR_DEPTH := 2.85
const TREAD := 0.32
const LANDING_DEPTH := STAIR_DEPTH - 5 * TREAD

var f: RefCounted # the NguFronts that builds the chunk


## Unit vector on the ground for a bearing (degrees) from YARD.
static func dir_of(deg: float) -> Vector2:
	var a := deg_to_rad(YARD + deg)
	return Vector2(cos(a), sin(a))


## Ground points of the bay corners (world x, z).
static func bay_ring() -> Array:
	var out := []
	for off: float in BAY_OFFS:
		out.append(CENTRE + dir_of(off) * BAY_R)
	return out


## The two ground ends of the canopy (world x, z): the door's midpoint, CANOPY_HALF each way along the door.
static func canopy_ends() -> Array[Vector2]:
	var ring := bay_ring()
	var m: Vector2 = (ring[2] + ring[3]) * 0.5
	var t: Vector2 = (ring[3] - ring[2]).normalized()
	var out: Array[Vector2] = [m - t * CANOPY_HALF, m + t * CANOPY_HALF]
	return out


## Builds the corner in the chunk of the platform: the bay up to top, the canopy and entrance, the roof at top + h.
func build(fronts: RefCounted, top: float, r: float, h: float) -> void:
	f = fronts
	var ring := bay_ring()
	_bay(ring, top)
	# The entrance is on the middle face of the bay, which faces the yard.
	var door: Transform3D = f._edge(ring[2], ring[3])
	door.origin -= f.batch.root.position
	f.wall = door
	entrance(f, CANOPY_HALF, "2")
	var mid: Vector2 = (ring[2] + ring[3]) * 0.5
	f.world._clear.append(Vector3(mid.x, mid.y, 14.0)) # no trees or props at the corner and the door
	f.world._clear.append(Vector3(-449.0, -259.0, 9.0)) # two birches in the yard in front of the corner
	_lattice(_local(CENTRE, top), r, h)


func _local(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y) - f.batch.root.position


func _wall_pt(p: Vector2, y: float) -> Vector3:
	return f.wall * Vector3(p.x, y, p.y)


## Glass bay: one face per pair of bearings, from the canopy up to the platform top, a dark mullion at each corner.
func _bay(ring: Array, top: float) -> void:
	for i in ring.size() - 1:
		var mid := dir_of((BAY_OFFS[i] + BAY_OFFS[i + 1]) * 0.5)
		var a: Vector2 = ring[i]
		var e: Vector2 = ring[i + 1]
		_glass(a, e, top, Vector3(mid.x, 0, mid.y), maxi(1, roundi(a.distance_to(e) / 1.1)), maxi(1, roundi((top - CANOPY_Y) / 1.6)))
	for p: Vector2 in ring:
		f.batch.trim.box(_local(p, (top + CANOPY_Y) * 0.5), Vector3(0.14, top - CANOPY_Y, 0.14), f.CHARCOAL, Transform3D.IDENTITY, false)
	_cap(ring, top)


## Snowy cap on the bay: a flat fan over the bay's ring, with a snow edge all round.
func _cap(ring: Array, top: float) -> void:
	var b: AkademKit.Builder = f.b
	var c := _local(CENTRE, top + CAP_DEPTH)
	var up := Vector3.UP * CAP_DEPTH
	for i in ring.size() - 1:
		var p := _local(ring[i], top)
		var q := _local(ring[i + 1], top)
		b.tri(c, p + up, q + up, Vector3.UP, f.SNOW)
		var out := (p + q) * 0.5 - _local(CENTRE, top)
		var n := Vector3(out.x, 0, out.z).normalized()
		b.quad(p, q, q + up, p + up, n, f.SNOW)


## One glass face between the ground points a and e (world x, z), from the canopy up to y1, facing out.
func _glass(a: Vector2, e: Vector2, y1: float, out: Vector3, cols: int, rows: int) -> void:
	var p := _local(a, CANOPY_Y)
	var q := _local(a, y1)
	var r := _local(e, y1)
	var s := _local(e, CANOPY_Y)
	var tiles := Vector2(cols, rows)
	if (s - p).cross(q - p).dot(out) < 0.0:
		f._panel(s, r, q, p, BAY_GLASS, f.CURTAIN, tiles)
	else:
		f._panel(p, q, r, s, BAY_GLASS, f.CURTAIN, tiles)


## The courtyard entrance module uses the current wall frame (+Z into the yard).
func entrance(fronts: RefCounted, half: float, number: String) -> void:
	f = fronts
	_canopy(half)
	_stairs(half)
	var outer := half - 2.6
	f._box(0, (CANOPY_LOW + LANDING_Y) * 0.5, 0.11, 2 * outer, CANOPY_LOW - LANDING_Y, 0.22, ENTRY_FRAME)
	for side: float in [-1.0, 1.0]:
		# At the bay the wings turn out towards the yard: set the granite in front of their cladding.
		var start := outer + 0.25 if number == "2" else outer
		var panel := half - start
		f._box(side * (start + panel * 0.5), (CANOPY_LOW + LANDING_Y) * 0.5, 0.54 if number == "2" else 0.14,
			panel, CANOPY_LOW - LANDING_Y, 1.40 if number == "2" else 0.24, DARK_GRANITE)
		_glazed_doors(side, outer)

	var columns := _body("NguEntranceColumns", Game.LAYER_WORLD)
	var trim: AkademKit.Builder = f.batch.trim
	for x: float in [-outer, 0.0, outer]:
		var w := 0.4 if x == 0.0 else 0.6
		var centre := Vector3(x, (CANOPY_LOW + LANDING_Y) * 0.5, 0.57)
		var size := Vector3(w, CANOPY_LOW - LANDING_Y, w)
		trim.box(centre, size, COLUMN, f.wall, false)
		_solid_box(columns, centre, size)
		if x == 0.0:
			continue
		var front := centre.z + w * 0.5
		trim.quad(_wall_pt(Vector2(x - 0.26, front + 0.006), 1.40),
			_wall_pt(Vector2(x + 0.26, front + 0.006), 1.40),
			_wall_pt(Vector2(x + 0.26, front + 0.006), 2.04),
			_wall_pt(Vector2(x - 0.26, front + 0.006), 2.04), f.wall.basis.z, PLAQUE)
		for i in 3:
			trim.box(Vector3(x, 1.60 + 0.10 * i, front + 0.012), Vector3(0.33, 0.018, 0.01), f.SNOW, f.wall, false)
		trim.box(Vector3(x, 2.16, front + 0.035), Vector3(0.25, 0.12, 0.07), ENTRY_FRAME, f.wall, false)

	if not number.is_empty():
		# dark grey digit, 0.8 m high, centred on the beige belt (3.2-4.2 m), just in front of it; light edge
		var sign: Label3D = f.world._sign_label(number, 1.6, 1.0, Color("4a4640"), 1, 0.004)
		sign.outline_size = 8
		sign.outline_modulate = Color("ece4d0")
		sign.transform = f.wall * Transform3D(Basis.IDENTITY, Vector3(0, 3.7, 2.06))
		sign.visibility_range_end = 155.0
		f.batch.root.add_child(sign)


func _canopy(w: float) -> void:
	var plan := [Vector2(-w, -2.6), Vector2(w, -2.6), Vector2(w, 0.3),
		Vector2(w - 1.6, 2.0), Vector2(1.6 - w, 2.0), Vector2(-w, 0.3)]
	var b: AkademKit.Builder = f.b
	for i in plan.size():
		var p: Vector2 = plan[i]
		var q: Vector2 = plan[(i + 1) % plan.size()]
		var n := (q - p).normalized().orthogonal()
		var out: Vector3 = f.wall.basis * Vector3(n.x, 0, n.y)
		b.quad(_wall_pt(p, CANOPY_LOW), _wall_pt(q, CANOPY_LOW), _wall_pt(q, CANOPY_Y), _wall_pt(p, CANOPY_Y),
			out, CANOPY_STONE)
		b.quad(_wall_pt(p, CANOPY_Y), _wall_pt(q, CANOPY_Y), _wall_pt(q, CANOPY_Y + 0.11),
			_wall_pt(p, CANOPY_Y + 0.11), out, f.SNOW)
		if i in [2, 3, 4]:
			var count := roundi(p.distance_to(q) / 1.2)
			for j in range(1, count):
				var seam := p.lerp(q, float(j) / count) + n * 0.005
				f._rib(_wall_pt(seam, CANOPY_LOW), _wall_pt(seam, CANOPY_Y), 0.015, CANOPY_STONE.darkened(0.30))
	for i in range(1, plan.size() - 1):
		var snow := CANOPY_Y + 0.11
		b.tri(_wall_pt(plan[0], snow), _wall_pt(plan[i], snow), _wall_pt(plan[i + 1], snow), Vector3.UP, f.SNOW)
		b.tri(_wall_pt(plan[0], CANOPY_LOW), _wall_pt(plan[i], CANOPY_LOW), _wall_pt(plan[i + 1], CANOPY_LOW), Vector3.DOWN, f.CHARCOAL)


func _glazed_doors(side: float, outer: float) -> void:
	var door := 1.30
	var pitch := 0.95
	var lintel := LANDING_Y + 2.10
	f._face(side * outer * 0.5, lintel, 0.27, outer, CANOPY_LOW - lintel, ENTRY_GLASS, f.CURTAIN,
		Vector2(roundi(outer / 0.85), 3))
	for span: Vector2 in [Vector2(0, door - pitch), Vector2(door + pitch, outer)]:
		var w := span.y - span.x
		f._face(side * (span.x + span.y) * 0.5, LANDING_Y, 0.27, w, lintel - LANDING_Y, ENTRY_GLASS,
			f.CURTAIN, Vector2(maxi(1, roundi(w / 0.85)), 2))
	for i in 2:
		var x := side * door + (i - 0.5) * pitch
		f._face(x, LANDING_Y + 0.06, 0.28, pitch - 0.09, 1.98, ENTRY_GLASS, f.CURTAIN)
		f.batch.trim.box(Vector3(x + (0.34 if i == 0 else -0.34), 1.52, 0.33),
			Vector3(0.04, 0.42, 0.11), f.STEEL, f.wall, false)


func _stairs(half: float) -> void:
	var rim := half - PARAPET_W
	var trim: AkademKit.Builder = f.batch.trim
	var body := _body("NguEntranceStairs", Game.LAYER_WORLD | Game.LAYER_NAV)
	var rise := LANDING_Y / 6.0
	for i in 6:
		var d := STAIR_DEPTH - TREAD * i
		trim.box(Vector3(0, rise * (i + 0.5), d * 0.5), Vector3(2 * rim, rise, d),
			STAIR_STONE.lightened(0.025 * i), f.wall, false)
	for side: float in [-1.0, 1.0]:
		var size := Vector3(PARAPET_W, PARAPET_H, STAIR_DEPTH + 0.20)
		var centre := Vector3(side * (half - PARAPET_W * 0.5), PARAPET_H * 0.5, (STAIR_DEPTH - 0.20) * 0.5)
		trim.box(centre, size, PARAPET_STONE, f.wall, false)
		_solid_box(body, centre, size)
	# The flight has one smooth ramp and a level landing. Inset the ramp under the parapets.
	var hull := PackedVector3Array()
	for x in [-rim, rim]:
		hull.append_array([Vector3(x, -0.12, -0.20), Vector3(x, -0.12, STAIR_DEPTH),
			Vector3(x, 0.0, STAIR_DEPTH), Vector3(x, LANDING_Y, LANDING_DEPTH), Vector3(x, LANDING_Y, -0.20)])
	var wedge := ConvexPolygonShape3D.new()
	wedge.points = hull
	var collision := CollisionShape3D.new()
	collision.shape = wedge
	body.add_child(collision)
	# Handrails do not split the navigable stair width.
	for x: float in [-rim + 0.12, 0.0, rim - 0.12]:
		for y: float in [0.60, 0.92]:
			f._rib(f.wall * Vector3(x, y + LANDING_Y, LANDING_DEPTH),
				f.wall * Vector3(x, y + rise, STAIR_DEPTH - 0.08), 0.038, f.STEEL)
		for z: float in [LANDING_DEPTH, (LANDING_DEPTH + STAIR_DEPTH) * 0.5, STAIR_DEPTH - 0.08]:
			var y := lerpf(LANDING_Y, rise, (z - LANDING_DEPTH) / (STAIR_DEPTH - LANDING_DEPTH))
			f._rib(f.wall * Vector3(x, y, z), f.wall * Vector3(x, y + 0.92, z), 0.033, f.STEEL)


func _body(title: String, layers: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = title
	body.collision_layer = layers
	body.collision_mask = 0
	body.transform = f.wall
	f.batch.root.add_child(body)
	return body


func _solid_box(body: StaticBody3D, centre: Vector3, size: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var collision := CollisionShape3D.new()
	collision.shape = box
	collision.position = centre
	body.add_child(collision)


## Open lattice roof on the platform: meridian ribs, three rings, a small drum with a flagpole and the flag.
## It goes to the far builder (no distance cut, no collider): nothing to walk on or hit.
func _lattice(c: Vector3, r: float, h: float) -> void:
	var far: AkademKit.Builder = f.batch.far
	var seg := 16
	var levels := 6
	var grid := []
	for k in levels: # rows from the rim (0) up to 75 degrees
		var a := PI * 0.5 * k / levels
		var row := []
		for j in seg:
			var t := TAU * j / seg
			row.append(c + Vector3(cos(t) * r * cos(a), sin(a) * h, sin(t) * r * cos(a)))
		grid.append(row)
	var crown: Vector3 = c + Vector3.UP * h
	for j in seg:
		for k in levels - 1:
			f._rib(grid[k][j], grid[k + 1][j], 0.1, f.CHARCOAL, far)
		f._rib(grid[levels - 1][j], crown, 0.1, f.CHARCOAL, far)
	for k in [0, 2, 4]:
		for j in seg:
			f._rib(grid[k][j], grid[k][(j + 1) % seg], 0.08, f.CHARCOAL, far)
	var lower := []
	var upper := []
	for j in 8:
		var t := TAU * j / 8
		lower.append(crown + Vector3(cos(t) * 0.9, 0, sin(t) * 0.9))
		upper.append(crown + Vector3(cos(t) * 0.9, 0.7, sin(t) * 0.9))
	for j in 8:
		var nj := (j + 1) % 8
		f._rib(lower[j], lower[nj], 0.08, f.CHARCOAL, far)
		f._rib(upper[j], upper[nj], 0.08, f.CHARCOAL, far)
		f._rib(lower[j], upper[j], 0.08, f.CHARCOAL, far)
	# The mast starts at the crown, where the ribs meet.
	far.cyl(crown, 0.05, 0.04, MAST_TOP, 6, f.STEEL)
	for j in 3:
		far.box(crown + Vector3(-0.62, 2.7 - j * 0.27, 0.0), Vector3(1.2, 0.27, 0.03), f.FLAG[j], Transform3D.IDENTITY, false)
