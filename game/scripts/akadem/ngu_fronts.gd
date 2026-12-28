extends RefCounted
## Пирогова, 1 и 2. Parts are already scaled by the map exporter. Each skin lives on
## the chunk of its own OSM part, including the collision, signs and roof ornaments.
const FINISH := preload("res://scripts/akadem/ngu_finish.gdshader")
const CORNER := preload("res://scripts/akadem/ngu_corner.gd") # the glass bay, entrance 2 and lattice dome at the yard corner
const OLD_FRONT := "w463266525" # four-storey street block, linked to ngu_main by the raised passage
const COURT := "w474129844"     # back of the courtyard, under the smaller dome
const VESTIBULE := "w474129854"
const CANOPY := "w474129856"
const CREAM := Color("e4d7bb")
const WHITE := Color("eae7e0")
const SAND := Color("eadcc1")
const GRANITE := Color("827970")
const CHARCOAL := Color("373942")
const SNOW := Color("f3f7ff")
const STEEL := Color("b5bec5")
const BRONZE := Color("8d7959")
const GLASS := Color("627788")
const OLIVE := Color("a4ac59")
const FLAG := [SNOW, Color("254cb5"), Color("ce3832")] # stripes of the flag, top to bottom
const STAIR_POINTS := [Vector2(-458.4, -273.94), Vector2(-470.42, -253.7)] # yard walls with a stair strip (north, west)
# Corner ends of the two yard walls that meet the yard corner (north wing, west wing): their ground floor is smooth
# cladding up to the end of the entrance canopy.
const WING_ENDS := [Vector2(-472.68, -269.62), Vector2(-474.27, -266.45)]
const TITLE := "НОВОСИБИРСКИЙ ГОСУДАРСТВЕННЫЙ УНИВЕРСИТЕТ"

# UV counts panels. UV2.x selects the surface treatment in ngu_finish.gdshader.
enum { SOLID, TILE, OLD_WINDOW, WINDOW, CURTAIN, LOUVRE, STAINED, DOME }

class Batch:
	var root: Node3D
	var skin := AkademKit.Builder.new()    # walls, collider; ends at the distance cut of the chunk
	var supports := AkademKit.Builder.new() # columns and posts, collider
	var trim := AkademKit.Builder.new()     # small parts, ends at the distance cut of the chunk, no collider
	var far := AkademKit.Builder.new()      # roofs and masts seen from afar: no distance cut, no collider

	func _init(chunk: Node3D) -> void:
		root = chunk
		skin.st.set_uv(Vector2.ZERO)
		skin.st.set_uv2(Vector2.ZERO)

var world: AkademWorld
var ground_y := 0.0
var batches := {}
var batch: Batch
var b: AkademKit.Builder
var wall: Transform3D # +Z out, +X to the right when viewed from the street, centre of edge
var width: float
var base: float
var top: float
var tower_axis := Vector3.ZERO
var secondary := Vector3.ZERO
var tower_door := Vector3.ZERO
var edges := {} # directed pair of shared OSM vertices -> vertical extent
var arches := {} # directed edges of the parts over a passage (ngu_passages.gd)
var doors: Array[Vector3] = [] # entrances drawn on a wall line (world space, on the wall, not offset)
var wall_doors: Array[Vector2] = [] # new doors on the wall being drawn: (local x, index in doors)
var drawn_doors: Array[int] = [] # indices of doors that _windows has drawn
var stair_at := -1.0 # fraction along the wall of a full-height glass stair strip (-1: none), see _windows
var arch_piece := false # passage piece over an arch (base above 0): its windows follow the side pieces' floor grid
var joint := false # the wall edge meets a neighbour part of the same base, so their undersides are flush
var zones: Array[Vector2] = [] # local x ranges of ground-floor entrances on this wall: smooth cladding, no glass
var corner_zone := Vector2.ZERO # the same for the canopy reach on a yard wall at the corner (see _corner_zone)
var anchor_hits := {} # points of STAIR_POINTS and WING_ENDS that matched a wall (build warns about the rest)
var corner_built := false # the yard corner (CORNER) was built on the platform's dome
# Inside kit doors on joints between parts (invisible). The first two move to the outer or courtyard wall
# as university entrances; the rest are removed, the big south and east entrances already serve those sides.
const MOVED_DOORS := [Vector2(-432.7, -292.53), Vector2(-476.38, -235.7)]
const REMOVED_DOORS := [Vector2(-409.35, -294.44), Vector2(-366.07, -289.7), Vector2(-432.81, -166.62)]
# Courtyard doors of the west, north and south wings, at least two bays from the arches.
const EXTRA_DOORS := [Vector2(-466.3, -240.1), Vector2(-428.0, -283.0), Vector2(-440.0, -185.0)]
const DOOR_W := 3.6 # four-leaf glass door
const VEST_GAP := 1.8 # from the back of the tower's vestibule to the tower


