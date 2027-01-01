extends RefCounted
## The shared pedestrian square by the east facade, in winter.

const Kit := preload("res://scripts/akadem/sunc_kit.gd")
const G := 0.084   # over the map's paths, just below the finished floor
const INK := Color("262b2d")
const CURB := Color("a6a7a3")
const PAVING := [Rect2(10.58, -2.15, 26.5, 25.8), Rect2(10.58, 23.65, 7.5, 24.7), Rect2(27.65, -18.0, 5.6, 15.85),
	Rect2(37.08, 7.85, 15.0, 4.85)]
var k: Kit


func build(kit: Kit) -> void:
	k = kit
	for r: Rect2 in PAVING:
		_paving(r)
	# Snow on the edge of the cleared footpath, low enough to step across.
	k.detail.box(Vector3(18.11, 0.047, 36), Vector3(0.24, 0.10, 24.7), Kit.SNOW)
	k.detail.box(Vector3(27.69, 0.047, 23.76), Vector3(19.2, 0.10, 0.24), Kit.SNOW)
	_monument(Kit.at(Vector3(14.05, G, 17.35), PI / 2 - 0.14))
	for i in 2:
		_flag(Kit.at(Vector3(14, G, 25.9 + i * 3.0), 0.94), i == 0)
	for p: Vector2 in [Vector2(20.8, 6.25), Vector2(33.3, 15.8), Vector2(32.7, -4.5), Vector2(17.53, 34.9)]:
		_lamp(Vector3(p.x, G, p.y))
	for p: Vector3 in [Vector3(16.2, 1.33, 2.7), Vector3(21.6, 0.83, 4.25), Vector3(27.8, 1.64, 4.6),
			Vector3(32.1, 2.03, 19), Vector3(24, 1.0, 20.3), Vector3(34.3, 0.9, 1.5)]:
		_planter(Vector3(p.x, G, p.z), p.y)
	for z: float in [15.7, 21.2]:
		_bench(Kit.at(Vector3(23.85, G, z), PI / 2))
	_pylon(Kit.at(Vector3(12.43, G, 3.85), PI / 2))
	# Address, wall-mounted dome cameras and the exterior intercom.
	var f := Kit.at(Vector3(Kit.HALF, Kit.GROUND, Kit.DOOR_Z), PI / 2)
	k.detail.box(Vector3(-4.56, 1.61, 0.033), Vector3(0.16, 0.34, 0.072), INK, f)
	k.detail.box(Vector3(-4.56, 1.67, 0.075), Vector3(0.1, 0.063, 0.016), Kit.BLUE, f)
	k.detail.box(Vector3(4.51, 2.15, 0.028), Vector3(0.77, 0.68, 0.06), Color("19436c"), f)
	k.label(f.translated_local(Vector3(4.51, 2.23, 0.066)), "4", 0.68, 0.51, Color.WHITE, 55)
	k.label(f.translated_local(Vector3(4.51, 1.95, 0.066)), "ПИРОГОВА", 0.69, 0.18, Color.WHITE, 44)
	for x: float in [-27.7, -4.62, 8.5]:
		k.detail.box(Vector3(x, 3.52, 0.128), Vector3(0.17, 0.089, 0.28), Kit.WHITE, f, false)
		k.detail.blob(f * Vector3(x, 3.47, 0.179), Vector3(0.09, 0.09, 0.09), INK)


func _paving(r: Rect2) -> void:
	var ground := Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(r.position.x, G, r.end.y))
	k.sheet(ground, r.size.x, r.size.y, Kit.Finish.PAVING, Vector2(r.position.x, -r.end.y))
	k.detail.box(Vector3(r.get_center().x, 0.039, r.get_center().y), Vector3(r.size.x, 0.078, r.size.y), CURB)


func _monument(f: Transform3D) -> void:
	k.detail.box(Vector3(0, 0.085, 0), Vector3(4.18, 0.17, 1.24), Kit.WHITE, f)
	var joint := Vector3(-0.68, 0.14, 0)
	var right := f * Transform3D(Basis(Vector3.BACK, PI / 4), joint)
	k.solid(k.detail, Vector3(1.90, 0.4, 0), Vector3(3.8, 0.80, 0.16), Kit.WHITE, right)
	k.solid(k.detail, Vector3(0.4, 1.20, 0), Vector3(0.8, 0.8, 0.16), Kit.WHITE, right)
	for side: float in [-1, 1]:
		var yaw := 0.0 if side > 0 else PI
		k.label(right * Kit.at(Vector3(1.87, 0.4, 0.09 * side), yaw), "СУНЦ НГУ", 3.6, 0.81, INK, 60)
		k.label(right * Kit.at(Vector3(0.4, 1.19, 0.09 * side), yaw), "Я", 0.7, 0.81, INK, 53)
	# Extruded red heart, straight sides flush with the inner V.
	var p := f * (joint + Vector3.UP * 1.12)
	var border := PackedVector3Array()
	for side: float in [-1, 1]:
		for i in 9:
			var t := (i if side < 0 else 8 - i) * PI / 8 - PI / 4
			border.append(p + f.basis * Vector3(side * (0.345 + 0.488 * cos(t)), 1.035 + 0.488 * sin(t), 0))
	border.append(p)
	var center := p + Vector3.UP * 0.55
	var ext := f.basis.z * 0.113
	for i in border.size():
		var a := border[i]
		var b := border[(i + 1) % border.size()]
		for s: float in [-1, 1]:
			k.detail.tri(center + s * ext, a + s * ext, b + s * ext, f.basis.z * s, Color("e51c35"))
		k.detail.quad(a - ext, b - ext, b + ext, a + ext, ext.cross(b - a).normalized(), Color("b90b27"))
	k.shape(Vector3(-0.68, 1.82, 0), Vector3(1.36, 1.03, 0.23), f)


