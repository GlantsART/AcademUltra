extends RefCounted
## Modelled fronts and their window reservations. Local +X runs along the wall, +Z faces out.

const OSM_41 := "w1071823874"
const OSM_43 := "w1071823876"
const OSM_DORM := "w1490936878"
const DORM_GLASS := Vector2(28.5, 35.6)   # from the old west wall's far end, out of the passage behind 4/3
const DORM_SIDE_DOOR := 37.5
# Typical kind-1 entrances with canopies that go: x, z, yaw (data entries of No. 4/1 and the new dormitory)
const OLD_ENTRANCES := [Vector3(-294.76, -326.34, -161.8), Vector3(-247.77, -319.56, 168.3),
	Vector3(-271.8, -355.51, 171.0), Vector3(-252.31, -353.9, -174.7), Vector3(-184.05, -458.69, -163.1)]
# Entrance doors of No. 4/1 in the same places, flat: x, z, yaw
const FLAT_DOORS := [Vector3(-294.76, -326.34, -161.8), Vector3(-247.77, -319.56, 168.3),
	Vector3(-271.8, -355.51, 171.0), Vector3(-252.31, -353.9, -174.7)]
# Balconies of No. 4/1 on the west ends (x, y, z, yaw) from the balcony list; the glass door sits on the same point
const WEST_WING_END := Vector3(-303.58, 0.0, -323.38)    # v17, yaw -71.7
const NORTH_WING_END := Vector3(-280.99, 0.0, -356.91)   # v2 of the north wing, yaw -99.0
const LINK_CENTRE := Vector3(-264.625, 0.0, -338.36)
const LINK_YAW := -91.98

const C_GLASS := Color("2a3640")
const C_GLASS_WARM := Color("4a4234")
const C_FRAME := Color("23272b")   # black frames, as on the photos
const C_GREY := Color("9a9ea2")
const C_CANOPY := Color("d6d9da")
const C_LAMP := Color("f4f4ee")


static func prepare(map: AkademWorld) -> void:
	var entrances: Array = map.data.get("entrances", [])   # tests build a map without these keys
	for e: Array in entrances.duplicate():
		if int(e[4]) != 1:
			continue
		for p: Vector3 in OLD_ENTRANCES:
			if Vector2(e[0], e[1]).distance_to(Vector2(p.x, p.y)) < 0.5:
				entrances.erase(e)
				break
	for b: Dictionary in map.data.get("buildings", []):
		match b.get("osm", ""):
			OSM_43:
				# Reserve complete runs behind the west door, both stair windows, and the north grille.
				b["window_masks"] = {
					0: [Rect2(9.5, 0.0, 3.55, 3.0), Rect2(10.43, 3.0, 1.75, 3.4),
						Rect2(10.43, 6.4, 3.4, 5.2)],
					1: [Rect2(9.05, 0.0, 3.4, 3.0)],
				}
			OSM_41:
				if float(b["top"]) < 4.0:
					b["window_masks"] = {0: [Rect2(0.0, 0.0, 6.65, 3.8)]}
					continue
				_reserve(b, _frame(WEST_WING_END, -71.7), 0.0, 12.5, 0.0)
				_reserve(b, _frame(NORTH_WING_END, -99.0), 0.0, 12.5, 0.0)
				for p: Vector3 in FLAT_DOORS:
					_reserve(b, _frame(Vector3(p.x, 0.0, p.y), p.z), -0.9, 0.9, 0.0)
				for xf: Transform3D in _balcony_frames(map.data):
					_reserve(b, xf, -1.35, 1.35, xf.origin.y)
			OSM_DORM:
				if not b.has("dorm_wing_edge"):
					continue
				var wing := int(b["dorm_wing_edge"])
				_reserve(b, _wall_frame(b, wing + 2), DORM_GLASS.x - 0.18, DORM_SIDE_DOOR + 1.0, 0.0)
				_reserve(b, _wall_frame(b, wing, 11.0), -2.55, 2.55, 0.0)
				# The only bush in the former doorway; leave the rest of the passage planting in place.
				map._clear.append(Vector3(-192.32, -442.89, 0.2))


