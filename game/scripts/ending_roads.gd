extends RefCounted
## Дорожная сеть финала: магистраль 29 м с разделителем, Бердское шоссе с запада (два пути по 14 м из OSM,
## продолжены по касательной к реальным концам), примыкания с юга и севера, съезды к горизонту.
## Одна поверхность (MeshInstance3D «EndingRoads»). Разметка и обочины — в ending_roads.gdshader по UV.
## is_clear() — индекс отрезков в ячейках 64 м, растеризации нет. Координаты: x — восток, z — юг, метры.

const Landscape := preload("res://scripts/ending_landscape.gd")
const SHADER := preload("res://scripts/ending_roads.gdshader")

const STEP := 12.0            # шаг сечений вдоль оси, м
const SEG_EVERY := 4          # в индекс попадает отрезок на каждые 4 сечения
const CELL := 64.0            # ячейка индекса is_clear, м
const LIFT := 0.10            # асфальт над рельефом у стыков с картой, м
const BUMP := 1.0             # подъём полотна над рельефом на склонах, м (кромки остаются внизу)
const SINK_DEPTH := 0.35      # заглубление последних метров въезда под асфальт магистрали, м
const BERM := 0.42            # гребень снежного вала у магистрали, м
const SKIRT := -0.7           # низ откоса, м
const MAIN_HALF := 14.5       # внешний край магистрали от оси, м
const LANE := 7.5             # ось въезда/съезда на полосе магистрали от её оси, м
const JOIN_HALF := 1.5        # полуширина полотна у слияния (3.0 м), м
const TAPER := 40.0           # длина сужения до слияния, м
const MINOR := ["footway", "path", "steps", "track", "cycleway", "pedestrian"]

var _cells: Dictionary = {}   # Vector2i -> Array из PackedFloat32Array(ax, az, bx, bz, радиус)
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()


## Считает сеть в чистых CPU-буферах: без нод, мешей и обращений к миру. map_roads только читается
## (содержимое world.data["roads"]), не изменяется. Можно вызывать из рабочего потока; ставит сеть attach() на главном.
func build(land: Landscape, rect: Rect2, map_roads: Array) -> void:
	# Магистраль: запад → восток, мягкий S-изгиб, концы у горизонта.
	var mc := _path(land, _main_ctrl(), 11.0, 3.5, true)

	# Бердское шоссе с запада: два пути по 14 м (как в OSM), продолжают реальные концы по их направлению.
	var wn := _end(map_roads, Vector2(rect.position.x, 323.0), Vector2.LEFT)
	_path(land, _ray(wn, [Vector2(-1600, 190), Vector2(-2700, 80), Vector2(-4200, -10), Vector2(-7000, -140)]), 7.0, 2.0, false)
	var ws := _end(map_roads, Vector2(rect.position.x, 344.8), Vector2.LEFT)
	_path(land, _ray(ws, [Vector2(-1600, 212), Vector2(-2700, 102), Vector2(-4200, 20), Vector2(-7000, -110)]), 7.0, 2.0, false)

	# Примыкания с юга: въезд заходит на асфальт магистрали касательно, последние метры заглублены.
	var sb := _end(map_roads, Vector2(-484.2, rect.end.y), Vector2.DOWN)
	_path(land, _merge(sb, mc), 7.0, 2.0, false, false, true)
	var sz := _end(map_roads, Vector2(271.8, rect.end.y), Vector2.DOWN)
	_path(land, _merge(sz, mc), 3.9, 1.5, false, false, true)

	# Съезды на юг с полосы магистрали, к горизонту.
	_path(land, _depart(mc, -2200.0, -1.0, [Vector2(-3200, 1700), Vector2(-4400, 2050), Vector2(-6000, 2400), Vector2(-7600, 2600)]), 3.0, 1.5, false, true, false)
	_path(land, _depart(mc, 1700.0, 1.0, [Vector2(2050, 1380), Vector2(2500, 1640), Vector2(3300, 2300), Vector2(4500, 3300), Vector2(6000, 4000), Vector2(6500, 4500)]), 3.0, 1.5, false, true, false)

	# Местные трассы от настоящих дорог на востоке и севере, к горизонту.
	var e := _end(map_roads, Vector2(rect.end.x, 389.0), Vector2.RIGHT)
	_path(land, _ray(e, [Vector2(1700, 220), Vector2(2400, 40), Vector2(3300, -300), Vector2(4300, -650), Vector2(5300, -900), Vector2(6400, -1200)]), 3.5, 1.5, false)
	var nn := _end(map_roads, Vector2(331.0, rect.position.y), Vector2.UP)
	_path(land, _ray(nn, [Vector2(150, -1500), Vector2(-100, -2700), Vector2(-300, -4300), Vector2(-500, -5600), Vector2(-800, -7000)]), 7.3, 2.0, false)