func build(map: AkademWorld) -> void:
	world = map
	ground_y = AkademTerrain.height(-421.0, -239.0)
	var parts: Array[Dictionary] = []
	var segs := [] # every ring edge as [a, end, base]
	for part: Dictionary in world.data.buildings:
		if part.get("key") in ["ngu_main", "ngu_new"] or part.get("osm") in [OLD_FRONT, COURT, CANOPY, VESTIBULE]:
			parts.append(part)
			var points := AkademWorld._pts(part.v)
			for ring: Array in part.rings:
				for i in ring.size():
					var a := points[int(ring[i - 1])]
					var end := points[int(ring[i])]
					edges[Rect2(a, end - a)] = Vector2(part.base, part.top)
					segs.append([a, end, part.base, _windowed(part, points)])
					if (i - 1 + ring.size()) % ring.size() in part.get("jamb_edges", []):
						arches[Rect2(a, end - a)] = true
			if part.osm == CANOPY:
				tower_axis = _edge(points[0], points[1]).basis.z
	if parts.is_empty():
		return
	_relocate_entrances(segs)
	# Remove only the two placeholder kits and their boards before the generic
	# detail pass. The original spawn coordinates are independent of these lists.
	for e: Array in world.data.entrances.duplicate():
		if int(e[4]) not in [3, 4]:
			continue
		world.data.entrances.erase(e)
		if int(e[4]) == 4:
			secondary = Vector3(e[0], 0, e[1])
		else:
			tower_door = Vector3(e[0], 0, e[1])
		for sign: Dictionary in world.data.signs.duplicate():
			if sign.kind in ["board", "canopy"] and Vector2(sign.p[0] - e[0], sign.p[1] - e[1]).length() < 0.5:
				world.data.signs.erase(sign)
	for part in parts:
		_part(part)
	for i in doors.size():
		if not drawn_doors.has(i):
			push_warning("NGU: entrance at %s is on no wall that _windows draws, so no door was made" % doors[i])
	if not corner_built:
		push_warning("NGU: no dome at the yard corner %s, so the corner was not built" % CORNER.CENTRE)
	for p: Vector2 in STAIR_POINTS + WING_ENDS:
		if not anchor_hits.has(p):
			push_warning("NGU: no yard wall through %s, so its stair strip or ground-floor zone is missing" % p)
	while world.domes.has(null):
		world.domes.erase(null)
	var mat := ShaderMaterial.new()
	mat.shader = FINISH
	for group: Batch in batches.values():
		for builder: AkademKit.Builder in [group.skin, group.supports, group.trim, group.far]:
			if not builder.count:
				continue
			var mesh := builder.commit()
			var mi := world._add_mesh(mesh, "NSU", builder != group.trim and builder != group.far, group.root)
			mi.position.y += ground_y
			if builder == group.skin:
				mi.material_override = mat
				_collision(mi, mesh.get_faces(), group.root)
			elif builder == group.trim:
				mi.visibility_range_end = 155.0
			elif builder == group.far:
				# No distance cut and no collider, but the chunk's sink reserve must cover the roof too.
				_reserve_sink(mesh.get_faces(), group.root)
			else:
				world._add_collider(mi, mesh.get_faces(), Game.LAYER_WORLD | Game.LAYER_NAV, "Solid")


func _collision(mi: MeshInstance3D, faces: PackedVector3Array, chunk: Node3D) -> void:
	_reserve_sink(faces, chunk)
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var p := faces[i + 1]
		var q := faces[i + 2]
		# Match the porch split in AkademWorld: the bake must see the outer
		# edge of the cladding, but leave the passages under galleries open.
		var dest := low if minf(a.y, minf(p.y, q.y)) < 2.4 else high
		dest.append(a)
		dest.append(p)
		dest.append(q)
	world._add_collider(mi, low, Game.LAYER_WORLD | Game.LAYER_NAV, "GroundSolid")
	world._add_collider(mi, high, Game.LAYER_WORLD, "Solid")


## Raises the chunk's sink reserve to cover these faces. EndingSequence._sink tilts the chunk by up to 0.12 rad on each
## axis, so a tall roof far from the pivot can rise more than the usual 6 m reserve.
func _reserve_sink(faces: PackedVector3Array, chunk: Node3D) -> void:
	var depth := float(chunk.get_meta("sink"))
	for v in faces:
		depth = maxf(depth, v.y + ground_y + 0.12 * (absf(v.x) + absf(v.z)) + 0.5)
	chunk.set_meta("sink", depth)


func _edge(a: Vector2, e: Vector2) -> Transform3D:
	var x := Vector3(a.x - e.x, 0, a.y - e.y).normalized()
	return Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), Vector3(a.x + e.x, 0, a.y + e.y) * 0.5)


func _part(part: Dictionary) -> void:
	var pts := AkademWorld._pts(part.v)
	var centre := Vector2.ZERO
	for p in pts:
		centre += p
	centre /= pts.size()
	var cell := (centre / AkademWorld.CHUNK).floor()
	var key := "Chunk_%d_%d" % [cell.x, cell.y]
	if not batches.has(key):
		batches[key] = Batch.new(world.get_node(key))
	batch = batches[key]
	b = batch.skin
	base = part.base
	top = part.top
	arch_piece = part.get("passage", false) and base > 0.2
	var osm := String(part.osm)
	if part.key == "ngu_new" and pts.size() == 16 and base > 20:
		_dome(centre)
		return
	if osm == CANOPY:
		wall = _edge(pts[0], pts[1])
		# The generic pavement lamps otherwise put a post through the stair flight.
		var stair := wall * Vector3(0, 0, 1.45)
		world._clear.append(Vector3(stair.x, stair.z, 3.6))
		wall.origin -= batch.root.position
		_new_entry(pts[0].distance_to(pts[1]))
		return
	if osm == VESTIBULE:
		wall = _edge(pts[1], pts[2])
		wall.origin -= batch.root.position
		width = pts[1].distance_to(pts[2])
		_vestibule(pts[0].distance_to(pts[1]))
		return
	if base == 18 and top < 22:
		wall = _edge(pts[1], pts[2])
		wall.origin = Vector3(centre.x, 0, centre.y) - batch.root.position
		_pyramid(Vector3.ZERO, top + 0.04, 2.05, 1.29)
	for ring: Array in part.rings:
		for i in ring.size():
			var a := pts[int(ring[i])]
			var end := pts[int(ring[(i + 1) % ring.size()])]
			var neighbour: Vector2 = edges.get(Rect2(end, a - end), Vector2(0, 0))
			if neighbour.x <= base and neighbour.y >= top:
				continue
			width = a.distance_to(end)
			wall = _edge(a, end)
			joint = edges.has(Rect2(end, a - end)) and absf(neighbour.x - base) < 0.01
			if arches.has(Rect2(end, a - end)):
				# Jamb of a passage: granite lining from the ground to the arch, no windows.
				wall.origin -= batch.root.position
				_jamb(neighbour.x)
				continue
			var side_door := wall.origin.distance_to(secondary) < 0.5
			if base == 0:
				_align_doors()
			corner_zone = _corner_zone(a, end)
			_find_entrances(side_door)
			wall.origin -= batch.root.position
			if part.key == "ngu_main" or osm == OLD_FRONT:
				var street := osm == OLD_FRONT and width > 40 and wall.basis.z.z > 0.9
				_windows(true, street, side_door)
			elif base == 3.0 or top < 5.0:
				_gallery()
			elif top > 29.0:
				_tower()
			elif base >= 18.0:
				_curtain(base, top, 0.19, 3)
			elif pts.size() == 4 and pts[0].distance_to(pts[2]) < 16.0 and not part.get("passage", false):
				# Projecting front block below the recessed upper strip.
				_glazed_block()
				if wall.basis.z.dot(tower_axis) > 0.98:
					# The procedural roof vents occupy the base of the roof lantern.
					var inv := wall.inverse()
					for vent: Array in world.data.roofprops.duplicate():
						if float(vent[1]) == top and (inv * (Vector3(vent[0], 0, vent[2]) - batch.root.position)).length() < 6:
							world.data.roofprops.erase(vent)
			else:
				# The yard faces of the north and west wings (courtyard block) carry one stair strip each.
				stair_at = _stair_at(a, end)
				_windows(false, false, false)
				stair_at = -1.0