## Reserve whole brick window bays that touch an opening, through the entire window row.
static func _reserve(b: Dictionary, xf: Transform3D, left: float, right: float, height: float) -> void:
	var ring: Array = b["rings"][0]
	var verts: Array = b["v"]
	var at := Vector2(xf.origin.x, xf.origin.z)
	var normal := Vector2(xf.basis.z.x, xf.basis.z.z)
	var bay := float(b["f"][1])
	var floor_height := float(b["f"][0])
	var plinth := float(b["f"][4])
	var row := maxi(0, roundi((height - plinth) / floor_height))
	var bottom := 0.0 if row == 0 else plinth + row * floor_height
	var top := plinth + (row + 1) * floor_height
	for i in ring.size():
		var a := Vector2(verts[ring[i]][0], verts[ring[i]][1])
		var e := Vector2(verts[ring[(i + 1) % ring.size()]][0], verts[ring[(i + 1) % ring.size()]][1])
		var length := a.distance_to(e)
		if length < bay:
			continue
		var along := (e - a) / length
		var outward := Vector2(along.y, -along.x)
		if normal.dot(outward) < 0.99 or absf((at - a).dot(outward)) > 0.14:
			continue
		var centre := (at - a).dot(along)
		var bays := floori(length / bay)
		var margin := (length - bays * bay) * 0.5
		var masks: Dictionary = b.get_or_add("window_masks", {})
		var spans: Array = masks.get_or_add(i, [])
		for k in bays:
			var u0 := margin + k * bay
			var u := u0 + bay * 0.5
			var half_width := 0.85
			if b.get("osm") == OSM_DORM:
				# Match the paired windows in S_BRICK, including the gap between each pair.
				var member := k % 3
				u += 0.42 if member == 0 else (-0.42 if member == 1 else 0.0)
				half_width = 0.46 if member == 2 else 0.77
			if u + half_width > centre - right and u - half_width < centre - left:
				spans.append(Rect2(u0, bottom, bay, top - bottom))


static func _balcony_frames(data: Dictionary) -> Array[Transform3D]:
	var frames: Array[Transform3D] = []
	var flat: Array = data.get("balconies", [])
	for i in range(0, flat.size(), 5):
		var at := Vector3(flat[i], flat[i + 1], flat[i + 2])
		if int(flat[i + 4]) == 7 and Rect2(-305, -358, 67, 62).has_point(Vector2(at.x, at.z)):
			frames.append(_frame(at, flat[i + 3]))
	return frames


func build(map: AkademWorld) -> void:
	var root := Node3D.new()
	root.name = "CampusDetails"
	map.add_child(root)
	map.chunks.append(root)
	var vis := AkademKit.Builder.new()
	_balcony_doors(vis, _balcony_frames(map.data))
	_flat_doors(vis)
	_west_end_41(vis)
	_north_end_41(vis)
	_link(vis)
	var canopy := AkademKit.Builder.new()
	for b: Dictionary in map.data.get("buildings", []):
		if b.has("dorm_wing_edge"):
			_dorm_front(vis, canopy, b)
		elif b.get("osm") == OSM_43:
			_leisure_centre(vis, canopy, b)
	_sunc_tower(vis, canopy)
	var mi := map._add_mesh(vis.commit(), "CampusGlazing", false, root)
	if mi:
		mi.visibility_range_end = 160.0
	map._add_collider(root, canopy.commit().get_faces(), Game.LAYER_WORLD, "CampusCanopy")
	_multi(root, map.data, "downpipes", "downpipe", true)
	_multi(root, map.data, "cornices", "cornice", false)


