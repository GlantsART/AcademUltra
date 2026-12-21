extends RefCounted
## Typical NSU classrooms (low-poly, vertex colours) for an empty room X -3.8..3.8, Z 0..7.6, floor y=0, height 3.54.
## Board is on the wall Z=0 (z 0..0.12), students face -Z. The door may be in either X wall: z 0.4..2.7 stays clear
## on both sides (no furniture before z 2.75 except the teacher's desk/stand in the middle), both board ends are reachable;
## walls, glazing and wall decor belong to the caller. make(kind) -> {"mesh": ArrayMesh, "blocks": Array[AABB]} in the same coordinates.
## kind: class, computer, physics, chemistry, biology, lecture, study, office, engineering.

const COLS := [-1.55, 1.55]      # centres of the two desk columns (1.9 wide, 1.2 m aisle between, 1.3 m at the sides)
const COL_W := 1.9
const ROWS := [3.1, 4.2, 5.3, 6.4]

const BLACK := Color("#1E2124")
const WHITE := Color("#F1F1EC")
const WOOD := Color("#B98B56")
const GLASS := Color("#9CC3DA")


static func make(kind: String) -> Dictionary:
	if not kind in ["class", "computer", "physics", "chemistry", "biology", "lecture", "study", "office", "engineering"]:
		push_warning("SuncRooms: unknown kind " + kind)
		kind = "class"
	var b := AkademKit.Builder.new()
	var blocks: Array[AABB] = []
	_shell(b, kind)
	_teacher(b, blocks, kind)
	match kind:
		"lecture":
			_lecture(b, blocks)
		"study":
			_study(b, blocks)
		"office":
			_office(b, blocks)
		_:
			_tables(b, blocks, kind)
			match kind:
				"physics":
					_pendulum(b, blocks)
				"chemistry":
					_chem_extras(b, blocks)
				"biology":
					_bio_extras(b, blocks)
				"engineering":
					_printers(b, blocks)
	return {"mesh": b.commit(), "blocks": blocks}


# ---------------------------------------------------------------- helpers

## Box from corner to corner; `down` also draws the bottom face (for things hanging above the head).
static func _bx(b: AkademKit.Builder, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, col: Color, down := false) -> void:
	var lo := Vector3(minf(x0, x1), minf(y0, y1), minf(z0, z1))
	var hi := Vector3(maxf(x0, x1), maxf(y0, y1), maxf(z0, z1))
	b.box((lo + hi) * 0.5, hi - lo, col, Transform3D.IDENTITY, not down)


static func _blk(blocks: Array[AABB], x0: float, z0: float, x1: float, z1: float, h: float) -> void:
	blocks.append(AABB(Vector3(x0, 0.0, z0), Vector3(x1 - x0, h, z1 - z0)))


## Cylinder with its axis along +X starting at p.
static func _cylx(b: AkademKit.Builder, p: Vector3, r: float, len: float, col: Color, seg := 8) -> void:
	b.cyl(Vector3.ZERO, r, r, len, seg, col, true, Transform3D(Basis(Vector3.BACK, -PI / 2.0), p))


static func _desk(b: AkademKit.Builder, cx: float, zc: float, top: Color, lab := false) -> void:
	var h := COL_W * 0.5
	if lab:
		_bx(b, cx - h + 0.05, 0.0, zc - 0.27, cx + h - 0.05, 0.86, zc + 0.27, Color("#C9C6BE"))
		_bx(b, cx - h, 0.86, zc - 0.3, cx + h, 0.92, zc + 0.3, top)
		return
	_bx(b, cx - h, 0.69, zc - 0.3, cx + h, 0.73, zc + 0.3, WOOD)
	_bx(b, cx - h + 0.02, 0.73, zc - 0.28, cx + h - 0.02, 0.75, zc + 0.28, top)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_bx(b, cx + sx * (h - 0.07) - 0.018, 0.0, zc + sz * 0.23 - 0.018, cx + sx * (h - 0.07) + 0.018, 0.69, zc + sz * 0.23 + 0.018, BLACK)


