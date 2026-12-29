extends RefCounted
## The square in front of the new NGU tower, between the tower steps and the crossing: a paved plaza between the
## footways, snow lawns with a low hedge (visual only, no collision) and spruces, a square enclosure of iron rails,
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
const IRON := Color("5e6668")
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
const SPRUCE_SCALE := 0.58  # the game's spruce is 9.5 m tall, so 5.5 m
const SPRUCES := [Vector2(-331.4, -216.2), Vector2(-327.0, -213.9), Vector2(-322.6, -211.5),
	Vector2(-318.2, -209.2), Vector2(-313.8, -206.9)]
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

# The enclosure and the furniture follow the entrance axis, not the diagonal paving.
const TOWER_OUT := Vector3(0.8829476, 0, 0.4694716)
const TOWER_SIDE := Vector3(-TOWER_OUT.z, 0, TOWER_OUT.x)
const TOWER_AXIS_S := -14.9
const FENCE_CENTRE := Vector3(-323.7, 0, -188.2)
const FENCE_ALONG := 10.0
const FENCE_ACROSS := 8.0
const SECTION_LEN := 2.0
const SECTION_H := 0.70
const SECTION_RAIL_TOP := 0.64
const SECTION_RAIL_LOW := 0.13
const MOTIF_Y := 0.38
const MOTIF_HALF := 0.175
const RING_R := 0.073
const RING_INNER := 0.052
const SECTION_BLOCK_T := 0.12

# Coordinates projected onto the tower axes; positive lateral is to the viewer's left.
const LAMPS := [Vector2(-392, 15.2), Vector2(-377, 15.2), Vector2(-365, 15.2),
	Vector2(-392, -15.2), Vector2(-377, -15.2), Vector2(-365, -15.2)]
const BENCHES := [Vector2(-392, 14), Vector2(-378, 14), Vector2(-392, -14), Vector2(-387.3, -14),
	Vector2(-382.7, -14), Vector2(-378, -14)]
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
	var ground := AkademKit.Builder.new()  # plaza, pattern, lawns, hedges
	var iron := AkademKit.Builder.new()  # rails, lamps
	var sculpture := AkademKit.Builder.new()  # the N* sculpture, see ngu_letter.gd
	var solid: Array = []
	var benches: Array = []
	_plaza(ground)
	_lawn(ground, LAWN_SW)
	_lawn(ground, LAWN_NE)
	LETTER.build(sculpture, solid)
	_enclosure(ground, iron, solid)
	for p: Vector2 in LAMPS:
		_lamp(iron, solid, p, 4.5, 1.2)
	for lat: float in [-8.0, -5.5, 5.5, 8.0]:
		_lamp(iron, solid, Vector2(-396, lat), 2.4, 0.22)
	for p: Vector2 in BENCHES:
		_bench(benches, solid, _tower_at(p), -signf(p.y) * TOWER_SIDE)
	var spruce_xfs: Array = []
	for p: Vector2 in SPRUCES:
		spruce_xfs.append(Transform3D(Basis.from_scale(Vector3.ONE * SPRUCE_SCALE), _flat(p, 0.0)))
	spruce_xfs.append(Transform3D(Basis.from_scale(Vector3.ONE * 0.47), Vector3(-344, 0, -170)))
	var pine_xfs: Array = []
	for p in PINES:
		if not _free_of_trees(world.data.get("trees", []), p):
			continue
		pine_xfs.append(Transform3D(Basis.from_scale(Vector3.ONE * PINE_SCALE), Vector3(p.x, 0.0, p.y)))
		LETTER.block(solid, Transform3D.IDENTITY, Vector3(p.x, PINE_TRUNK_H * 0.5, p.y),
			Vector3(PINE_TRUNK_W, PINE_TRUNK_H, PINE_TRUNK_W))
	world._add_mesh(ground.commit(), "NguSquareGround", false, world.details_root)
	world._add_mesh(iron.commit(), "NguSquareIron", false, world.details_root)
	world._add_mesh(sculpture.commit(), "NguSquareSculpture", true, world.details_root)
	world._instances(AkademKit.baked("spruce"), spruce_xfs, 120.0, 0.0, 260.0, true, "NguSquareSpruce")
	world._instances(AkademKit.baked("bench"), benches, 120.0, 0.0, 150.0, true, "NguSquareBench")
	world._instances(AkademKit.baked("pine_tall"), pine_xfs, 120.0, 0.0, 600.0, true, "NguSquarePine")
	world._add_collider(world, PackedVector3Array(solid), Game.LAYER_WORLD | Game.LAYER_NAV, "NguSquareSolids")
	# At this voxel size the bake can climb the rails and seat lips. Route outside both objects.
	var exclusion := []
	var fence_frame := Transform3D(Basis(TOWER_OUT, Vector3.UP, TOWER_SIDE), FENCE_CENTRE)
	LETTER.block(exclusion, fence_frame, Vector3.UP * 0.75, Vector3(FENCE_ALONG, 1.5, FENCE_ACROSS))
	var deck_width: float = 2.0 * (LETTER.DECK_R + LETTER.SEAT_DEPTH)
	LETTER.block(exclusion, Transform3D.IDENTITY, _flat(LETTER.DECK_AT, 0.75), Vector3(deck_width, 1.5, deck_width))
	world._add_collider(world, PackedVector3Array(exclusion), Game.LAYER_NAV, "NguSquareObstaclesNav")


## Point `t` metres from the steps along the axis, `lat` metres to the south-west (+) or north-east (-).
static func _at(t: float, lat: float) -> Vector3:
	var p := AXIS_FROM + AXIS_U * t + AXIS_N * lat
	return Vector3(p.x, 0.0, p.y)


