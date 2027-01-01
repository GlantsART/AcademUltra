extends RefCounted
## Elevations read from the 2024 campus photos. Pairs are (first panel, span),
## left to right when facing each wall. A zero span is the glazed entrance;
## negatives are the ventilation louvres and flush service doors.

const Kit := preload("res://scripts/akadem/sunc_kit.gd")
const Entry := preload("res://scripts/akadem/sunc_entry.gd")
const H := Kit.RISE
const D := 0.34
const COPING := 1.04
const PLINTH_TOP := H - 0.20
const FRONT := [
	[1,-2, 5,-4, 11,1, 13,1, 16,3, 21,1, 24,2, 28,3, 32,1, 34,0, 43.5,1, 45.5,2],
	[1,1, 3,4, 8,3, 12,4, 18,1, 20,3, 24,2, 27,3, 31,1, 33,1, 34.5,2, 37.5,2, 40.5,1, 42.5,5],
	[1,1, 3,2, 6,1, 9,3, 14,2, 17,2, 21,1, 23,3, 27,1, 29,3, 33,2, 35.5,4, 40.5,1, 42.5,5],
	[1,3, 5,1, 8,4, 14,3, 18,1, 20,1, 22,1, 24,3, 28,2, 31,1, 33,1, 34.5,2, 37.5,2, 40.5,1, 43.5,1, 45.5,1],
]
const BACK := [
	[1,3, 5,1, 7,2, 10,1, 13,2, 16,3, 20,1, 22,2, 26,3, 30,1, 32,3, 36,1, 38,1, 40,3, 44,1],
	[1,1, 3,3, 7,2, 10,3, 14,1, 16,1, 18,2, 21,4, 26,1, 28,1, 30,3, 35,1, 37,3, 41,1, 43,2],
	[1,2, 4,1, 6,3, 10,2, 13,1, 15,3, 19,1, 21,2, 24,1, 26,3, 30,2, 33,3, 37,1, 39,1, 41,4],
	[1,2, 4,1, 6,1, 8,2, 11,3, 15,2, 18,3, 22,2, 25,2, 28,1, 30,1, 32,3, 36,2, 39,3, 43,2],
]
const END_WALL := [
	[1,1, 3,-2, 6,1, 9,3, 13,1, 17,1, 19,-2, 22,3],
	[1,1, 3,2, 6,1, 9,1, 11,1, 13,1, 17,3, 21,1, 23,2],
	[1,1, 3,1, 5,2, 9,1, 11,3, 18,3, 22,1, 24,1],
	[1,3, 5,1, 10,2, 13,1, 17,3, 21,2, 24,1],
	[1,1, 3,3, 9,2, 12,2, 18,1, 20,3, 24,1],
]
const NORTH := [
	[1,2, 4,1, 6,2, 8,-2, 12,2, 15,2, 18,1, 20,4, 25,1, 28,2, 31,-4, 36,2],
	[1,1, 3,1, 5,2, 8,4, 13,1, 15,2, 18,1, 20,2, 23,3, 27,2, 31,1, 33,3, 37,1],
	[1,3, 5,1, 7,1, 9,3, 13,1, 15,3, 19,2, 22,2, 25,1, 27,3, 31,1, 33,2, 36,2],
	[1,2, 4,2, 7,1, 9,1, 11,2, 14,3, 18,2, 21,1, 23,1, 25,3, 29,1, 31,3, 35,3],
	[1,1, 3,4, 8,1, 10,3, 14,1, 16,1, 18,3, 22,2, 25,3, 29,3, 33,1, 35,2],
]

var k: Kit


