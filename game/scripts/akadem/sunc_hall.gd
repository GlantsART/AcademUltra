extends RefCounted
## Lobbies and circulation. See the entrance, stair landing and green study tables
## in the campus photo albums linked in tools/akadem/REFERENCES.md.

const Kit := preload("res://scripts/akadem/sunc_kit.gd")
const Structure := preload("res://scripts/akadem/sunc_structure.gd")
const CAP := Kit.CEIL
const GREEN := Color("26834f")
const DIRECTORY := ["Лекционные   /   Гардероб", "Учебные аудитории", "Классы информатики", "Химия   /   Биология", "Лаборатории физики"]
const SOUTH := ["1.2–1.5   /   1.14–1.17", "2.2–2.9", "3.8–3.14   /   3.18", "Химия   /   Биология"]
const NORTH := ["Гардероб   /   Учебный отдел", "Кафедры   /   2.10", "3.19–3.27", "4.1–4.7   /   4.10–4.11", "Лаборатории физики"]
var k: Kit


func build(kit: Kit) -> void:
	k = kit
	for level in 5:
		var f := Kit.at(Vector3.UP * (Kit.GROUND + level * Kit.RISE))
		var n := Kit.NORTH * f
		# The central void for the stairs extends to the west facade.
		_slats(f, Rect2(-2.5, 1.36, 12.78, 14.89))
		_slats(f, Rect2(-10.28, 2.6, 7.78, 4.67))
		_slats(f, Rect2(-10.28, 13.24, 7.78, 3.05))
		_slats(n, Rect2(0.34, 8.1, 38.59, 4.45))
		_slats(n, Rect2(8.15, 12.55, 7.56, 7.88))
		for i in 6:
			_led(n, 3.66 + i * 6.35, 10.34, 2.83, 3.65, true)
		_led(n, 11.66, 16.34, 3.4, 3.88)
		for z: float in [4.45, 10.17]:
			_led(f, 0.0, z, 3.55, 3.90)
		_led(f, -6.4, 4.93, 2.42, 4.64, true)
		_led(f, -6.4, 14.71, 1.72, 4.7, true)
		if level < 4:
			_slats(f, Rect2(-2.49, 16.25, 4.98, 32.63))
			for i in 6:
				_led(f, 0.0, 14.93 + i * 5.95, 3.39, 3.66)
			_sign(f * Kit.at(Vector3(0, 2.91, 16.32), PI), SOUTH[level] + "   ↑", level)
		_sign(f.translated_local(Vector3(0, 2.91, 1.78)), NORTH[level] + "   ↑", level)
		# Bench, notice board and the service cabinet along the brick sides of the stair.
		_bench(f.translated_local(Vector3(-6.64, 0, 13.66)))
		_bulletin(f.translated_local(Vector3(-6.64, 1.83, 13.26)), level)
		_cabinet(f * Kit.at(Vector3(-7.57, 0, 7.252), PI))
		_plant(f * Vector3(-9.36, 0, 13.94))
		_plant(f * Vector3(-4.02, 0, 6.15))
		if level == 0:
			_reception(f)
		else:
			_common_room(f, level)


func _slats(f: Transform3D, rect: Rect2) -> void:
	var start := Vector3(rect.position.x, CAP - 0.075, rect.position.y)
	var base := f * Transform3D(Basis(Vector3.RIGHT, PI / 2), start)
	k.sheet(base, rect.size.x, rect.size.y, Kit.Finish.SLATS, rect.position)


func _led(f: Transform3D, x: float, z: float, w: float, d: float, across := false) -> void:
	var center := f * Kit.at(Vector3(x, CAP - 0.106, z), PI / 2 if across else 0.0)
	k.inside.box(Vector3.ZERO, Vector3(w, 0.029, d), Color("18191b"), center, false)
	for i in 3:
		k.inside.box(Vector3(0, -0.026, d * (i - 1) * 0.32), Vector3(w, 0.025, 0.048), Kit.FRAME, center, false)
	for side: float in [-1, 1]:
		k.glow.box(Vector3(side * w / 2, -0.03, 0), Vector3(0.049, 0.046, d), Kit.WHITE, center, false)
		k.glow.box(Vector3(0, -0.03, side * d / 2), Vector3(w, 0.046, 0.049), Kit.WHITE, center, false)
	k.light(f * Vector3(x, 2.77, z), 3.5, 5.37)


func _sign(f: Transform3D, title: String, level: int) -> void:
	k.inside.box(Vector3.ZERO, Vector3(3.12, 0.42, 0.09), Structure.COLORS[level], f, false)
	for x: float in [-1.3, 1.3]:
		k.inside.box(Vector3(x, 0.39, 0), Vector3(0.035, 0.41, 0.035), Kit.FRAME, f)
	k.label(f.translated_local(Vector3(0, 0, 0.057)), title, 2.96, 0.36, Color.WHITE)
	var back := "Выход" if level == 0 else "Лестница"
	k.label(f * Kit.at(Vector3(0, 0, -0.057), PI), back + "   ↑", 2.94, 0.36, Color.WHITE)


