extends RefCounted
## Пирогова, 1 и 2. Parts are already scaled by the map exporter. Each skin lives on
## the chunk of its own OSM part, including the collision, signs and roof ornaments.
const FINISH := preload("res://scripts/akadem/ngu_finish.gdshader")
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
const TITLE := "НОВОСИБИРСКИЙ ГОСУДАРСТВЕННЫЙ УНИВЕРСИТЕТ"

# UV counts panels. UV2.x selects the surface treatment in ngu_finish.gdshader.
enum { SOLID, TILE, OLD_WINDOW, WINDOW, CURTAIN, LOUVRE, STAINED, DOME }

class Batch:
	var root: Node3D
	var skin := AkademKit.Builder.new()
	var supports := AkademKit.Builder.new()
	var trim := AkademKit.Builder.new()

	func _init(chunk: Node3D) -> void:
		root = chunk
		skin.st.set_uv(Vector2.ZERO)
		skin.st.set_uv2(Vector2.ZERO)

var world: AkademWorld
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


func build(map: AkademWorld) -> void:
	world = map
	var parts: Array[Dictionary] = []
	for part: Dictionary in world.data.buildings:
		if part.get("key") in ["ngu_main", "ngu_new"] or part.get("osm") in [OLD_FRONT, COURT, CANOPY, VESTIBULE]:
			parts.append(part)
			var points := AkademWorld._pts(part.v)
			for ring: Array in part.rings:
				for i in ring.size():
					var a := points[int(ring[i - 1])]
					var end := points[int(ring[i])]
					edges[Rect2(a, end - a)] = Vector2(part.base, part.top)
			if part.osm == CANOPY:
				tower_axis = _edge(points[0], points[1]).basis.z
	if parts.is_empty():
		return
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
	while world.domes.has(null):
		world.domes.erase(null)
	var mat := ShaderMaterial.new()
	mat.shader = FINISH
	for group: Batch in batches.values():
		for builder: AkademKit.Builder in [group.skin, group.supports, group.trim]:
			if not builder.count:
				continue
			var mesh := builder.commit()
			var mi := world._add_mesh(mesh, "NSU", builder != group.trim, group.root)
			if builder == group.skin:
				mi.material_override = mat
				_collision(mi, mesh.get_faces(), group.root)
			elif builder == group.trim:
				mi.visibility_range_end = 155.0
			else:
				world._add_collider(mi, mesh.get_faces(), Game.LAYER_WORLD | Game.LAYER_NAV, "Solid")


func _collision(mi: MeshInstance3D, faces: PackedVector3Array, chunk: Node3D) -> void:
	# EndingSequence._sink tilts the chunk by up to 0.12 rad on each axis.
	# A tall roof far from the pivot can rise more than the usual 6 m reserve.
	var depth := float(chunk.get_meta("sink"))
	for v in faces:
		depth = maxf(depth, v.y + 0.12 * (absf(v.x) + absf(v.z)) + 0.5)
	chunk.set_meta("sink", depth)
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
			var side_door := wall.origin.distance_to(secondary) < 0.5
			if base == 0:
				_align_doors()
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
			elif pts.size() == 4 and pts[0].distance_to(pts[2]) < 16.0:
				# Projecting front block below the recessed upper strip.
				_glazed_block()
				if wall.basis.z.dot(tower_axis) > 0.98:
					# The procedural roof vents occupy the base of the roof lantern.
					var inv := wall.inverse()
					for vent: Array in world.data.roofprops.duplicate():
						if float(vent[1]) == top and (inv * (Vector3(vent[0], 0, vent[2]) - batch.root.position)).length() < 6:
							world.data.roofprops.erase(vent)
			else:
				_windows(false, false, false)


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
	var floors := maxi(1, roundi((top - base) / (3.5 if old else 3.2)))
	var plinth := 0.56 if base == 0 else 0.06
	var cornice := 0.84 if old else 0.47
	var pitch := width / bays
	var rise := (top - base - plinth - cornice) / floors
	var glass_w := pitch * (0.71 if old else 0.54)
	var gap := pitch - glass_w
	var y0 := base + plinth
	var z := 0.23 if old else 0.19
	_box(0, base + plinth * 0.5, z * 0.5, width, plinth, z, GRANITE)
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
		_face(x, y0, projection, w, height, stone, TILE, Vector2(w, height))
		for side in [-1.0, 1.0]:
			var at := wall * Vector3(x + side * w * 0.5, y0, 0)
			var up := Vector3.UP * height
			var out := wall.basis.z * projection
			b.quad(at, at + up, at + up + out, at + out, wall.basis.x * side, stone.darkened(0.18))
	for j in floors:
		var y := y0 + j * rise
		var h := rise * (0.65 if old else 0.49)
		if not old and j == floors - 1:
			h *= 0.52
		var dy := (rise - h) * 0.55
		for i in bays:
			var x := (i + 0.5) * pitch - width * 0.5
			var blind := (old and (i + 3 * j) % 11 == 0)
			_face(x, y, z, glass_w, dy, stone, LOUVRE if old else TILE, Vector2(glass_w, dy))
			_face(x, y + dy + h, z, glass_w, rise - dy - h, stone, TILE, Vector2(glass_w, rise - dy - h))
			_face(x, y + dy, 0.055, glass_w, h, Color("aaa99a") if blind else GLASS, frames)
			if street:
				_box(x, y + dy - 0.04, z + 0.025, glass_w + 0.09, 0.08, 0.18, WHITE)
			for k in 2:
				var at := wall * Vector3(x - glass_w * 0.5, y + dy + k * h, 0.05)
				var right := wall.basis.x * glass_w
				var out := wall.basis.z * (z - 0.05)
				b.quad(at, at + right, at + right + out, at + out, Vector3.UP if k == 0 else Vector3.DOWN,
					WHITE if k == 0 else GRANITE)
			if street and j > 0 and (i + j * 3) % 5 == 0:
				_box(x + 1.15, y + 0.04, 0.47, 0.71, 0.51, 0.35, WHITE)
				batch.trim.cyl(Vector3.ZERO, 0.19, 0.19, 0.025, 10, GRANITE, true,
					wall * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x + 1.05, y + 0.04, 0.64)))
	if street or side_door:
		_old_entry(street)