func build(kit: Kit) -> void:
	k = kit
	var east := Kit.at(Vector3(Kit.HALF, Kit.GROUND, Kit.END), PI / 2)
	_wall(east, Kit.END, 48, FRONT, 0, true)
	var high := east.translated_local(Vector3(Kit.END - Kit.STEP, 4 * H, 0))
	_wall(high, Kit.STEP, 16, [[1,3, 5.5,4]], 4)
	_star(high.translated_local(Vector3(Kit.STEP - 3.22, 2.56, 0.045)))
	Entry.new().build(k, 8.0 * Kit.END / 48.0)

	var west := Kit.at(Vector3(-Kit.HALF, Kit.GROUND, Kit.JOIN), -PI / 2)
	_wall(west, Kit.END - Kit.JOIN, 46, BACK)
	_wall(west.translated_local(Vector3.UP * 4 * H), Kit.STEP - Kit.JOIN, 14, [[1,3, 5,1, 7,3, 11,2]], 4)
	_wall(Kit.at(Vector3(-Kit.HALF, Kit.GROUND, Kit.END)), Kit.HALF * 2, 26, END_WALL.slice(0, 4))
	_wall(Kit.at(Vector3(-Kit.HALF, Kit.GROUND + 4 * H, Kit.STEP)), Kit.HALF * 2, 26, [[]], 4)

	var n := Kit.NORTH.translated_local(Vector3.UP * Kit.GROUND)
	_wall(n * Kit.at(Vector3(Kit.NORTH_W, 0, 0), PI), Kit.NORTH_W, 39, NORTH)
	_wall(n * Kit.at(Vector3(Kit.NORTH_W, 0, Kit.NORTH_D), PI / 2), Kit.NORTH_D, 26, END_WALL)
	_wall(n * Kit.at(Vector3.ZERO, -PI / 2), Kit.NORTH_D, 26, [
		[1,2, 4,3, 8,1, 10,2, 14,1, 16,1, 18,2, 21,3], END_WALL[2], END_WALL[1], END_WALL[4], END_WALL[3]])
	_wall(n.translated_local(Vector3(22.1, 0, Kit.NORTH_D)), Kit.NORTH_W - 22.1, 17, [
		[2,1, 4,1, 6,1, 8,2, 11,3, 16,1], [2,1, 4,1, 6,1, 8,1, 11,1, 13,1, 15,1],
		[2,1, 4,1, 6,3, 11,2, 14,1, 16,1], [2,1, 4,2, 7,1, 9,1, 12,2, 15,1],
		[1,1, 4,1, 6,2, 9,1, 11,2, 14,1, 16,1]])
	_wall(n.translated_local(Vector3(0, 0, Kit.NORTH_D)), 0.74, 1, [[], [], [], [], []])
	_roof()


func _wall(f: Transform3D, length: float, cols: int, rows: Array, first := 0, entry := false) -> void:
	var unit := length / cols
	var h := H * rows.size()
	# The windows are solid. Only the middle two leaves of the ground-floor curtain wall move.
	if entry:
		var a := length - Kit.DOOR_Z - Kit.DOOR_W / 2
		var b := a + Kit.DOOR_W
		k.shape(Vector3(a / 2, h / 2, -D / 2), Vector3(a, h, D), f)
		k.shape(Vector3((b + length) / 2, h / 2, -D / 2), Vector3(length - b, h, D), f)
		k.shape(Vector3((a + b) / 2, (h + Kit.DOOR_H) / 2, -D / 2), Vector3(b - a, h - Kit.DOOR_H, D), f)
	else:
		k.shape(Vector3(length / 2, h / 2, -D / 2), Vector3(length, h, D), f)
	for i in rows.size():
		var row: Array = rows[i]
		var level := i + first
		var frame := f.translated_local(Vector3(0, i * H, 0))
		var corner := 0.035 if level else 0.012
		var start := -corner
		for j in range(0, row.size(), 2):
			var span := int(row[j + 1])
			var x := float(row[j]) * unit
			var w := (8 if span == 0 else absi(span)) * unit
			_pier(frame, start, x, 0, H, unit, level)
			if span == 0:
				_pier(frame, x, x + w, Kit.CEIL, H, unit, level)
				_reveals(frame.translated_local(Vector3(x, 0, 0)), w, Kit.CEIL, [Kit.CEIL])   # the floor runs on below
			else:
				var sill := 0.0 if span == -2 else (0.39 if level == 0 else 0.68)
				var head := 2.74 if span < 0 else 3.15
				_pier(frame, x, x + w, 0, sill, unit, level)
				_pier(frame, x, x + w, head, H, unit, level)
				_opening(frame.translated_local(Vector3(x, sill, 0)), w, head - sill, span,
					(int(row[j]) * 13 + level * 7 + cols * 17) % 43)
			start = x + w
		_pier(frame, start, length + corner, 0, H, unit, level)
		if level == 0:
			k.shell.box(Vector3(length / 2, PLINTH_TOP, -0.13), Vector3(length, 0.073, 0.34), Kit.FRAME, f, false)
			k.sheet(f.translated_local(Vector3(-0.035, PLINTH_TOP, 0.035)), length + 0.07, H - PLINTH_TOP,
				Kit.Finish.STONE, Vector2(-0.035 / unit, PLINTH_TOP - 0.68), Vector2(1.0 / unit, 1))
	if first + rows.size() == 5 or is_equal_approx(length, 2 * Kit.HALF):
		_edge(f.translated_local(Vector3.UP * h), length, unit)
	elif entry:
		_edge(f.translated_local(Vector3.UP * h), length - Kit.STEP, unit)
	else:
		_edge(f.translated_local(Vector3(Kit.STEP - Kit.JOIN, h, 0)), Kit.END - Kit.STEP, unit)


