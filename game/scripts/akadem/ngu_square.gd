extends RefCounted
## The square in front of the new NGU tower, between the tower steps and the crossing: a paved plaza between the
## footways, snow lawns with a low hedge (visual only, no collision) and spruces, low iron rails across the middle,
## lamps, benches and tall pines on the outer edges. The N* sculpture is in ngu_letter.gd.
## clear() drops the trees, bushes, snowdrifts and props standing here; it runs on the map data before props and trees
## are built (AkademWorld.build). Map coordinates: X east, Z south, metres.

const LETTER := preload("res://scripts/akadem/ngu_letter.gd")

# Colours
const PAVE := Color("c4c9d1")  # grey paving, darker than the snow
const ROSE := Color("c4a29b")  # pink frames and bands
const SNOW := Color("eef3fa")
const LAWN_SNOW := Color("dce9dc")  # snow on the lawns, a greener tone, so they read apart from the paving
const HEDGE := Color("2e4236")
const IRON := Color("1f2126")
const POLE := Color("2b2e33")

# Heights above the ground, metres
const Y_PLAZA := 0.07  # 3.5 cm above the footways (ROAD_Y 0.035): no z-fighting even at 120 m
const Y_PATTERN := 0.10  # rosy frames and bands, 3 cm above the plaza
const Y_LAWN := 0.06
const HEDGE_H := 0.35
const HEDGE_SNOW := 0.03

# Plaza outline: footway centrelines from the steps round to the crossing corner (footways 1104, 1719, 1882, 1103).
const PLAZA := [Vector2(-346.6, -188.6), Vector2(-342.4, -186.2), Vector2(-318.3, -172.0), Vector2(-305.4, -175.3),
	Vector2(-310.0, -193.1), Vector2(-332.4, -204.5), Vector2(-335.4, -205.0)]
# Fan lawns: the triangles between the diagonal footways. The north-east one has its acute corner (at -310, -193.1)
# cut off by a chord 4 m from it, so no wedge of lawn sticks out beside the deck.
const LAWN_SW := [Vector2(-318.3, -172.0), Vector2(-351.9, -191.7), Vector2(-347.4, -163.1)]
const LAWN_NE := [Vector2(-342.3, -209.6), Vector2(-313.56, -194.92), Vector2(-311.14, -196.93), Vector2(-318.9, -223.1)]
const HEDGE_INSET := 2.5  # hedge line this far inside the lawn edges
const HEDGE_SEG := 0.5  # hedge segment length
const HEDGE_END := 1.45  # no hedge this close to a lawn corner
const HEDGE_SPAN_TRIM := 2.4  # the hedge stops this much short of the whole edge
const HEDGE_DECK_GAP := 4.0  # no hedge this close to the deck
const SPRUCE_DECK_GAP := 4.5  # no spruce this close to the deck
const SPRUCE_SCALE := 0.27  # the game's spruce is 9.5 m tall, so 2.6 m
const PORCH := [Vector2(-339.0, -197.5), Vector2(-383.0, -220.0), Vector2(-338.4, -205.3), Vector2(-335.4, -224.4),
	Vector2(-329.1, -227.9)]  # the tower steps, the gallery and the last trees between them
const ZONE_MARGIN := 1.5  # clear() reaches this far past the plaza and the lawns
const SIGN_AT := Vector2(-310.8, -175.5)  # the crossing sign stays: it is by the kerb
const SIGN_KEEP := 1.0  # radius around SIGN_AT in which the crossing sign is kept

# Axis of the square, from the tower steps to the crossing corner. Computed once, at load.
const AXIS_FROM := Vector2(-339.0, -197.5)  # in front of the tower steps
const AXIS_TO := Vector2(-305.4, -175.3)  # the crossing corner
const AXIS_LEN := 40.27  # |AXIS_TO - AXIS_FROM|
const AXIS_U := (AXIS_TO - AXIS_FROM) / AXIS_LEN  # along the axis
const AXIS_N := Vector2(-AXIS_U.y, AXIS_U.x)  # across it, towards the south-west