## Chair whose back is on the +Z side; s = -1 turns it to face +Z.
static func _chair(b: AkademKit.Builder, x: float, z: float, col: Color, s := 1.0) -> void:
	_bx(b, x - 0.21, 0.43, z - 0.2, x + 0.21, 0.47, z + 0.2, col)
	_bx(b, x - 0.21, 0.55, z + s * 0.17, x + 0.21, 0.9, z + s * 0.2, col)
	for sx in [-0.18, 0.18]:
		_bx(b, x + sx - 0.015, 0.0, z + s * 0.17, x + sx + 0.015, 0.55, z + s * 0.2, BLACK)  # rear legs run up to the back
		_bx(b, x + sx - 0.015, 0.0, z - s * 0.2, x + sx + 0.015, 0.43, z - s * 0.17, BLACK)


static func _stool(b: AkademKit.Builder, x: float, z: float) -> void:
	b.cyl(Vector3(x, 0.0, z), 0.16, 0.12, 0.05, 6, BLACK)
	b.cyl(Vector3(x, 0.05, z), 0.025, 0.025, 0.4, 5, BLACK, false)
	b.cyl(Vector3(x, 0.45, z), 0.17, 0.17, 0.05, 8, Color("#8E6A4A"))


static func _monitor(b: AkademKit.Builder, x: float, z: float, y: float) -> void:
	_bx(b, x - 0.03, y, z - 0.03, x + 0.03, y + 0.1, z + 0.03, BLACK)
	_bx(b, x - 0.27, y + 0.1, z - 0.02, x + 0.27, y + 0.42, z + 0.02, BLACK)
	var f := z + 0.021
	var n := Vector3.BACK
	b.quad(Vector3(x - 0.24, y + 0.13, f), Vector3(x + 0.24, y + 0.13, f), Vector3(x + 0.24, y + 0.39, f), Vector3(x - 0.24, y + 0.39, f), n, Color("#071018"))
	var cols := [Color("#19D3E6"), Color("#E619A8"), Color("#6BE35B"), Color("#F5C542")]
	for i in 3:
		var bx := x - 0.17 + i * 0.12
		var k := absi(int(x * 10.0))
		var hh := 0.07 + 0.05 * ((i * 2 + k) % 3)
		var cc: Color = cols[(i + k) % 4]
		b.quad(Vector3(bx - 0.04, y + 0.15, f + 0.002), Vector3(bx + 0.04, y + 0.15, f + 0.002), Vector3(bx + 0.04, y + 0.15 + hh, f + 0.002), Vector3(bx - 0.04, y + 0.15 + hh, f + 0.002), n, cc)
	b.quad(Vector3(x - 0.2, y + 0.3, f + 0.002), Vector3(x + 0.22, y + 0.34, f + 0.002), Vector3(x + 0.22, y + 0.35, f + 0.002), Vector3(x - 0.2, y + 0.31, f + 0.002), n, Color("#FFFFFF"))
	_bx(b, x - 0.2, y, z + 0.2, x + 0.2, y + 0.015, z + 0.33, Color("#3A3D42"))  # keyboard


static func _micro(b: AkademKit.Builder, x: float, z: float, y: float) -> void:
	_bx(b, x - 0.08, y, z - 0.1, x + 0.08, y + 0.025, z + 0.1, BLACK)
	_bx(b, x - 0.02, y + 0.025, z - 0.09, x + 0.02, y + 0.26, z - 0.05, Color("#D8D8D2"))
	_bx(b, x - 0.05, y + 0.1, z - 0.04, x + 0.05, y + 0.115, z + 0.06, Color("#8E9296"))
	b.box(Vector3(0, 0.07, 0), Vector3(0.04, 0.16, 0.04), Color("#E6E6E0"), Transform3D(Basis(Vector3.RIGHT, 0.45), Vector3(x, y + 0.14, z - 0.05)))


## Lens on a small foot standing on a surface at height y.
static func _lens(b: AkademKit.Builder, x: float, y: float, z: float, r: float) -> void:
	_bx(b, x - 0.015, y, z - 0.015, x + 0.015, y + r + 0.02, z + 0.015, Color("#4A4E53"))
	_cylx(b, Vector3(x - 0.0075, y + r + 0.02, z), r, 0.015, GLASS)