func _reception(f: Transform3D) -> void:
	_led(f, 6.49, 3.98, 2.89, 4.84, true)
	# White globes in a row in front of the double glass screen.
	var globe := SphereMesh.new()
	globe.radius = 0.30
	globe.height = 0.60
	globe.radial_segments = 16
	globe.rings = 8
	globe.material = k.luminous
	for i in 5:
		var p := Vector3(5.45, 2.93, Kit.DOOR_Z + (i - 2) * 0.76)
		k.inside.box(p + Vector3.UP * 0.28, Vector3(0.022, 0.56, 0.022), Kit.FRAME, f)
		k.instance("Pendant", globe, f.translated_local(p), 54, false)
	k.light(f * Vector3(5.45, 2.57, Kit.DOOR_Z), 4.05, 6.5)
	k.inside.box(Vector3(9.11, 0.012, Kit.DOOR_Z), Vector3(2.67, 0.02, 5), Kit.FRAME, f)
	for i in 18:
		k.inside.box(Vector3(7.83 + 0.146 * i, 0.024, Kit.DOOR_Z), Vector3(0.032, 0.005, 4.98), Kit.STEEL, f)
	var desk := f.translated_local(Vector3(6.72, 0, 4.96))
	k.solid(k.inside, Vector3(0, 0.54, 0), Vector3(4.91, 1.08, 0.85), Kit.WOOD, desk)
	k.sheet(desk.translated_local(Vector3(-2.45, 0.1, 0.43)), 4.9, 0.97, Kit.Finish.SLATS)
	k.inside.box(Vector3(0, 1.115, 0), Vector3(5.04, 0.07, 0.98), Kit.WHITE, desk, false)
	k.inside.box(Vector3(1.33, 1.34, -0.1), Vector3(0.055, 0.38, 0.055), Kit.FRAME, desk)
	k.inside.box(Vector3(1.33, 1.56, -0.1), Vector3(0.76, 0.46, 0.055), Kit.FRAME, desk, false)
	k.label(desk.translated_local(Vector3(0, 0.63, 0.455)), "СУНЦ НГУ", 2.74, 0.46, Color.WHITE)
	_plant(f * Vector3(9.54, 0, 5.32))
	_bench(f * Kit.at(Vector3(6.45, 0, 15.83), PI))
	_bulletin(f * Kit.at(Vector3(6.45, 1.8, 16.30), PI), 0)
	# Floor directory next to the reception desk, visible on the way in.
	var panel := f.translated_local(Vector3(3.72, 0, 5.04))
	k.solid(k.inside, Vector3(0, CAP / 2, 0), Vector3(1.93, CAP, 0.35), Kit.WHITE, panel)
	for i in 5:
		var y := 0.92 + 0.365 * i
		k.inside.box(Vector3(-0.68, y, 0.185), Vector3(0.29, 0.31, 0.027), Structure.COLORS[i], panel)
		k.label(panel.translated_local(Vector3(-0.68, y, 0.21)), str(i + 1), 0.24, 0.28, Color.WHITE, 13)
		k.label(panel.translated_local(Vector3(0.19, y, 0.19)), DIRECTORY[i], 1.29, 0.19, Kit.FRAME, 13)


func _common_room(f: Transform3D, level: int) -> void:
	for z: float in [4.41, 10.53]:
		_led(f, 6.49, z, 3.37, 4.98, true)
	for p: Vector2 in [Vector2(5.36, 4.42), Vector2(8.19, 7.66), Vector2(5.36, 10.32), Vector2(8.19, 13.37)]:
		_table(f.translated_local(Vector3(p.x, 0, p.y)))
	_plant(f * Vector3(9.4, 0, 2.34))
	# Graphic wall facing the reading area. A stylised Akadem skyline and a different
	# scientific motif for each floor, drawn as flat polygons in the game's palette.
	var wall := f * Kit.at(Vector3(6.33, 0, 16.29 if level < 4 else Kit.STEP - 0.36), PI)
	k.inside.box(Vector3(0, 1.73, 0), Vector3(7.41, 3.46, 0.04), Color("dbdad2"), wall)
	var col: Color = Structure.COLORS[level]
	for i in 31:
		var x := 0.235 * i - 3.52
		var h := 0.50 + 0.13 * ((i * 17) % 7) + 0.37 * cos(x)
		k.inside.tri(wall * Vector3(x - 0.162, 0, 0.025), wall * Vector3(x + 0.162, 0, 0.025),
			wall * Vector3(x, h, 0.025), wall.basis.z, col.lerp(Kit.FRAME, (i % 4) * 0.195))
	for i in 3:
		var rot := wall * Transform3D(Basis(Vector3.BACK, i * PI / 3), Vector3(-2.13, 2.01, 0.036))
		for j in 20:
			var a := TAU * j / 20
			var b := TAU * (j + 1) / 20
			var p := Vector3(cos(a), 0.36 * sin(a), 0)
			var q := Vector3(cos(b), 0.36 * sin(b), 0)
			k.inside.quad(rot * p, rot * q, rot * (q * 0.96), rot * (p * 0.96), wall.basis.z, col)
	k.inside.blob(wall * Vector3(-2.13, 2.01, 0.045), Vector3(0.102, 0.102, 0.035), col)
	k.label(wall.translated_local(Vector3(1.09, 2.51, 0.052)), "ФИЗМАТШКОЛА   •   НГУ", 4.57, 0.43, col)
	k.label(wall.translated_local(Vector3(1.09, 1.97, 0.052)), DIRECTORY[level], 4.47, 0.26, Kit.STEEL)