## Where the strip stands on the wall piece a-e: the fraction from e (the local start of the wall), or -1.
## STAIR_POINTS (yard walls of the north and west wings, kept clear of the arches and the doors) are matched by a point
## on the piece, because the arches cut each wall into pieces.
func _stair_at(a: Vector2, e: Vector2) -> float:
	for t: Vector2 in STAIR_POINTS:
		if Geometry2D.get_closest_point_to_segment(t, a, e).distance_to(t) < 0.05:
			anchor_hits[t] = true
			return t.distance_to(e) / a.distance_to(e)
	return -1.0


## Local x range (the frame of _edge(a, e): +x toward a) of the ground floor from the piece's end at the yard corner
## to the nearer end of the entrance canopy, or zero for pieces that are not a corner wing. width is set before the call.
func _corner_zone(a: Vector2, e: Vector2) -> Vector2:
	for c: Vector2 in WING_ENDS:
		if minf(a.distance_to(c), e.distance_to(c)) > 0.3:
			continue
		anchor_hits[c] = true
		var near_a := a.distance_to(c) < e.distance_to(c)
		var from := a if near_a else e
		var to := e if near_a else a
		var u := (to - from).normalized()
		var reach := INF
		var end := Vector2.ZERO
		for p: Vector2 in CORNER.canopy_ends():
			if p.distance_to(from) < reach:
				reach = p.distance_to(from)
				end = p
		var t := clampf((end - from).dot(u), 0.0, width)
		var half := width * 0.5
		return Vector2(half - t, half) if near_a else Vector2(-half, -half + t)
	return Vector2.ZERO


func _relocate_entrances(segs: Array) -> void:
	# Drop the kit doors on the inside joints; the entrances below are drawn by _windows.
	for e: Array in world.data.entrances.duplicate():
		var p := Vector2(e[0], e[1])
		if int(e[4]) == 1 and (MOVED_DOORS.any(func(q: Vector2) -> bool: return p.distance_to(q) < 0.05)
				or REMOVED_DOORS.any(func(q: Vector2) -> bool: return p.distance_to(q) < 0.05)):
			world.data.entrances.erase(e)
	for p: Vector2 in MOVED_DOORS + EXTRA_DOORS:
		_place_door(p, segs)


## Puts an entrance on the free wall nearest to p (no neighbour, at least 5.5 m long, drawn by _windows), at least
## 2.6 m from its ends.
func _place_door(p: Vector2, segs: Array) -> void:
	var best := []
	var best_d := INF
	for s: Array in segs:
		var a: Vector2 = s[0]
		var end: Vector2 = s[1]
		if float(s[2]) != 0.0 or not bool(s[3]) or a.distance_to(end) < 5.5 or edges.has(Rect2(end, a - end)):
			continue
		var d := Geometry2D.get_closest_point_to_segment(p, a, end).distance_to(p)
		if d < best_d:
			best_d = d
			best = s
	if best.is_empty():
		push_warning("NGU: no free wall near %s for an entrance" % p)
		return
	var a: Vector2 = best[0]
	var end: Vector2 = best[1]
	var u := (end - a).normalized()
	var t := clampf((p - a).dot(u), 2.6, a.distance_to(end) - 2.6)
	var at := Vector3(a.x, 0, a.y) + Vector3(u.x, 0, u.y) * t
	doors.append(at)


func _align_doors() -> void:
	# Keep the generic side entrance kits in front of the cladding. Their pads
	# already extend beyond the spawn positions in the unmodified map.
	for e: Array in world.data.entrances:
		if int(e[4]) != 1:
			continue
		var p := Vector3(e[0], 0, e[1])
		var local := wall.inverse() * p
		if absf(local.z) > 0.1 or absf(local.x) > width * 0.5:
			continue
		if Basis(Vector3.UP, deg_to_rad(e[2])).z.dot(wall.basis.z) > 0.99:
			p += wall.basis.z * (0.34 - local.z)
			e[0] = p.x
			e[1] = p.z


## Ground-floor entrances on the wall being built (world space, before the origin shift). Every entrance on the wall
## gets a zone with its own half width (kit kinds from AkademWorld.ENT_HALF); new glass doors also go to wall_doors.
## True when _part draws this wall with _windows, the only walls that can take a new door. Mirrors the branches of _part.
func _windowed(part: Dictionary, pts) -> bool:
	var osm := String(part.osm)
	if osm == CANOPY or osm == VESTIBULE or (part.key == "ngu_new" and pts.size() == 16 and part.base > 20):
		return false
	if part.key == "ngu_main" or osm == OLD_FRONT:
		return true
	if part.base == 3.0 or part.top < 5.0 or part.top > 29.0 or part.base >= 18.0:
		return false
	return not (pts.size() == 4 and pts[0].distance_to(pts[2]) < 16.0 and not part.get("passage", false))


func _find_entrances(side_door: bool) -> void:
	wall_doors.clear()
	zones.clear()
	if base > 0.2:
		return
	if corner_zone.x < corner_zone.y:
		zones.append(corner_zone)
	for i in doors.size():
		var lp := wall.affine_inverse() * doors[i]
		if absf(lp.z) < 0.05 and absf(lp.x) < width * 0.5:
			wall_doors.append(Vector2(lp.x, i))
			zones.append(Vector2(lp.x - 2.2, lp.x + 2.2))
	for e: Array in world.data.entrances:
		var lp := wall.affine_inverse() * Vector3(e[0], 0, e[1])
		var half := float(AkademWorld.ENT_HALF.get(int(e[4]), 1.5)) + 0.7 # canopy half width plus glass beside its columns
		if absf(lp.z) < 0.5 and absf(lp.x) < width * 0.5 + half:
			zones.append(Vector2(lp.x - half, lp.x + half))
	if side_door:
		zones.append(Vector2(-2.95, 2.95)) # under the canopy of the big side entrance