static func _model(b: AkademKit.Builder, x: float, y: float, z: float) -> void:
	_bx(b, x - 0.15, y, z - 0.04, x - 0.07, y + 0.08, z + 0.04, Color("#3E6BB0"))
	b.cyl(Vector3(x, y, z), 0.05, 0.0, 0.11, 6, Color("#E8751A"))
	b.cyl(Vector3(x + 0.12, y, z), 0.035, 0.035, 0.07, 6, Color("#6BB35B"))


static func _printer(b: AkademKit.Builder, x: float, y: float, z: float) -> void:
	_bx(b, x - 0.2, y, z - 0.2, x + 0.2, y + 0.04, z + 0.2, BLACK)
	_bx(b, x - 0.15, y + 0.04, z - 0.1, x + 0.15, y + 0.06, z + 0.14, Color("#3A3D42"))
	for sx in [-0.18, 0.18]:
		_bx(b, x + sx - 0.012, y + 0.04, z - 0.1, x + sx + 0.012, y + 0.38, z - 0.06, Color("#D9602A"))
	_bx(b, x - 0.19, y + 0.26, z - 0.08, x + 0.19, y + 0.29, z - 0.04, Color("#9EA3A8"))
	_bx(b, x - 0.03, y + 0.2, z - 0.07, x + 0.03, y + 0.26, z - 0.01, Color("#D9602A"))


static func _flask(b: AkademKit.Builder, x: float, y: float, z: float, r: float, h: float, col: Color) -> void:
	b.cyl(Vector3(x, y, z), r, r * 0.25, h, 7, col)
	b.cyl(Vector3(x, y + h, z), r * 0.25, r * 0.25, h * 0.35, 6, col.lightened(0.3), false)


static func _plant(b: AkademKit.Builder, x: float, y: float, z: float, s: float) -> void:
	b.cyl(Vector3(x, y, z), 0.09 * s, 0.07 * s, 0.14 * s, 6, Color("#B5683F"))
	b.blob(Vector3(x, y + 0.14 * s + 0.12 * s, z), Vector3(0.14, 0.16, 0.14) * s, Color("#4C9A47"), 6)


# ---------------------------------------------------------------- board

static func _shell(b: AkademKit.Builder, kind: String) -> void:
	var panel := Color("#2F4A3C")
	match kind:
		"chemistry", "computer", "office", "engineering":
			panel = Color("#F4F6F7")
		"lecture":
			panel = Color("#2E3335")
	_bx(b, -2.2, 0.98, 0.0, 2.2, 2.28, 0.08, Color("#B8BCC0"))
	_bx(b, -2.12, 1.06, 0.0, 2.12, 2.2, 0.12, panel)
	_bx(b, -1.6, 0.94, 0.0, 1.6, 0.98, 0.22, Color("#9EA3A8"))


# ---------------------------------------------------------------- teacher's desk (x -1.7..-0.1, z 1.0..1.8)