## Точка на дороге: false — внутри асфальта или обочин (откосы не учитываются). Вне сети — всегда true.
func is_clear(p: Vector2) -> bool:
	for s in _cells.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), []):
		var q := Geometry2D.get_closest_point_to_segment(p, Vector2(s[0], s[1]), Vector2(s[2], s[3]))
		if p.distance_to(q) < s[4]:
			return false
	return true


# ------------------------------------------------------------ профили: Vector2(смещение от оси, подъём)

func _prof_main() -> PackedVector2Array:
	return PackedVector2Array([Vector2(-21, SKIRT), Vector2(-MAIN_HALF, LIFT), Vector2(-13, BERM),
		Vector2(-11, LIFT), Vector2(-3, LIFT), Vector2(3, LIFT), Vector2(11, LIFT), Vector2(13, BERM),
		Vector2(MAIN_HALF, LIFT), Vector2(21, SKIRT)])


func _prof_road(hw: float, sh: float) -> PackedVector2Array:
	var o := hw + sh
	return PackedVector2Array([Vector2(-o - 4.0, SKIRT), Vector2(-o, LIFT), Vector2(-hw, LIFT),
		Vector2(hw, LIFT), Vector2(o, LIFT), Vector2(o + 4.0, SKIRT)])


# ------------------------------------------------------------ путь: сечения, вершины, индекс

## Полоса дороги по сплайну ctrl. Возвращает ось (сечения). join_start / join_end — конец на магистрали:
## полотно сужается до 3 м на TAPER, обочина уходит под асфальт, последние метры заглубляются.
func _path(land: Landscape, ctrl: PackedVector2Array, hw: float, sh: float, main: bool,
		join_start: bool = false, join_end: bool = false) -> PackedVector2Array:
	var c := _split_at_cells(_resample(ctrl))
	var n := c.size()
	var base := _v.size()
	var outer := hw + sh
	var prof_main := _prof_main()
	var k := prof_main.size() if main else 6
	var s := PackedFloat32Array([0.0])
	for i in range(1, n):
		s.append(s[i - 1] + c[i].distance_to(c[i - 1]))
	var total := s[n - 1]
	for i in n:
		var t := (c[mini(i + 1, n - 1)] - c[maxi(i - 1, 0)]).normalized()
		var lat := Vector2(-t.y, t.x)
		var a_s := s[i]
		var a_e := total - s[i]
		var f := 1.0      # 1 вдали от стыков, 0 на стыке
		var sink := 0.0   # 1 — полностью заглублён у стыка с магистралью
		if join_start:
			f = minf(f, smoothstep(0.0, TAPER, a_s))
			sink = maxf(sink, 1.0 - smoothstep(20.0, 40.0, a_s))
		if join_end:
			f = minf(f, smoothstep(0.0, TAPER, a_e))
			sink = maxf(sink, 1.0 - smoothstep(20.0, 40.0, a_e))
		# Подъём на склонах: 0 у стыков с магистралью и у края карты (там LIFT), полный вдали.
		var rise := 0.0 if main else BUMP * smoothstep(60.0, 120.0, minf(a_s, a_e))
		var hw_i := lerpf(JOIN_HALF, hw, f)
		var sh_i := lerpf(0.0, sh, f)
		var oi := hw_i + sh_i
		var lift := LIFT + rise - SINK_DEPTH * sink
		var prof := prof_main if main else _prof_road(hw_i, sh_i)
		for j in k:
			var off: float = prof[j].x
			var p := c[i] + lat * off
			var y: float = prof[j].y
			if y >= LIFT:       # асфальт и гребни поднимаются/заглубляются, кромки откоса остаются внизу
				y += lift - LIFT
			var nrm := Vector3.UP
			if absf(off) > oi:
				nrm = (Vector3.UP + Vector3(lat.x, 0.0, lat.y) * signf(off) * 0.6).normalized()
			_v.append(Vector3(p.x, land.height_at(p) + y, p.y))
			_n.append(nrm)
			_uv.append(Vector2(off, s[i]))
			_uv2.append(Vector2(hw_i, oi))
			_c.append(Color(1.0 if main else 0.0, 0.0, 0.0, 1.0))
	# Обход по часовой стрелке (лицевая сторона Godot): верх дороги смотрит вверх.
	for i in n - 1:
		for j in k - 1:
			var a := base + i * k + j
			var b := a + k
			_i.append_array([a, b + 1, a + 1, a, b, b + 1])
	for i in range(0, n - 1, SEG_EVERY):
		_seg(c[i], c[mini(i + SEG_EVERY, n - 1)], outer)
	return c