func _curtain(y: float, end: float, depth: float, rows: int) -> void:
	var n := maxi(1, roundi(width / 1.09))
	_face(0, y, depth, width, end - y, GLASS, CURTAIN, Vector2(n, rows))
	for i in range(0, n + 1, 3):
		batch.trim.box(Vector3((float(i) / n - 0.5) * (width - 0.06), (y + end) * 0.5, depth + 0.025),
			Vector3(0.065, end - y, 0.07), CHARCOAL, wall, false)


func _gallery() -> void:
	if base == 0:
		# The upper glass volume overlaps this ground storey by 80 cm.
		_box(0, 1.5, 0.08, width, 3, 0.16, WHITE)
		var n := maxi(1, roundi(width / 2.8))
		for i in n:
			_face((i + 0.5) * width / n - width * 0.5, 0.65, 0.19, width / n * 0.59, 1.95, GLASS, WINDOW)
		return
	_curtain(base, top, 0.32, roundi((top - base) / 1.58))
	for side in [-1.0, 1.0]:
		_box(side * (width * 0.5 - 0.03), (base + top) * 0.5, 0.16, 0.063, top - base, 0.35, CHARCOAL)
	_box(0, base + 0.06, 0.17, width, 0.12, 0.36, CHARCOAL)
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
		_face(0, 0.58, 0.31, 6.12, top - 4.35, GLASS, CURTAIN, Vector2(7, 17))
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


func _label(text: String, y: float, z: float, w: float, h: float) -> void:
	var label := world._sign_label(text, h, w, Color("f4e3b6"), text.count("\n") + 1, 0.002)
	label.transform = wall * Transform3D(Basis.IDENTITY, Vector3(0, y, z))
	label.visibility_range_end = 140.0
	batch.root.add_child(label)


func _steps(w: float, depth: float, back := 0.0) -> void:
	# Keep each riser below the climb limit of the player's 40 cm capsule.
	var rise := 0.56 / 6
	for i in 6:
		var d := depth - 0.29 * i
		_box(0, rise * (i + 0.5), d * 0.5, w, rise, d, GRANITE.lightened(i * 0.029))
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


func _rib(p: Vector3, q: Vector3, size: float, col: Color) -> void:
	var axis := Basis.looking_at(q - p, Vector3.RIGHT if absf((q - p).normalized().y) > 0.99 else Vector3.UP)
	batch.trim.box(Vector3.ZERO, Vector3(size, size, p.distance_to(q)), col, Transform3D(axis, (p + q) * 0.5), false)


func _dome(centre: Vector2) -> void:
	for i in world.data.domes.size():
		var d: Dictionary = world.data.domes[i]
		if Vector2(d.p[0], d.p[1]).distance_to(centre) > 0.5:
			continue
		var c := Vector3(d.p[0], top, d.p[1]) - batch.root.position
		var radius := float(d.r) + 0.24
		var h := float(d.h)
		var col := OLIVE if d.flag else Color("a1b7c2")
		# Replace mesh, flag and collider as a unit and let the same chunk carry them down.
		var old := world.domes[i]
		old.free()
		world.domes[i] = null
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
				var color: Color = [SNOW, Color("254cb5"), Color("ce3832")][j]
				b.box(peak + Vector3(-0.99, 4.02 - j * 0.43, 0), Vector3(2, 0.43, 0.035), color, Transform3D.IDENTITY, false)
		return