## Downpipes and the cornice of Tsvetnoy 23: one MultiMesh per kind, no shadows, no collision. The flat lists
## come from build_akadem.drainage_details: [x, y, z, yaw, size] per item; size is the height (pipe) or the length (cornice).
static func _multi(root: Node3D, data: Dictionary, key: String, kit_name: String, pipe: bool) -> void:
	var flat: Array = data.get(key, [])
	var count := flat.size() / 5
	if count == 0:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = AkademKit.mesh(kit_name)
	mm.instance_count = count
	for i in count:
		var s := float(flat[i * 5 + 4])
		var bs := Basis(Vector3.UP, deg_to_rad(float(flat[i * 5 + 3])))
		bs *= Basis.from_scale(Vector3(1.0, s, 1.0) if pipe else Vector3(s, 1.0, 1.0))   # along the local axis
		var at := Vector3(float(flat[i * 5]), float(flat[i * 5 + 1]), float(flat[i * 5 + 2]))
		mm.set_instance_transform(i, Transform3D(bs, at))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = kit_name.capitalize().replace(" ", "")
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 160.0
	root.add_child(mmi)


## Front frame: origin on the wall, yaw in degrees (local +Z out of the wall).
static func _frame(origin: Vector3, yaw_deg: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), origin)


static func _wall_frame(b: Dictionary, edge: int, inset := 0.0) -> Transform3D:
	var vertices: Array = b["v"]
	var ring: Array = b["rings"][0]
	var a := Vector3(vertices[ring[edge]][0], b["base"], vertices[ring[edge]][1])
	var e := Vector3(vertices[ring[(edge + 1) % ring.size()]][0], b["base"], vertices[ring[(edge + 1) % ring.size()]][1])
	var along := (a - e).normalized()
	return Transform3D(Basis(Vector3.UP, atan2(-along.z, along.x)), e + along * inset)