## Wall parts between the entrance zones (local x ranges), used for glass on the ground floor.
func _gaps() -> Array:
	var sorted := zones.duplicate()
	sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var gaps := []
	var cur := -width * 0.5
	for r: Vector2 in sorted:
		if r.x > cur + 0.01:
			gaps.append(Vector2(cur, minf(r.x, width * 0.5)))
		cur = maxf(cur, r.y)
	if cur < width * 0.5 - 0.01:
		gaps.append(Vector2(cur, width * 0.5))
	return gaps


func _zone_at(x: float) -> bool:
	return _zone_overlap(x, x)


func _zone_overlap(a: float, b: float) -> bool:
	for r: Vector2 in zones:
		if b > r.x and a < r.y:
			return true
	return false


func _box(x: float, y: float, z: float, w: float, h: float, depth: float, col: Color) -> void:
	b.box(Vector3(x, y, z), Vector3(w, h, depth), col, wall, false)


func _post(x: float, z: float, h: float, w: float, col: Color) -> void:
	batch.supports.box(Vector3(x, h * 0.5, z), Vector3(w, h, w), col, wall)


# Clockwise from outside. One opaque material across windows, reveals, glass and stone.
func _panel(p: Vector3, q: Vector3, r: Vector3, s: Vector3, col: Color, kind: int, tiles: Vector2, seed := 0.0) -> void:
	var st := b.st
	st.set_normal((s - p).cross(q - p).normalized())
	st.set_color(col)
	st.set_uv2(Vector2(kind, seed))
	var uv := [Vector2.ZERO, Vector2(0, tiles.y), tiles, Vector2(tiles.x, 0)]
	var points := [p, q, r, s]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uv[i])
		st.add_vertex(points[i])
	st.set_uv2(Vector2.ZERO)
	st.set_uv(Vector2.ZERO)
	b.count += 2


func _face(x: float, y: float, z: float, w: float, h: float, col: Color, kind := SOLID, tiles := Vector2.ONE) -> void:
	var p := wall * Vector3(x - w * 0.5, y, z)
	var u := Vector3.UP * h
	var v := wall.basis.x * w
	_panel(p, p + u, p + u + v, p + v, col, kind, tiles, fposmod(p.x * 3.73 + y * 7.31 + p.z, 1.0))


func _cap(col: Color, depth := 0.54) -> void:
	_box(0, top - 0.06, 0.04, width, 0.34, depth, col)
	_box(0, top + 0.15, 0.04, width, 0.09, depth + 0.04, SNOW)


