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
const COLUMN_X := [-4.4, -2.3, 2.3, 4.4] # four granite columns; the outer pair stands clear of the wings
const COLUMN_Z := 0.9 # the columns stand in front of the glass wall
const COLUMN := Color("5b5650")
const BAY_GLASS := Color("35495c")
const CAP_DEPTH := 0.12 # snow on top of the bay
const MAST_TOP := 2.9 # flagpole top above the lattice crown; the flag hangs from 2.7 m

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
	_canopy()
	_entrance()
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


## Canopy over the door: a 14 m beige band with a rounded, faceted front (eight faces) and a snowy top.
func _canopy() -> void:
	var w := CANOPY_HALF
	var plan := [Vector2(-w, -2.6), Vector2(w, -2.6), Vector2(w, 0.0), Vector2(5.6, 1.3), Vector2(3.4, 2.0),
		Vector2(0.0, 2.2), Vector2(-3.4, 2.0), Vector2(-5.6, 1.3), Vector2(-w, 0.0)]
	var centre := Vector2.ZERO
	for p: Vector2 in plan:
		centre += p / plan.size()
	var b: AkademKit.Builder = f.b
	for i in plan.size():
		var p: Vector2 = plan[i]
		var q: Vector2 = plan[(i + 1) % plan.size()]
		var d := (q - p).normalized()
		var n2 := Vector2(d.y, -d.x)
		if n2.dot((p + q) * 0.5 - centre) < 0.0:
			n2 = -n2
		b.quad(_wall_pt(p, CANOPY_LOW), _wall_pt(q, CANOPY_LOW), _wall_pt(q, CANOPY_Y), _wall_pt(p, CANOPY_Y),
			f.wall.basis * Vector3(n2.x, 0, n2.y), f.SAND)
	for i in range(1, plan.size() - 1):
		b.tri(_wall_pt(plan[0], CANOPY_Y), _wall_pt(plan[i], CANOPY_Y), _wall_pt(plan[i + 1], CANOPY_Y), Vector3.UP, f.SNOW)
		b.tri(_wall_pt(plan[0], CANOPY_LOW), _wall_pt(plan[i], CANOPY_LOW), _wall_pt(plan[i + 1], CANOPY_LOW), Vector3.DOWN, f.CHARCOAL)


## Entrance "2": wide steps with granite parapets, a glass wall between the outer columns, the four-leaf door in a dark
## frame, and a white "2" on the canopy front.
func _entrance() -> void:
	# 2.4 m deep: the top step (the sixth, 0.56 m) is then 0.95 m deep, room for a capsule in front of the glass (z 0.22).
	f._steps(10.0, 2.4, 0.0, false)
	# Glass wall: dark backing plate, glass from the top step (z 0.22) between the outer columns, the door in the gap.
	f._box(0, 1.88, 0.05, 2.0 * COLUMN_X[3], 2.64, 0.1, f.CHARCOAL)
	var door_half: float = f.DOOR_W * 0.5 + 0.05
	for seg: Vector2 in [Vector2(COLUMN_X[0], -door_half), Vector2(door_half, COLUMN_X[3])]:
		var w := seg.y - seg.x
		f._face((seg.x + seg.y) * 0.5, CANOPY_Y - 3.6, 0.22, w, 2.6, BAY_GLASS, f.CURTAIN, Vector2(maxi(1, roundi(w / 1.1)), 2))
	var pitch: float = f.DOOR_W / 4.0
	for i in 4:
		var lx := (i - 1.5) * pitch
		f._face(lx, 0.6, 0.24, pitch - 0.1, 2.35, BAY_GLASS, f.CURTAIN, Vector2(1, 2))
		f._face(lx, 3.0, 0.24, pitch - 0.1, 0.2, BAY_GLASS, f.CURTAIN)
		f.batch.trim.box(Vector3(lx + (0.3 if i % 2 == 0 else -0.3), 1.6, 0.36), Vector3(0.045, 0.62, 0.12), f.STEEL, f.wall, false)
	for x: float in COLUMN_X:
		f._post(x, COLUMN_Z, CANOPY_LOW, 0.5, COLUMN)
	# White "2" with a dark outline (readable on the beige band from 30 m): digits about 1 m high, the height of the band.
	var sign: Label3D = f.world._sign_label("2", 2.0, 1.2, Color.WHITE, 1, 0.004)
	sign.outline_size = 14
	sign.outline_modulate = f.CHARCOAL
	sign.transform = f.wall * Transform3D(Basis.IDENTITY, Vector3(0, (CANOPY_LOW + CANOPY_Y) * 0.5, 2.3))
	sign.visibility_range_end = 220.0
	f.batch.root.add_child(sign)
	sign.position.y += f.ground_y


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