## Axis-aligned box in local front coordinates: u along the wall, y up, z out of the wall.
static func _box(b: AkademKit.Builder, xf: Transform3D, u0: float, u1: float, y0: float, y1: float,
		z0: float, z1: float, col: Color) -> void:
	var c := xf * Vector3((u0 + u1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	b.box(Vector3.ZERO, Vector3(absf(u1 - u0), absf(y1 - y0), absf(z1 - z0)), col, Transform3D(xf.basis, c), false)


## Glazed opening: dark glass in a black frame, proud of the wall by zo (0.0 for the wall, 0.04 for a door).
static func _glazed(b: AkademKit.Builder, xf: Transform3D, u0: float, u1: float, y0: float, y1: float,
		col: Color, zo := 0.0) -> void:
	var glass_z := zo + 0.03
	b.quad(xf * Vector3(u0 + 0.06, y0 + 0.06, glass_z), xf * Vector3(u1 - 0.06, y0 + 0.06, glass_z),
		xf * Vector3(u1 - 0.06, y1 - 0.06, glass_z), xf * Vector3(u0 + 0.06, y1 - 0.06, glass_z), xf.basis.z, col)
	_box(b, xf, u0, u1, y1 - 0.06, y1, zo, zo + 0.08, C_FRAME)                   # head
	_box(b, xf, u0, u0 + 0.06, y0 + 0.06, y1 - 0.06, zo, zo + 0.08, C_FRAME)     # jambs
	_box(b, xf, u1 - 0.06, u1, y0 + 0.06, y1 - 0.06, zo, zo + 0.08, C_FRAME)
	_box(b, xf, u0, u1, y0, y0 + 0.06, zo, zo + 0.08, C_FRAME)                   # sill


## One glass door behind each balcony: 2.4 m wide, from the floor of the balcony up to 2.5 m above it.
static func _balcony_doors(b: AkademKit.Builder, frames: Array[Transform3D]) -> void:
	for xf in frames:
		_glazed(b, xf, -1.2, 1.2, 0.0, 2.5, C_GLASS)


static func _flat_doors(b: AkademKit.Builder) -> void:
	for p: Vector3 in FLAT_DOORS:
		var xf := _frame(Vector3(p.x, 0.0, p.y), p.z)
		_glazed(b, xf, -0.9, 0.9, 0.05, 2.5, C_GLASS)
		_box(b, xf, -0.9, 0.9, 2.5, 2.56, 0.0, 0.08, C_FRAME)


## West wing, west end: glass door, storefront under the balconies, a grille to the right of the door.
static func _west_end_41(b: AkademKit.Builder) -> void:
	var xf := _frame(WEST_WING_END, -71.7)
	_glazed(b, xf, 6.8, 8.6, 0.05, 2.5, C_GLASS, 0.0)
	_glazed(b, xf, 0.8, 5.2, 0.4, 2.7, C_GLASS_WARM)
	_grille(b, xf, 9.6, 11.4, 1.0, 2.0)
	_lamp(b, xf, 6.2, 2.9)
	_lamp(b, xf, 9.0, 2.9)


## North wing, west end: door left of the middle, warm shop window, a grille to its right.
static func _north_end_41(b: AkademKit.Builder) -> void:
	var xf := _frame(NORTH_WING_END, -99.0)
	_glazed(b, xf, 4.2, 6.0, 0.05, 2.5, C_GLASS)
	_glazed(b, xf, 6.5, 9.6, 0.4, 2.7, C_GLASS_WARM)
	_grille(b, xf, 9.9, 11.7, 1.0, 2.0)
	_lamp(b, xf, 5.1, 2.9)
	_lamp(b, xf, 8.1, 2.9)


## Horizontal louvre grille: six slats with gaps (not a solid panel).
static func _grille(b: AkademKit.Builder, xf: Transform3D, u0: float, u1: float, y0: float, y1: float) -> void:
	_box(b, xf, u0, u1, y0, y1, -0.01, 0.035, C_FRAME)
	var n := 6
	for i in n:
		var y := y0 + (y1 - y0) * (i + 0.5) / n
		_box(b, xf, u0, u1, y - 0.03, y + 0.03, 0.0, 0.1, C_GREY)


## Round wall lamp, a short disc facing out of the wall (the cylinder axis is turned to the front's +Z).
static func _lamp(b: AkademKit.Builder, xf: Transform3D, u: float, y: float) -> void:
	var lx := xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(u, y, 0.0))
	b.cyl(Vector3.ZERO, 0.12, 0.12, 0.08, 10, C_LAMP, true, lx)


## The glazed link between the north wing and the centre: continuous glass with a double door in the middle.
static func _link(b: AkademKit.Builder) -> void:
	var xf := _frame(LINK_CENTRE, LINK_YAW)
	_glazed(b, xf, -3.31, -1.12, 0.0, 3.65, C_GLASS)
	_glazed(b, xf, 1.12, 3.31, 0.0, 3.65, C_GLASS)
	_double_door(b, xf, 0.0, 1.12, 3.65)


static func _double_door(b: AkademKit.Builder, xf: Transform3D, u: float, half_width: float, height: float) -> void:
	_glazed(b, xf, u - half_width, u + half_width, 0.0, height, C_GLASS)
	var transom := height - 0.55
	_box(b, xf, u - half_width + 0.06, u + half_width - 0.06, transom, transom + 0.08, 0.02, 0.09, C_FRAME)
	_box(b, xf, u - 0.045, u + 0.045, 0.06, transom, 0.02, 0.09, C_FRAME)
	for side: float in [-1.0, 1.0]:
		var handle := u + side * 0.14
		_box(b, xf, handle - 0.018, handle + 0.018, 0.94, 1.17, 0.022, 0.105, C_GREY)


static func _dorm_front(vis: AkademKit.Builder, solid: AkademKit.Builder, b: Dictionary) -> void:
	var wing := int(b["dorm_wing_edge"])
	var left := _wall_frame(b, wing + 2)
	_glazed(vis, left, DORM_GLASS.x, DORM_GLASS.y, 0.0, 3.28, C_GLASS.lightened(0.08))
	for u in [30.25, 32.05, 33.85]:
		_box(vis, left, u - 0.035, u + 0.035, 0.06, 3.22, 0.015, 0.075, C_FRAME)
	_glazed(vis, left, DORM_SIDE_DOOR - 0.75, DORM_SIDE_DOOR + 0.75, 0.0, 2.7, C_GLASS)
	_box(vis, left, DORM_SIDE_DOOR + 0.43, DORM_SIDE_DOOR + 0.47, 0.94, 1.17, 0.022, 0.105, C_GREY)
	var right := _wall_frame(b, wing, 11.0)
	_double_door(vis, right, 0.0, 1.95, 2.82)
	_box(vis, right, -2.55, 2.55, 2.9, 3.1, -0.035, 1.3, C_CANOPY)
	_box(solid, right, -2.55, 2.55, 2.9, 3.1, -0.035, 1.3, C_CANOPY)
	for u: float in [-2.18, 2.18]:
		_box(vis, right, u - 0.06, u + 0.06, 2.78, 2.92, 0.59, 0.71, C_FRAME)
		_box(vis, right, u - 0.13, u + 0.13, 2.64, 2.8, 0.52, 0.78, C_LAMP)


static func _leisure_centre(vis: AkademKit.Builder, solid: AkademKit.Builder, b: Dictionary) -> void:
	var west := _wall_frame(b, 0, 11.85)
	_glazed(vis, west, -0.34, 0.34, 5.75, 7.5, C_GLASS)
	_glazed(vis, west, -0.34, 0.34, 8.98, 10.73, C_GLASS.lightened(0.12))
	var north := _wall_frame(b, 1, 71.35)
	_grille(vis, north, -1.58, 1.58, 1.12, 2.72)
	var top := float(b["top"])
	_box(vis, west, -4.0, 4.0, top - 0.025, top + 2.3, -13.8, -4.6, C_TOWER)
	_box(vis, west, -4.04, 4.04, top + 2.3, top + 2.39, -13.84, -4.56, C_CANOPY)
	_box(solid, west, -4.0, 4.0, top - 0.025, top + 2.39, -13.8, -4.6, C_TOWER)


## Stair tower on the roof of the west wing of No. 4 (the low part, roof 15.2 m): a light box with a dark roof cap
## and an outside ladder on its west face. The box is the only collision (its visible volume).
const TOWER_C := Vector3(-308.0, 15.2, -386.0)
const TOWER_SIZE := Vector3(3.0, 3.0, 2.6)

static func _sunc_tower(vis: AkademKit.Builder, col: AkademKit.Builder) -> void:
	var c := TOWER_C
	var s := TOWER_SIZE
	var body := Transform3D.IDENTITY
	vis.box(c + Vector3(0, s.y * 0.5, 0), s, C_TOWER)
	vis.box(c + Vector3(0, s.y + 0.05, 0), Vector3(s.x + 0.3, 0.1, s.z + 0.3), C_ROOF_CAP, body, false)
	col.box(c + Vector3(0, s.y * 0.5, 0), s, C_TOWER, body, false)
	# ladder: two rails and rungs on the west face, from the roof up to the cap
	var lx := c.x - s.x * 0.5 - 0.06
	for z in [-0.25, 0.25]:
		vis.box(Vector3(lx, c.y + s.y * 0.5, c.z + z), Vector3(0.06, s.y, 0.05), C_ROOF_CAP)
	for k in 7:
		var y := c.y + 0.3 + k * 0.4
		vis.box(Vector3(lx, y, c.z), Vector3(0.05, 0.04, 0.5), C_ROOF_CAP)


const C_TOWER := Color("D9DCDD")
const C_ROOF_CAP := Color("34393E")


