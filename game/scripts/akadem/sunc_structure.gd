extends RefCounted
## Continuous slabs across the two rotated grids and a single open stairwell, opposite the entrance.

const Kit := preload("res://scripts/akadem/sunc_kit.gd")
const HALF := Kit.HALF
const H := Kit.RISE
const FRONT := -2.50
const TURN := -6.90
const Z := Kit.DOOR_Z
const WIDTH := 2.90
const STEPS := 11
const COLORS := [Color("237f97"), Color("369067"), Color("26659d"), Color("b26634"), Color("665597")]
var k: Kit


func build(kit: Kit) -> void:
	k = kit
	for level in 6:
		var y := Kit.GROUND + level * H
		var base := Kit.at(Vector3.UP * y)
		_slab(Kit.NORTH * base, Rect2(0, 0, Kit.NORTH_W, Kit.NORTH_D), level == 5, true)
		if level == 0 or level == 5:
			_slab(base, Rect2(-HALF, 0, 2 * HALF, Kit.STEP), level == 5)
		else:
			_slab(base, Rect2(-HALF, 0, 2 * HALF, Z - WIDTH))
			_slab(base, Rect2(-HALF, Z + WIDTH, 2 * HALF, Kit.STEP - Z - WIDTH))
			_slab(base, Rect2(FRONT, Z - WIDTH, HALF - FRONT, 2 * WIDTH))
		if level < 5:
			_slab(base, Rect2(-HALF, Kit.STEP, 2 * HALF, Kit.END - Kit.STEP), level == 4)
			_stairs(level, y)
	# The square is level with the threshold, the map's snow collider is 10 cm lower.
	k.slope(Vector3(HALF, Kit.GROUND, Z), Vector3(HALF + 3, 0, Z), 4.0, 0.14, false)


func _slab(f: Transform3D, r: Rect2, roof := false, north := false) -> void:
	var p := Vector3(r.get_center().x, -0.13, r.get_center().y)
	var size := Vector3(r.size.x, 0.26, r.size.y)
	k.shape(p, size, f, not roof)
	# The rectangles overlap in a shallow triangle at the seam. Keep their finishes apart.
	var offset := 0.009 if north else 0.0
	if roof:
		k.shell.box(p + Vector3.UP * offset, size, Kit.SNOW, f, false)
	else:
		var col := Kit.FRAME if f.origin.y < 1 else Color("dfdfda")
		k.inside.box(p + Vector3.UP * (offset - 0.01), size, col, f, false)
		var top := Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(r.position.x, offset, r.end.y))
		k.sheet(f * top, r.size.x, r.size.y, Kit.Finish.TERRAZZO, Vector2(r.position.x, -r.end.y))


func _stairs(level: int, y: float) -> void:
	var cap := Kit.CEIL
	# Keep both flights separated all the way to the half landing.
	for side: float in [-1, 1]:
		var z := Z + WIDTH * side
		k.solid(k.inside, Vector3((FRONT - HALF) / 2, y + H / 2, z), Vector3(HALF + FRONT, H, 0.17), Kit.WHITE)
		var face := Kit.at(Vector3((FRONT - HALF) / 2, y, z + side * 0.09), 0 if side > 0 else PI)
		k.sheet(face.translated_local(Vector3(-(HALF + FRONT) / 2, 0, 0)), HALF + FRONT, cap, Kit.Finish.BRICK)
	k.solid(k.inside, Vector3((TURN + FRONT) / 2, y + H / 2, Z), Vector3(FRONT - TURN, H, 0.18), Kit.WHITE)
	k.solid(k.inside, Vector3(FRONT, y + cap / 2, Z), Vector3(0.22, cap, 0.77), COLORS[level])
	k.label(Kit.at(Vector3(FRONT + 0.122, y + 1.85, Z), PI / 2), str(level + 1), 0.68, 1.4, Color.WHITE)
	if level == 0 or level == 4:
		# No flight below the foyer or up to the plant roof.
		var z := Z + (-1 if level == 0 else 1) * WIDTH / 2
		k.solid(k.inside, Vector3(FRONT - 0.10, y + cap / 2, z), Vector3(0.2, cap, WIDTH), Kit.WHITE)
		var face := Kit.at(Vector3(FRONT + 0.006, y, z + WIDTH / 2), PI / 2)
		k.sheet(face, WIDTH, cap, Kit.Finish.BRICK)
		var legend := "СУНЦ НГУ\nФИЗМАТШКОЛА" if level == 0 else "ФИЗИКА\nЛАБОРАТОРИИ"
		var center := WIDTH * 0.5 + (0.18 if level == 0 else -0.18)
		k.label(face.translated_local(Vector3(center, 1.85, 0.018)), legend, 1.91, 1.04, Color.WHITE)
	if level == 4:
		return
	var half_y := y + H / 2
	k.solid(k.inside, Vector3((TURN - HALF) / 2, half_y - 0.12, Z), Vector3(HALF + TURN, 0.24, 2 * WIDTH), Kit.WOOD)
	_flight(Vector3(FRONT, y, Z + WIDTH / 2), Vector3(TURN, half_y, Z + WIDTH / 2))
	_flight(Vector3(TURN, half_y, Z - WIDTH / 2), Vector3(FRONT, y + H, Z - WIDTH / 2))
	for side: float in [-1, 1]:
		k.inside.box(Vector3(-8.6, half_y + 0.91, Z + side * (WIDTH - 0.18)), Vector3(3.39, 0.052, 0.05), Kit.FRAME)
	var ceiling := half_y + H - 0.24 if level < 3 else y + H + cap
	k.glow.box(Vector3(-8.7, ceiling - 0.049, Z), Vector3(0.13, 0.09, 3.4), Kit.WHITE, Transform3D.IDENTITY, false)
	k.light(Vector3(-8.5, half_y + 2.36, Z), 2.6, 5.4)


func _flight(a: Vector3, b: Vector3) -> void:
	# The collider follows the middle of each tread so walking works in either direction.
	k.slope(a, b, WIDTH, 0.18)
	var step := (b - a) / STEPS
	for i in STEPS:
		var p := a + step * (i + 0.5)
		var oak := Kit.WOOD.lightened(0.04 * ((i * 7) % 3))
		k.inside.box(p - Vector3.UP * 0.09, Vector3(absf(step.x), 0.18, WIDTH), oak)
		k.inside.box(p + Vector3(step.x * -0.45, 0.003, 0), Vector3(0.031, 0.009, WIDTH), Color("785234"))
	var delta := b - a
	var angle := atan(delta.y / delta.x)
	for side: float in [-1, 1]:
		var rail := (a + b) / 2 + Vector3(0, 0.91, (WIDTH / 2 - 0.18) * side)
		k.inside.box(Vector3.ZERO, Vector3(delta.length(), 0.052, 0.05), Kit.FRAME,
			Transform3D(Basis(Vector3.BACK, angle), rail), false)
		for t: float in [-0.42, 0.0, 0.42]:
			k.inside.box(rail + t * delta + Vector3(0, -0.03, 0.055 * side), Vector3(0.033, 0.063, 0.11), Kit.STEEL)