# Pink frames and bands on the plaza, along the axis (t) and across it
const FRAME_T := [6.5, 10.5, 14.5, 18.5, 22.5]
const FRAME_HALF := 1.3
const FRAME_W := 0.22
const PATTERN_T0 := 5.0
const PATTERN_T1 := 27.0
const PATTERN_LAT_IN := 4.7
const PATTERN_LAT_OUT := 5.7

# Iron rail sections across the plaza: centres along the axis, FENCE_LAT either side
const FENCE_LAT := 2.6
const FENCE_CENTRE_T := 16.0
const FENCE_SECTIONS := 10
const FENCE_SKIP := 4  # the first sections of each row (two groups by the tower steps) are left out: a free way to the entrance
const FENCE_GAP_AFTER := [1, 3, 5, 7]  # gaps after these sections: groups of two, symmetric, none in the middle
const FENCE_GAP := 2.2  # the passage between the groups (not narrower than 1.8 m)
const SECTION_LEN := 2.0
const SECTION_H := 0.9
const SECTION_POSTS := 10
const SECTION_POST_X0 := -0.9  # first post, then every POST_STEP
const SECTION_POST_STEP := 0.2
const SECTION_POST_H := 0.8
const SECTION_POST_MID := 0.44
const SECTION_RAIL_TOP := 0.84
const SECTION_RAIL_LOW := 0.08
const SECTION_ARCH_RISE := 0.07  # the scroll at the top rises this much at the middle
const SECTION_RING_R := 0.12
const SECTION_RING_Y := 0.45
const SECTION_BLOCK_T := 0.06  # collider thickness

# Lamps and benches: (t, lateral) along the axis; lateral < 0 is north-east, see _at
const LAMPS := [Vector2(7, 8.5), Vector2(7, -8.5), Vector2(19, 8.5), Vector2(19, -8.5), Vector2(28, 4.5), Vector2(28, -4.5)]
const BENCHES := [Vector2(14, 7.5), Vector2(14, -7.5), Vector2(24, 7.5), Vector2(24, -7.5)]
const LAMP_H := 4.5
const LAMP_ARM := 1.2
const LAMP_TOP := 4.4
const BENCH_LEN := 2.0
const BENCH_H := 0.92
const BENCH_D := 0.69
const BENCH_CENTRE_Y := 0.46  # height of the bench's collider centre

# Tall pines on the outer edges: three on Pirogova (north), three on the prospect's south side. A pine is dropped
# if a tree stands within PINE_TREE_GAP of it.
const PINE_SCALE := 0.8  # pine_tall is 20 m tall, so 16 m
const PINE_TREE_GAP := 4.0
const PINE_TRUNK_W := 0.8
const PINE_TRUNK_H := 8.0
const PINES := [Vector2(-310.7, -259.9), Vector2(-314.7, -271.9), Vector2(-318.6, -283.9),
	Vector2(-282.1, -189.2), Vector2(-256.9, -169.5), Vector2(-229.7, -176.4)]


## Before props and trees: no trees, bushes, snowdrifts or props in the square, the lawns, the porch and a margin round them.
static func clear(world: AkademWorld) -> void:
	var zones := _zones()
	var box := _bounds(zones)
	var data: Dictionary = world.data
	if data.has("trees"):
		var trees: Array = data["trees"]
		var kept := []
		for i in range(0, trees.size() - 4, 5):
			if not _in(zones, box, float(trees[i]), float(trees[i + 1])):
				kept.append_array(trees.slice(i, i + 5))
		data["trees"] = kept
	if data.has("props"):
		var props: Dictionary = data["props"]
		for model in props.keys():
			var arr: Array = props[model]
			var left := []
			for i in range(0, arr.size() - 4, 5):
				var x := float(arr[i])
				var z := float(arr[i + 1])
				if _in(zones, box, x, z) and not _sign_kept(model, x, z):
					continue
				left.append_array(arr.slice(i, i + 5))
			props[model] = left