static func _teacher(b: AkademKit.Builder, blocks: Array[AABB], kind: String) -> void:
	_bx(b, -1.7, 0.72, 1.0, -0.1, 0.77, 1.8, WOOD.lightened(0.1))
	_bx(b, -1.7, 0.0, 1.0, -1.64, 0.72, 1.8, WOOD.darkened(0.15))
	_bx(b, -0.16, 0.0, 1.0, -0.1, 0.72, 1.8, WOOD.darkened(0.15))
	_bx(b, -1.64, 0.2, 1.74, -0.16, 0.72, 1.78, WOOD.darkened(0.25))
	_blk(blocks, -1.7, 1.0, -0.1, 1.8, 0.8)
	var y := 0.77
	match kind:
		"class", "study":
			_bx(b, -1.5, y, 1.15, -1.1, y + 0.08, 1.4, Color("#3E6BB0"))
			_bx(b, -1.48, y + 0.08, 1.17, -1.12, y + 0.14, 1.38, Color("#C94A3C"))
			b.cyl(Vector3(-0.45, y, 1.4), 0.07, 0.04, 0.06, 6, BLACK)  # globe
			b.blob(Vector3(-0.45, y + 0.2, 1.4), Vector3(0.14, 0.14, 0.14), Color("#4A8FC4"), 6)
		"computer", "office", "engineering":
			_monitor(b, -1.2 if kind == "engineering" else -0.9, 1.25, y)
			if kind == "engineering":
				_printer(b, -0.45, y, 1.4)
			elif kind == "office":
				_plant(b, -0.4, y, 1.4, 1.0)
				b.cyl(Vector3(-1.5, y, 1.5), 0.04, 0.04, 0.09, 6, Color("#C94A3C"))  # mug
		"physics":
			_bx(b, -1.55, y, 1.2, -0.8, y + 0.02, 1.26, Color("#9EA3A8"))
			_lens(b, -1.4, y + 0.02, 1.23, 0.07)
			_lens(b, -1.1, y + 0.02, 1.23, 0.05)
			_bx(b, -0.85, y, 1.17, -0.72, y + 0.14, 1.3, Color("#F2D16B"))
			b.cyl(Vector3(-0.35, y, 1.5), 0.02, 0.02, 0.3, 5, Color("#7A7E82"), false)
			_bx(b, -0.5, y + 0.28, 1.47, -0.2, y + 0.3, 1.53, Color("#7A7E82"))
		"chemistry":
			_flask(b, -1.4, y, 1.3, 0.08, 0.18, Color("#7AD6B0"))
			_flask(b, -1.15, y, 1.45, 0.06, 0.14, Color("#E8A04A"))
			_bx(b, -0.7, y, 1.2, -0.3, y + 0.02, 1.6, Color("#D8D8D2"))  # sink tray
			b.cyl(Vector3(-0.5, y, 1.25), 0.015, 0.015, 0.22, 5, Color("#B8BCC0"), false)
		"biology":
			_micro(b, -1.3, 1.35, y)
			_plant(b, -0.5, y, 1.4, 1.3)
		"lecture":
			_bx(b, -1.2, y, 1.2, -0.6, y + 0.015, 1.5, Color("#3A3D42"))
			# screen hinged on the class-side edge of the base, tilted back and facing the teacher (-Z)
			b.box(Vector3(0, 0.11, 0), Vector3(0.6, 0.22, 0.012), Color("#2A2E33"), Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(-0.9, y + 0.015, 1.494)), false)


# ---------------------------------------------------------------- desks + chairs in two columns, rows paired

static func _tables(b: AkademKit.Builder, blocks: Array[AABB], kind: String) -> void:
	var top := WHITE
	var seat := WOOD
	match kind:
		"physics":
			top = WOOD.lightened(0.1)
			seat = Color("#7A7E82")
		"computer", "engineering":
			seat = Color("#2B2E33")
		"chemistry":
			top = Color("#25282B")
		"biology":
			seat = Color("#7DB46C")
	var i := 0
	for cx: float in COLS:
		for zc: float in ROWS:
			_desk(b, cx, zc, top, kind == "chemistry")
			for sx in [-0.45, 0.45]:
				if kind == "chemistry":
					_stool(b, cx + sx, zc + 0.55)
				else:
					_chair(b, cx + sx, zc + 0.55, seat)
				_table_item(b, kind, cx + sx, zc, i)
				i += 1
		_blk(blocks, cx - COL_W * 0.5, 2.8, cx + COL_W * 0.5, 4.95, 0.9)
		_blk(blocks, cx - COL_W * 0.5, 5.0, cx + COL_W * 0.5, 7.2, 0.9)