func _table(f: Transform3D) -> void:
	k.inside.cyl(Vector3.ZERO, 0.38, 0.37, 0.046, 10, Kit.FRAME, true, f)
	k.inside.cyl(Vector3.ZERO, 0.065, 0.065, 0.72, 6, Kit.FRAME, false, f)
	k.inside.cyl(Vector3.UP * 0.72, 0.64, 0.64, 0.062, 16, Kit.WHITE, true, f)
	k.shape(Vector3.UP * 0.42, Vector3(1.75, 0.84, 1.75), f)
	for i in 3:
		var seat := f * Kit.at(Vector3.ZERO, TAU / 3 * i)
		k.inside.box(Vector3(0, 0.455, 0.82), Vector3(0.48, 0.056, 0.47), GREEN, seat)
		k.inside.box(Vector3(0, 0.66, 1.04), Vector3(0.48, 0.44, 0.05), GREEN, seat)
		for x: float in [-0.2, 0.2]:
			for z: float in [0.64, 1.01]:
				k.inside.box(Vector3(x, 0.22, z), Vector3(0.028, 0.44, 0.028), Kit.STEEL, seat)


func _plant(p: Vector3) -> void:
	k.inside.cyl(p, 0.26, 0.32, 0.56, 8, Kit.WHITE)
	k.shape(p + Vector3.UP * 0.37, Vector3(0.54, 0.74, 0.54))
	for i in 6:
		var dir := Vector3(cos(i * 2.4), 0, sin(i * 2.4))
		k.inside.blob(p + Vector3.UP * (0.91 + (i % 3) * 0.16) + dir * 0.15, Vector3(0.17, 0.48, 0.17),
			GREEN.lightened(0.057 * i), 5)


func _bench(f: Transform3D) -> void:
	for x: float in [-1.53, 1.53]:
		k.inside.box(Vector3(x, 0.17, 0), Vector3(0.088, 0.34, 0.51), Kit.FRAME, f)
	k.inside.box(Vector3(0, 0.42, 0), Vector3(3.69, 0.17, 0.65), Kit.WOOD, f)
	k.shape(Vector3(0, 0.25, 0), Vector3(3.69, 0.5, 0.65), f)


func _bulletin(f: Transform3D, level: int) -> void:
	k.inside.box(Vector3.ZERO, Vector3(3.88, 1.68, 0.066), Kit.FRAME, f)
	k.label(f.translated_local(Vector3(0, 0.594, 0.04)), "СУНЦ НГУ     /     " + DIRECTORY[level], 3.59, 0.27, Kit.WHITE, 11)
	for i in 6:
		var page := f.translated_local(Vector3(0.608 * i - 1.52, -0.13, 0.048))
		k.inside.box(Vector3.ZERO, Vector3(0.53, 0.93, 0.018), Kit.WHITE, page)
		k.inside.box(Vector3(0, 0.29, 0.013), Vector3(0.43, 0.19, 0.009), Structure.COLORS[(level + i) % 5], page)
		for j in 4:
			k.inside.box(Vector3(0, 0.063 - j * 0.11, 0.013), Vector3(0.41, 0.022, 0.009), Kit.STEEL, page)


func _cabinet(f: Transform3D) -> void:
	for x: float in [-0.53, 0.53]:
		k.inside.box(Vector3(x, 1.15, 0.04), Vector3(1.045, 2.30, 0.095), Kit.STEEL, f)
		k.inside.box(Vector3(x * 0.24, 1.05, 0.103), Vector3(0.039, 0.31, 0.06), Kit.FRAME, f)
		for i in 5:
			k.inside.box(Vector3(x, 0.14 + i * 0.071, 0.095), Vector3(0.69, 0.027, 0.024), Kit.FRAME, f)