func _windows(old: bool, street: bool, side_door: bool) -> void:
	var stone := CREAM if old else WHITE
	var frames := OLD_WINDOW if old else WINDOW
	var bays := 16 if street else maxi(1, roundi(width / (2.87 if old else 2.56)))
	if side_door:
		bays = 8
	# A passage piece over an arch takes the floor grid of the side pieces (they start at 0), so its rows line up.
	var grid := 0.0 if arch_piece else base
	var floors := maxi(1, roundi((top - grid) / (3.5 if old else 3.2)))
	var plinth := 0.56 if grid == 0.0 else 0.06
	var band := 0.56 if base == 0 else 0.06 # granite at the foot of the wall
	var foot := base + 0.015 if base > 0.2 else base # off the ceiling of the part below: flush faces flicker
	var cornice := 0.84 if old else 0.47
	var pitch := width / bays
	var rise := (top - grid - plinth - cornice) / floors
	var glass_w := pitch * (0.71 if old else 0.54)
	var gap := pitch - glass_w
	var y0 := grid + plinth
	# Above an arch the facade starts at its top (low_edge): piers, sills and windows stop there. A floor whose
	# glass lies entirely below it is dropped; a window that straddles it is cut at that line, rows stay in place.
	var low_edge := base + band
	var first := 0
	if arch_piece:
		var h_rel := 0.65 if old else 0.49
		var glass_top := rise * ((1.0 - h_rel) * 0.55 + h_rel) # glass top above the floor's bottom
		while first < floors and y0 + first * rise + glass_top < low_edge:
			first += 1
	var z := 0.23 if old else 0.19
	# Bays that touch an entrance zone lose their ground-floor windows. Each run of them is one smooth
	# cladding block between full-height piers; the piers inside a run are lifted above the ground floor.
	var zb: Array[bool] = []
	for i in bays:
		var x0 := i * pitch - width * 0.5
		var hit := false
		for r: Vector2 in zones:
			hit = hit or (x0 + pitch > r.x and x0 < r.y)
		zb.append(hit)
	var stair_bay := -1 if stair_at < 0.0 else clampi(roundi(bays * stair_at), 0, bays - 1)
	if stair_bay >= 0 and zb[stair_bay]:
		stair_bay = -1
	var runs: Array[Vector2] = []
	var start := -1
	for i in range(bays + 1):
		var on := i < bays and zb[i]
		if on and start < 0:
			start = i
		elif not on and start >= 0:
			runs.append(Vector2(start * pitch - width * 0.5 + gap * 0.5, i * pitch - width * 0.5 - gap * 0.5))
			start = -1
	var spans := []
	var from := -width * 0.5
	for r: Vector2 in runs:
		spans.append(Vector2(from, r.x))
		from = r.y
	spans.append(Vector2(from, width * 0.5))
	for sp: Vector2 in spans:
		_box((sp.x + sp.y) * 0.5, (foot + base + band) * 0.5, z * 0.5, sp.y - sp.x, base + band - foot, z, GRANITE)
	_box(0, top - cornice * 0.5, z * 0.5, width, cornice, z, GRANITE if old else WHITE)
	_cap(GRANITE if old else STEEL, 0.88 if old else 0.58)
	if old:
		_box(0, top - cornice, 0.15, width, 0.1, 0.35, WHITE)
		if width > 9:
			_box(width * 0.5 - 0.2, (base + top) * 0.5, 0.29, 0.13, top - base, 0.14, STEEL)
	# Continuous jamb strips and horizontal spandrels form real openings;
	# the glass sits just in front of the original procedural wall.
	var height := rise * floors
	for i in bays + 1:
		var edge := i == 0 or i == bays
		var w := gap * 0.5 if edge else gap
		var x := pitch * i - width * 0.5
		if edge:
			x -= signf(x) * w * 0.5
		var projection := z + (0.12 if old and i % 2 == 0 else 0.0)
		var lift := rise if i > 0 and i < bays and zb[i - 1] and zb[i] else 0.0 # no pier inside an entrance zone
		var low_pier := low_edge if arch_piece else y0 + lift # piers stand on the granite foot above an arch
		var pier := y0 + height - low_pier
		_face(x, low_pier, projection, w, pier, stone, TILE, Vector2(w, pier))
		for side in [-1.0, 1.0]:
			var at := wall * Vector3(x + side * w * 0.5, low_pier, 0)
			var up := Vector3.UP * pier
			var out := wall.basis.z * projection
			b.quad(at, at + up, at + up + out, at + out, wall.basis.x * side, stone.darkened(0.18))
	for j in range(first, floors):
		var y := y0 + j * rise
		var h := rise * (0.65 if old else 0.49)
		if not old and j == floors - 1:
			h *= 0.52
		var dy := (rise - h) * 0.55
		var gy := maxf(y + dy, low_edge) # glass bottom; a window cut by the arch top starts on that line
		var gh := y + dy + h - gy
		# Wall under the glass, down to the arch top (the first kept floor covers the whole band above it).
		var sill_low := low_edge if j == first else y
		for i in bays:
			var x := (i + 0.5) * pitch - width * 0.5
			if (j == 0 and zb[i]) or i == stair_bay:
				continue  # the entrance zone: smooth cladding and the doors instead of windows; the stair strip below
			var blind := (old and (i + 3 * j) % 11 == 0)
			var sill := gy - sill_low
			if sill > 0.001:
				_face(x, sill_low, z, glass_w, sill, stone, LOUVRE if old else TILE, Vector2(glass_w, sill))
			_face(x, y + dy + h, z, glass_w, rise - dy - h, stone, TILE, Vector2(glass_w, rise - dy - h))
			_face(x, gy, 0.055, glass_w, gh, Color("aaa99a") if blind else GLASS, frames)
			if street:
				_box(x, gy - 0.04, z + 0.025, glass_w + 0.09, 0.08, 0.18, WHITE)
			for k in 2:
				var at := wall * Vector3(x - glass_w * 0.5, gy + k * gh, 0.05)
				var right := wall.basis.x * glass_w
				var out := wall.basis.z * (z - 0.05)
				b.quad(at, at + right, at + right + out, at + out, Vector3.UP if k == 0 else Vector3.DOWN,
					WHITE if k == 0 else GRANITE)
			if street and j > 0 and (i + j * 3) % 5 == 0:
				_box(x + 1.15, y + 0.04, 0.47, 0.71, 0.51, 0.35, WHITE)
				batch.trim.cyl(Vector3.ZERO, 0.19, 0.19, 0.025, 10, GRANITE, true,
					wall * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x + 1.05, y + 0.04, 0.64)))
	if stair_bay >= 0:
		# Stair tower: one glass strip from the foot to the cornice, in the bay where the windows would be.
		var sy := top - cornice
		_face((stair_bay + 0.5) * pitch - width * 0.5, y0, 0.055, glass_w, sy - y0, GLASS, CURTAIN, Vector2(1, roundi((sy - y0) / 1.6)))
	for r: Vector2 in runs:
		var top_zone := y0 + rise
		_box((r.x + r.y) * 0.5, (foot + top_zone) * 0.5, z * 0.5, r.y - r.x, top_zone - foot, z, stone)
	for d: Vector2 in wall_doors:
		drawn_doors.append(int(d.y))
		_entrance(d.x, z)
	if street or side_door:
		_old_entry(street)


## Glass university entrance on a ground-floor zone: four-leaf doors in a dark frame, a low porch and a flat snowy canopy.
func _entrance(x: float, z: float) -> void:
	# Porch in two 8 cm steps, so no riser is an obstacle.
	_box(x, 0.04, z + 0.85, DOOR_W + 1.0, 0.08, 1.7, GRANITE)
	_box(x, 0.08, z + 0.5, DOOR_W + 0.6, 0.16, 1.0, GRANITE)
	# Dark plate behind the glass, leaves in front of it.
	_box(x, 1.46, z + 0.07, DOOR_W + 0.16, 2.6, 0.2, CHARCOAL)
	var pitch := DOOR_W / 4
	for i in 4:
		var lx := x + (i - 1.5) * pitch
		_face(lx, 0.26, z + 0.2, pitch - 0.1, 2.0, GLASS, CURTAIN, Vector2(1, 2))
		_face(lx, 2.3, z + 0.2, pitch - 0.1, 0.4, GLASS, CURTAIN)
		batch.trim.box(Vector3(lx + (0.3 if i % 2 == 0 else -0.3), 1.2, z + 0.28),
			Vector3(0.045, 0.62, 0.12), STEEL, wall, false)
	# Flat canopy with a snow cap, clear of the neighbouring windows.
	_box(x, 3.05, z + 0.75, DOOR_W + 0.8, 0.3, 1.5, CHARCOAL)
	_box(x, 3.22, z + 0.8, DOOR_W + 0.85, 0.06, 1.6, SNOW)