static func _table_item(b: AkademKit.Builder, kind: String, x: float, zc: float, i: int) -> void:
	match kind:
		"computer", "engineering":
			_monitor(b, x, zc - 0.16, 0.75)
			if kind == "engineering" and i % 2 == 0:
				_model(b, x + 0.45, 0.75, zc)  # between the two monitors
		"biology":
			_micro(b, x, zc - 0.05, 0.75)
			b.cyl(Vector3(x + 0.2, 0.75, zc + 0.1), 0.05, 0.05, 0.015, 8, Color("#B8E0B0"))
		"physics":
			if i % 2 == 0:
				_bx(b, x - 0.4, 0.75, zc - 0.05, x + 0.4, 0.77, zc + 0.0, Color("#9EA3A8"))
				_lens(b, x - 0.12, 0.77, zc - 0.025, 0.07)
				_lens(b, x + 0.12, 0.77, zc - 0.025, 0.05)
				_bx(b, x - 0.4, 0.75, zc - 0.09, x - 0.28, 0.9, zc + 0.04, Color("#F2D16B"))
			else:
				b.cyl(Vector3(x - 0.2, 0.75, zc - 0.1), 0.015, 0.015, 0.34, 5, Color("#7A7E82"), false)
				_bx(b, x - 0.2, 1.06, zc - 0.115, x + 0.15, 1.08, zc - 0.085, Color("#7A7E82"))
				for k in 3:
					b.cyl(Vector3(x + 0.06 - k * 0.05, 0.75, zc + 0.05), 0.025, 0.025, 0.05, 6, Color("#555A5E"))
				_bx(b, x + 0.055, 0.85, zc - 0.105, x + 0.065, 1.07, zc - 0.095, BLACK)  # thread from the arm to the hanging weight
				b.cyl(Vector3(x + 0.06, 0.75, zc - 0.1), 0.025, 0.025, 0.1, 6, Color("#C94A3C"))
		"chemistry":
			_flask(b, x - 0.12, 0.92, zc - 0.05, 0.06, 0.13, [Color("#7AD6B0"), Color("#E8A04A"), Color("#6FA8E8"), Color("#D970B4")][i % 4])
			_bx(b, x + 0.05, 0.92, zc - 0.1, x + 0.3, 0.945, zc + 0.05, WOOD)
			for k in 3:
				b.cyl(Vector3(x + 0.1 + k * 0.07, 0.945, zc - 0.03), 0.014, 0.014, 0.11, 5, [Color("#E85A4A"), Color("#F2D16B"), Color("#5AA8E8")][(k + i) % 3], false)
		"class":
			if i % 3 == 0:
				_bx(b, x - 0.15, 0.75, zc - 0.1, x + 0.15, 0.78, zc + 0.12, Color("#3E6BB0"))


# ---------------------------------------------------------------- per-kind extras

static func _pendulum(b: AkademKit.Builder, blocks: Array[AABB]) -> void:
	var steel := Color("#7A7E82")
	_bx(b, 0.6, 0.0, 1.15, 1.2, 0.05, 1.65, BLACK)  # in the middle, away from both doors
	_bx(b, 0.65, 0.05, 1.37, 0.69, 2.1, 1.43, steel)
	_bx(b, 1.11, 0.05, 1.37, 1.15, 2.1, 1.43, steel)
	_bx(b, 0.65, 2.08, 1.37, 1.15, 2.14, 1.43, steel)
	_bx(b, 0.89, 1.15, 1.39, 0.91, 2.08, 1.41, Color("#4A4E53"))
	b.cyl(Vector3(0.9, 0.98, 1.4), 0.1, 0.1, 0.2, 8, Color("#C9A24A"))
	_blk(blocks, 0.6, 1.15, 1.2, 1.65, 2.1)