func _pier(f: Transform3D, x0: float, x1: float, y0: float, y1: float, unit: float, level: int) -> void:
	if x1 - x0 < 0.001 or y1 - y0 < 0.001:
		return
	var face := 0.035 if level else 0.012
	k.sheet(f.translated_local(Vector3(x0, y0, face)), x1 - x0, y1 - y0,
		Kit.Finish.STONE if level else Kit.Finish.PLINTH, Vector2(x0 / unit, y0 + level * H - 0.68), Vector2(1.0 / unit, 1))
	k.inside.quad(f * Vector3(x0, y0, -D), f * Vector3(x1, y0, -D), f * Vector3(x1, y1, -D),
		f * Vector3(x0, y1, -D), -f.basis.z, Kit.WHITE)


## The thickness of the wall round an opening: both jambs, and the faces at the heights ys (the sill, the head).
func _reveals(f: Transform3D, w: float, h: float, ys: Array) -> void:
	var r := f.basis.x
	var jamb := Color("85898b") if f.origin.y > H else Color("373b3e")
	for x: float in [0, w]:
		var a := f * Vector3(x, 0, 0.035)
		var b := f * Vector3(x, 0, -D)
		k.shell.quad(a, b, b + Vector3.UP * h, a + Vector3.UP * h, r if x == 0 else -r, jamb)
	for y: float in ys:
		var a := f * Vector3(0, y, 0.035)
		var b := f * Vector3(0, y, -D)
		k.shell.quad(a, b, b + r * w, a + r * w, Vector3.UP if y == 0 else Vector3.DOWN, Kit.STEEL)