static func build(world: AkademWorld) -> void:
	var ground_y := AkademTerrain.height(-421.0, -239.0)
	var ground := AkademKit.Builder.new()  # plaza, pattern, lawns, hedges
	var iron := AkademKit.Builder.new()  # rails, lamps
	var sculpture := AkademKit.Builder.new()  # the N* sculpture, see ngu_letter.gd
	var solid: Array = []
	var spruce: Array = []
	var benches: Array = []
	_plaza(ground)
	_lawn(ground, spruce, LAWN_SW)
	_lawn(ground, spruce, LAWN_NE)
	LETTER.build(sculpture, solid)
	for side in [-1.0, 1.0]:
		for t in _fence_centres():
			_section(iron, solid, Transform3D(Basis(_axis3(), Vector3.UP, _normal3()), _at(t, FENCE_LAT * side)))
	for p in LAMPS:
		_lamp(iron, solid, p)
	for p in BENCHES:
		_bench(benches, solid, _at(p.x, p.y), -signf(p.y) * _normal3())
	var spruce_xfs: Array = []
	for p in spruce:
		spruce_xfs.append(Transform3D(Basis.from_scale(Vector3.ONE * SPRUCE_SCALE), p + Vector3.UP * ground_y))
	for i in benches.size():
		var xf: Transform3D = benches[i]
		xf.origin.y += ground_y
		benches[i] = xf
	var pine_xfs: Array = []
	for p in PINES:
		if not _free_of_trees(world.data.get("trees", []), p):
			continue
		var pine_y := AkademTerrain.height(p.x, p.y)
		pine_xfs.append(Transform3D(Basis.from_scale(Vector3.ONE * PINE_SCALE), Vector3(p.x, pine_y, p.y)))
		LETTER.block(solid, Transform3D.IDENTITY, Vector3(p.x, pine_y - ground_y + PINE_TRUNK_H * 0.5, p.y),
			Vector3(PINE_TRUNK_W, PINE_TRUNK_H, PINE_TRUNK_W))
	for item in [[ground, "NguSquareGround", false], [iron, "NguSquareIron", true], [sculpture, "NguSquareSculpture", true]]:
		var mi := world._add_mesh(item[0].commit(), item[1], item[2], world.details_root)
		if mi:
			mi.position.y += ground_y
	world._instances(AkademKit.baked("spruce"), spruce_xfs, 120.0, 0.0, 260.0, true, "NguSquareSpruce")
	world._instances(AkademKit.baked("bench"), benches, 120.0, 0.0, 150.0, true, "NguSquareBench")
	world._instances(AkademKit.baked("pine_tall"), pine_xfs, 120.0, 0.0, 600.0, true, "NguSquarePine")
	for i in solid.size():
		solid[i] += Vector3.UP * ground_y
	world._add_collider(world, PackedVector3Array(solid), Game.LAYER_WORLD | Game.LAYER_NAV, "NguSquareSolids")


## Point `t` metres from the steps along the axis, `lat` metres to the south-west (+) or north-east (-).
static func _at(t: float, lat: float) -> Vector3:
	var p := AXIS_FROM + AXIS_U * t + AXIS_N * lat
	return Vector3(p.x, 0.0, p.y)


static func _axis3() -> Vector3:
	return Vector3(AXIS_U.x, 0.0, AXIS_U.y)


static func _normal3() -> Vector3:
	return Vector3(AXIS_N.x, 0.0, AXIS_N.y)