func _curtain(y: float, end: float, depth: float, rows: int) -> void:
	var n := maxi(1, roundi(width / 1.09))
	var low := y + (0.015 if joint else 0.003)  # off a joint's flush ceiling (dark wedge), else barely off it
	if y > 0.2 or zones.is_empty():
		_face(0, y, depth, width, end - y, GLASS, CURTAIN, Vector2(n, rows))
		for i in range(0, n + 1, 3):
			batch.trim.box(Vector3((float(i) / n - 0.5) * (width - 0.06), (low + end) * 0.5, depth + 0.025),
				Vector3(0.065, end - low, 0.07), CHARCOAL, wall, false)
		return
	# Ground floor with entrances: glass in the gaps and above 3.2 m, smooth cladding in the zones.
	var lintel := minf(y + 3.2, end)
	_face(0, lintel, depth, width, end - lintel, GLASS, CURTAIN, Vector2(n, rows * (end - lintel) / (end - y)))
	var at := -width * 0.5
	for g: Vector2 in _gaps():
		if g.x > at + 0.01:
			_smooth(at, g.x, y, lintel, depth)
		_face((g.x + g.y) * 0.5, y, depth, g.y - g.x, lintel - y, GLASS, CURTAIN, Vector2(maxi(1, roundi((g.y - g.x) / 1.09)), 1))
		at = g.y
	if at < width * 0.5 - 0.01:
		_smooth(at, width * 0.5, y, lintel, depth)
	for i in range(0, n + 1, 3):
		var mx := (float(i) / n - 0.5) * (width - 0.06)
		var bottom := lintel if _zone_at(mx) else low
		batch.trim.box(Vector3(mx, (bottom + end) * 0.5, depth + 0.025), Vector3(0.065, end - bottom, 0.07), CHARCOAL, wall, false)


## Smooth cladding block for an entrance zone between local x a and b.
func _smooth(a: float, b: float, y: float, top: float, depth: float) -> void:
	_box((a + b) * 0.5, (y + top) * 0.5, depth * 0.5, b - a, top - y, depth, WHITE)


## Granite lining 25 cm proud of a passage jamb, from the ground to the arch. Smooth: no windows.
func _jamb(h: float) -> void:
	_box(0, h * 0.5, 0.125, width, h, 0.25, GRANITE)


func _gallery() -> void:
	if base == 0:
		# The upper glass volume overlaps this ground storey by 80 cm.
		_box(0, 1.5, 0.08, width, 3, 0.16, WHITE)
		var n := maxi(1, roundi(width / 2.8))
		for i in n:
			var x := (i + 0.5) * width / n - width * 0.5
			var pw := width / n * 0.59
			if _zone_overlap(x - pw * 0.5, x + pw * 0.5):
				continue # entrance zone: the white backing shows instead of glass
			_face(x, 0.65, 0.19, pw, 1.95, GLASS, WINDOW)
		return
	_curtain(base, top, 0.32, roundi((top - base) / 1.58))
	# Bottoms start above base. At a joint with a same-base part, flush undersides z-fight as a dark wedge: 1.5 cm there.
	var low := base + (0.015 if joint else 0.003)
	for side in [-1.0, 1.0]:
		_box(side * (width * 0.5 - 0.03), (low + top) * 0.5, 0.16, 0.063, top - low, 0.35, CHARCOAL)
	_box(0, (low + base + 0.12) * 0.5, 0.17, width, base + 0.12 - low, 0.36, CHARCOAL)
	_cap(CHARCOAL, 0.71)
	if width > 23 and (top < 10 or width < 30):
		var count := roundi(width / 6)
		for i in count:
			var x := (i + 0.5) * width / count - width * 0.5
			var pos := batch.root.position + wall * Vector3(x, 0, -1.25)
			if not world.cleared(pos.x, pos.z) and not world.in_building(pos, 0.6):
				_post(x, -1.25, base, 0.54, GRANITE)


func _glazed_block() -> void:
	_curtain(base, top - 3.1, 0.23, 10)
	for side in [-1.0, 1.0]:
		_box(side * (width * 0.5 - 0.035), (base + top - 3.1) * 0.5, 0.13, 0.07, top - base - 3.1, 0.28, CHARCOAL)
	_box(0, top - 1.55, 0.14, width, 3.1, 0.28, GRANITE)
	for i in 4:
		_face((i - 1.5) * width * 0.235, top - 2.06, 0.31, 1.17, 1.07, GLASS, WINDOW)
	_cap(STEEL, 0.65)


func _tower() -> void:
	if base > 10:
		_glazed_block()
		return
	var facing := wall.basis.z.dot(tower_axis)
	var front := facing > 0.96 and width > 4.4 and width < 5
	var back := facing < -0.96 and width > 9.5
	var thickness := 0.55 if front else 0.24
	var tint := GRANITE if width < 3 else SAND
	_box(0, 0.5, thickness * 0.5, width, 1.0, thickness, CHARCOAL)
	_box(0, top - 1.82, thickness * 0.5, width, 3.64, thickness, GRANITE)
	_face(0, 1, thickness, width, top - 4.64, tint, TILE, Vector2(width, top - 4.64))
	for side in [-1.0, 1.0]:
		var p := wall * Vector3(side * width * 0.5, 1, 0)
		var up := Vector3.UP * (top - 4.64)
		var out := wall.basis.z * thickness
		b.quad(p, p + up, p + up + out, p + out, wall.basis.x * side, tint.darkened(0.08))
	_cap(GRANITE, thickness * 2)
	# On each side the projecting stairwell has a tall gridded central strip.
	if absf(facing) < 0.15 and width > 10 and width < 11:
		_stairwell_glass()
		for x in [-3.1, 3.1]:
			_box(x, top * 0.45, 0.3, 0.13, top * 0.9, 0.18, GRANITE)
		for i in 5:
			_face((i - 2) * 1.62, top - 2.4, 0.28, 0.59, 0.91, GLASS, WINDOW)
		if (wall.origin + batch.root.position).distance_to(tower_door) < 0.5:
			_side_doors()
	elif back or (width > 20 and absf(facing) < 0.15):
		var offset := 0.0 if back else signf(wall.basis.x.dot(tower_axis)) * -7.65
		for j in 10:
			for side in [-1.0, 1.0]:
				_face(offset + side * 1.57, 1.25 + 3.2 * j, thickness + 0.04, 1.58, 1.67 if j < 9 else 0.83, GLASS, WINDOW)