func _opening(f: Transform3D, w: float, h: float, span: int, index: int) -> void:
	# Model the reveals on both sides of the pane: there is real daylight through the rooms.
	_reveals(f, w, h, [0, h])
	if span < 0:
		k.shell.box(Vector3(w / 2, h / 2, -0.18), Vector3(w, h, 0.16), Kit.FRAME, f)
		if span == -4:
			for j in 22:
				k.detail.box(Vector3(w / 2, 0.06 + j * 0.105, -0.068), Vector3(w, 0.047, 0.075), Kit.STEEL, f)
		else:
			for s: float in [-1, 1]:
				k.detail.box(Vector3(w * (0.5 + s * 0.245), 1.51, -0.095), Vector3(w * 0.43, 2.1, 0.04), Color("354954"), f)
				k.detail.box(Vector3(w / 2 + s * 0.125, 1.22, -0.025), Vector3(0.04, 0.69, 0.08), Color("bcbeba"), f)
		return
	for x: float in [0.034, w - 0.034]:
		k.shell.box(Vector3(x, h / 2, -0.17), Vector3(0.068, h, 0.107), Kit.FRAME, f)
	for y: float in [0.035, h - 0.035]:
		k.shell.box(Vector3(w / 2, y, -0.17), Vector3(w, 0.07, 0.107), Kit.FRAME, f, false)
	if span >= 3:
		var divider := w * 0.5 if index % 3 == 0 else (w - 0.92 if index % 2 else 0.92)
		k.shell.box(Vector3(divider, h / 2, -0.17), Vector3(0.062, h, 0.088), Kit.FRAME, f)
	var blind := [0.0, 0.26, 0.64, 0.93][index % 4] as float if index < 14 else 0.0
	k.pane(f.translated_local(Vector3(0, 0, -0.17)), w, h, index / 43.0, blind)
	k.inside.box(Vector3(w / 2, -0.02, -0.36), Vector3(w + 0.08, 0.04, 0.22), Kit.STEEL, f)
	if f.origin.y > H:
		k.inside.box(Vector3(w / 2, -0.4, -0.40), Vector3(w * 0.82, 0.30, 0.125), Color("d6d5cf"), f)


func _edge(f: Transform3D, length: float, unit: float) -> void:
	k.solid(k.shell, Vector3(length / 2, COPING / 2, -0.14), Vector3(length, COPING, 0.3), Color("d9dad6"), f, false)
	k.sheet(f.translated_local(Vector3(-0.035, 0, 0.035)), length + 0.07, COPING,
		Kit.Finish.STONE, Vector2(-0.035 / unit, 2.1), Vector2(1.0 / unit, 1))
	k.shell.box(Vector3(length / 2, COPING, -0.12), Vector3(length + 0.09, 0.055, 0.405), Kit.STEEL, f)
	k.shell.box(Vector3(length / 2, COPING + 0.074, -0.12), Vector3(length + 0.12, 0.108, 0.44), Kit.SNOW, f)


## The blue five-armed asterisk above the entrance. Square ends, one continuous extruded face.
func _star(f: Transform3D) -> void:
	var edge := PackedVector3Array()
	for i in 5:
		var turn := Basis(Vector3.BACK, i * TAU / 5)
		edge.append(turn * Vector3(0.49, 1.98, 0))
		edge.append(turn * Vector3(-0.49, 1.98, 0))
		edge.append(turn * Vector3(-0.49, 0.675, 0))
	var ext := f.basis.z * 0.29
	for i in edge.size():
		var a := f * edge[i]
		var b := f * edge[(i + 1) % edge.size()]
		k.shell.tri(f.origin + ext, a + ext, b + ext, f.basis.z, Kit.BLUE)
		k.shell.quad(a, b, b + ext, a + ext, (b - a).cross(ext).normalized(), Color("2373a7"))


func _roof() -> void:
	var top := Kit.GROUND + H * 5
	# The white plant screen is set back from the four-storey facade.
	k.solid(k.shell, Vector3(-2.7, top - H + 0.95, 25), Vector3(10.1, 1.9, 16), Color("d7d9d6"), Transform3D.IDENTITY, false)
	k.shell.box(Vector3(-2.7, top - H + 1.96, 25), Vector3(10.3, 0.15, 16.2), Kit.SNOW)
	for p: Vector3 in [Vector3(-5, top, 10), Vector3(5, top, -9), Vector3(17, top, -9),
			Vector3(-5, top - H, 40), Vector3(2, top - H, 40)]:
		k.solid(k.shell, p + Vector3.UP * 0.57, Vector3(3, 1.14, 2), Color("979fa4"), Transform3D.IDENTITY, false)
		k.shell.box(p + Vector3.UP * 1.2, Vector3(3.14, 0.15, 2.16), Kit.SNOW)
		for s: float in [-1, 1]:
			for i in 6:
				k.detail.box(p + Vector3(0, 0.28 + i * 0.125, s * 1.015), Vector3(2.5, 0.06, 0.045), Kit.STEEL)