static func _tower_at(p: Vector2) -> Vector3:
	return TOWER_OUT * p.x + TOWER_SIDE * (TOWER_AXIS_S + p.y)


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


## One fan lawn (a triangle or the cut-off triangle): snow inside and a low hedge along its sides.
## The hedge is visual only: no collision and no navigation, so the lawn can be crossed.
static func _lawn(b: AkademKit.Builder, outline: Array) -> void:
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


static func _enclosure(ground: AkademKit.Builder, iron: AkademKit.Builder, solid: Array) -> void:
	var a := TOWER_OUT * (FENCE_ALONG * 0.5)
	var s := TOWER_SIDE * (FENCE_ACROSS * 0.5)
	var snow := FENCE_CENTRE + Vector3.UP * (Y_PATTERN + 0.013)
	ground.quad(snow - a - s, snow + a - s, snow + a + s, snow - a + s, Vector3.UP, LAWN_SNOW)
	for side: float in [-1.0, 1.0]:
		_fence_side(iron, solid, FENCE_CENTRE + a * side, TOWER_SIDE, FENCE_ACROSS)
		_fence_side(iron, solid, FENCE_CENTRE + s * side, TOWER_OUT, FENCE_ALONG)
		for end: float in [-1.0, 1.0]:
			iron.box(FENCE_CENTRE + a * side + s * end + Vector3.UP * SECTION_H * 0.5,
				Vector3(0.12, SECTION_H, 0.12), IRON)


static func _fence_side(b: AkademKit.Builder, solid: Array, at: Vector3, along: Vector3, length: float) -> void:
	var f := Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), at)
	for y: float in [SECTION_RAIL_LOW, SECTION_RAIL_TOP]:
		b.box(Vector3(0, y, 0), Vector3(length, 0.04, 0.04), IRON, f)
	var count := roundi(length / SECTION_LEN)
	for i in count:
		var x := -length * 0.5 + i * SECTION_LEN
		if i > 0:
			b.box(Vector3(x, SECTION_H * 0.5, 0), Vector3(0.10, SECTION_H, 0.10), IRON, f)
		for j in 3:
			_motif(b, f * Transform3D(Basis.IDENTITY, Vector3(x + 0.42 + j * 0.58, MOTIF_Y, 0)))
	LETTER.block(solid, f, Vector3(0, SECTION_H * 0.5, 0), Vector3(length, SECTION_H, SECTION_BLOCK_T))


static func _motif(b: AkademKit.Builder, f: Transform3D) -> void:
	var h := MOTIF_HALF
	var t := 0.020
	for side: float in [-1.0, 1.0]:
		_strip(b, f, Vector2(-h, side * h), Vector2(h, side * h), t)
		_strip(b, f, Vector2(side * h, -h), Vector2(side * h, h), t)
		_strip(b, f, Vector2(side * RING_R, 0), Vector2(side * 0.29, 0), t)
		_strip(b, f, Vector2(0, side * RING_R), Vector2(0, side * 0.25), t)
	for i in 12:
		var a := Vector2.from_angle(i * TAU / 12.0)
		var e := Vector2.from_angle((i + 1) * TAU / 12.0)
		_ornament_quad(b, f, a * RING_INNER, a * RING_R, e * RING_R, e * RING_INNER)


static func _strip(b: AkademKit.Builder, f: Transform3D, a: Vector2, e: Vector2, width: float) -> void:
	var n := (e - a).normalized().orthogonal() * (width * 0.5)
	_ornament_quad(b, f, a - n, a + n, e + n, e - n)


static func _ornament_quad(b: AkademKit.Builder, f: Transform3D, a: Vector2, e: Vector2, c: Vector2, d: Vector2) -> void:
	var p := f * Vector3(a.x, a.y, 0)
	var q := f * Vector3(e.x, e.y, 0)
	var r := f * Vector3(c.x, c.y, 0)
	var s := f * Vector3(d.x, d.y, 0)
	b.quad(p, q, r, s, f.basis.z, IRON)
	b.quad(p, q, r, s, -f.basis.z, IRON)


## Street lamp: a pole with an arm towards the plaza, no light.
static func _lamp(b: AkademKit.Builder, solid: Array, p: Vector2, height: float, arm: float) -> void:
	var base := _tower_at(p)
	var inward := -signf(p.y) * TOWER_SIDE
	var yaw := atan2(-inward.z, inward.x)
	var top := Vector3.UP * (height - 0.10)
	b.cyl(Vector3.ZERO, 0.07, 0.05, height, 6, POLE, true, Transform3D(Basis.IDENTITY, base))
	b.box(Vector3.ZERO, Vector3(arm, 0.06, 0.06), POLE, Transform3D(Basis(Vector3.UP, yaw), base + top + inward * arm * 0.5))
	b.box(Vector3.ZERO, Vector3(0.42, 0.14, 0.25), POLE, Transform3D(Basis(Vector3.UP, yaw), base + top + inward * arm))
	LETTER.block(solid, Transform3D.IDENTITY, base + Vector3.UP * height * 0.5, Vector3(0.15, height, 0.15))


## Bench model on the ground, its back to `facing`'s opposite. The collider is the bench's box.
static func _bench(xfs: Array, solid: Array, pos: Vector3, facing: Vector3) -> void:
	var z := Vector3(facing.x, 0.0, facing.z).normalized()
	var xf := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), pos)
	xfs.append(xf)
	LETTER.block(solid, xf, Vector3(0, BENCH_CENTRE_Y, 0), Vector3(BENCH_LEN, BENCH_H, BENCH_D))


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
