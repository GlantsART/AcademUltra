extends RefCounted
## Снежный рельеф финала. build(rect) — фон (только CPU); attach(parent) — главный поток (нода EndingSnow).
## height_at(p) — y меша по треугольникам; forest_at(p) — 0..1. Внутри карты и на PLATEAU м за ней — FLOOR_Y.
## LOD: 40 м до 2.56 км, 80 до 5.12, 160 до 10.24, 320 до 12.8 км. Шов: нечётные узлы мелкого кольца — на середине грубой линии.

const FLOOR_Y := -0.04
const PLATEAU := 40.0
const TREELINE := 145.0
const SEED := 20260714
const SHADER := preload("res://scripts/ending_landscape.gdshader")
const RING_CELL := [40.0, 80.0, 160.0, 320.0]
const RING_OUTER := [2560.0, 5120.0, 10240.0, 12800.0]


class Ring:
	var cell := 0.0
	var outer := 0.0
	var n := 0      # клеток по стороне
	var nh := 0     # полуширина дыры (её рисует мелкое кольцо), клеток
	var base := 0   # первая вершина кольца в общем буфере
	var h := PackedFloat32Array()


var _rect := Rect2()
var _rings: Array[Ring] = []
var _verts := PackedVector3Array()
var _nrms := PackedVector3Array()
var _cols := PackedColorArray()
var _idx := PackedInt32Array()
var _n_hill: FastNoiseLite
var _n_big: FastNoiseLite
var _n_mtn: FastNoiseLite
var _n_var: FastNoiseLite
var _n_forest: FastNoiseLite
var _n_grove: FastNoiseLite


func _init() -> void:
	_n_hill = _noise(1.0 / 1100.0, 4, 1)
	_n_big = _noise(1.0 / 3000.0, 3, 2)
	_n_mtn = _noise(1.0 / 1600.0, 3, 3)
	_n_var = _noise(1.0 / 4000.0, 2, 4)
	_n_forest = _noise(1.0 / 1650.0, 4, 5)
	_n_grove = _noise(1.0 / 310.0, 3, 6)


## Фон: буферы меша. Узлов, ArrayMesh и ресурсов рендера не создаёт.
func build(ground_rect: Rect2) -> void:
	_rect = ground_rect
	_rings.clear()
	_idx = PackedInt32Array()
	var total := 0
	var prev := 0.0
	for k in RING_CELL.size():
		var r := Ring.new()
		r.cell = RING_CELL[k]
		r.outer = RING_OUTER[k]
		r.n = roundi(2.0 * r.outer / r.cell)
		r.nh = roundi(prev / r.cell)
		r.base = total
		total += (r.n + 1) * (r.n + 1)
		prev = r.outer
		_rings.append(r)
	_verts.resize(total)
	_nrms.resize(total)
	_cols.resize(total)
	for r in _rings:
		_heights(r)
	for k in _rings.size() - 1:
		_snap(_rings[k])
	for r in _rings:
		_emit(r)


## Главный поток: ArrayMesh из готовых буферов, нода EndingSnow в parent.
func attach(parent: Node3D) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _verts
	arr[Mesh.ARRAY_NORMAL] = _nrms
	arr[Mesh.ARRAY_COLOR] = _cols
	arr[Mesh.ARRAY_INDEX] = _idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("ground_rect", Vector4(_rect.position.x, _rect.position.y, _rect.end.x, _rect.end.y))
	am.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "EndingSnow"
	mi.mesh = am
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func height_at(p: Vector2) -> float:
	var m := maxf(absf(p.x), absf(p.y))
	for r in _rings:
		if m < r.outer:
			return _sample(r, p)
	return _raw_height(p)


## Одни и те же массивы и поляны управляют посадкой и цветом дальних склонов.
## Вблизи посёлка лес гуще, дальше рощи распадаются на отдельные группы.
func forest_at(p: Vector2) -> float:
	var woods := _n_forest.get_noise_2d(p.x, p.y)
	var grove := _n_grove.get_noise_2d(p.x, p.y)
	var density := clampf(0.9 + 0.22 * woods + 0.46 * grove, 0.45, 1.0)
	var canopy := smoothstep(-0.39, -0.09, woods + 0.55 * grove)
	var gaps := smoothstep(1080.0, 1900.0, p.length() - 420.0 * grove)
	return density * lerpf(1.0, canopy, gaps)


## По мере удаления часть крон переходит из геометрии в материал рельефа.
static func canopy_lod(distance_m: float) -> float:
	return smoothstep(1340.0, 2690.0, distance_m)


## На высоких гребнях редеют и отдельные ели, и лес на дальнем плане.
static func tree_cover(height_m: float) -> float:
	return 1.0 - smoothstep(TREELINE, 410.0, height_m)