## Central glass of the stairwell (6.12 m wide, from 0.58 m). Where an entrance zone is, its ground floor is smooth cladding.
func _stairwell_glass() -> void:
	var lintel := 3.2
	var rows := 17.0 * (top - 4.35 - lintel) / (top - 4.35 - 0.58)
	_face(0, lintel, 0.31, 6.12, top - 4.35 - lintel, GLASS, CURTAIN, Vector2(7, rows))
	var at := -3.06
	for g: Vector2 in _gaps():
		var a := maxf(g.x, -3.06)
		var b := minf(g.y, 3.06)
		if a >= b:
			continue
		if a > at + 0.01:
			_smooth(at, a, 0.58, lintel, 0.31)
		_face((a + b) * 0.5, 0.58, 0.31, b - a, lintel - 0.58, GLASS, CURTAIN, Vector2(maxi(1, roundi((b - a) / 1.09)), 2))
		at = b
	if at < 3.06 - 0.01:
		_smooth(at, 3.06, 0.58, lintel, 0.31)


func _label(text: String, y: float, z: float, w: float, h: float) -> void:
	var label := world._sign_label(text, h, w, Color("f4e3b6"), text.count("\n") + 1, 0.002)
	label.transform = wall * Transform3D(Basis.IDENTITY, Vector3(0, y, z))
	label.position.y += ground_y
	label.visibility_range_end = 140.0
	batch.root.add_child(label)


func _steps(w: float, depth: float, back := 0.0, drifts := true) -> void:
	# Keep each riser below the climb limit of the player's 40 cm capsule.
	var rise := 0.56 / 6
	for i in 6:
		var d := depth - 0.29 * i
		_box(0, rise * (i + 0.5), d * 0.5, w, rise, d, GRANITE.lightened(i * 0.029))
	if not drifts:
		# Open sides (no wall to lean the snow on): a flat granite parapet to the top step, 0.56 m.
		for side: float in [-1.0, 1.0]:
			_box(side * (w * 0.5 + 0.15), 0.28, depth * 0.5, 0.3, 0.56, depth, GRANITE)
		return
	# Snow drifts (about 35°) against the sides, along the nosings and, under the canopy, behind the
	# platform: a granny crossing the flight cannot lift her capsule over a bare side.
	var run := 0.84
	var top_d := depth - 0.29 * 5
	for side: float in [-1.0, 1.0]:
		var x := side * w * 0.5
		var out := Vector3(x + side * run, 0, 0)
		var lip := wall * Vector3(x, 0.56, top_d)
		var toe := wall * Vector3(x, 0, depth + 0.29)
		var rear := wall * Vector3(x, 0.56, back)
		var lip_out := wall * (out + Vector3(0, 0, top_d))
		var normal := wall.basis * Vector3(side * 0.56, run, 0).normalized()
		b.quad(rear, lip, lip_out, wall * (out + Vector3(0, 0, back)), normal, SNOW)
		var n := (toe - lip).cross(lip_out - lip).normalized()
		b.tri(lip, toe, lip_out, n if n.y > 0 else -n, SNOW)
		if back < 0.0:
			var heel := wall * Vector3(x, 0, back - run)
			var rear_out := wall * (out + Vector3(0, 0, back))
			var m := (heel - rear).cross(rear_out - rear).normalized()
			b.tri(rear, heel, rear_out, m if m.y > 0 else -m, SNOW)
	if back < 0.0:
		b.quad(wall * Vector3(-w * 0.5, 0.56, back), wall * Vector3(w * 0.5, 0.56, back),
			wall * Vector3(w * 0.5, 0, back - run), wall * Vector3(-w * 0.5, 0, back - run),
			wall.basis * Vector3(0, run, -0.56).normalized(), SNOW)


func _doors(w: float, z: float, count: int) -> void:
	var pitch := w / count
	_box(0, 1.92, z - 0.1, w + 0.16, 2.72, 0.2, CHARCOAL)
	for i in count:
		var x := (i + 0.5) * pitch - w * 0.5
		_face(x, 0.74, z + 0.025, pitch - 0.11, 1.94, GLASS, CURTAIN, Vector2(1, 2))
		_face(x, 2.8, z + 0.025, pitch - 0.11, 0.4, GLASS, CURTAIN)
		batch.trim.box(Vector3(x + (0.32 if i % 2 == 0 else -0.32), 1.62, z + 0.085),
			Vector3(0.045, 0.62, 0.12), STEEL, wall, false)


func _side_doors() -> void:
	_box(0, 1.35, 0.32, 4.18, 2.7, 0.22, CHARCOAL)
	_face(0, 0.1, 0.45, 4.0, 2.48, GLASS, CURTAIN, Vector2(4, 2))
	_box(0, 2.87, 1.25, 5.8, 0.34, 2.5, CHARCOAL)
	_box(0, 3.075, 1.25, 5.87, 0.07, 2.57, SNOW)
	for x in [-1.14, -0.86, 0.86, 1.14]:
		batch.trim.box(Vector3(x, 1.18, 0.52), Vector3(0.052, 0.6, 0.14), STEEL, wall)


func _old_entry(street: bool) -> void:
	if not street:
		# Secondary entrance of the lab wing. Its spawn is 1.3 m out from the wall.
		_side_doors()
		_box(0, 5.91, 0.28, 4.97, 5.65, 0.24, CHARCOAL)
		_face(0, 3.16, 0.42, 4.72, 5.42, GLASS, STAINED, Vector2(8, 10))
		return
	_steps(7.4, 3.7)
	_doors(4.55, 0.59, 4)
	_box(0, 1.66, 0.64, 0.26, 2.2, 0.22, SAND)
	for side in [-1.0, 1.0]:
		_post(side * 2.65, 0.47, 3.28, 0.54, SAND)
		_face(side * 2.65, 1.67, 0.76, 0.43, 0.58, Color("2c5183"))
	_box(0, 3.46, 1.35, 6.45, 0.65, 2.7, CHARCOAL)
	_box(0, 3.83, 1.35, 6.55, 0.09, 2.8, SNOW)
	_label(TITLE.replace(" ГОС", "\nГОС"), 3.46, 2.73, 6.15, 0.65)
	_face(0, 2.77, 0.64, 4.6, 0.43, GLASS, STAINED, Vector2(23, 2))