static func _flat(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


## Flat rectangle between t0..t1 along the axis and l0..l1 across it.
static func _rect(b: AkademKit.Builder, t0: float, t1: float, l0: float, l1: float, y: float, col: Color) -> void:
	var up := Vector3.UP * y
	b.quad(_at(t0, l0) + up, _at(t1, l0) + up, _at(t1, l1) + up, _at(t0, l1) + up, Vector3.UP, col)


static func _frame(b: AkademKit.Builder, t: float) -> void:
	var h := FRAME_HALF
	var w := FRAME_W
	_rect(b, t - h, t + h, h - w, h, Y_PATTERN, ROSE)
	_rect(b, t - h, t + h, -h, -h + w, Y_PATTERN, ROSE)
	_rect(b, t - h, t - h + w, -h + w, h - w, Y_PATTERN, ROSE)
	_rect(b, t + h - w, t + h, -h + w, h - w, Y_PATTERN, ROSE)


static func _plaza(b: AkademKit.Builder) -> void:
	var poly := PackedVector2Array(PLAZA)
	var idx := Geometry2D.triangulate_polygon(poly)
	for i in range(0, idx.size(), 3):
		b.tri(_flat(poly[idx[i]], Y_PLAZA), _flat(poly[idx[i + 1]], Y_PLAZA), _flat(poly[idx[i + 2]], Y_PLAZA),
			Vector3.UP, PAVE)
	for t: float in FRAME_T:
		_frame(b, t)
	_rect(b, PATTERN_T0, PATTERN_T1, PATTERN_LAT_IN, PATTERN_LAT_OUT, Y_PATTERN, ROSE)
	_rect(b, PATTERN_T0, PATTERN_T1, -PATTERN_LAT_OUT, -PATTERN_LAT_IN, Y_PATTERN, ROSE)


## One fan lawn (a triangle or the cut-off triangle): snow inside, a low hedge along its sides, spruces in the middle.
## The hedge is visual only: no collision and no navigation, so the lawn can be crossed.
static func _lawn(b: AkademKit.Builder, spruce: Array, outline: Array) -> void:
	var poly := PackedVector2Array(outline)
	var inner: PackedVector2Array = Geometry2D.offset_polygon(poly, -HEDGE_INSET, Geometry2D.JOIN_MITER)[0]
	var idx := Geometry2D.triangulate_polygon(inner)
	for i in range(0, idx.size(), 3):
		b.tri(_flat(inner[idx[i]], Y_LAWN), _flat(inner[idx[i + 1]], Y_LAWN), _flat(inner[idx[i + 2]], Y_LAWN),
			Vector3.UP, LAWN_SNOW)
	for k in inner.size():
		var a := inner[k]
		var d := inner[(k + 1) % inner.size()] - a
		var dir := d.normalized()
		var yaw := atan2(-dir.y, dir.x)
		for j in int((d.length() - HEDGE_SPAN_TRIM) / HEDGE_SEG):
			var p := a + dir * (HEDGE_END + HEDGE_SEG * j)
			if p.distance_to(LETTER.DECK_AT) < HEDGE_DECK_GAP:
				continue
			var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, Y_LAWN, p.y))
			b.box(Vector3(0, HEDGE_H * 0.5, 0), Vector3(HEDGE_SEG, HEDGE_H, HEDGE_SEG), HEDGE, xf)
			b.box(Vector3(0, HEDGE_H + HEDGE_SNOW * 0.5, 0), Vector3(HEDGE_SEG, HEDGE_SNOW, HEDGE_SEG), SNOW, xf)
	var centre := Vector2.ZERO
	for v in inner:
		centre += v
	centre /= float(inner.size())
	for v in inner:
		var q := centre + (v - centre) * 0.5
		if q.distance_to(LETTER.DECK_AT) > SPRUCE_DECK_GAP:
			spruce.append(Vector3(q.x, 0.0, q.y))


## Iron rail section, 2 m long and 0.9 m high: bars, posts, a scrolled arch and a ring. Solid.
static func _section(b: AkademKit.Builder, solid: Array, f: Transform3D) -> void:
	for k in SECTION_POSTS:
		b.box(Vector3(SECTION_POST_X0 + SECTION_POST_STEP * k, SECTION_POST_MID, 0.0), Vector3(0.03, SECTION_POST_H, 0.03), IRON, f)
	b.box(Vector3(0, SECTION_RAIL_TOP, 0), Vector3(SECTION_LEN, 0.04, 0.03), IRON, f)
	b.box(Vector3(0, SECTION_RAIL_LOW, 0), Vector3(SECTION_LEN, 0.04, 0.03), IRON, f)
	var arch_steps := 6
	for k in arch_steps:
		var x0 := -1.0 + k / 3.0
		var x1 := x0 + 1.0 / 3.0
		var y0 := SECTION_RAIL_TOP + SECTION_ARCH_RISE * (1.0 - x0 * x0)
		var y1 := SECTION_RAIL_TOP + SECTION_ARCH_RISE * (1.0 - x1 * x1)
		var mid := Vector2((x0 + x1) * 0.5, (y0 + y1) * 0.5)
		var seg := Vector2(x1 - x0, y1 - y0)
		b.box(Vector3.ZERO, Vector3(seg.length(), 0.03, 0.03), IRON,
			f * Transform3D(Basis(Vector3.BACK, seg.angle()), Vector3(mid.x, mid.y, 0.0)))
	for k in 8:
		var phi := TAU * k / 8.0
		b.box(Vector3.ZERO, Vector3(0.05, 0.05, 0.03), IRON,
			f * Transform3D(Basis.IDENTITY, Vector3(SECTION_RING_R * cos(phi), SECTION_RING_Y + SECTION_RING_R * sin(phi), 0.0)))
	LETTER.block(solid, f, Vector3(0, SECTION_RING_Y, 0), Vector3(SECTION_LEN, SECTION_H, SECTION_BLOCK_T))