func _flag(f: Transform3D, school: bool) -> void:
	k.detail.cyl(Vector3.ZERO, 0.19, 0.14, 0.32, 8, CURB, true, f)
	k.detail.cyl(Vector3.ZERO, 0.065, 0.04, 7.58, 8, Color("b5bdbf"), true, f)
	k.detail.blob(f * Vector3.UP * 7.64, Vector3.ONE * 0.085, Kit.WHITE)
	k.shape(Vector3.UP * 3.8, Vector3(0.18, 7.6, 0.18), f)
	# A fold at the pole and a second one near the hanging tip.
	var colors := [Color("13775a"), Kit.WHITE, Kit.WHITE] if school else [Color("ca2a3e"), Color("2156a2"), Kit.WHITE]
	var points := [Vector3(0.04, 6.47, 0), Vector3(0.44, 6.38, 0.15),
		Vector3(0.85, 6.09, 0.02), Vector3(1.29, 5.69, 0.21)]
	for i in 3:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var n := f.basis * ((b - a).cross(Vector3.UP)).normalized()
		for j in 3:
			var offset := Vector3.UP * 0.32 * j
			var top := offset + Vector3.UP * 0.32
			for side: float in [-1, 1]:
				k.detail.quad(f * (a + offset), f * (b + offset), f * (b + top), f * (a + top), n * side, colors[j])


func _pylon(f: Transform3D) -> void:
	k.solid(k.detail, Vector3.UP * 1.32, Vector3(0.74, 2.64, 0.22), Kit.WHITE, f)
	k.detail.box(Vector3(-0.352, 1.32, 0), Vector3(0.039, 2.64, 0.23), Kit.BLUE, f)
	var title := f * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-0.09, 1.24, 0.121))
	k.label(title, "Учебный корпус", 2.17, 0.32, INK, 48)
	k.label(f.translated_local(Vector3(0, 2.46, 0.121)), "СУНЦ НГУ", 0.64, 0.17, Color("155582"), 42)


func _lamp(p: Vector3) -> void:
	k.detail.cyl(p, 0.116, 0.085, 0.23, 8, INK)
	k.detail.cyl(p, 0.072, 0.039, 5.05, 8, INK)
	k.shape(p + Vector3.UP * 2.51, Vector3(0.18, 5.02, 0.18))
	for i in 6:
		var yaw := i * TAU / 6 + 0.27
		var base := p + Vector3.UP * (3.28 + (i % 3) * 0.34)
		var dir := Vector3(cos(yaw), 0, sin(yaw))
		var elbow := base + dir * (0.83 + (i % 2) * 0.18) + Vector3.UP * (1.16 - (i % 3) * 0.18)
		var tip := elbow + dir * 0.64 + Vector3.UP * 0.36
		_branch(base, elbow, 0.047)
		_branch(elbow, tip, 0.068)
		_branch(elbow + Vector3.DOWN * 0.042, tip + Vector3.DOWN * 0.042, 0.036, true)


func _branch(a: Vector3, b: Vector3, width: float, lit := false) -> void:
	var x := (b - a).normalized()
	var z := x.cross(Vector3.UP).normalized()
	var f := Transform3D(Basis(x, z.cross(x), z), (a + b) / 2)
	var batch := k.glow if lit else k.detail
	batch.box(Vector3.ZERO, Vector3(a.distance_to(b), width, width), INK, f, false)


func _planter(p: Vector3, r: float) -> void:
	k.detail.cyl(p, r, r, 0.37, 16, CURB)
	k.detail.cyl(p + Vector3.UP * 0.37, r, r, 0.05, 16, Kit.SNOW)
	k.shape(p + Vector3.UP * 0.2, Vector3(r * 1.65, 0.4, r * 1.65))
	for i in int(6 * r):
		var q := p + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * r * (0.26 + 0.117 * (i % 5))
		var h := 0.15 + 0.042 * (i % 4)
		k.detail.blob(q + Vector3.UP * 0.47, Vector3(0.24, h, 0.24), Color("405848"))
		k.detail.blob(q + Vector3.UP * (0.48 + h * 0.63), Vector3(0.212, h * 0.52, 0.212), Kit.SNOW)


func _bench(f: Transform3D) -> void:
	for s: float in [-1, 1]:
		k.detail.box(Vector3(s * 1.15, 0.205, 0), Vector3(0.29, 0.41, 0.61), CURB, f)
	for j in 5:
		k.detail.box(Vector3(0, 0.45, 0.26 - j * 0.13), Vector3(3.05, 0.08, 0.11), Kit.WOOD, f)
	k.shape(Vector3(0, 0.245, 0), Vector3(3.05, 0.49, 0.62), f)