## Отрезок в индекс: во все ячейки 64 м, которые пересекает bbox отрезка, расширенный на радиус.
## Проверяемый радиус — r + 3 м (запас от кромки).
func _seg(a: Vector2, b: Vector2, r: float) -> void:
	var m := r + 3.0
	var s := PackedFloat32Array([a.x, a.y, b.x, b.y, m])
	for x in range(floori((minf(a.x, b.x) - m) / CELL), floori((maxf(a.x, b.x) + m) / CELL) + 1):
		for z in range(floori((minf(a.y, b.y) - m) / CELL), floori((maxf(a.y, b.y) + m) / CELL) + 1):
			var key := Vector2i(x, z)
			if not _cells.has(key):
				_cells[key] = []
			_cells[key].append(s)


## Сечения на каждой границе треугольника рельефа: внутри треугольника меш линеен, поэтому полотно,
## лежащее между такими сечениями, совпадает с мешем и не уходит под землю на гребнях сетки.
func _split_at_cells(c: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in c.size() - 1:
		var a := c[i]
		var b := c[i + 1]
		out.append(a)
		var n := maxi(1, ceili(a.distance_to(b) / 2.0))
		var p0 := a
		var t0 := _tri(a)
		for k in range(1, n + 1):
			var p1 := a.lerp(b, float(k) / n)
			if _tri(p1) == t0:
				p0 = p1
				continue
			var lo := p0
			var hi := p1
			for _it in 10:   # бисекция: 2 м / 2^10 ≈ 2 мм
				var mid := (lo + hi) * 0.5
				if _tri(mid) == t0:
					lo = mid
				else:
					hi = mid
			if lo.distance_to(a) > 0.1 and lo.distance_to(b) > 0.1:
				out.append(lo)
			p0 = hi
			t0 = _tri(hi)
	out.append(c[c.size() - 1])
	return out


## Идентификатор треугольника рельефа под точкой: кольцо, ячейка и половина ячейки (как в Landscape.height_at).
func _tri(p: Vector2) -> Vector4i:
	var m := maxf(absf(p.x), absf(p.y))
	var k := 0
	while k < Landscape.RING_OUTER.size() - 1 and m >= Landscape.RING_OUTER[k]:
		k += 1
	var cell: float = Landscape.RING_CELL[k]
	var outer: float = Landscape.RING_OUTER[k]
	var fx := (p.x + outer) / cell
	var fz := (p.y + outer) / cell
	var i := floori(fx)
	var j := floori(fz)
	return Vector4i(k, i, j, 1 if fx - i >= fz - j else 0)


func _resample(ctrl: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var m := ctrl.size()
	for i in m - 1:
		var p0: Vector2 = ctrl[maxi(i - 1, 0)]
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[i + 1]
		var p3: Vector2 = ctrl[mini(i + 2, m - 1)]
		var k := maxi(1, ceili(p1.distance_to(p2) / STEP))
		for j in k:
			var t := float(j) / float(k)
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(ctrl[m - 1])
	return out


## Точка оси магистрали при заданном x (магистраль монотонна по x).
func _centre_x(c: PackedVector2Array, x: float) -> Vector2:
	for i in c.size() - 1:
		var a := c[i]
		var b := c[i + 1]
		if (a.x - x) * (b.x - x) <= 0.0 and not is_equal_approx(a.x, b.x):
			return a.lerp(b, (x - a.x) / (b.x - a.x))
	return c[c.size() - 1]


# ------------------------------------------------------------ сплайны и примыкания

func _main_ctrl() -> PackedVector2Array:
	return PackedVector2Array([Vector2(-7000, 1095), Vector2(-5000, 1050), Vector2(-3000, 1072),
		Vector2(-1500, 1112), Vector2(-300, 1098), Vector2(700, 1068), Vector2(1800, 1094),
		Vector2(3200, 1135), Vector2(4800, 1150), Vector2(7000, 1118)])


## Продолжение настоящей дороги наружу: начало в её конце, затем точки дальше.
func _ray(e: Array, far: Array) -> PackedVector2Array:
	var c := PackedVector2Array([e[0], e[0] + e[1] * 60.0])
	for q in far:
		c.append(q)
	return c


## Въезд с севера: из настоящего конца наружу, поворот ~110 м и касательный заход на полосу магистрали
## (ось на LANE от её оси, то есть внутри асфальта).
func _merge(e: Array, mc: PackedVector2Array) -> PackedVector2Array:
	var p: Vector2 = e[0]
	var tx := p.x + 220.0
	var m := Vector2(tx, _centre_x(mc, tx).y - LANE)
	var p1: Vector2 = p + e[1] * 35.0
	var p2 := Vector2(p.x + 70.0, _centre_x(mc, p.x + 70.0).y - 26.0)
	var p3 := Vector2(m.x - 70.0, m.y - 6.0)
	return PackedVector2Array([p, p1, p2, p3, m])


## Съезд с полосы магистрали на юг: начинается на LANE от её оси внутри асфальта, уходит к горизонту.
func _depart(mc: PackedVector2Array, x: float, sgn: float, far: Array) -> PackedVector2Array:
	var p1 := Vector2(x, _centre_x(mc, x).y + LANE)
	var c := PackedVector2Array([p1, p1 + Vector2(sgn * 20.0, 14.0)])
	for q in far:
		c.append(q)
	return c


## Ближайший настоящий конец дороги OSM у target (в пределах 60 м) и его наружное направление.
## Без совпадения — сама точка target и направление edge_out.
func _end(roads: Array, target: Vector2, edge_out: Vector2) -> Array:
	var best := target
	var out := edge_out
	var best_d := 60.0
	for r in roads:
		var pts: Array = r.get("pts", [])
		if pts.size() < 2 or String(r.get("cls", "")) in MINOR:
			continue
		for ep in [0, pts.size() - 1]:
			var p := Vector2(pts[ep][0], pts[ep][1])
			var d := p.distance_to(target)
			if d < best_d:
				var nb_i: int = 1 if ep == 0 else ep - 1
				var nb := Vector2(pts[nb_i][0], pts[nb_i][1])
				best_d = d
				best = p
				out = (p - nb).normalized()
	return [best, out]


# ------------------------------------------------------------ меш (только главный поток)

## Создаёт меш и материал из готовых буферов и добавляет MeshInstance3D «EndingRoads» к parent.
## Объект одноразовый: вызывающий освобождает его после attach (is_clear до освобождения остаётся доступным).
func attach(parent: Node3D) -> void:
	if _v.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	arrays[Mesh.ARRAY_INDEX] = _i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "EndingRoads"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