static func _chem_extras(b: AkademKit.Builder, blocks: Array[AABB]) -> void:
	# glass-front cabinet with bottles on the back wall
	var body := Color("#D8D4C8")
	_bx(b, -1.2, 0.0, 7.3, 1.2, 0.5, 7.6, body)
	_bx(b, -1.2, 0.5, 7.54, 1.2, 1.95, 7.6, body)
	_bx(b, -1.2, 0.5, 7.3, -1.16, 1.95, 7.54, body)
	_bx(b, 1.16, 0.5, 7.3, 1.2, 1.95, 7.54, body)
	_bx(b, -1.2, 1.92, 7.3, 1.2, 1.97, 7.6, body)
	var bc := [Color("#7AD6B0"), Color("#E8A04A"), Color("#6FA8E8"), Color("#D970B4"), Color("#F2D16B")]
	for k in 3:
		var sy := 0.9 + k * 0.35
		_bx(b, -1.16, sy, 7.3, 1.16, sy + 0.03, 7.54, body)
		for j in 7:
			b.cyl(Vector3(-1.0 + j * 0.33, sy + 0.03, 7.43), 0.045, 0.045, 0.16 + 0.03 * ((j + k) % 3), 5, bc[(j + k) % 5])
	_blk(blocks, -1.2, 7.3, 1.2, 7.6, 1.97)
	# overhead utility rails with lamps, lowest point 2.5 m
	for cx: float in COLS:
		_bx(b, cx - 0.05, 2.62, 2.9, cx + 0.05, 2.72, 7.0, BLACK, true)
		for z in [3.2, 5.0, 6.8]:
			_bx(b, cx - 0.015, 2.72, z - 0.015, cx + 0.015, 3.54, z + 0.015, BLACK)
		for z in [3.9, 6.0]:
			_bx(b, cx - 0.45, 2.5, z - 0.12, cx + 0.45, 2.58, z + 0.12, Color("#FFF1C4"), true)
			_bx(b, cx - 0.01, 2.58, z - 0.01, cx + 0.01, 2.62, z + 0.01, BLACK)


static func _bio_extras(b: AkademKit.Builder, blocks: Array[AABB]) -> void:
	# low shelf with plants at the back, big plants in the corners (floor only)
	_bx(b, -1.2, 0.0, 7.3, 1.2, 0.8, 7.6, Color("#E6E2D6"))
	_bx(b, -1.2, 0.8, 7.3, 1.2, 0.84, 7.6, WOOD)
	for j in 4:
		_plant(b, -0.9 + j * 0.6, 0.84, 7.4, 1.2)
	_blk(blocks, -1.2, 7.3, 1.2, 7.6, 1.2)
	_corner_plants(b, blocks)


static func _corner_plants(b: AkademKit.Builder, blocks: Array[AABB]) -> void:
	for x in [-3.35, 3.35]:
		b.cyl(Vector3(x, 0.0, 7.2), 0.2, 0.15, 0.32, 7, Color("#B5683F"))
		b.blob(Vector3(x, 0.85, 7.2), Vector3(0.38, 0.55, 0.38), Color("#3F8A45"), 6)
		_blk(blocks, x - 0.22, 7.03, x + 0.22, 7.47, 1.3)


## Back-wall table with two 3D printers (engineering lab).
static func _printers(b: AkademKit.Builder, blocks: Array[AABB]) -> void:
	_bx(b, -1.2, 0.72, 7.2, 1.2, 0.75, 7.6, WOOD)
	for x in [-1.15, 1.15]:
		_bx(b, x - 0.025, 0.0, 7.22, x + 0.025, 0.72, 7.27, BLACK)
		_bx(b, x - 0.025, 0.0, 7.53, x + 0.025, 0.72, 7.58, BLACK)
	_printer(b, -0.5, 0.75, 7.4)
	_printer(b, 0.5, 0.75, 7.4)
	_blk(blocks, -1.2, 7.2, 1.2, 7.6, 1.15)


## Small-group room: four tables (two desks each) with chairs on both long sides.
static func _study(b: AkademKit.Builder, blocks: Array[AABB]) -> void:
	for cx: float in COLS:
		for z0 in [3.3, 5.6]:
			_desk(b, cx, z0, WHITE)
			_desk(b, cx, z0 + 0.6, WHITE)
			for sx in [-0.45, 0.45]:
				_chair(b, cx + sx, z0 + 1.15, WOOD)
				_chair(b, cx + sx, z0 - 0.55, WOOD, -1.0)
			_bx(b, cx - 0.6, 0.75, z0 + 0.35, cx - 0.2, 0.765, z0 + 0.7, Color("#3E6BB0"))
			_bx(b, cx + 0.2, 0.75, z0 + 0.5, cx + 0.55, 0.765, z0 + 0.85, Color("#F2D16B"))
			_blk(blocks, cx - COL_W * 0.5, z0 - 0.75, cx + COL_W * 0.5, z0 + 1.35, 0.9)