func _vestibule(depth: float) -> void:
	_box(0, 3.36, -depth * 0.5, width + 0.18, 6.72, depth + 0.18, CHARCOAL)
	_doors(width, 0.22, 4)
	_face(0, 3.87, 0.13, width, 2.84, GLASS, CURTAIN, Vector2(4, 3))
	_pyramid(Vector3(0, 0, -depth * 0.5), 6.7, 2.24, 2.02)
	# The way on into the tower, under the canopy slab: the vestibule stands 1.8 m off the glass wall.
	var front := wall
	_box(0, 1.67, -depth - VEST_GAP * 0.5, width, 3.34, VEST_GAP + 0.1, CHARCOAL)
	for side: float in [-1.0, 1.0]:
		wall = front * Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * width * 0.5, 0, -depth - VEST_GAP * 0.5))
		_face(-0.05 * side, 0.7, 0.03, VEST_GAP - 0.5, 2.4, GLASS, CURTAIN, Vector2(1, 2))
	wall = front


func _pyramid(offset: Vector3, y: float, half: float, h: float) -> void:
	var centre := wall * (offset + Vector3.UP * y)
	var apex := centre + Vector3.UP * h
	b.box(offset + Vector3.UP * (y - 0.06), Vector3(2 * half, 0.12, 2 * half), CHARCOAL, wall, false)
	for i in 4:
		var axis := wall.basis.rotated(Vector3.UP, i * PI * 0.5)
		var p := centre + (axis.z - axis.x) * half
		var q := centre + (axis.z + axis.x) * half
		var n := (apex - p).cross(q - p).normalized()
		b.tri(p, q, apex, -n, OLIVE)
		for j in range(1, 6):
			var a := p.lerp(q, j / 6.0)
			var tip := p.lerp(q, 0.5).lerp(apex, 1.0 - absf(j - 3.0) / 3.0) + (a - (p + q) * 0.5)
			_rib(a, tip, 0.045, CHARCOAL)
		for j in 4:
			_rib(p.lerp(apex, j * 0.25), q.lerp(apex, j * 0.25), 0.055, CHARCOAL)
		_rib(p, apex, 0.08, BRONZE)


func _new_entry(w: float) -> void:
	_steps(w + 1.25, 2.92, -4.5)
	_box(0, 0.28, -2.25, w + 1.25, 0.56, 4.5, GRANITE)
	_box(0, 3.92, -1.4, w + 1.08, 1.28, 3.1, CHARCOAL)
	_box(0, 4.62, -1.4, w + 1.19, 0.13, 3.22, SNOW)
	_label(TITLE.replace(" ", "\n"), 3.92, 0.19, w, 1.39)
	for side in [-1.0, 1.0]:
		_post(side * (w * 0.5 - 0.18), -0.46, 3.34, 0.4, GRANITE)
		_box(side * (w * 0.5 + 0.3), 3.91, 0.18, 0.11, 1.25, 0.09, Color("31988b"))
		_box(side * (w * 0.5 + 0.1), 0.89, -0.39, 0.42, 0.66, 1.86, GRANITE)


## A square bar from p to q. Into the trim builder unless another one is given (the corner roof: the far builder).
func _rib(p: Vector3, q: Vector3, size: float, col: Color, into: AkademKit.Builder = null) -> void:
	var axis := Basis.looking_at(q - p, Vector3.RIGHT if absf((q - p).normalized().y) > 0.99 else Vector3.UP)
	var target: AkademKit.Builder = batch.trim if into == null else into
	target.box(Vector3.ZERO, Vector3(size, size, p.distance_to(q)), col, Transform3D(axis, (p + q) * 0.5), false)


func _dome(centre: Vector2) -> void:
	for i in world.data.domes.size():
		var d: Dictionary = world.data.domes[i]
		if Vector2(d.p[0], d.p[1]).distance_to(centre) > 0.5:
			continue
		# Replace mesh, flag and collider as a unit and let the same chunk carry them down.
		var old := world.domes[i]
		old.free()
		world.domes[i] = null
		if centre.distance_to(CORNER.CENTRE) < 1.0:
			# The yard corner: its own roof and bay, no round dome (the corner dome has no flag).
			CORNER.new().build(self, top, float(d.r), float(d.h))
			corner_built = true
			return
		var c := Vector3(d.p[0], top, d.p[1]) - batch.root.position
		var radius := float(d.r) + 0.24
		var h := float(d.h)
		var col := OLIVE if d.flag else Color("a1b7c2")
		b.cyl(c - Vector3.UP * 0.29, radius + 0.17, radius + 0.17, 0.32, 32, CHARCOAL)
		if d.flag:
			b.cyl(c - Vector3.UP * 1.58, radius + 0.7, radius + 0.7, 0.32, 32, CHARCOAL)
			for j in 12:
				var at := c + Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 12) * (radius + 0.15)
				b.cyl(at - Vector3.UP * 3.6, 0.12, 0.12, 2.22, 6, CHARCOAL)
		for j in 32:
			var a := Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 32)
			var e := Vector3.RIGHT.rotated(Vector3.UP, (j + 1) * TAU / 32)
			var p := c + a * radius
			var q := c + e * radius
			var foot := c - Vector3.UP * (top - base)
			_panel(foot + a * radius, p, q, foot + e * radius, col, DOME, Vector2(1, 2))
			for k in range(1, 8):
				var t := k * PI / 16
				var up := c + Vector3.UP * sin(t) * h
				var r := up + e * radius * cos(t)
				var s := up + a * radius * cos(t)
				_panel(p, s, r, q, col, DOME, Vector2.ONE, j % 3)
				if j % 2 == 0:
					_rib(p, s, 0.085, BRONZE)
				p = s
				q = r
			b.tri(p, q, c + Vector3.UP * h, Vector3.UP, BRONZE)
		if d.flag:
			var peak := c + Vector3.UP * h
			b.cyl(peak, 0.075, 0.045, 4.36, 8, STEEL)
			for j in 6:
				_rib(peak + Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 6) * 0.87 - Vector3.UP * 0.06,
					peak + Vector3.UP * 1.7, 0.067, STEEL)
			for j in 3:
				b.box(peak + Vector3(-0.99, 4.02 - j * 0.43, 0), Vector3(2, 0.43, 0.035), FLAG[j], Transform3D.IDENTITY, false)
		return