func _noise(freq: float, octaves: int, salt: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = SEED + salt
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	n.fractal_lacunarity = 2.0
	return n


func _raw_height(p: Vector2) -> float:
	var t := _dist(p) - PLATEAU
	if t <= 0.0:
		return FLOOR_Y
	# холмы 40–100 м; русла — извилистые впадины по нулям холмового шума
	var hn := _n_hill.get_noise_2d(p.x, p.y)
	var q := hn / 0.05
	var h := smoothstep(0.0, 500.0, t) * (130.0 * hn - 25.0 * exp(-q * q))
	# дальние массивы: с 1.6 км, полные к 3 км; высоты разнообразны, дальше ниже и глаже
	var far := smoothstep(1600.0, 3000.0, t)
	if far > 0.0:
		var big := _n_big.get_noise_2d(p.x, p.y)
		var qq := Vector2(p.x * 0.8 + p.y * 0.6, (p.y * 0.8 - p.x * 0.6) * 1.6)
		var rn := _n_mtn.get_noise_2d(qq.x, qq.y)
		var ridge := clampf(1.0 - sqrt(rn * rn + 0.05), 0.0, 1.0)
		var rw := 1.0 - 0.6 * smoothstep(3000.0, 8000.0, t)
		var m := maxf(1.2 * big + 0.45 * ridge * rw - 0.12, 0.0)
		var v := 0.25 + 0.75 * smoothstep(-0.2, 0.3, _n_var.get_noise_2d(p.x, p.y))
		h += far * v * m * 650.0 * (1.0 - 0.4 * smoothstep(4000.0, 12000.0, t))
	return FLOOR_Y + h


func _dist(p: Vector2) -> float:
	var dx := maxf(maxf(_rect.position.x - p.x, p.x - _rect.end.x), 0.0)
	var dz := maxf(maxf(_rect.position.y - p.y, p.y - _rect.end.y), 0.0)
	return sqrt(dx * dx + dz * dz)


## Высоты узлов. Узлы глубоко в дыре пропускаются; слой у её границы нужен нормалям.
func _heights(r: Ring) -> void:
	var s := r.n + 1
	var c := r.n >> 1
	r.h.resize(s * s)
	for j in s:
		for i in s:
			if maxi(absi(i - c), absi(j - c)) >= r.nh - 1:
				r.h[i + j * s] = _raw_height(Vector2(-r.outer + i * r.cell, -r.outer + j * r.cell))


## Нечётные узлы внешней границы — на середину грубой линии (среднее чётных соседей).
func _snap(r: Ring) -> void:
	var s := r.n + 1
	var last := r.n
	for i in range(1, last, 2):
		r.h[i] = 0.5 * (r.h[i - 1] + r.h[i + 1])
		r.h[i + last * s] = 0.5 * (r.h[i - 1 + last * s] + r.h[i + 1 + last * s])
	for j in range(1, last, 2):
		r.h[j * s] = 0.5 * (r.h[(j - 1) * s] + r.h[(j + 1) * s])
		r.h[last + j * s] = 0.5 * (r.h[last + (j - 1) * s] + r.h[last + (j + 1) * s])


## COLOR.r = сомкнутость крон, g = доля крон в материале. Диагональ как в _sample.
func _emit(r: Ring) -> void:
	var s := r.n + 1
	var c := r.n >> 1
	for j in s:
		var z := -r.outer + j * r.cell
		for i in s:
			var x := -r.outer + i * r.cell
			var v := r.base + i + j * s
			var il := maxi(i - 1, 0)
			var ir := mini(i + 1, r.n)
			var jd := maxi(j - 1, 0)
			var ju := mini(j + 1, r.n)
			var gx := (r.h[ir + j * s] - r.h[il + j * s]) / ((ir - il) * r.cell)
			var gz := (r.h[i + ju * s] - r.h[i + jd * s]) / ((ju - jd) * r.cell)
			_verts[v] = Vector3(x, r.h[i + j * s], z)
			_nrms[v] = Vector3(-gx, 1.0, -gz).normalized()
			if maxi(absi(i - c), absi(j - c)) >= r.nh:
				var p := Vector2(x, z)
				_cols[v] = Color(forest_at(p) * tree_cover(_verts[v].y), canopy_lod(p.length()), 0.0, 1.0)
	for j in r.n:
		for i in r.n:
			if i >= c - r.nh and i < c + r.nh and j >= c - r.nh and j < c + r.nh:
				continue   # внутри дыры — рисует мелкое кольцо
			var a := r.base + i + j * s
			_idx.append_array(PackedInt32Array([a, a + 1, a + s + 1, a, a + s + 1, a + s]))


## Интерполяция по тем же треугольникам, что в меше (диагональ (0,0)–(1,1)).
func _sample(r: Ring, p: Vector2) -> float:
	var fx := (p.x + r.outer) / r.cell
	var fz := (p.y + r.outer) / r.cell
	var i := clampi(floori(fx), 0, r.n - 1)
	var j := clampi(floori(fz), 0, r.n - 1)
	var u := fx - i
	var v := fz - j
	var s := r.n + 1
	var h00 := r.h[i + j * s]
	var h10 := r.h[i + 1 + j * s]
	var h01 := r.h[i + (j + 1) * s]
	var h11 := r.h[i + 1 + (j + 1) * s]
	if u >= v:
		return h00 + u * (h10 - h00) + v * (h11 - h10)
	return h00 + u * (h11 - h01) + v * (h01 - h00)