## Staff room: workstations with monitors and dividers, low folder cabinets, plants.
static func _office(b: AkademKit.Builder, blocks: Array[AABB]) -> void:
	for cx: float in COLS:
		for zc in [3.3, 5.5]:
			_desk(b, cx, zc, WHITE)
			_bx(b, cx - 0.015, 0.75, zc - 0.3, cx + 0.015, 1.15, zc + 0.1, Color("#8FA3B5"))  # divider
			for sx in [-0.45, 0.45]:
				_monitor(b, cx + sx, zc - 0.16, 0.75)
				_chair(b, cx + sx, zc + 0.55, Color("#3A3D42"))
			_bx(b, cx + 0.75, 0.75, zc + 0.05, cx + 0.9, 0.83, zc + 0.25, Color("#C94A3C"))  # folders
			_blk(blocks, cx - COL_W * 0.5, zc - 0.3, cx + COL_W * 0.5, zc + 0.75, 0.9)
		var x0 := cx - 0.8
		_bx(b, x0, 0.0, 7.2, x0 + 1.6, 1.0, 7.6, Color("#C9C6BE"))
		_bx(b, x0 - 0.02, 1.0, 7.2, x0 + 1.62, 1.03, 7.6, WOOD)
		for y in [0.33, 0.66]:
			_bx(b, x0, y, 7.19, x0 + 1.6, y + 0.015, 7.2, BLACK)
		for k in 4:
			_bx(b, x0 + 0.1 + k * 0.1, 1.03, 7.35, x0 + 0.17 + k * 0.1, 1.28, 7.55, [Color("#3E6BB0"), Color("#C94A3C"), Color("#F2D16B"), Color("#6BB35B")][k])
		_plant(b, x0 + 1.1, 1.03, 7.4, 1.2)
		_blk(blocks, x0, 7.2, x0 + 1.6, 7.6, 1.3)
	_corner_plants(b, blocks)


static func _lecture(b: AkademKit.Builder, blocks: Array[AABB]) -> void:
	# projector screen above the board, projector hanging from the ceiling (lowest point 2.9 m)
	_bx(b, -1.8, 2.34, 0.12, 1.8, 3.2, 0.15, Color("#F7F7F2"))
	_bx(b, -1.85, 3.2, 0.0, 1.85, 3.34, 0.2, Color("#B8BCC0"))  # case touches wall and ceiling; the cloth hangs from it
	_bx(b, -0.2, 2.9, 3.9, 0.2, 3.04, 4.25, Color("#D8D8D2"), true)
	_bx(b, -0.02, 3.04, 4.05, 0.02, 3.54, 4.09, BLACK)
	var orange := Color("#F08A24")
	for cx: float in COLS:
		for i in 4:
			var z0: float = 2.8 + i * 1.1
			var ht := 0.14 * (i + 1)
			_bx(b, cx - 0.95, 0.0, z0 - 0.05, cx + 0.95, ht, z0 + 1.05, Color("#EDEDEA"))
			# narrow desk-shelf in front of the row
			_bx(b, cx - 0.95, ht + 0.72, z0 + 0.02, cx + 0.95, ht + 0.75, z0 + 0.34, WHITE)
			for sx in [-0.9, 0.9]:
				_bx(b, cx + sx - 0.015, ht, z0 + 0.04, cx + sx + 0.015, ht + 0.72, z0 + 0.28, BLACK)  # clear of the seats
			for k in 4:
				var x := cx - 0.7 + k * 0.467
				_bx(b, x - 0.04, ht, z0 + 0.4, x + 0.04, ht + 0.44, z0 + 0.74, WHITE)  # pedestal carries seat and back
				_bx(b, x - 0.21, ht + 0.44, z0 + 0.3, x + 0.21, ht + 0.48, z0 + 0.74, orange)
				_bx(b, x - 0.21, ht + 0.46, z0 + 0.72, x + 0.21, ht + 0.88, z0 + 0.77, orange)
			_blk(blocks, cx - 0.95, z0 - 0.05, cx + 0.95, z0 + 1.05, ht + 0.9)