## Street lamp: a pole with an arm towards the plaza, no light.
static func _lamp(b: AkademKit.Builder, solid: Array, p: Vector2) -> void:
	var base := _at(p.x, p.y)
	var inward := -signf(p.y) * _normal3()
	var yaw := atan2(-inward.z, inward.x)
	var top := Vector3(0, LAMP_TOP, 0)
	b.cyl(Vector3.ZERO, 0.09, 0.07, LAMP_H, 6, POLE, true, Transform3D(Basis.IDENTITY, base))
	b.box(Vector3.ZERO, Vector3(LAMP_ARM, 0.08, 0.08), POLE, Transform3D(Basis(Vector3.UP, yaw), base + top + inward * 0.6))
	b.box(Vector3.ZERO, Vector3(0.5, 0.14, 0.25), POLE, Transform3D(Basis(Vector3.UP, yaw), base + top + inward * 1.25))
	LETTER.block(solid, Transform3D.IDENTITY, base + Vector3(0, LAMP_H * 0.5, 0), Vector3(0.2, LAMP_H, 0.2))


## Bench model on the ground, its back to `facing`'s opposite. The collider is the bench's box.
static func _bench(xfs: Array, solid: Array, pos: Vector3, facing: Vector3) -> void:
	var z := Vector3(facing.x, 0.0, facing.z).normalized()
	var xf := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), pos)
	xfs.append(xf)
	LETTER.block(solid, xf, Vector3(0, BENCH_CENTRE_Y, 0), Vector3(BENCH_LEN, BENCH_H, BENCH_D))


## Centres of the rail sections along the axis: groups of sections with a FENCE_GAP between them.
static func _fence_centres() -> Array:
	var span := FENCE_SECTIONS * SECTION_LEN + FENCE_GAP_AFTER.size() * FENCE_GAP
	var t := FENCE_CENTRE_T - span * 0.5
	var out := []
	for k in FENCE_SECTIONS:
		if k >= FENCE_SKIP:
			out.append(t + SECTION_LEN * 0.5)
		t += SECTION_LEN
		if k in FENCE_GAP_AFTER:
			t += FENCE_GAP
	return out


## True if no tree stands within PINE_TREE_GAP of p. `trees` is the flat list (stride 5, x and z first).
static func _free_of_trees(trees: Array, p: Vector2) -> bool:
	for i in range(0, trees.size() - 4, 5):
		if Vector2(float(trees[i]), float(trees[i + 1])).distance_to(p) < PINE_TREE_GAP:
			return false
	return true


static func _porch() -> PackedVector2Array:
	return Geometry2D.convex_hull(PackedVector2Array(PORCH))


static func _zones() -> Array:
	var out := []
	for poly in [PackedVector2Array(PLAZA), PackedVector2Array(LAWN_SW), PackedVector2Array(LAWN_NE), _porch()]:
		out.append_array(Geometry2D.offset_polygon(poly, ZONE_MARGIN, Geometry2D.JOIN_ROUND))
	return out


## The rectangle around all zones: a quick reject before the polygon tests.
static func _bounds(zones: Array) -> Rect2:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for poly: PackedVector2Array in zones:
		for v in poly:
			lo = lo.min(v)
			hi = hi.max(v)
	return Rect2(lo, hi - lo)


static func _in(zones: Array, box: Rect2, x: float, z: float) -> bool:
	var p := Vector2(x, z)
	if not box.has_point(p):
		return false
	for poly: PackedVector2Array in zones:
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
	return false


static func _sign_kept(model: String, x: float, z: float) -> bool:
	return model == "kit:sign_crossing" and Vector2(x, z).distance_to(SIGN_AT) < SIGN_KEEP
